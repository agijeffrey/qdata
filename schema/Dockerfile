# syntax=docker/dockerfile:1
# ==============================================================================
# qdata ClickHouse 数据库镜像（内置 schema/clickhouse.sql 自动建库建表）
# ==============================================================================
FROM clickhouse/clickhouse-server:24.8

ENV TZ=Asia/Shanghai \
    CLICKHOUSE_DB=qdata \
    CLICKHOUSE_USER=default \
    CLICKHOUSE_PASSWORD=quant123456 \
    CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT=1

# 将建库建表 DDL 打包进镜像初始化目录，容器首次启动时自动执行
COPY clickhouse.sql /docker-entrypoint-initdb.d/01-schema.sql
RUN chmod 644 /docker-entrypoint-initdb.d/01-schema.sql

# 8123: HTTP 接口 | 9000: Native TCP 接口
EXPOSE 8123 9000
