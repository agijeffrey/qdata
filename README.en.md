# qdata — China A-Share Quantitative Data Pipeline, Research & Paper Trading Platform

**[简体中文](README.md) | [English](README.en.md)**

---

## Documentation Index

- **Data Initialization, Full & Incremental Runbook (with unified script)**: [docs/数据初始化与全量增量-Runbook.md](docs/数据初始化与全量增量-Runbook.md) · [`scripts/data_pipeline.sh`](scripts/data_pipeline.sh)
- **Data Ingestion Operations Guide**: [docs/数据采集操作说明.md](docs/数据采集操作说明.md)
- **Development Plan Checklist (✅/❌)**: [docs/开发计划手册.md](docs/开发计划手册.md)
- **Platform Developer Manual (Module Capabilities)**: [docs/量化平台开发手册.md](docs/量化平台开发手册.md)
- **Operations Console UI Spec & Prototype**: [docs/运营后台-UI与前端架构设计.md](docs/运营后台-UI与前端架构设计.md) · [`ui/ops-console/index.html`](ui/ops-console/index.html)
- **Institutional Trading Terminal UI Spec & Prototype**: [docs/量化交易终端-UI设计规范.md](docs/量化交易终端-UI设计规范.md) · [`ui/trading-terminal/index.html`](ui/trading-terminal/index.html)
- **Web Frontend (React)**: [`apps/web`](apps/web) · BFF: `python -m qdata.jobs.web_api` → `cd apps/web && npm run dev`
- **Feature Progress Tracker**: [docs/开发功能进度.md](docs/开发功能进度.md)
- **Next-Stage Execution Playbook (Commands & Notes)**: [docs/下一阶段执行计划-命令手册.md](docs/下一阶段执行计划-命令手册.md)
- **Application Pipeline Plan**: [docs/应用链路-开发计划.md](docs/应用链路-开发计划.md)
- **Data Depth & DevOps Loop Plan**: [docs/数据纵深与运维闭环-开发计划.md](docs/数据纵深与运维闭环-开发计划.md)
- **M1.5 Production Backfill Acceptance**: [docs/M1.5-生产回填验收.md](docs/M1.5-生产回填验收.md)
- **M3 Live Trading Gate Acceptance**: [docs/M3-开闸验收.md](docs/M3-开闸验收.md)
- **Roadmap**: [docs/下一阶段功能规划.md](docs/下一阶段功能规划.md)

---

## Architecture & Data Flow

`qdata` is an end-to-end daily-frequency quantitative research and paper trading platform tailored for China A-shares. It is built around a five-stage data pipeline and extends upward into factor research, backtesting, signal generation, and simulated execution:

```text
① Fetchers (Pluggable Multi-Source / Auto Failover)
  → ② Raw Data Lake (Immutable Parquet Partitions)
  → ③ Loaders (Cleaning, Normalization & HARD/SOFT Quality Gates)
  → ④ ClickHouse (Idempotent Partitions & dataset_version Publishing)
  → ⑤ DataAPI / Seed Factors / Daily Backtest Engine / Experiment Matrix / Signal Desk / Paper Trading
  → ⑥ Web Console (React + FastAPI BFF) & Streamlit Dashboards
```

### Quick Command Reference

- **Unified Operations Script**: `bash scripts/data_pipeline.sh help`
- **Index Constituents (SCD2)**: `python -m qdata.jobs.sync_index_member`
- **Shenwan Industry Classification (SCD2)**: `python -m qdata.jobs.sync_industry_member --levels sw_l1`
- **Seed Factor Computation**: `python -m qdata.jobs.compute_factors --date <YYYY-MM-DD>`
- **Daily Backtest Engine**: `python -m qdata.jobs.run_backtest --start <START> --end <END> --factor mom_20`
- **Strategy Experiment Matrix**: `python -m qdata.jobs.run_experiment_matrix --start <START> --end <END>`
- **Research Signal Desk**: `python -m qdata.jobs.build_signal --date <YYYY-MM-DD> --factor ep --top-n 50`
- **5-Dimension Stock Judgment**: `python -m qdata.jobs.stock_judgment --code 600000.SH --date <YYYY-MM-DD>`
- **Paper Rebalance & Mark-to-Market**: `python -m qdata.jobs.paper_rebalance --date <YYYY-MM-DD>` / `python -m qdata.jobs.paper_mark --latest`
- **Intraday Realtime Snapshot**: `python -m qdata.jobs.realtime_snapshot --source easyquotation`

---

## Directory Structure

