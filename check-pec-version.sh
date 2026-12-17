#!/usr/bin/env bash
# Verifica a versão mais recente do PEC (Linux64) no site do e-SUS APS e,
# se for mais nova que a do .env.template, atualiza ESUS_DOWNLOAD_URL e ESUS_IMAGE
# no .env.template e no .env.
#
# Uso: ./check-pec-version.sh [--check]   (--check só informa, não altera nada)
set -euo pipefail

BASE_URL="https://sisaps.saude.gov.br/sistemas/esusaps/"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILES=("$DIR/.env.template" "$DIR/.env")
CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

get() { curl -fsSL --max-time 30 "$BASE_URL$1"; }
die() { echo "Erro: $*" >&2; exit 1; }

# 1. Páginas base do site (Docusaurus)
index=$(get "")
main_path=$(grep -oP 'assets/js/main\.[0-9a-f]+\.js' <<<"$index" | head -1) || true
runtime_path=$(grep -oP 'assets/js/runtime~main\.[0-9a-f]+\.js' <<<"$index" | head -1) || true
[[ -n "$main_path" && -n "$runtime_path" ]] || die "não achei main/runtime JS (site mudou?)"
main_js=$(get "$main_path")
runtime_js=$(get "$runtime_path")

# 2. Posts "versao-X-Y-Z" -> chave do conteúdo (ordenado por versão, maior primeiro)
posts=$(grep -oP '/blog/versao-\d+(-\d+)*-[0-9a-f]{3}":\{.{0,300}?"content":"[0-9a-f]+"' <<<"$main_js" \
  | sed -E 's#^/blog/versao-([0-9-]+)-[0-9a-f]{3}.*"content":"([0-9a-f]+)"$#\1 \2#' \
  | sort -t' ' -k1,1Vr | head -5)
[[ -n "$posts" ]] || die "nenhum post de versão encontrado"

# 3. Para cada post: id do chunk -> arquivo do chunk -> link do .jar
latest_url=""
while read -r _ key; do
  id=$(grep -oP "\"?$key\"?:\[\(\)=>n\.e\(\K\d+" <<<"$main_js" | head -1) || true
  [[ -n "$id" ]] || continue
  name=$(grep -oP "[{,]$id:\"\K[^\"]*" <<<"$(grep -oP '\.u=e=>"assets/js/"\+\(\{.*?\}\[e\]\|\|e\)' <<<"$runtime_js")" | head -1) || true
  hash=$(grep -oP "\.\"\+\{.*?\}\[e\]\+\"\.js\"" <<<"$runtime_js" | grep -oP "[{,]$id:\"\K[^\"]*" | head -1) || true
  [[ -n "$hash" ]] || continue
  chunk=$(get "assets/js/${name:-$id}.$hash.js")
  latest_url=$(grep -oP 'https://arquivos\.[a-z.]+/PEC/[0-9a-f]+/\d+(\.\d+)+/e-?SUS-[A-Z]+-PEC-\d+(\.\d+)+-Linux64\.jar' <<<"$chunk" \
    | sort -u | sort -t/ -k6,6Vr | head -1) || true
  [[ -n "$latest_url" ]] && break
done <<<"$posts"
[[ -n "$latest_url" ]] || die "link de download do PEC não encontrado"

latest_version=$(sed -E 's#.*/PEC/[0-9a-f]+/([0-9.]+)/.*#\1#' <<<"$latest_url")
current_version=$(grep -oP '^ESUS_IMAGE=\K.*' "$DIR/.env.template")

echo "Versão atual (.env.template): $current_version"
echo "Versão mais recente no site : $latest_version"
echo "URL: $latest_url"

if [[ "$latest_version" == "$current_version" ]]; then
  echo "Já está atualizado."
  exit 0
fi
# só atualiza se a do site for realmente maior
if [[ "$(printf '%s\n%s\n' "$current_version" "$latest_version" | sort -V | tail -1)" != "$latest_version" ]]; then
  echo "A versão do site é mais antiga que a atual; nada a fazer."
  exit 0
fi

echo "Nova versão disponível!"
[[ $CHECK_ONLY -eq 1 ]] && exit 10

for f in "${FILES[@]}"; do
  [[ -f "$f" ]] || continue
  sed -i -E "s#^ESUS_DOWNLOAD_URL=.*#ESUS_DOWNLOAD_URL=$latest_url#; s#^ESUS_IMAGE=.*#ESUS_IMAGE=$latest_version#" "$f"
  echo "Atualizado: $f"
done
