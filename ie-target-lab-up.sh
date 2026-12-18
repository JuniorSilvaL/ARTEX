#!/usr/bin/env bash
# ie-target-lab-up.sh — Sobe lab-next + ARTEX IE com overlays Passo I8 (lab-target-net)
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Pré-requisito: rede lab-target-net já criada (--internal) no host.
#
# Uso:
#   chmod +x ie-target-lab-up.sh ie-target-lab-check.sh   # uma vez
#   ./ie-target-lab-up.sh            # sobe lab + IE com overlays
#   ./ie-target-lab-up.sh --check    # mesmo acima + ./ie-target-lab-check.sh
#   ./ie-target-lab-up.sh --create-net  # cria a rede se ainda não existir, depois sobe

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

LAB_DIR="${LAB_DIR:-$ROOT/../lab-next-sqlite}"
NET_NAME="${LAB_TARGET_NET:-lab-target-net}"
RUN_CHECK=0
CREATE_NET=0

usage() {
  echo "Uso: ./ie-target-lab-up.sh [--create-net] [--check]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) RUN_CHECK=1; shift ;;
    --create-net) CREATE_NET=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [[ ! -d "$LAB_DIR" ]]; then
  echo "[ie-target-lab-up] FAIL — pasta do lab não encontrada: $LAB_DIR" >&2
  exit 1
fi

if [[ "$CREATE_NET" -eq 1 ]]; then
  if docker network inspect "$NET_NAME" >/dev/null 2>&1; then
    echo "[ie-target-lab-up] rede $NET_NAME já existe"
  else
    echo "[ie-target-lab-up] criando rede --internal $NET_NAME"
    docker network create --internal \
      --label cyber-lab.isolation=artex-to-lab-target \
      "$NET_NAME"
  fi
fi

if ! docker network inspect "$NET_NAME" >/dev/null 2>&1; then
  echo "[ie-target-lab-up] FAIL — rede $NET_NAME ausente. Crie com:" >&2
  echo "  docker network create --internal --label cyber-lab.isolation=artex-to-lab-target $NET_NAME" >&2
  echo "  ou: ./ie-target-lab-up.sh --create-net" >&2
  exit 1
fi

IS_INTERNAL="$(docker network inspect -f '{{.Internal}}' "$NET_NAME" 2>/dev/null || echo "false")"
if [[ "$IS_INTERNAL" != "true" ]]; then
  echo "[ie-target-lab-up] WARN — rede $NET_NAME Internal=$IS_INTERNAL (esperado: true). Recrie com --internal." >&2
fi

echo "[ie-target-lab-up] 1/2 lab-next-sqlite com compose.target-net.yml"
(
  cd "$LAB_DIR"
  docker compose -f compose.yaml -f compose.target-net.yml up -d
)

echo "[ie-target-lab-up] 2/2 ARTEX IE com docker-compose.ie-target-lab.yml"
docker compose \
  -f "$ROOT/docker-compose.ingress-egress.yml" \
  -f "$ROOT/docker-compose.ie-target-lab.yml" \
  up -d

echo "[ie-target-lab-up] status (trechos):"
(
  cd "$LAB_DIR"
  docker compose -f compose.yaml -f compose.target-net.yml ps next-target
)
docker compose \
  -f "$ROOT/docker-compose.ingress-egress.yml" \
  -f "$ROOT/docker-compose.ie-target-lab.yml" \
  ps artex ingress

echo "[ie-target-lab-up] host browser: http://127.0.0.1:3100 (lab) · http://127.0.0.1:28787 (ARTEX)"
echo "[ie-target-lab-up] URL do alvo DENTRO do artex: http://next-target:3000"

if [[ "$RUN_CHECK" -eq 1 ]]; then
  echo "[ie-target-lab-up] executando ./ie-target-lab-check.sh…"
  exec bash "$ROOT/ie-target-lab-check.sh"
fi

echo "[ie-target-lab-up] pronto. Próximo: ./ie-target-lab-check.sh"
