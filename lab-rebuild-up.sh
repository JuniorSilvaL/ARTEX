#!/usr/bin/env bash
# Lab isolado: rebuild binário (Dockerfile.build) + imagem runtime + up.
# Referência para o USUÁRIO. Agent NÃO executa sem permissão no chat.
#
# Uso:
#   chmod +x lab-rebuild-up.sh   # uma vez
#   ./lab-rebuild-up.sh
#
# UI: http://127.0.0.1:18787
set -euo pipefail
cd "$(dirname "$0")"

TARGETARCH="${TARGETARCH:-amd64}"

echo "[lab] builder export → dist/ (TARGETARCH=${TARGETARCH})"
docker build -f Dockerfile.build --target export \
  --build-arg "TARGETARCH=${TARGETARCH}" \
  -o type=local,dest=./dist .

mkdir -p "dist/${TARGETARCH}"
if [[ -f "dist/out/${TARGETARCH}/artex" ]]; then
  cp -f "dist/out/${TARGETARCH}/artex" "dist/${TARGETARCH}/artex"
elif [[ ! -f "dist/${TARGETARCH}/artex" ]]; then
  echo "[lab] binário não encontrado em dist/out/${TARGETARCH}/artex nem dist/${TARGETARCH}/artex" >&2
  exit 1
fi
test -x "dist/${TARGETARCH}/artex"
echo "[lab] binário OK: dist/${TARGETARCH}/artex"

echo "[lab] compose build + up (lab-isolated)"
docker compose -f docker-compose.lab-isolated.yml build --no-cache
docker compose -f docker-compose.lab-isolated.yml up -d --force-recreate

echo "[lab] últimos logs artex:"
docker logs --tail 40 artex-lab-isolated-artex-1 || true
echo "[lab] UI: http://127.0.0.1:18787"
