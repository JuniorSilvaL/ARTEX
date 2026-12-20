#!/usr/bin/env bash
# ie-ddg-search-test.sh — Passo 32: testa o POST do DuckDuckGo (ddgs) pelo search-egress
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Repete, de dentro do container artex, o POST usado pelo backend ddgs:
#   https://html.duckduckgo.com/html/  via http://search-egress:3128
# Mostra o código HTTP, o início da resposta e as últimas linhas do access log.
#
# Uso:
#   chmod +x ie-ddg-search-test.sh
#   ./ie-ddg-search-test.sh
#   DDG_QUERY="outra consulta" ./ie-ddg-search-test.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

QUERY="${DDG_QUERY:-teste}"
LOG_FILE="$ROOT/data/ie-logs/search-egress/access.log"

COMPOSE=(docker compose
  -f "$ROOT/docker-compose.ingress-egress.yml"
  -f "$ROOT/docker-compose.ie-target-lab.yml"
  -f "$ROOT/docker-compose.egress-guard.yml"
  -f "$ROOT/docker-compose.search-fetch-egress.yml")

echo "[ie-ddg-search-test] POST https://html.duckduckgo.com/html/ via http://search-egress:3128"
echo "[ie-ddg-search-test] consulta: $QUERY"

"${COMPOSE[@]}" exec -T -e DDG_QUERY="$QUERY" artex sh -c '
curl --proxy http://search-egress:3128 \
  -sS -X POST "https://html.duckduckgo.com/html/" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -H "User-Agent: Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0" \
  -H "Referer: https://html.duckduckgo.com/" \
  --data-urlencode "q=${DDG_QUERY}" \
  --data "kl=wt-wt" \
  -o /tmp/ddg-test.html \
  -w "http_code=%{http_code}\n"
echo "--- início da resposta ---"
head -c 600 /tmp/ddg-test.html
echo
'

echo
echo "[ie-ddg-search-test] últimas linhas de data/ie-logs/search-egress/access.log"
if [[ -f "$LOG_FILE" ]]; then
  if [[ -r "$LOG_FILE" ]]; then
    tail -n 10 "$LOG_FILE"
  else
    echo "[ie-ddg-search-test] WARN — sem permissão de leitura em $LOG_FILE; tente: sudo tail -n 10 $LOG_FILE"
  fi
else
  echo "[ie-ddg-search-test] WARN — log ausente: $LOG_FILE"
fi

echo
echo "[ie-ddg-search-test] leitura:"
echo "  200 + HTML com resultados: POST pelo proxy funcionou"
echo "  202 ou 429: resposta que o ARTEX trata como limitação do DuckDuckGo"
echo "  403 + TCP_DENIED/403 no log: search-egress recusou a conexão"
echo "  TCP_TUNNEL/200 no log: proxy abriu a conexão HTTPS"
