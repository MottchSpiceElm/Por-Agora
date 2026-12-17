#!/usr/bin/env bash
# Uso: bash scripts/backup.sh PASTA_ORIGEM [--rotate]
set -euo pipefail
umask 077
exec 3<&0
exec </dev/null
cd "$(dirname "$0")/.."
root=$PWD
src=$(realpath "${1:?Informe o diretório da instalação a preservar}")
[[ ! -e "$src/.secrets/ledger" ]] || { echo "Use scripts/recovery.py para a nova instalação."; exit 1; }
mode=${2:---check}
[[ $mode == --check || $mode == --rotate ]] || exit 2
[[ -d "$src/backend/storage" && -f "$src/compose.yaml" ]] || { echo "Faltam armazenamento local ou Compose."; exit 1; }
cid=$(cd "$src" && docker compose ps -q db)
[[ $cid =~ ^[a-f0-9]{12,64}$ ]] || { echo "Banco da origem não identificado."; exit 1; }
db() { docker exec -i "$cid" "$@"; }
idle() {
  [[ $(db psql -XAt -U agora -d agora -c "SELECT count(*) FROM pg_stat_activity WHERE datname='agora' AND backend_type='client backend' AND pid<>pg_backend_pid()") == 0 ]] || { echo "Pare a API e outros clientes antes de continuar."; exit 1; }
}
idle
mkdir -p backups
dest=$(mktemp -d "$root/backups/$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")
echo "Destino: $dest"
db pg_dump -U agora -Fc agora >"$dest/db.dump"
db pg_dumpall -U agora --globals-only --no-role-passwords >"$dest/globals.sql"
tar czf "$dest/photos.tgz" -C "$src/backend/storage" .
(cd "$dest" && sha256sum db.dump globals.sql photos.tgz >SHA256SUMS && sha256sum -c SHA256SUMS)
# Banco de conferência descartável sem rede ou volume compartilhado.
image=$(docker inspect -f '{{.Image}}' "$cid")
check=$(docker run --rm -d --network none -e POSTGRES_USER=agora -e POSTGRES_DB=conferencia -e POSTGRES_HOST_AUTH_METHOD=trust "$image")
trap 'docker stop "$check" >/dev/null' EXIT
verify() { docker exec -i "$check" "$@"; }
for i in {1..60}; do
  if verify pg_isready -h 127.0.0.1 -U agora -d conferencia >/dev/null; then break; fi
  sleep 1
done
verify pg_restore --exit-on-error --single-transaction -U agora -d conferencia <"$dest/db.dump"
verify mkdir /tmp/images
verify tar xzf - -C /tmp/images <"$dest/photos.tgz"
# Compara os dados de todas as tabelas públicas e o estado das sequências.
fingerprint() {
 "$1" psql -XqAt -v ON_ERROR_STOP=1 -U agora -d "$2" <<'SQL' | sha256sum
SELECT format('SELECT %L, count(*), md5(coalesce(string_agg(h, '''' ORDER BY h), '''')) FROM (SELECT md5(row_to_json(t)::text) h FROM public.%I t) z',tablename,tablename)
FROM pg_tables WHERE schemaname='public' ORDER BY tablename
\gexec
SELECT sequencename,last_value FROM pg_sequences WHERE schemaname='public' ORDER BY 1;
SQL
}
a=$(fingerprint db agora)
b=$(fingerprint verify conferencia)
[[ $a == "$b" ]] || { echo "Divergência de dados."; exit 1; }
verify psql -XAt -v ON_ERROR_STOP=1 -U agora -d conferencia -c "SELECT owner::text || '/' || id::text FROM pfp_assets" |
 verify sh -ec 'while read -r asset; do for size in feed thumb; do test -s "/tmp/images/pfps/$asset/$size.webp" || { echo "Variante ausente no backup." >&2; exit 1; }; done; done'
tar dzf "$dest/photos.tgz" -C "$src/backend/storage"
echo "Restauração conferida em banco isolado."
if [[ $mode == --rotate ]]; then
  echo "A rotação altera a senha da instalação de origem. Digite ROTACIONAR para continuar."
  read -r answer <&3
  [[ $answer == ROTACIONAR ]] || exit 1
  idle
  [[ $(fingerprint db agora) == "$a" ]] || exit 1
  tar dzf "$dest/photos.tgz" -C "$src/backend/storage"
  mkdir -p .secrets
  chmod 700 .secrets
  key=.secrets/db_password
  [[ ! -e $key.pending ]] || { echo "Confira a rotação pendente."; exit 1; }
  if [[ -e $key && $src != "$root" ]]; then echo "Use uma extração limpa para migrar."; exit 1; fi
  (set -C; openssl rand -hex 32 >"$key.pending")
  pw=$(cat "$key.pending")
  [[ $pw =~ ^[0-9a-f]{64}$ ]] || exit 1
  printf '%s\n%s\n' "$pw" "$pw" | db psql -X -v ON_ERROR_STOP=1 -U agora -d agora -c '\password agora'
  printf '%s\n' "$pw" | db sh -ec 'read -r PGPASSWORD; export PGPASSWORD; psql -Xw -h 127.0.0.1 -U agora -d agora -c "SELECT 1" >/dev/null'
  mv "$key.pending" "$key"
  echo "Senha rotacionada e autenticação TCP verificada."
fi
