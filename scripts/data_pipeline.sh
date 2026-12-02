#!/usr/bin/env bash
# ==============================================================================
# qdata 数据管道统一运维脚本 (Runbook CLI)
# 覆盖：
#   一、数据初始化 (init / init-env / init-schema / init-calendar)
#   二、全量数据获取 (full / full-bars / full-extras / full-universe / full-factors)
#   三、增量数据获取 (incremental / inc-daily / inc-extras / inc-bars / inc-realtime)
#   四、数据校验与状态查看 (verify / status)
#   五、可视化服务启动 (serve-bff / serve-web / serve-dashboard)
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

export PYTHONPATH="${ROOT}/src${PYTHONPATH:+:$PYTHONPATH}"

# 解析 Python 解释器
resolve_python() {
  if [[ -x "$ROOT/.venv/bin/python" ]]; then
    echo "$ROOT/.venv/bin/python"
  elif command -v python3 >/dev/null 2>&1; then
    command -v python3
  else
    echo "错误: 未找到 .venv/bin/python 或 python3，请先运行: bash scripts/data_pipeline.sh init-env" >&2
    exit 1
  fi
}

# 默认参数（可通过环境变量覆盖）
CAL_START="${CAL_START:-2024-01-01}"
CAL_END="${CAL_END:-2026-12-31}"
FULL_START="${FULL_START:-2025-07-01}"
FULL_END="${FULL_END:-2026-07-15}"
FINANCE_START="${FINANCE_START:-2025-01-01}"
PROD_SOURCE="${PROD_SOURCE:-baostock}"
EXTRAS_SOURCE="${EXTRAS_SOURCE:-joinquant}"
FACTOR_VERSION="${FACTOR_VERSION:-v1}"
INDUSTRY_LEVELS="${INDUSTRY_LEVELS:-sw_l1,sw_l2}"

