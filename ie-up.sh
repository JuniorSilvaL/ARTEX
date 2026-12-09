#!/usr/bin/env bash
# Ingress+Egress: só (re)sobe o stack — sem rebuild de binário/imagem.
# Referência para o USUÁRIO. Agent NÃO executa sem permissão no chat.
#
# Pré-reqs: dist/<arch>/artex; .env com POSTGRES_PASSWORD, DEEPSEEK_API_KEY, LITELLM_MASTER_KEY
#
# Uso:
#   chmod +x ie-up.sh   # uma vez
#   ./ie-up.sh
#
# UI: http://127.0.0.1:28787  (via ingress Caddy)
# Validar: ./ie-validate.sh
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE_FILE="docker-compose.ingress-egress.yml"
INGRESS_CTR="${IE_INGRESS_CTR:-artex-ingress-egress-ingress-1}"
ARTEX_CTR="${IE_ARTEX_CTR:-artex-ingress-egress-artex-1}"

echo "[ie] up -d --force-recreate ($COMPOSE_FILE)"
docker compose -f "$COMPOSE_FILE" up -d --force-recreate

echo "[ie] docker port ingress (esperado: 80 -> 127.0.0.1:28787):"
docker port "$INGRESS_CTR" 2>/dev/null || echo "[ie] container ingress ainda não listável"

echo "[ie] docker port artex (esperado: vazio / sem publish):"
if docker port "$ARTEX_CTR" 2>/dev/null | grep -q .; then
  docker port "$ARTEX_CTR"
else
  echo "[ie] OK: artex sem ports (ou container ainda subindo)"
fi

echo "[ie] últimos logs artex:"
docker logs --tail 30 "$ARTEX_CTR" 2>/dev/null || true
echo "[ie] últimos logs ingress:"
docker logs --tail 15 "$INGRESS_CTR" 2>/dev/null || true
echo "[ie] UI: http://127.0.0.1:28787"
echo "[ie] validar (VM): ./ie-validate.sh   # s10 + ie-publish-check"
echo "[ie] publish só: ./ie-publish-check.sh"
echo "[ie] host/LAN (PC): ./ie-host-exposure-check.sh"
echo "[ie] logs: ./ie-logs.sh caddy|egress|artex|postgres|all"
