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
if [ "$(docker ps -q --filter name=^esus_db$)" ]; then
  echo "O container esus_db está rodando. Pare o stack (docker compose stop) antes de copiar." >&2
  exit 1
fi

# O diretório do banco pertence ao uid do postgres (700), então as checagens e a cópia
# rodam dentro de um container (root).
echo "Copiando $SRC -> $DST ..."
docker run --rm -v "$BASE:/v" "$PG_IMAGE" sh -c '
  FROM="$1"; TO="$2"
  [ -f "/v/$FROM/db/PG_VERSION" ] || { echo "Banco de origem não encontrado em /v/$FROM/db" >&2; exit 1; }
  if [ -f "/v/$TO/db/PG_VERSION" ]; then
    echo "O destino já tem um banco. Remova-o manualmente se quiser sobrescrever." >&2; exit 1
  fi
  rm -rf "/v/$TO/db" && mkdir -p "/v/$TO/db"
  cp -a "/v/$FROM/db/." "/v/$TO/db/"
' _ "$FROM" "$TO"

echo "Pronto. Suba o stack para o PEC aplicar a migration: docker compose up -d"
