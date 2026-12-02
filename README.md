# qdata — A 股量化平台数据管道与研究/纸交易闭环系统

**[简体中文](README.md) | [English](README.en.md)**

---

## 文档导航

- **数据初始化与全量/增量 Runbook（含一键脚本）**：[docs/数据初始化与全量增量-Runbook.md](docs/数据初始化与全量增量-Runbook.md) · [`scripts/data_pipeline.sh`](scripts/data_pipeline.sh)
- **采集操作手册**：[docs/数据采集操作说明.md](docs/数据采集操作说明.md)
- **开发计划手册（✅/❌）**：[docs/开发计划手册.md](docs/开发计划手册.md)
- **量化平台开发手册（模块功能总册）**：[docs/量化平台开发手册.md](docs/量化平台开发手册.md)
- **运营后台 UI**：[docs/运营后台-UI与前端架构设计.md](docs/运营后台-UI与前端架构设计.md) · [`ui/ops-console/index.html`](ui/ops-console/index.html)
- **量化交易终端 UI（机构级高保真）**：[docs/量化交易终端-UI设计规范.md](docs/量化交易终端-UI设计规范.md) · [`ui/trading-terminal/index.html`](ui/trading-terminal/index.html)
- **Web 前端（React）**：[`apps/web`](apps/web) · BFF：`python -m qdata.jobs.web_api` → `cd apps/web && npm run dev`
- **开发功能进度**：[docs/开发功能进度.md](docs/开发功能进度.md)
- **执行计划（命令+备注）**：[docs/下一阶段执行计划-命令手册.md](docs/下一阶段执行计划-命令手册.md)
- **应用链路专项**：[docs/应用链路-开发计划.md](docs/应用链路-开发计划.md)
- **数据纵深与运维闭环**：[docs/数据纵深与运维闭环-开发计划.md](docs/数据纵深与运维闭环-开发计划.md)
- **M1.5 生产回填验收**：[docs/M1.5-生产回填验收.md](docs/M1.5-生产回填验收.md)
- **M3 实盘开闸验收**：[docs/M3-开闸验收.md](docs/M3-开闸验收.md)
- **下一阶段规划**：[docs/下一阶段功能规划.md](docs/下一阶段功能规划.md)

---

## 平台架构与数据流

`qdata` 面向 A 股日频量化研究与模拟交易（Paper Trading），核心采用五段式数据流并向上延伸至研究、回测与交易闭环：

```text
① 采集层 Fetcher（多源可插拔 / auto 故障转移）
  → ② Raw 区 Parquet（不可变数据湖）
  → ③ Loader 清洗转换 + HARD/SOFT 质检
  → ④ ClickHouse（dataset_version 版本发布）
  → ⑤ DataAPI / 种子因子 / 日频回测 / 实验矩阵 / 信号台 / Paper 模拟交易
  → ⑥ Web 终端（React + FastAPI BFF） & Streamlit 看板
```

### 常用快捷入口

- **一键运维脚本**：`bash scripts/data_pipeline.sh help`
- **指数成分**：`python -m qdata.jobs.sync_index_member`
- **行业分类**：`python -m qdata.jobs.sync_industry_member --levels sw_l1`
- **种子因子**：`python -m qdata.jobs.compute_factors --date <日>`
- **回测引擎**：`python -m qdata.jobs.run_backtest --start <起> --end <止> --factor mom_20`
- **策略实验矩阵**：`python -m qdata.jobs.run_experiment_matrix --start <起> --end <止>`
- **研究信号台**：`python -m qdata.jobs.build_signal --date <日> --factor ep --top-n 50`
- **个股五维研判**：`python -m qdata.jobs.stock_judgment --code 600000.SH --date <日>`
- **Paper 模拟调仓 / 盯市**：`python -m qdata.jobs.paper_rebalance --date <日>` / `python -m qdata.jobs.paper_mark --latest`
- **实时快照**：`python -m qdata.jobs.realtime_snapshot --source easyquotation`

---

## 目录结构

