# qdata 数据初始化与全量/增量操作手册 (Runbook)

> **配套自动化脚本**：[scripts/data_pipeline.sh](../scripts/data_pipeline.sh)  
> **适用场景**：新环境首次搭建、全市场历史数据回填、每个交易日盘后增量更新、数据质量验收与服务启动。

---

## 0. 快速速查表 (Cheat Sheet)

所有操作均已封装至统一脚本 `scripts/data_pipeline.sh`，可在项目根目录下直接调用：

| 阶段 | 目标 | 一键 Shell 命令 |
| :--- | :--- | :--- |
| **一、数据初始化** | 虚拟环境 + 建表 + 交易日历（一键） | `bash scripts/data_pipeline.sh init` |
| **一、数据初始化（分步）** | 1) 安装环境与 `.env`<br>2) 初始化 ClickHouse 表<br>3) 同步交易日历 | `bash scripts/data_pipeline.sh init-env`<br>`bash scripts/data_pipeline.sh init-schema`<br>`bash scripts/data_pipeline.sh init-calendar 2024-01-01 2026-12-31` |
| **二、全量数据获取** | 日线 → 估值/财务 → 指数/行业 → 因子（一键） | `bash scripts/data_pipeline.sh full 2025-07-01 2026-07-15` |
| **二、全量数据获取（分步）** | 1) 全量日线与主表<br>2) 按季度分段补齐日线<br>3) 全量估值/停牌/财务<br>4) 指数成分与申万行业<br>5) 批量计算种子因子 | `bash scripts/data_pipeline.sh full-bars 2025-07-01 2026-07-15`<br>`bash scripts/data_pipeline.sh full-depth next`<br>`bash scripts/data_pipeline.sh full-extras 2025-01-01 2026-07-15`<br>`bash scripts/data_pipeline.sh full-universe 2026-07-15`<br>`bash scripts/data_pipeline.sh full-factors 2025-07-01 2026-07-15` |
| **三、增量数据获取** | **盘后全链路增量日批（推荐）** | `bash scripts/data_pipeline.sh incremental` |
| **三、增量数据获取（专项）** | 1) 指定日期补跑日批<br>2) 估值/停牌/财务水位增量<br>3) 单日主数据+日线拉取入库<br>4) 盘中实时行情快照<br>5) 安装工作日 17:30 Cron | `bash scripts/data_pipeline.sh incremental 2026-07-15`<br>`bash scripts/data_pipeline.sh inc-extras`<br>`bash scripts/data_pipeline.sh inc-bars 2026-07-15 baostock`<br>`bash scripts/data_pipeline.sh inc-realtime easyquotation`<br>`bash scripts/data_pipeline.sh install-cron` |
| **四、数据校验与状态** | 1) 版本连续性 + 生产级冒烟<br>2) 单日生产冒烟检查<br>3) 全局库表水位与缺口总览 | `bash scripts/data_pipeline.sh verify 2025-07-01 2026-07-15`<br>`bash scripts/data_pipeline.sh smoke 2026-07-15`<br>`bash scripts/data_pipeline.sh status` |
| **五、启动服务与看板** | 1) 启动 FastAPI BFF (`:8787`)<br>2) 启动 React Web (`:5173`)<br>3) 启动 Streamlit (`:8501`) | `bash scripts/data_pipeline.sh serve-bff`<br>`bash scripts/data_pipeline.sh serve-web`<br>`bash scripts/data_pipeline.sh serve-dashboard` |

---

## 一、 数据初始化（首次必做）

### 1.1 环境安装与配置文件生成
```bash
bash scripts/data_pipeline.sh init-env
```
**底层执行内容：**
1. 调用 `scripts/dev_install.sh` 创建 `.venv` 虚拟环境并安装核心包及 `ensure_import_path.py`。
2. 安装扩展依赖：`pip install -e ".[sources,joinquant,web,dashboard]"`。
3. 若根目录不存在 `.env`，自动从 `.env.example` 复制生成。

