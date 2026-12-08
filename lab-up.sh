#!/usr/bin/env bash
# Lab isolado: só (re)sobe o stack — sem rebuild de binário/imagem.
# Útil após mudar YAML (ex. lab-publish) ou reiniciar containers.
# Referência para o USUÁRIO. Agent NÃO executa sem permissão no chat.
#
# Uso:
#   chmod +x lab-up.sh   # uma vez
#   ./lab-up.sh
#
# Rebuild completo (builder + imagem): ./lab-rebuild-up.sh
# UI: http://127.0.0.1:18787
set -euo pipefail
cd "$(dirname "$0")"

echo "[lab] up -d --force-recreate (lab-isolated)"
docker compose -f docker-compose.lab-isolated.yml up -d --force-recreate

echo "[lab] docker port (esperado: 18787 -> 127.0.0.1:18787):"
docker port artex-lab-isolated-artex-1 2>/dev/null || echo "[lab] container artex ainda não listável"

echo "[lab] últimos logs:"
docker logs --tail 30 artex-lab-isolated-artex-1 2>/dev/null || true
echo "[lab] UI: http://127.0.0.1:18787"
