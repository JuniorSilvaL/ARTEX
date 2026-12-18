#!/usr/bin/env bash
# ie-defense-debug.sh — Diagnóstico rápido ARTEX IE (ingress Caddy) → SIEM
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Uso:
#   chmod +x ie-defense-debug.sh   # uma vez
#   ./ie-defense-debug.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

LOG_DIR="$ROOT/data/ie-logs/caddy"
LOG_FILE="$LOG_DIR/access.ndjson"
INGRESS_CTR="${IE_INGRESS_CTR:-artex-ingress-egress-ingress-1}"
FB_CTR="${SIEM_IE_FB_CTR:-artex-siem-filebeat-artex-ie-1}"
SIEM_ES="${SIEM_ES:-http://127.0.0.1:9201}"
ENV_FILE="${SIEM_ENV_FILE:-$ROOT/siem/.env}"

echo "========== [1/4] Bind de logs Caddy ($LOG_DIR) =========="
if [[ -d "$LOG_DIR" ]]; then
  ls -la "$LOG_DIR"
else
  echo "[warn] diretório ausente: $LOG_DIR (rode ./ie-defense-up.sh)"
fi

if [[ -f "$LOG_FILE" ]]; then
  echo "--- últimas 5 linhas de $LOG_FILE ---"
  tail -n 5 "$LOG_FILE"
else
  echo "[warn] arquivo ainda não existe: $LOG_FILE"
fi

echo
echo "========== [2/4] Logs ingress Caddy ($INGRESS_CTR, tail=25) =========="
if docker inspect "$INGRESS_CTR" >/dev/null 2>&1; then
  docker logs --tail=25 "$INGRESS_CTR"
else
  echo "[warn] container ausente: $INGRESS_CTR"
fi

echo
echo "========== [3/4] Logs filebeat-artex-ie ($FB_CTR, tail=35) =========="
if docker inspect "$FB_CTR" >/dev/null 2>&1; then
  docker logs --tail=35 "$FB_CTR"
else
  echo "[warn] container ausente: $FB_CTR"
fi

echo
echo "========== [4/4] Índice SIEM artex-ie-defense-* ($SIEM_ES) =========="
ELASTIC_PASSWORD=""
if [[ -f "$ENV_FILE" ]]; then
  ELASTIC_PASSWORD="$(grep -E '^ELASTIC_PASSWORD=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d '"' | tr -d "'")"
fi

if [[ -n "$ELASTIC_PASSWORD" ]]; then
  ES_USER="${FILEBEAT_ES_USERNAME:-elastic}"
  echo "--- _cat/indices/artex-ie-defense-* ---"
  curl -sS -u "${ES_USER}:${ELASTIC_PASSWORD}" "${SIEM_ES}/_cat/indices/artex-ie-defense-*?v" || true
  echo
  echo "--- _search?size=2 ---"
  curl -sS -u "${ES_USER}:${ELASTIC_PASSWORD}" "${SIEM_ES}/artex-ie-defense-*/_search?size=2&pretty" | head -c 2500 || true
  echo
else
  echo "[warn] ELASTIC_PASSWORD não encontrado em $ENV_FILE — pulando consulta ao ES"
fi