```text
qdata/
├── pyproject.toml
├── README.md                       # 中文说明文档
├── README.en.md                    # 英文说明文档 (English README)
├── scripts/
│   ├── data_pipeline.sh            # 数据初始化 / 全量 / 增量 / 校验 / 服务启动统一脚本
│   ├── dev_install.sh              # 可编辑安装 + 修复 import 路径
│   ├── ensure_import_path.py       # macOS/Py3.14 .pth 隐藏问题修复
│   ├── install_daily_cron.sh       # 安装工作日 17:30 日批 crontab
│   └── qdata.sh                    # PYTHONPATH=src 包装启动
├── schema/
│   └── clickhouse.sql              # ClickHouse 全部建表 DDL
├── dags/
│   └── daily_etl.py                # Airflow 每日 ETL DAG（含主数据）
├── apps/
│   └── web/                        # React 19 + TypeScript + Vite 前端应用
├── ui/
│   ├── ops-console/                # 运营后台静态高保真原型
│   └── trading-terminal/           # 量化交易终端高保真原型
├── src/qdata/
│   ├── jobs/                       # CLI 与服务入口（日历/回填/日批/因子/回测/实验/信号/Paper/Web API/Dashboard）
│   ├── prod.py                     # 生产主源固化与全市场约束
│   ├── publish.py                  # 数据版本发布
│   ├── release.py                  # dataset_version 连续性检查
│   ├── notify.py                   # 钉钉/企微 Webhook 告警
│   ├── constants.py                # A 股规则常量（板块、涨跌幅、整手规则）
│   ├── config.py                   # 配置（pydantic-settings，从环境变量读取）
│   ├── symbols.py                  # 证券代码格式转换
│   ├── calendar.py                 # 交易日历
│   ├── db.py                       # ClickHouse 连接与分区幂等写入
│   ├── fetchers/                   # ① 采集层（akshare/baostock/tushare/joinquant/efinance/mootdx/easyquotation/zvt/miniqmt）
│   ├── lake/                       # ② Raw 区（Parquet 落盘 + manifest 登记）
│   ├── loaders/                    # ③ 清洗转换（security_master/daily_bar/daily_basic/fin_statement/suspend/index/industry）
│   ├── quality/                    # 数据质检（HARD/SOFT 规则）
│   ├── index/                      # 指数成分 SCD2
│   ├── industry/                   # 申万行业属性 SCD2
│   ├── factors/                    # 六大种子因子计算（mom_20/mom_60/vol_20/turn_20/ep/bp）
│   ├── research/                   # 组合权重构建、技术指标(ta)、个股研判(judgment)、日频回测引擎(backtest/)
│   ├── apps/                       # 应用链路（实验矩阵/研究信号/因子监控/Paper 模拟盘）
│   ├── trading/                    # 交易网关(gateway)与交易成本模型(cost)
│   ├── risk/                       # 交易前风控检查
│   ├── brokers/                    # 交易通道（paper / miniqmt / easytrader）
│   ├── dashboard/                  # Streamlit 多页面看板
│   └── api/
│       ├── data_api.py             # get_price / get_universe / get_industry / get_fundamental / load_factor
│       ├── bff.py                  # FastAPI Web BFF 接口
│       ├── job_queue.py            # Web 后台作业队列
│       └── alerts.py               # 告警聚合
└── tests/                          # 单元与集成测试
```

---

## 快速开始

### 方式一：使用统一 Runbook 脚本（推荐）

详见 [docs/数据初始化与全量增量-Runbook.md](docs/数据初始化与全量增量-Runbook.md)：

```bash
# 1. 一键初始化（虚拟环境 + 依赖安装 + .env + ClickHouse 建表 + 交易日历）
bash scripts/data_pipeline.sh init

# 2. 一键全量历史回填（日线 → 估值/停牌/财务 → 指数/行业 → 种子因子）
bash scripts/data_pipeline.sh full 2025-07-01 2026-07-15

# 3. 盘后一键全链路增量更新（非交易日自动跳过）
bash scripts/data_pipeline.sh incremental

# 4. 数据连续性校验与水位状态查看
bash scripts/data_pipeline.sh status
bash scripts/data_pipeline.sh verify 2025-07-01 2026-07-15

# 5. 启动 Web 前后端或 Streamlit 看板（本地或 Docker 容器化）
bash scripts/data_pipeline.sh serve-bff        # 本地 FastAPI BFF (:8787)
bash scripts/data_pipeline.sh serve-web        # 本地 React Web (:5173)
bash scripts/data_pipeline.sh serve-dashboard  # 本地 Streamlit (:8501)
bash scripts/data_pipeline.sh docker-up        # Docker Compose 一键启动 (ClickHouse + BFF + Web)
```

### 方式二：分步原生 Python 命令

