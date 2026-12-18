#!/usr/bin/env bash
# ie-target-lab-check.sh — Prova Passo I8: artex alcança next-target via lab-target-net
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Fluxo: compose exec no container artex → GET http://next-target:3000/health
# Esperado: HTTP 200
#
# Uso:
#   chmod +x ie-target-lab-check.sh   # uma vez
#   ./ie-target-lab-check.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

TARGET_URL="${TARGET_URL:-http://next-target:3000/health}"
NET_NAME="${LAB_TARGET_NET:-lab-target-net}"
COMPOSE=(docker compose
  -f "$ROOT/docker-compose.ingress-egress.yml"
  -f "$ROOT/docker-compose.ie-target-lab.yml")

echo "[ie-target-lab-check] rede $NET_NAME…"
if ! docker network inspect "$NET_NAME" >/dev/null 2>&1; then
  echo "[ie-target-lab-check] FAIL — rede $NET_NAME ausente (rode ./ie-target-lab-up.sh --create-net)" >&2
  exit 1
fi
IS_INTERNAL="$(docker network inspect -f '{{.Internal}}' "$NET_NAME" 2>/dev/null || echo "false")"
echo "  Internal=$IS_INTERNAL"
if [[ "$IS_INTERNAL" != "true" ]]; then
  echo "[ie-target-lab-check] WARN — rede deveria ser Internal=true" >&2
fi

echo "[ie-target-lab-check] GET $TARGET_URL (de dentro do container artex)"

# Imprime: CODE\nBODY  (CODE = 3 dígitos ou 000)
RAW="$("${COMPOSE[@]}" exec -T artex sh -c "
set +e
URL='$TARGET_URL'
if command -v curl >/dev/null 2>&1; then
  BODY=\$(curl -sS \"\$URL\" 2>/dev/null)
  CODE=\$?
  if [ \$CODE -ne 0 ]; then
    printf '000\n'
    exit 0
  fi
  # curl -w no final
  CODE=\$(curl -sS -o /tmp/i8h.out -w '%{http_code}' \"\$URL\" 2>/dev/null || echo 000)
  BODY=\$(cat /tmp/i8h.out 2>/dev/null)
  printf '%s\n%s\n' \"\$CODE\" \"\$BODY\"
elif command -v wget >/dev/null 2>&1; then
  if wget -qO /tmp/i8h.out \"\$URL\" 2>/dev/null; then
    printf '200\n'
    cat /tmp/i8h.out
    printf '\n'
  else
    printf '000\n'
  fi
else
  printf '000\nno-curl-wget\n'
fi
" 2>/dev/null || true)"

CODE="$(printf '%s\n' "$RAW" | head -n 1 | tr -d '\r')"
BODY="$(printf '%s\n' "$RAW" | tail -n +2 | head -c 400)"

echo "  http_code=${CODE:-?} body=${BODY:-<vazio>}"

if [[ "${CODE:-}" == "200" ]]; then
  echo "[ie-target-lab-check] PASS — artex alcança next-target via $NET_NAME"
  echo "[ie-target-lab-check] Lembrete: na UI ARTEX use http://next-target:3000 (não 127.0.0.1:3100)"
  exit 0
fi

echo "[ie-target-lab-check] FAIL — sem HTTP 200 (overlays up? rede Internal? DNS next-target?)" >&2
echo "  Dicas: ./ie-target-lab-up.sh --create-net && ./ie-target-lab-up.sh --check" >&2
exit 1
