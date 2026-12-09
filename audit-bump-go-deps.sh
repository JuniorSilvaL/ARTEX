#!/usr/bin/env bash
# Bump deps Go apontadas pelo govulncheck (Passo 27) — só no Docker.
# Correção: klauspost/compress, golang.org/x/net, gorilla/websocket + tidy + re-audit.
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso:
#   chmod +x audit-bump-go-deps.sh   # uma vez
#   ./audit-bump-go-deps.sh
#
# Exit: propaga exit de audit-check.sh (0 PASS | 1 FAIL | 2 docker/uso)
set -euo pipefail
cd "$(dirname "$0")"

GO_IMG="golang:1.26-bookworm@sha256:3b99e9aac875be108f84977411858dff8155b1ee26f154a4c025139f7b3353ff"

if ! command -v docker >/dev/null 2>&1; then
  echo "[audit-bump] FAIL: docker não encontrado" >&2
  exit 2
fi

echo "[audit-bump] Agent NUNCA executa — script para o usuário."
echo "[audit-bump] go get compress@v1.20.2 + x/net@v0.62.0 + gorilla/websocket (fix) + tidy"

docker run --rm -v "$PWD":/src -w /src "$GO_IMG" \
  bash -c 'go get github.com/klauspost/compress@v1.20.2 \
    golang.org/x/net@v0.62.0 \
    github.com/gorilla/websocket@v1.5.4-0.20240701034025-d67f41855da4 \
    && go mod tidy'

echo "[audit-bump] versões em go.mod:"
grep -E 'klauspost/compress|golang.org/x/net|gorilla/websocket' go.mod || true

if [[ ! -f ./audit-check.sh ]]; then
  echo "[audit-bump] FAIL: audit-check.sh ausente" >&2
  exit 2
fi

echo "[audit-bump] re-audit: ./audit-check.sh"
if [[ -x ./audit-check.sh ]]; then
  exec ./audit-check.sh
else
  exec bash ./audit-check.sh
fi