log_step() {
  printf "\n\033[1;34m==> [%s] %s\033[0m\n" "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

usage() {
  cat <<'EOF'
用法:
  bash scripts/data_pipeline.sh <命令> [参数...]

================================================================================
一、数据初始化 (Part 1: Initialization)
================================================================================
  init                    一键执行环境初始化 + 建表 + 交易日历同步
  init-env                创建虚拟环境、安装依赖（含 sources,joinquant,web,dashboard）并生成 .env
  init-schema             导入 schema/clickhouse.sql 初始化 ClickHouse 库表
  init-calendar [S] [E]   同步交易日历（默认 2024-01-01 ~ 2026-12-31）

================================================================================
二、全量数据获取 (Part 2: Full Historical Backfill)
================================================================================
  full [START] [END]              一键执行全量回填（日线 → Extras → 指数/行业 → 种子因子）
  full-bars [START] [END]         全量生产回填证券主表 + 日线 + 复权 + 停牌并发布版本
  full-depth [ status | next | all | <季度如2025Q3> ]
                                  使用 DD1 按季度分段回填长周期日线
  full-extras [START] [END]       全量同步估值(daily_basic)、停牌(suspend)、财务三大表(fin_statement)
  full-universe [DATE]            同步指数成分(000300/000905/000852)与申万行业分类(SCD2)
  full-factors [START] [END]      批量计算区间内六大种子因子 (mom_20/mom_60/vol_20/turn_20/ep/bp)

================================================================================
三、增量数据获取 (Part 3: Incremental Updates)
================================================================================
  incremental [DATE]              【推荐】盘后一键全链路增量日批 (daily_run --post-m2 --with-basic --with-extras)
  inc-extras [END_DATE]           按数据库最高水位自动增量补齐 daily_basic / suspend / fin_statement
  inc-bars <DATE> [SOURCE]        单日增量拉取并入库 security_master + daily_bar
  inc-realtime [SOURCE]           拉取盘中实时行情快照落盘 Raw (默认 easyquotation)
  install-cron                    注册工作日 17:30 自动增量日批到系统 crontab

================================================================================
四、数据校验与水位查看 (Part 4: Verification & Status)
================================================================================
  verify [START] [END]            校验区间 dataset_version 发布连续性 + 尾日生产级 Smoke 测试
  smoke [DATE]                    对指定交易日执行生产级冒烟测试 (--prod --check-m2)
  status                          查看日线季度水位(DD1)、估值/财务水位(DD2)、因子覆盖率水位(DD3)及库表行数

================================================================================
五、启动前端看板与 API 服务 / Docker 容器化部署 (Services & Docker)
================================================================================
  serve-bff [PORT]                启动 FastAPI Web BFF 后端 (默认端口 8787)
  serve-web                       启动 apps/web React 前端开发服务器 (默认端口 5173)
  serve-dashboard [PORT]          启动 Streamlit 统一数据看板 (默认端口 8501)
  docker-build                    分别构建数据库(qdata-clickhouse)、后端(qdata-backend)与前端(qdata-web)镜像
  docker-up                       使用 docker compose 一键启动 ClickHouse + BFF + Web 前端
  docker-down                     停止并移除 docker compose 容器

环境变量覆盖示例:
  FULL_START=2026-01-01 FULL_END=2026-07-15 bash scripts/data_pipeline.sh full
  EXTRAS_SOURCE=tushare bash scripts/data_pipeline.sh inc-extras
EOF
}

# ==============================================================================
# 一、数据初始化
# ==============================================================================
cmd_init_env() {
  log_step "1.1 安装开发环境与基础依赖 (scripts/dev_install.sh)"
  bash "$ROOT/scripts/dev_install.sh"

  local py
  py="$(resolve_python)"

  log_step "1.2 安装扩展数据源与 Web/Dashboard 依赖"
  if command -v uv >/dev/null 2>&1; then
    uv pip install -e ".[sources,joinquant,web,dashboard]" --python "$py"
  else
    "$py" -m pip install -e ".[sources,joinquant,web,dashboard]"
  fi

  if [[ ! -f "$ROOT/.env" ]]; then
    log_step "1.3 生成默认配置文件 .env"
    cp "$ROOT/.env.example" "$ROOT/.env"
    echo "已从 .env.example 复制生成 .env，请按需检查 ClickHouse 密码与数据源凭证。"
  else
    log_step "1.3 .env 已存在，跳过覆盖"
  fi
}

cmd_init_schema() {
  log_step "初始化 ClickHouse 库表结构 ($ROOT/schema/clickhouse.sql)"
  local schema_file="$ROOT/schema/clickhouse.sql"
  if [[ ! -f "$schema_file" ]]; then
    echo "错误: 未找到建表文件 $schema_file" >&2
    exit 1
  fi

  local py
  py="$(resolve_python)"

  # 优先通过 Python clickhouse-connect (HTTP 8123) 执行，无需本机安装 clickhouse-client CLI
  "$py" - "$schema_file" <<'PY'
import re
import sys
from pathlib import Path
import clickhouse_connect
from qdata.config import settings

schema_path = Path(sys.argv[1])
sql_text = schema_path.read_text(encoding="utf-8")

# 去除单行注释并按分号切分 DDL 语句
lines = [line for line in sql_text.splitlines() if not line.strip().startswith("--")]
clean_sql = "\n".join(lines)
statements = [stmt.strip() for stmt in clean_sql.split(";") if stmt.strip()]

s = settings()
# 先不指定 database 连接，确保 CREATE DATABASE IF NOT EXISTS qdata 可执行
ch = clickhouse_connect.get_client(
    host=s.ch_host,
    port=s.ch_port,
    username=s.ch_user,
    password=s.ch_password,
)

for stmt in statements:
    ch.command(stmt)
    first_line = stmt.splitlines()[0].strip()
    print(f"  [OK] {first_line}")

print(f"ClickHouse 建表完成（共执行 {len(statements)} 条 DDL 语句）。")
PY
}

cmd_init_calendar() {
  local start="${1:-$CAL_START}"
  local end="${2:-$CAL_END}"
  local py
  py="$(resolve_python)"
  log_step "同步交易日历: ${start} ~ ${end} (source=${PROD_SOURCE})"
  "$py" -m qdata.jobs.sync_calendar --start "$start" --end "$end" --source "$PROD_SOURCE"
}

cmd_init_all() {
  cmd_init_env
  cmd_init_schema
  cmd_init_calendar "$CAL_START" "$CAL_END"
  log_step "数据初始化全部完成！"
}

# ==============================================================================
# 二、全量数据获取
# ==============================================================================
cmd_full_bars() {
  local start="${1:-$FULL_START}"
  local end="${2:-$FULL_END}"
  local py
  py="$(resolve_python)"
  log_step "2.1 全量生产回填日线与主数据: ${start} ~ ${end}"
  "$py" -m qdata.jobs.prod_backfill \
    --start "$start" \
    --end "$end" \
    --skip-calendar
}

cmd_full_depth() {
  local action="${1:-status}"
  local py
  py="$(resolve_python)"
  case "$action" in
    status)
      log_step "查看 DD1 季度日线回填水位"
      "$py" -m qdata.jobs.dd1_depth --status
      ;;
    next)
      log_step "执行 DD1 下一未完成季度回填"
      "$py" -m qdata.jobs.dd1_depth --run-next
      ;;
    all)
      log_step "执行 DD1 全部季度缺口回填"
      "$py" -m qdata.jobs.dd1_depth --run-all
      ;;
    *)
      log_step "执行 DD1 指定季度回填: ${action}"
      "$py" -m qdata.jobs.dd1_depth --run "$action"
      ;;
  esac
}