```text
qdata/
├── pyproject.toml
├── README.md                       # Chinese README
├── README.en.md                    # English README
├── scripts/
│   ├── data_pipeline.sh            # Unified CLI for init, full backfill, incremental, verify & services
│   ├── dev_install.sh              # Editable install + import path fixer
│   ├── ensure_import_path.py       # Workaround for macOS/Python 3.14 hidden .pth flag issue
│   ├── install_daily_cron.sh       # Installs weekday 17:30 CST daily ETL cron job
│   └── qdata.sh                    # Wrapper script ensuring PYTHONPATH=src
├── schema/
│   └── clickhouse.sql              # Full ClickHouse DDL schema
├── dags/
│   └── daily_etl.py                # Airflow daily ETL DAG
├── apps/
│   └── web/                        # React 19 + TypeScript + Vite web application
├── ui/
│   ├── ops-console/                # High-fidelity static prototype for Operations Console
│   └── trading-terminal/           # High-fidelity static prototype for Trading Terminal
├── src/qdata/
│   ├── jobs/                       # CLI & service entrypoints (calendar/backfill/daily_run/factors/backtest/web_api/dashboard)
│   ├── prod.py                     # Production source pinning & full-universe guardrails
│   ├── publish.py                  # Dataset version publishing
│   ├── release.py                  # dataset_version continuity validation
│   ├── notify.py                   # DingTalk / WeCom webhook alerting
│   ├── constants.py                # A-share market constants (boards, price limits, lot sizes)
│   ├── config.py                   # Global settings via pydantic-settings (QDATA_ env prefix)
│   ├── symbols.py                  # Security code normalization (e.g. 600000.SH)
│   ├── calendar.py                 # Trading calendar utilities
│   ├── db.py                       # ClickHouse client & idempotent partition writes
│   ├── fetchers/                   # ① Ingestion layer (akshare/baostock/tushare/joinquant/efinance/mootdx/easyquotation/zvt/miniqmt)
│   ├── lake/                       # ② Raw Data Lake (Parquet writer + manifest tracking)
│   ├── loaders/                    # ③ Cleaning & loading (security_master/daily_bar/daily_basic/fin_statement/suspend/index/industry)
│   ├── quality/                    # Data quality checks (HARD/SOFT rules)
│   ├── index/                      # Index constituent SCD2 logic
│   ├── industry/                   # Shenwan industry classification SCD2 logic
│   ├── factors/                    # 6 seed factors (mom_20/mom_60/vol_20/turn_20/ep/bp)
│   ├── research/                   # Portfolio construction, technical indicators (ta), stock judgment, daily backtest engine
│   ├── apps/                       # Application workflows (experiment matrix, signals, factor monitor, paper trading)
│   ├── trading/                    # TradingGateway & shared CostModel (commission, stamp duty, slippage)
│   ├── risk/                       # Pre-trade RiskLimits (lot size, limit up/down, suspension, concentration)
│   ├── brokers/                    # Execution adapters (paper / miniqmt / easytrader)
│   ├── dashboard/                  # Multi-page Streamlit dashboards
│   └── api/
│       ├── data_api.py             # Research DataAPI (get_price / get_universe / get_industry / get_fundamental / load_factor)
│       ├── bff.py                  # FastAPI Web BFF server
│       ├── job_queue.py            # Background job runner for Web UI
│       └── alerts.py               # Alert aggregation
└── tests/                          # Unit and integration test suites
```

---

## Quick Start

### Option 1: Unified Runbook Script (Recommended)

See [docs/数据初始化与全量增量-Runbook.md](docs/数据初始化与全量增量-Runbook.md) for full details:

```bash
# 1. One-click initialization (virtualenv + dependencies + .env + ClickHouse schema + trading calendar)
bash scripts/data_pipeline.sh init

# 2. Full historical backfill (Daily Bars → Valuation/Suspension/Financials → Index/Industry → Seed Factors)
bash scripts/data_pipeline.sh full 2025-07-01 2026-07-15

# 3. Post-market incremental update (skips non-trading days automatically)
bash scripts/data_pipeline.sh incremental

# 4. Check table watermarks & verify dataset_version continuity
bash scripts/data_pipeline.sh status
bash scripts/data_pipeline.sh verify 2025-07-01 2026-07-15

# 5. Start Web UI or Streamlit Dashboard (Local or Docker Compose)
bash scripts/data_pipeline.sh serve-bff        # Local FastAPI BFF (:8787)
bash scripts/data_pipeline.sh serve-web        # Local React Web (:5173)
bash scripts/data_pipeline.sh serve-dashboard  # Local Streamlit (:8501)
bash scripts/data_pipeline.sh docker-up        # Docker Compose stack (ClickHouse + BFF + Web)
```