```bash
bash scripts/dev_install.sh
cp .env.example .env

# 可选行情源（Tushare / JoinQuant / Efinance / MootDX / EasyQuotation）
# .venv/bin/python -m pip install -e '.[sources,joinquant,web,dashboard]'

clickhouse-client --multiquery < schema/clickhouse.sql

.venv/bin/python -m qdata.fetchers --list-sources

# M1.5 生产：主源固化 + 全市场回填 + version 连续/smoke 全绿验收
# .env: QDATA_PROD_SOURCE=baostock  QDATA_AKSHARE_MAX_SYMBOLS=0
.venv/bin/python -m qdata.jobs.prod_backfill --start 2026-07-01 --end 2026-07-15

# 联调回填（可用 MAX_SYMBOLS）
.venv/bin/python -m qdata.jobs.sync_calendar --start 2026-01-01 --end 2026-12-31
.venv/bin/python -m qdata.jobs.backfill --start 2026-07-01 --end 2026-07-15 --source baostock
.venv/bin/python -m qdata.jobs.smoke --date 2026-07-15

# 或单日拉取入库
.venv/bin/python -m qdata.loaders.security_master --date 2026-07-15 --fetch
.venv/bin/python -m qdata.loaders.daily_bar --date 2026-07-15 --fetch
```

Raw 数据湖落盘路径：`data/data-lake/raw/<source>/<dataset>/dt=<date>/`。

---

## 多源采集支持

| 源 | 类型 | 安装 | 说明 |
|----|------|------|------|
| `akshare` | 历史 | 默认 | 东财等公开接口，网络敏感 |
| `baostock` | 历史 | 默认 | 稳定免费日线，默认生产兜底主源 |
| `tushare` | 历史 | `.[tushare]` + token | 正式跑批推荐，按积分计权 |
| `joinquant` | 历史 | `.[joinquant]` + 账号 | 聚宽 `jqdatasdk`（别名 `jq`），推荐用于 `daily_basic` / `suspend` / `fin_statement` 全量与增量 |
| `efinance` | 历史 | `.[efinance]` | 东财封装 |
| `mootdx` | 历史/实时 | `.[mootdx]` | 通达信协议（PyTDX） |
| `easyquotation` | 实时 | `.[easyquotation]` | 新浪/腾讯盘中快照，无历史日线 |
| `zvt` | 历史 | `.[zvt]` | 读本地 ZVT 库 |
| `miniqmt` | 历史/实时 | 本机 QMT+`xtquant` | 行情用 Fetcher；下单用 `get_broker` |
| `easytrader` | 交易 | `.[easytrader]`+客户端 | 仅交易通道，不做 ETL |

详见 [docs/数据采集操作说明.md](docs/数据采集操作说明.md)。

```bash
# 指定源 / 故障转移链
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset daily_bar --source tushare
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset daily_bar --source baostock
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset realtime_quote --source easyquotation
.venv/bin/python -m qdata.loaders.daily_bar --date 2026-07-15 --fetch --source mootdx
```

`QDATA_DATA_SOURCE=auto` 时按 `QDATA_DATA_SOURCE_CHAIN` 依次回退（默认 `akshare,baostock,tushare,efinance,mootdx`）。

### 排查：`No module named 'qdata'`

```bash
.venv/bin/python scripts/ensure_import_path.py
./scripts/qdata.sh -m qdata.loaders.security_master --date 2026-07-15 --fetch
```

---

## 核心设计要点

- **Raw 区不可变**：`raw/<source>/<dataset>/dt=<date>/`，原始响应落 Parquet 并登记 `raw_manifest`。
- **行情存不复权价 + 复权因子**：复权在 `DataAPI.get_price` 读取时动态计算（支持 `none` / `pre` / `post`），避免历史复权因子更新触发全表重写。
- **财务与选股域严格 PIT（Point-in-Time）**：财务报表按公告日 `ann_date <= T` 查询；指数成分与申万行业采用 SCD2（`in_date` / `out_date`）避免未来函数与幸存者偏差。
- **分区幂等与版本门禁**：Loader 按日先删后插；通过 HARD 质检后发布 `dataset_version`，研究与回测读取绑定版本号确保可复现。
- **行情与交易分离**：数据采集使用 `get_fetcher`，交易执行经由 `TradingGateway`（前置风控 `RiskLimits` + `CostModel`）调用 `get_broker`。
