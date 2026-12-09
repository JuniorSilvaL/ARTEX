#!/usr/bin/env bash
# Passo 27 Fase 1 — audit de deps só no Docker (govulncheck + npm audit).
# NÃO gera dist/; NÃO bloqueia --target export.
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso:
#   chmod +x audit-check.sh   # uma vez
#   ./audit-check.sh
#
# Exit: 0 = PASS | 1 = FAIL audit/build | 2 = docker ausente / uso inválido
set -euo pipefail
cd "$(dirname "$0")"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "Uso: $0"
  echo "  docker build -f Dockerfile.build --target audit ."
  exit 0
fi

if [[ $# -gt 0 ]]; then
  echo "[audit] FAIL: argumentos não suportados: $*" >&2
  echo "Uso: $0" >&2
  exit 2
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "[audit] FAIL: docker não encontrado" >&2
  exit 2
fi

echo "[audit] Agent NUNCA executa — script para o usuário."
echo "[audit] docker build -f Dockerfile.build --target audit (rede necessária)"
echo "[audit] Fase 1: FAIL aqui NÃO impede --target export / dist/"

set +e
docker build -f Dockerfile.build --target audit .
ec=$?
set -e

if [[ "$ec" -ne 0 ]]; then
  echo "[audit] FAIL (exit $ec) — govulncheck e/ou npm audit (ou rede/deps)" >&2
  echo "[audit] documente em docs/analises/2026-12-08-audit-docker-pass.md (ou fail)" >&2
  exit 1
fi

echo "[audit] PASS (target audit). Colar saída em docs/analises/2026-12-08-audit-docker-pass.md"
exit 0
