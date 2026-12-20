#!/usr/bin/env bash
# ie-firewall-up.sh — Passo 30: sobe ARTEX IE + I8 + egress-guard em monitor
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Uso:
#   chmod +x ie-firewall-up.sh artex-firewall-check.sh
#   EGRESS_MODE=monitor ./ie-firewall-up.sh
#   ./ie-firewall-up.sh --check

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

LAB_DIR="${LAB_DIR:-$ROOT/../lab-next-sqlite}"
NET_NAME="${LAB_TARGET_NET:-lab-target-net}"
MODE="${EGRESS_MODE:-monitor}"
RUN_CHECK=0

usage() {
  echo "Uso: EGRESS_MODE=monitor ./ie-firewall-up.sh [--check]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) RUN_CHECK=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [[ "$MODE" == "enforce" ]]; then
  echo "[ie-firewall-up] FAIL — enforce não faz parte deste Passo 30. Use EGRESS_MODE=monitor." >&2
  exit 1
fi

if [[ "$MODE" != "monitor" && "$MODE" != "off" ]]; then
  echo "[ie-firewall-up] FAIL — EGRESS_MODE inválido: $MODE (use monitor)" >&2
  exit 1
fi

if [[ ! -d "$LAB_DIR" ]]; then
  echo "[ie-firewall-up] FAIL — pasta do lab não encontrada: $LAB_DIR" >&2
  exit 1
fi

if ! docker network inspect "$NET_NAME" >/dev/null 2>&1; then
  echo "[ie-firewall-up] FAIL — rede $NET_NAME ausente." >&2
  echo "  Crie com: ./ie-target-lab-up.sh --create-net" >&2
  exit 1
fi

if [[ ! -f "$ROOT/egress-guard/allowlist.txt" ]]; then
  cp "$ROOT/egress-guard/allowlist.txt.example" "$ROOT/egress-guard/allowlist.txt"
  echo "[ie-firewall-up] criado egress-guard/allowlist.txt a partir do example"
fi

if [[ ! -f "$ROOT/egress-guard/config.env" ]]; then
  cp "$ROOT/egress-guard/config.env.example" "$ROOT/egress-guard/config.env"
  echo "[ie-firewall-up] criado egress-guard/config.env a partir do example"
fi

export EGRESS_MODE="$MODE"

echo "[ie-firewall-up] 1/2 lab-next-sqlite com compose.target-net.yml (I8)"
(
  cd "$LAB_DIR"
  docker compose -f compose.yaml -f compose.target-net.yml up -d
)

echo "[ie-firewall-up] 2/2 ARTEX IE + I8 + egress-guard (EGRESS_MODE=$MODE)"
docker compose \
  -f "$ROOT/docker-compose.ingress-egress.yml" \
  -f "$ROOT/docker-compose.ie-target-lab.yml" \
  -f "$ROOT/docker-compose.egress-guard.yml" \
  up -d

echo "[ie-firewall-up] logs do guard:"
docker logs artex-egress-guard 2>&1 | tail -n 40 || true

echo "[ie-firewall-up] status:"
docker compose \
  -f "$ROOT/docker-compose.ingress-egress.yml" \
  -f "$ROOT/docker-compose.ie-target-lab.yml" \
  -f "$ROOT/docker-compose.egress-guard.yml" \
  ps

if [[ "$RUN_CHECK" -eq 1 ]]; then
  echo "[ie-firewall-up] executando ./artex-firewall-check.sh --i8…"
  exec bash "$ROOT/artex-firewall-check.sh" --i8
fi

echo "[ie-firewall-up] pronto. Próximo: ./artex-firewall-check.sh --i8"
echo "[ie-firewall-up] monitor não dropa. Não use enforce neste passo."
