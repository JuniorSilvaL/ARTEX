#!/usr/bin/env bash
# Lab isolado: só (re)sobe o stack — sem rebuild de binário/imagem.
# Útil após mudar YAML (lab-proxy, redes) ou reiniciar containers.
# Referência para o USUÁRIO. Agent NÃO executa sem permissão no chat.
#
# Uso:
#   chmod +x lab-up.sh   # uma vez
#   ./lab-up.sh
#
# Rebuild completo (builder + imagem): ./lab-rebuild-up.sh
# UI: http://127.0.0.1:18787  (via lab-proxy Caddy)
set -euo pipefail
cd "$(dirname "$0")"

echo "[lab] up -d --force-recreate (lab-isolated + lab-proxy)"
docker compose -f docker-compose.lab-isolated.yml up -d --force-recreate

echo "[lab] docker port lab-proxy (esperado: 80 -> 127.0.0.1:18787):"
docker port artex-lab-isolated-lab-proxy-1 2>/dev/null || echo "[lab] container lab-proxy ainda não listável"

echo "[lab] últimos logs artex:"
docker logs --tail 30 artex-lab-isolated-artex-1 2>/dev/null || true
echo "[lab] últimos logs lab-proxy:"
docker logs --tail 15 artex-lab-isolated-lab-proxy-1 2>/dev/null || true
echo "[lab] UI: http://127.0.0.1:18787"
echo "[lab] §10 (usuário): ./lab-s10-check.sh   # esperado: PASS (app sem egress)"
echo "[lab] host/LAN (no PC): ./lab-host-exposure-check.sh   # esperado: PASS (18787 nao exposto)"
echo "[lab] Playwright (após rebuild P4): ./lab-playwright-check.sh   # esperado: PASS /ms-playwright"
echo "[lab] logs: ./lab-logs.sh caddy|artex|postgres|all"