cmd_full_extras() {
  local start="${1:-$FINANCE_START}"
  local end="${2:-$FULL_END}"
  local only="${3:-basic,suspend,finance}"
  local py
  py="$(resolve_python)"
  log_step "2.2 全量同步市场扩展数据 (basic/suspend/finance): ${start} ~ ${end} (source=${EXTRAS_SOURCE})"
  "$py" -m qdata.jobs.sync_market_extras \
    --source "$EXTRAS_SOURCE" \
    --mode full \
    --start "$start" \
    --end "$end" \
    --only "$only" \
    --reuse-min-rows 500
}

cmd_full_universe() {
  local asof="${1:-$FULL_END}"
  local py
  py="$(resolve_python)"
  log_step "2.3 同步指数成分快照 (asof=${asof})"
  "$py" -m qdata.jobs.sync_index_member --date "$asof"

  log_step "2.4 同步申万行业分类 (${INDUSTRY_LEVELS}, asof=${asof})"
  "$py" -m qdata.jobs.sync_industry_member --date "$asof" --levels "$INDUSTRY_LEVELS"
}

cmd_full_factors() {
  local start="${1:-$FULL_START}"
  local end="${2:-$FULL_END}"
  local py
  py="$(resolve_python)"
  log_step "2.5 批量计算区间种子因子: ${start} ~ ${end} (version=${FACTOR_VERSION})"
  "$py" -m qdata.jobs.compute_factors \
    --start "$start" \
    --end "$end" \
    --version "$FACTOR_VERSION"
}

cmd_full_all() {
  local start="${1:-$FULL_START}"
  local end="${2:-$FULL_END}"
  cmd_full_bars "$start" "$end"
  cmd_full_extras "$start" "$end"
  cmd_full_universe "$end"
  cmd_full_factors "$start" "$end"
  log_step "全量数据获取全部完成: ${start} ~ ${end}"
}

# ==============================================================================
# 三、增量数据获取
# ==============================================================================
cmd_incremental() {
  local target_date="${1:-}"
  local py
  py="$(resolve_python)"
  if [[ -n "$target_date" ]]; then
    log_step "执行指定日全链路增量日批: date=${target_date}"
    "$py" -m qdata.jobs.daily_run \
      --date "$target_date" \
      --post-m2 \
      --with-basic \
      --with-extras \
      --sync-industry \
      --industry-levels "$INDUSTRY_LEVELS"
  else
    log_step "执行当日全链路增量日批 (非交易日自动跳过)"
    "$py" -m qdata.jobs.daily_run \
      --post-m2 \
      --with-basic \
      --with-extras \
      --sync-industry \
      --industry-levels "$INDUSTRY_LEVELS"
  fi
}

cmd_inc_extras() {
  local end_date="${1:-}"
  local py
  py="$(resolve_python)"
  log_step "按库内最高水位增量同步 daily_basic / suspend / fin_statement (source=${EXTRAS_SOURCE})"
  if [[ -n "$end_date" ]]; then
    "$py" -m qdata.jobs.sync_market_extras \
      --source "$EXTRAS_SOURCE" \
      --mode incremental \
      --end "$end_date"
  else
    "$py" -m qdata.jobs.sync_market_extras \
      --source "$EXTRAS_SOURCE" \
      --mode incremental
  fi
}