**关键 `.env` 配置项检查清单：**
```dotenv
# 1. ClickHouse 数据库连接
QDATA_CH_HOST=localhost
QDATA_CH_PORT=8123
QDATA_CH_DATABASE=qdata
QDATA_CH_USER=default
QDATA_CH_PASSWORD=quant123456

# 2. 生产日线主源与全市场门禁（禁止 auto，MAX_SYMBOLS 必须为 0）
QDATA_PROD_SOURCE=baostock
QDATA_PROD_MIN_UNIVERSE=500
QDATA_AKSHARE_MAX_SYMBOLS=0

# 3. 扩展数据源（推荐开启 JoinQuant 用于 daily_basic / suspend / fin_statement）
QDATA_EXTRAS_SOURCE=joinquant
QDATA_JOINQUANT_ENABLED=true
QDATA_JOINQUANT_USER=你的11位手机号
QDATA_JOINQUANT_PASSWORD=你的聚宽密码

# 4. 可选：Tushare Pro（若主源或财务使用 tushare 时开启）
QDATA_TUSHARE_ENABLED=false
# QDATA_TUSHARE_TOKEN=你的token
```

### 1.2 初始化 ClickHouse 库表
确保本地 ClickHouse 服务已启动，执行：
```bash
bash scripts/data_pipeline.sh init-schema
# 等价底层命令：
# clickhouse-client --multiquery < schema/clickhouse.sql
```
将创建 `qdata` 数据库及以下核心表：
- 基础与行情：`trade_calendar`、`security_master`、`daily_bar`、`daily_basic`、`suspend`、`fin_statement`
- 选股域与因子：`index_member`（SCD2）、`industry_member`（SCD2）、`factor_value`
- 版本与运行记录：`dataset_version`、`raw_manifest`、`quality_check_log`、`backtest_run`、`backtest_equity`、`experiment_run`

### 1.3 同步交易日历 (`trade_calendar`)
所有区间回填与每日增量作业都依赖交易日历表判断开市日：
```bash
bash scripts/data_pipeline.sh init-calendar 2024-01-01 2026-12-31
# 等价底层命令：
# .venv/bin/python -m qdata.jobs.sync_calendar --start 2024-01-01 --end 2026-12-31 --source baostock
```

---

## 二、 如何获取全量数据（历史回填）

全量回填支持**一键全流程执行**，也支持**分步执行**（推荐长周期历史分步执行，方便观察进度）。所有采集步骤均遵循先落盘 `data/data-lake/raw/<source>/<dataset>/dt=<YYYY-MM-DD>/data.parquet`，再清洗入库 ClickHouse，中断重跑会自动复用已完整落盘的 Raw 文件。

### 2.1 步骤一：全量日线与证券主表回填 (`security_master` + `daily_bar` + `adj_factor`)
- **方式 A：指定起止日期区间回填**
  ```bash
  bash scripts/data_pipeline.sh full-bars 2025-07-01 2026-07-15
  # 等价底层命令：
  # .venv/bin/python -m qdata.jobs.prod_backfill --start 2025-07-01 --end 2026-07-15 --skip-calendar
  ```
- **方式 B：按季度分段回填编排（适合 1 年以上长周期）**
  ```bash
  # 1. 查看各季度（2025Q3 ~ 2026Q3a）已发布天数与缺口
  bash scripts/data_pipeline.sh full-depth status

  # 2. 自动跑下一个未完成的季度（或指定 2025Q3）
  bash scripts/data_pipeline.sh full-depth next
  bash scripts/data_pipeline.sh full-depth 2025Q3
  ```

