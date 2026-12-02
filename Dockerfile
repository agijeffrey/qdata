# syntax=docker/dockerfile:1
# ==============================================================================
# qdata 后端服务 & 数据管道镜像 (FastAPI BFF / ETL Jobs / Streamlit Dashboard)
# ==============================================================================
FROM python:3.12-slim

ARG INSTALL_EXTRAS="web,sources,joinquant,dashboard"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PYTHONPATH=/app/src \
    TZ=Asia/Shanghai

WORKDIR /app

# 安装基础系统工具与时区支持
RUN apt-get update && apt-get install -y --no-install-recommends \
    tzdata \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# 先复制依赖声明与包骨架以利用 Docker 层缓存
COPY pyproject.toml README.md ./
COPY src/ ./src/

RUN pip install --upgrade pip && \
    if [ -n "$INSTALL_EXTRAS" ]; then \
        pip install -e ".[${INSTALL_EXTRAS}]"; \
    else \
        pip install -e "."; \
    fi

# 复制建表 SQL 与运维脚本
COPY schema/ ./schema/
COPY scripts/ ./scripts/

# 创建运行时数据湖与日志挂载目录
RUN mkdir -p /app/data/data-lake /app/logs

# 8787: FastAPI Web BFF | 8501: Streamlit Dashboard
EXPOSE 8787 8501

# 默认启动 FastAPI Web BFF 服务（可通过 docker run / compose command 覆盖执行任意 ETL 作业）
CMD ["python", "-m", "qdata.jobs.web_api", "--host", "0.0.0.0", "--port", "8787"]
