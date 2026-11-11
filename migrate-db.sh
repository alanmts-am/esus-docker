#!/usr/bin/env bash
# Copia o banco de uma versão anterior do e-SUS para o volume da versão atual (.env).
# A migration do schema é aplicada pelo próprio PEC no start (init.sh -> pec.jar -continue).
#
# Uso: ./migrate-db.sh <versao_anterior>      ex.: ./migrate-db.sh 5.5.28
set -euo pipefail

FROM="${1:?Uso: $0 <versao_anterior>  (ex.: $0 5.5.28)}"
PG_IMAGE="${PG_IMAGE:-postgres:14-alpine}"

cd "$(dirname "$0")"
[ -f .env ] || { echo "Arquivo .env não encontrado." >&2; exit 1; }

env_get() { grep -E "^$1=" .env | head -1 | cut -d= -f2- | tr -d '\r'; }

TO="$(env_get ESUS_IMAGE)"
BASE="$(env_get ESUS_VOLUME_PATH)"
BASE="${BASE/#\~/$HOME}"

SRC="$BASE/$FROM/db"
DST="$BASE/$TO/db"

[ "$FROM" != "$TO" ] || { echo "Versão de origem e destino são iguais ($TO)." >&2; exit 1; }
[ -f "$SRC/PG_VERSION" ] || { echo "Banco de origem não encontrado em $SRC" >&2; exit 1; }
if [ -f "$DST/PG_VERSION" ]; then
  echo "O destino $DST já tem um banco. Remova-o manualmente se quiser sobrescrever." >&2
  exit 1
fi
if [ "$(docker ps -q --filter name=^esus_db$)" ]; then
  echo "O container esus_db está rodando. Pare o stack (docker compose stop) antes de copiar." >&2
  exit 1
fi

echo "Copiando $SRC -> $DST ..."
docker run --rm -v "$BASE:/v" "$PG_IMAGE" sh -c \
  "rm -rf '/v/$TO/db' && mkdir -p '/v/$TO/db' && cp -a '/v/$FROM/db/.' '/v/$TO/db/' && rmdir '/v/$TO/db/data' 2>/dev/null; true"

echo "Pronto. Suba o stack para o PEC aplicar a migration: docker compose up -d"