### Option 2: Step-by-Step Native Python Commands

```bash
bash scripts/dev_install.sh
cp .env.example .env

# Optional market data sources & UI extras
# .venv/bin/python -m pip install -e '.[sources,joinquant,web,dashboard]'

clickhouse-client --multiquery < schema/clickhouse.sql

.venv/bin/python -m qdata.fetchers --list-sources

# M1.5 Production: pinned primary source + full-market backfill + version continuity & smoke acceptance
# .env: QDATA_PROD_SOURCE=baostock  QDATA_AKSHARE_MAX_SYMBOLS=0
.venv/bin/python -m qdata.jobs.prod_backfill --start 2026-07-01 --end 2026-07-15

# Dev / smoke backfill (can limit symbols via QDATA_AKSHARE_MAX_SYMBOLS=30)
.venv/bin/python -m qdata.jobs.sync_calendar --start 2026-01-01 --end 2026-12-31
.venv/bin/python -m qdata.jobs.backfill --start 2026-07-01 --end 2026-07-15 --source baostock
.venv/bin/python -m qdata.jobs.smoke --date 2026-07-15

# Single-day fetch and load
.venv/bin/python -m qdata.loaders.security_master --date 2026-07-15 --fetch
.venv/bin/python -m qdata.loaders.daily_bar --date 2026-07-15 --fetch
```

Raw Data Lake path pattern: `data/data-lake/raw/<source>/<dataset>/dt=<date>/`.

---

## Multi-Source Ingestion Matrix

| Source | Type | Installation | Description |
|--------|------|--------------|-------------|
| `akshare` | Historical | Default | Eastmoney / public web endpoints; sensitive to network/proxy conditions |
| `baostock` | Historical | Default | Stable, free daily bars; default production primary source |
| `tushare` | Historical | `.[tushare]` + token | Recommended for production batches; credit-tiered API |
| `joinquant` | Historical | `.[joinquant]` + account | JQData SDK (alias `jq`); recommended for full & incremental `daily_basic`, `suspend`, and `fin_statement` |
| `efinance` | Historical | `.[efinance]` | Eastmoney wrapper |
| `mootdx` | Historical / Realtime | `.[mootdx]` | Tongdaxin protocol (PyTDX) |
| `easyquotation` | Realtime | `.[easyquotation]` | Sina / Tencent intraday quotes; no historical daily bars |
| `zvt` | Historical | `.[zvt]` | Reads from local ZVT storage |
| `miniqmt` | Historical / Realtime | Local QMT + `xtquant` | Market data via Fetcher; order routing via `get_broker` |
| `easytrader` | Execution | `.[easytrader]` + client | Execution broker only; not used for historical ETL |

```bash
# Explicit source selection or auto failover chain
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset daily_bar --source tushare
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset daily_bar --source baostock
.venv/bin/python -m qdata.fetchers --date 2026-07-15 --dataset realtime_quote --source easyquotation
.venv/bin/python -m qdata.loaders.daily_bar --date 2026-07-15 --fetch --source mootdx
```

When `QDATA_DATA_SOURCE=auto`, the fetcher falls back along `QDATA_DATA_SOURCE_CHAIN` (default: `akshare,baostock,tushare,efinance,mootdx`).

### Troubleshooting: `No module named 'qdata'`

```bash
.venv/bin/python scripts/ensure_import_path.py
./scripts/qdata.sh -m qdata.loaders.security_master --date 2026-07-15 --fetch
```

---

## Key Design Principles

- **Immutable Raw Zone**: `raw/<source>/<dataset>/dt=<date>/` stores raw snapshots in Parquet and registers metadata in `raw_manifest`.
- **Unadjusted Prices + Adjustment Factors**: ClickHouse stores unadjusted OHLCV alongside `adj_factor`. Forward (`pre`) and backward (`post`) adjustments are computed on-the-fly in `DataAPI.get_price`, avoiding full-table rewrites on corporate actions.
- **Strict Point-in-Time (PIT) Modeling**: Financial statements are queried by announcement date (`ann_date <= T`), and index/industry memberships are tracked via SCD2 (`in_date` / `out_date`) to eliminate look-ahead and survivorship bias.
- **Idempotent Partitions & Versioned Releases**: Loaders replace daily partitions atomically and publish a `dataset_version` only after passing `HARD` quality checks, guaranteeing reproducible research and backtests.
- **Separation of Market Data & Execution**: Market ETL uses `get_fetcher`, while order routing goes through `TradingGateway` (with pre-trade `RiskLimits` and shared `CostModel`) to `get_broker`.
