#!/usr/bin/env bash
# ie-defense-up.sh — Sobe/recria defesa ARTEX IE (ingress Caddy + filebeat-artex-ie)
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Uso:
#   chmod +x ie-defense-up.sh     # uma vez
#   ./ie-defense-up.sh            # cria bind + recria ingress + sobe filebeat-artex-ie
#   ./ie-defense-up.sh --check    # mesmo acima e roda ./ie-defense-check.sh no final

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

RUN_CHECK=0
if [[ "${1:-}" == "--check" ]]; then
  RUN_CHECK=1
elif [[ -n "${1:-}" ]]; then
  echo "Uso: ./ie-defense-up.sh [--check]" >&2
  exit 1
fi

LOG_DIR="$ROOT/data/ie-logs/caddy"

echo "[ie-defense-up] 1/3 garantindo bind de logs: $LOG_DIR"
mkdir -p "$LOG_DIR"
chmod 1777 "$LOG_DIR"

echo "[ie-defense-up] 2/3 recriando serviço ingress (ARTEX IE)"
docker compose -f "$ROOT/docker-compose.ingress-egress.yml" up -d --force-recreate ingress

echo "[ie-defense-up] 3/3 subindo/recriando filebeat-artex-ie (ARTEX/siem)"
(
  cd "$ROOT/siem"
  docker compose up -d --force-recreate filebeat-artex-ie
)

echo "[ie-defense-up] status:"
docker compose -f "$ROOT/docker-compose.ingress-egress.yml" ps ingress
(
  cd "$ROOT/siem"
  docker compose ps filebeat-artex-ie
)

if [[ "$RUN_CHECK" -eq 1 ]]; then
  echo "[ie-defense-up] executando ./ie-defense-check.sh…"
  exec bash "$ROOT/ie-defense-check.sh"
fi

echo "[ie-defense-up] pronto. Próximo passo: ./ie-defense-check.sh (ou ./ie-defense-debug.sh se falhar)"
