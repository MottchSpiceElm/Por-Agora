FROM rust:1.93-bookworm AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY migrations migrations
COPY src src
RUN cargo build --release --locked -j 2

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl && mkdir -p /app/storage && chown 10001:10001 /app/storage
WORKDIR /app
COPY --from=build /src/target/release/por-agora /usr/local/bin/
USER 10001:10001
ENV BIND=127.0.0.1:3000
HEALTHCHECK --interval=15s --timeout=5s --start-period=25s CMD curl -fsS http://127.0.0.1:3000/healthz || exit 1
CMD ["por-agora"]