cmd_inc_bars() {
  local target_date="${1:?用法: bash scripts/data_pipeline.sh inc-bars <YYYY-MM-DD> [SOURCE]}"
  local src="${2:-$PROD_SOURCE}"
  local py
  py="$(resolve_python)"
  log_step "单日增量拉取并入库 security_master + daily_bar: date=${target_date}, source=${src}"
  "$py" -m qdata.loaders.security_master --date "$target_date" --fetch --source "$src"
  "$py" -m qdata.loaders.daily_bar --date "$target_date" --fetch --source "$src"
}

cmd_inc_realtime() {
  local src="${1:-easyquotation}"
  local py
  py="$(resolve_python)"
  log_step "拉取盘中实时行情快照 (source=${src})"
  "$py" -m qdata.jobs.realtime_snapshot --source "$src"
}

# ==============================================================================
# 四、数据校验与水位查看
# ==============================================================================
cmd_verify() {
  local start="${1:-$FULL_START}"
  local end="${2:-$FULL_END}"
  local py
  py="$(resolve_python)"
  log_step "4.1 验证区间 dataset_version 连续性: ${start} ~ ${end}"
  "$py" -m qdata.jobs.validate_release --start "$start" --end "$end"

  log_step "4.2 执行尾日 (${end}) 生产级冒烟检查 (--prod --check-m2)"
  "$py" -m qdata.jobs.smoke --date "$end" --prod --check-m2
}

cmd_smoke() {
  local d="${1:-$FULL_END}"
  local py
  py="$(resolve_python)"
  log_step "执行单日冒烟检查: ${d}"
  "$py" -m qdata.jobs.smoke --date "$d" --prod --check-m2
}

cmd_status() {
  local py
  py="$(resolve_python)"
  log_step "1) 日线季度回填水位 (DD1)"
  "$py" -m qdata.jobs.dd1_depth --status || true

  log_step "2) 估值与财务对齐水位 (DD2)"
  "$py" -m qdata.jobs.dd2_extras --status || true

  log_step "3) 因子覆盖率水位 (DD3)"
  "$py" -m qdata.jobs.dd3_factors --status || true

  log_step "4) ClickHouse 核心表数据量与最新水位概览"
  "$py" - <<'PY'
from qdata import db

queries = [
    ("trade_calendar", "SELECT count() AS rows, min(cal_date) AS min_dt, max(cal_date) AS max_dt FROM trade_calendar WHERE is_open = 1"),
    ("security_master", "SELECT count() AS rows, min(list_date) AS min_dt, max(list_date) AS max_dt FROM security_master"),
    ("daily_bar", "SELECT count() AS rows, min(trade_date) AS min_dt, max(trade_date) AS max_dt FROM daily_bar"),
    ("daily_basic", "SELECT count() AS rows, min(trade_date) AS min_dt, max(trade_date) AS max_dt FROM daily_basic"),
    ("suspend", "SELECT count() AS rows, min(suspend_date) AS min_dt, max(suspend_date) AS max_dt FROM suspend"),
    ("fin_statement", "SELECT count() AS rows, min(ann_date) AS min_dt, max(ann_date) AS max_dt FROM fin_statement"),
    ("index_member", "SELECT count() AS rows, min(in_date) AS min_dt, max(in_date) AS max_dt FROM index_member"),
    ("industry_member", "SELECT count() AS rows, min(in_date) AS min_dt, max(in_date) AS max_dt FROM industry_member"),
    ("factor_value", "SELECT count() AS rows, min(trade_date) AS min_dt, max(trade_date) AS max_dt FROM factor_value"),
    ("dataset_version", "SELECT count() AS rows, min(version) AS min_dt, max(version) AS max_dt FROM dataset_version"),
]

print(f"{'Table':<18} | {'Rows':>10} | {'Min Date':<12} | {'Max Date':<12}")
print("-" * 60)
for name, sql in queries:
    try:
        df = db.query_df(sql)
        if df is not None and not df.empty:
            r = df.iloc[0]
            print(f"{name:<18} | {int(r['rows']):>10} | {str(r['min_dt'])[:10]:<12} | {str(r['max_dt'])[:10]:<12}")
        else:
            print(f"{name:<18} | {'0':>10} | {'-':<12} | {'-':<12}")
    except Exception as e:
        print(f"{name:<18} | ERROR: {e}")
PY
}

