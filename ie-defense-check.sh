#!/usr/bin/env bash
# ie-defense-check.sh — ARTEX IE (ingress Caddy) → ARTEX/siem
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário.
#
# Fluxo: N GETs sem JWT em http://127.0.0.1:28787/api/stats (HTTP 401)
#        → query ES SIEM (127.0.0.1:9201) índice artex-ie-defense-*
# Requer: ARTEX IE up (ingress gravando data/ie-logs/caddy/access.ndjson)
#       + SIEM up (ARTEX/siem/.env com ELASTIC_PASSWORD + filebeat-artex-ie)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

IE_URL="${IE_URL:-http://127.0.0.1:28787}"
PROBE_PATH="${PROBE_PATH:-/api/stats}"
SIEM_ES="${SIEM_ES:-http://127.0.0.1:9201}"
FAILS="${FAILS:-5}"
SLEEP_SECS="${SLEEP_SECS:-10}"
ENV_FILE="${SIEM_ENV_FILE:-$ROOT/siem/.env}"

if [[ -f "$ENV_FILE" ]]; then
  set -a
  # Ler só ELASTIC_PASSWORD sem executar o resto como código arbitrário
  ELASTIC_PASSWORD="$(grep -E '^ELASTIC_PASSWORD=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d '"' | tr -d "'")"
  set +a
fi

if [[ -z "${ELASTIC_PASSWORD:-}" ]]; then
  echo "[ie-defense-check] FAIL — defina ELASTIC_PASSWORD (env ou $ENV_FILE)"
  exit 1
fi

ES_USER="${FILEBEAT_ES_USERNAME:-elastic}"

echo "[ie-defense-check] GET sem JWT x${FAILS} → ${IE_URL}${PROBE_PATH}"
for i in $(seq 1 "$FAILS"); do
  code="$(curl -sS -o /dev/null -w '%{http_code}' "${IE_URL}${PROBE_PATH}" || true)"
  echo "  try ${i}: HTTP ${code}"
done

echo "[ie-defense-check] aguardando filebeat-artex-ie (${SLEEP_SECS}s)…"
sleep "$SLEEP_SECS"

QUERY='{"query":{"bool":{"filter":[{"bool":{"should":[{"term":{"artex.profile.keyword":"ingress-egress"}},{"term":{"artex.profile":"ingress-egress"}}],"minimum_should_match":1}}],"should":[{"term":{"http.response.status_code":401}},{"term":{"caddy.status":401}}],"minimum_should_match":1}},"size":0}'

echo "[ie-defense-check] query SIEM ES ${SIEM_ES}/artex-ie-defense-*/_search"
RESP="$(curl -sS -u "${ES_USER}:${ELASTIC_PASSWORD}" -X POST \
  "${SIEM_ES}/artex-ie-defense-*/_search" \
  -H 'content-type: application/json' \
  -d "$QUERY" || true)"

echo "$RESP" | head -c 2000
echo

HITS="$(printf '%s' "$RESP" | sed -n 's/.*"hits":{[^}]*"total":{[^}]*"value":\([0-9][0-9]*\).*/\1/p' | head -1)"
if [[ -z "${HITS}" ]]; then
  HITS="$(printf '%s' "$RESP" | sed -n 's/.*"value":\([0-9][0-9]*\).*/\1/p' | head -1)"
fi

if [[ -n "${HITS}" && "${HITS}" -ge 1 ]]; then
  echo "[ie-defense-check] PASS hits=${HITS} (401 no SIEM artex-ie-defense-*)"
  exit 0
fi

echo "[ie-defense-check] FAIL — sem hits (IE ingress down? chmod 1777 data/ie-logs/caddy? filebeat-artex-ie?)"
exit 1
