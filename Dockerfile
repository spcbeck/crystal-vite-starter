# Stage 1: Build Vite bundle and generate .br/.gz sidecars
FROM node:22-slim AS frontend
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json vite.config.ts ./
COPY frontend ./frontend
COPY src/views ./src/views
RUN npm run build

# Stage 2: Compile Crystal release binary
FROM crystallang/crystal:latest-alpine AS backend
WORKDIR /app
RUN apk add --no-cache sqlite-dev
COPY shard.yml shard.lock ./
RUN shards install --production
COPY src ./src
RUN mkdir -p bin && crystal build --release --no-debug src/server.cr -o bin/server

# Stage 3: Minimal runtime image
FROM alpine:3.21 AS runtime
RUN apk add --no-cache ca-certificates gc libevent libgcc pcre2 sqlite-libs wget \
  && addgroup -S app \
  && adduser -S -G app app
WORKDIR /app
COPY --from=backend /app/bin/server /app/bin/server
COPY --from=frontend /app/public/build /app/public/build
RUN mkdir -p /app/data && chown -R app:app /app

USER app
ENV APP_ENV=production
ENV HOST=0.0.0.0
ENV PORT=3000
ENV DATABASE_URL=sqlite3:///app/data/app.db

EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:3000/healthz || exit 1

CMD ["/app/bin/server"]