# ==============================================================================
# 五、服务启动
# ==============================================================================
cmd_serve_bff() {
  local port="${1:-8787}"
  local py
  py="$(resolve_python)"
  log_step "启动 FastAPI Web BFF (http://127.0.0.1:${port})"
  "$py" -m qdata.jobs.web_api --port "$port"
}

cmd_serve_web() {
  log_step "启动 React Web 前端 (apps/web)"
  cd "$ROOT/apps/web"
  npm run dev
}

cmd_serve_dashboard() {
  local port="${1:-8501}"
  local py
  py="$(resolve_python)"
  log_step "启动 Streamlit 统一看板 (http://127.0.0.1:${port})"
  "$py" -m qdata.jobs.dashboard --port "$port"
}

cmd_docker_build() {
  log_step "1/3 构建数据库镜像 qdata-clickhouse:latest ($ROOT/schema/Dockerfile)"
  docker build -t qdata-clickhouse:latest -f "$ROOT/schema/Dockerfile" "$ROOT/schema"

  log_step "2/3 构建后端镜像 qdata-backend:latest ($ROOT/Dockerfile)"
  docker build -t qdata-backend:latest -f "$ROOT/Dockerfile" "$ROOT"

  log_step "3/3 构建前端镜像 qdata-web:latest ($ROOT/apps/web/Dockerfile)"
  docker build -t qdata-web:latest -f "$ROOT/apps/web/Dockerfile" "$ROOT/apps/web"
}

cmd_docker_up() {
  log_step "启动 Docker Compose 服务栈 (ClickHouse + BFF + Web)"
  docker compose -f "$ROOT/docker-compose.yml" up -d --build "$@"
  echo "服务已启动:"
  echo "  - Web 前端:    http://localhost:${WEB_PORT:-5173}"
  echo "  - BFF API:     http://localhost:${BFF_PORT:-8787}/api/overview"
  echo "  - ClickHouse:  http://localhost:${QDATA_CH_PORT:-8123}"
}

cmd_docker_down() {
  log_step "停止 Docker Compose 服务栈"
  docker compose -f "$ROOT/docker-compose.yml" down "$@"
}

# ==============================================================================
# 命令分发
# ==============================================================================
SUBCMD="${1:-help}"
shift || true

case "$SUBCMD" in
  init)             cmd_init_all "$@" ;;
  init-env)         cmd_init_env "$@" ;;
  init-schema)      cmd_init_schema "$@" ;;
  init-calendar)    cmd_init_calendar "$@" ;;

  full)             cmd_full_all "$@" ;;
  full-bars)        cmd_full_bars "$@" ;;
  full-depth)       cmd_full_depth "$@" ;;
  full-extras)      cmd_full_extras "$@" ;;
  full-universe)    cmd_full_universe "$@" ;;
  full-factors)     cmd_full_factors "$@" ;;

  incremental|inc-daily) cmd_incremental "$@" ;;
  inc-extras)       cmd_inc_extras "$@" ;;
  inc-bars)         cmd_inc_bars "$@" ;;
  inc-realtime)     cmd_inc_realtime "$@" ;;
  install-cron)     bash "$ROOT/scripts/install_daily_cron.sh" ;;

  verify)           cmd_verify "$@" ;;
  smoke)            cmd_smoke "$@" ;;
  status)           cmd_status "$@" ;;

  serve-bff)        cmd_serve_bff "$@" ;;
  serve-web)        cmd_serve_web "$@" ;;
  serve-dashboard)  cmd_serve_dashboard "$@" ;;
  docker-build)     cmd_docker_build "$@" ;;
  docker-up)        cmd_docker_up "$@" ;;
  docker-down)      cmd_docker_down "$@" ;;

  help|-h|--help)   usage ;;
  *)
    echo "未知命令: $SUBCMD" >&2
    usage
    exit 1
    ;;
esac
