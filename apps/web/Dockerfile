# syntax=docker/dockerfile:1
# ==============================================================================
# Stage 1: 构建 React + TypeScript + Vite 前端静态产物
# ==============================================================================
FROM node:22-alpine AS builder

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY . .
RUN npm run build

# ==============================================================================
# Stage 2: Nginx 静态托管 + /api 反向代理至后端 BFF
# ==============================================================================
FROM nginx:1.27-alpine AS runner

# 仅替换以 BFF_ 开头的环境变量，保留 Nginx 内置变量 ($uri, $host 等)
ENV NGINX_ENVSUBST_FILTER="^BFF_" \
    BFF_UPSTREAM="http://bff:8787"

COPY --from=builder /app/dist /usr/share/nginx/html
COPY nginx.conf.template /etc/nginx/templates/default.conf.template

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
