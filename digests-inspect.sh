#!/usr/bin/env bash
# Passo 24 — inspeciona digests de imagens flutuantes + SHA do Chromium CFT (one-shot Docker).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso:
#   chmod +x digests-inspect.sh   # uma vez
#   ./digests-inspect.sh            # imagens + chromium
#   ./digests-inspect.sh --images   # só imagetools
#   ./digests-inspect.sh --chromium # só SHA CFT
#
# Exit: 0 = OK | 1 = falha em inspect/hash | 2 = docker/buildx ausente / uso inválido
set -euo pipefail
cd "$(dirname "$0")"

MODE="all"
case "${1:-}" in
  "" ) MODE="all" ;;
  --images ) MODE="images" ;;
  --chromium ) MODE="chromium" ;;
  -h|--help )
    echo "Uso: $0 [--images|--chromium]"
    exit 0
    ;;
  * )
    echo "[digests] FAIL: flag desconhecida: $1 (use --images | --chromium)" >&2
    exit 2
    ;;
esac

if ! command -v docker >/dev/null 2>&1; then
  echo "[digests] FAIL: docker não encontrado" >&2
  exit 2
fi

# Python pinado no Dockerfile runtime — base do one-shot Chromium (nunca host).
PYTHON_PIN="python:3.12-slim-bookworm@sha256:44cf1793efa7c7a476bb0f2cff81443f4a072c90c1cb127e2924933daa3e8c64"
CFT_VERSION="159.0.8154.6"
CFT_URL="https://storage.googleapis.com/chrome-for-testing-public/${CFT_VERSION}/linux64/chrome-linux64.zip"

IMAGES=(
  "postgres:16-alpine"
  "caddy:2-alpine"
  "ghcr.io/berriai/litellm:main-stable"
  "node:22-bookworm"
  "golang:1.26-bookworm"
)

FAIL=0

inspect_one() {
  local img="$1"
  local digest out ec
  echo "[digests] inspect $img"
  set +e
  out=$(docker buildx imagetools inspect "$img" --format '{{.Manifest.Digest}}' 2>&1)
  ec=$?
  set -e
  if [[ "$ec" -ne 0 || -z "$out" || "$out" != sha256:* ]]; then
    # Fallback: linha Digest: do output textual
    set +e
    out=$(docker buildx imagetools inspect "$img" 2>&1)
    ec=$?
    set -e
    digest=$(echo "$out" | awk '/^Digest:/{print $2; exit}')
    if [[ "$ec" -ne 0 || -z "$digest" || "$digest" != sha256:* ]]; then
      echo "[digests] FAIL $img (exit=$ec)"
      echo "$out" | head -n 8
      FAIL=1
      return
    fi
  else
    digest="$out"
  fi
  echo "[digests] OK $img"
  echo "         PIN: ${img}@${digest}"
}

run_images() {
  if ! docker buildx version >/dev/null 2>&1; then
    echo "[digests] FAIL: docker buildx indisponível" >&2
    exit 2
  fi
  echo "[digests] === imagens flutuantes (colar @sha256 nos YAML/Dockerfile) ==="
  local img
  for img in "${IMAGES[@]}"; do
    inspect_one "$img"
  done
}

run_chromium() {
  echo "[digests] === Chromium CFT ${CFT_VERSION} (SHA zip; só Docker) ==="
  echo "[digests] URL: $CFT_URL"
  echo "[digests] base: $PYTHON_PIN"
  set +e
  docker run --rm "$PYTHON_PIN" bash -c "
    set -euo pipefail
    apt-get update -qq
    apt-get install -y -qq curl ca-certificates >/dev/null
    curl -fsSL -o /tmp/chrome-linux64.zip '$CFT_URL'
    echo -n 'CFT_ZIP_SHA256='
    sha256sum /tmp/chrome-linux64.zip | awk '{print \$1}'
    ls -la /tmp/chrome-linux64.zip
  "
  ec=$?
  set -e
  if [[ "$ec" -ne 0 ]]; then
    echo "[digests] FAIL chromium one-shot (exit=$ec)" >&2
    FAIL=1
  else
    echo "[digests] OK chromium one-shot — registre CFT_ZIP_SHA256 no Dockerfile (comentário/check) + matriz pins"
  fi
}

print_apply_table() {
  cat <<'EOF'

[digests] === onde aplicar (manual; script NÃO edita YAML) ===
  postgres:16-alpine@sha256:…     → docker-compose.yml
                                    docker-compose.lab-isolated.yml
                                    docker-compose.ingress-egress.yml
  caddy:2-alpine@sha256:…         → lab-proxy (lab-isolated) + ingress (IE)
  litellm:main-stable@sha256:…    → egress (IE)
  node:22-bookworm@sha256:…       → Dockerfile.build
  golang:1.26-bookworm@sha256:…   → Dockerfile.build
  CFT zip SHA                     → Dockerfile (comentário / verificação) + step-by-step matriz
EOF
}

case "$MODE" in
  images )
    run_images
    print_apply_table
    ;;
  chromium )
    run_chromium
    print_apply_table
    ;;
  all )
    run_images
    run_chromium
    print_apply_table
    ;;
esac

if [[ "$FAIL" -ne 0 ]]; then
  echo "[digests] FAIL — revise saída acima"
  exit 1
fi
echo "[digests] PASS inspect concluído (cole os PINs nos arquivos)"
exit 0