### 2.2 步骤二：全量估值、停复牌与财务三大表 (`daily_basic` / `suspend` / `fin_statement`)
使用 `sync_market_extras --mode full` 全量拉取区间内的换手率/市值/PE/PB（按交易日）、停复牌（按交易日）以及三大财务报表（按公告日 `ann_date` PIT 建模，建议财务起点比研究起点提前半年以保证首日 PIT 财务覆盖）：
```bash
bash scripts/data_pipeline.sh full-extras 2025-01-01 2026-07-15
# 等价底层命令：
# .venv/bin/python -m qdata.jobs.sync_market_extras \
#   --source joinquant --mode full --start 2025-01-01 --end 2026-07-15 --reuse-min-rows 500
```
- 若只需单独拉取某一项，可传第 3 个参数过滤（`basic`、`suspend`、`finance` 逗号组合）：
  ```bash
  bash scripts/data_pipeline.sh full-extras 2025-01-01 2026-07-15 finance
  ```

### 2.3 步骤三：同步指数成分与申万行业分类 (`index_member` / `industry_member`)
```bash
bash scripts/data_pipeline.sh full-universe 2026-07-15
# 等价底层命令：
# .venv/bin/python -m qdata.jobs.sync_index_member --date 2026-07-15
# .venv/bin/python -m qdata.jobs.sync_industry_member --date 2026-07-15 --levels sw_l1,sw_l2
```
> **注意**：若拥有 Tushare 积分并希望回放多年历史指数调仓进出记录，可执行：
> `.venv/bin/python -m qdata.jobs.sync_index_member --mode tushare --start 2020-01-01 --end 2026-07-15`

### 2.4 步骤四：全量计算历史种子因子 (`factor_value`)
当日线（需 ≥21～60 个交易日窗口）与 `daily_basic` / `fin_statement` 就绪后，批量计算六大种子因子（`mom_20`, `mom_60`, `vol_20`, `turn_20`, `ep`, `bp`）：
```bash
bash scripts/data_pipeline.sh full-factors 2025-07-01 2026-07-15
# 等价底层命令：
# .venv/bin/python -m qdata.jobs.compute_factors --start 2025-07-01 --end 2026-07-15 --version v1
```

---

## 三、 如何获取增量数据（日常更新）

### 3.1 盘后一键全链路增量（生产推荐）
每个交易日收盘后（如 `17:30`），执行以下命令即可一站式完成当日所有增量同步、计算、质检、发布与因子监控（若当天是非交易日会自动跳过并返回成功）：
```bash
# 更新「今天」（上海时区）
bash scripts/data_pipeline.sh incremental

# 或补跑指定交易日
bash scripts/data_pipeline.sh incremental 2026-07-15
```
**内部自动串联的增量流程：**
1. **日历滚动同步**：自动更新 `[当日-40天, 当日+5天]` 的交易日历。
2. **主表与日线增量**：使用生产主源拉取当日全市场主表、日线、复权因子与估值（`--with-basic`），执行 HARD 质检，通过后写入 `dataset_version` 并跑 `smoke` 验证。
3. **Extras 水位自动追平 (`--with-extras`)**：查询 ClickHouse 内 `daily_basic`、`suspend`、`fin_statement` 的最大日期水位，自动从 `max_date + 1` 增量拉取至当日。
4. **选股域与因子增量 (`--post-m2` + `--sync-industry`)**：更新当日指数成分快照、申万 L1/L2 行业快照、计算当日 6 个种子因子。
5. **软挂因子监控 (`A405`)**：检查当日因子覆盖率与分层收益，生成监控报告落盘 `data/data-lake/factor_monitor/<date>/report.json`，如有异常或配置了 `QDATA_ALERT_WEBHOOK` 会自动推送钉钉/企微通知。

### 3.2 注册 Crontab 定时自动增量
```bash
bash scripts/data_pipeline.sh install-cron
# 查看已注册的定时任务（每周一至周五 17:30 自动运行，日志输出至 logs/daily_run.log）：
crontab -l | grep qdata
```

### 3.3 单模块独立增量命令
当只需要单独补齐某类增量数据时：
- **仅按数据库水位增量同步估值/停牌/财务**：
  ```bash
  bash scripts/data_pipeline.sh inc-extras
  # 或指定截止日：
  bash scripts/data_pipeline.sh inc-extras 2026-07-15
  ```
