#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p .secrets
chmod 700 .secrets
exec 9>.secrets/maintenance.lock
flock -n 9 || { echo "Instância ou manutenção em curso."; exit 1; }
for key in db_password jwt; do
  if [[ ! -e .secrets/$key ]]; then
    (set -C; openssl rand -hex 32 >".secrets/$key")
  fi
  grep -qxE '[0-9a-f]{64}' ".secrets/$key" || exit 1
done
docker compose up -d --wait db
export BIND="127.0.0.1:${API_PORT:-3000}"
export DATABASE_URL="postgres://agora:$(cat .secrets/db_password)@127.0.0.1:${DB_PORT:-54329}/agora"
JWT_SECRET=$(cat .secrets/jwt)
export JWT_SECRET
export ERASURE_FILE="$PWD/.secrets/ledger"
if [[ ${1:-} == --init-ledger && ! -e "$ERASURE_FILE" && ! -e .secrets/erasure ]]; then
  (set -C; openssl rand -hex 32 >.secrets/erasure)
fi
grep -qxE "[0-9a-f]{64}" .secrets/erasure || exit 1
export ERASURE_KEY=$(cat .secrets/erasure)
export TMPDIR="${XDG_RUNTIME_DIR:-/tmp}"
cd backend
exec cargo run --locked -- "$@"