- **仅拉取并入库某一天的主数据 + 日线**：
  ```bash
  bash scripts/data_pipeline.sh inc-bars 2026-07-15 baostock
  ```
- **盘中拉取实时行情快照（落盘 Raw 供模拟盘盯市叠加）**：
  ```bash
  bash scripts/data_pipeline.sh inc-realtime easyquotation
  ```

---

## 四、 数据校验与水位查看

### 4.1 全局数据水位与缺口概览
随时查看各季度日线完成度（DD1）、估值/财务对齐情况（DD2）、因子覆盖情况（DD3）以及 ClickHouse 各核心表的总行数与起止日期：
```bash
bash scripts/data_pipeline.sh status
```

### 4.2 区间版本连续性与生产级冒烟验收
验证指定区间内是否**每一个交易日**都已成功发布 `dataset_version`（无断档、且每日股票数 ≥ `QDATA_PROD_MIN_UNIVERSE`），并对尾日执行生产级 DataAPI 读写与 M2 软门禁测试：
```bash
bash scripts/data_pipeline.sh verify 2025-07-01 2026-07-15
```
看到终端输出 `ACCEPTANCE PASS` 与 `SMOKE OK` 即表示数据底座验收全绿。

---

## 五、 启动可视化看板与 Web 服务（本地 & Docker 容器化部署）

### 5.1 本地直接启动
```bash
# 1. 启动 FastAPI BFF 后端（默认 http://127.0.0.1:8787）
bash scripts/data_pipeline.sh serve-bff

# 2. 另开终端启动 React Web 前端（默认 http://localhost:5173，自动代理 /api -> :8787）
bash scripts/data_pipeline.sh serve-web

# 3. 或启动 Streamlit 统一数据与回测看板（默认 http://127.0.0.1:8501）
bash scripts/data_pipeline.sh serve-dashboard
```

### 5.2 Docker 容器化部署（数据库 / 后端 / 前端独立 Dockerfile + Docker Compose）
项目已内置数据库、后端、前端三套独立容器构建文件与编排文件：
- **数据库 Dockerfile**：[schema/Dockerfile](../schema/Dockerfile)（基于 `clickhouse/clickhouse-server:24.8`，内置 `schema/clickhouse.sql`，容器首次启动自动建库建表）
- **后端 Dockerfile**：[Dockerfile](../Dockerfile)（基于 `python:3.12-slim`，包含 `qdata` 核心包、数据源插件、FastAPI BFF 及 Streamlit）
- **前端 Dockerfile**：[apps/web/Dockerfile](../apps/web/Dockerfile)（多阶段构建：`node:22-alpine` 打包静态产物 + `nginx:1.27-alpine` 托管并反向代理 `/api/` 至后端 BFF）
- **容器编排**：[docker-compose.yml](../docker-compose.yml)（一键构建并拉起 `clickhouse` + `bff` + `web`）

```bash
# 1. 一键构建并启动全套容器（ClickHouse + 后端 BFF + 前端 Web）
bash scripts/data_pipeline.sh docker-up
# 等价于：docker compose up -d --build

# 2. 分别单独构建数据库、后端、前端镜像
bash scripts/data_pipeline.sh docker-build
# 等价于：
# docker build -t qdata-clickhouse:latest -f schema/Dockerfile schema
# docker build -t qdata-backend:latest -f Dockerfile .
# docker build -t qdata-web:latest -f apps/web/Dockerfile apps/web

# 3. 在运行中的后端容器中执行数据初始化 / 全量 / 增量作业
docker compose exec bff python -m qdata.jobs.sync_calendar --start 2024-01-01 --end 2026-12-31
docker compose exec bff python -m qdata.jobs.daily_run --post-m2 --with-basic

# 4. 停止容器
bash scripts/data_pipeline.sh docker-down
```
启动后访问地址：
- **React Web 前端**：`http://localhost:5173`
- **FastAPI BFF 接口**：`http://localhost:8787/api/overview`
- **ClickHouse HTTP**：`http://localhost:8123`
