#!/usr/bin/env bash
# Lab — smoke Playwright/Chromium path vs uid 10001 (P4 / Passo 23).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Pré-requisito: imagem rebuildada com ENV PLAYWRIGHT_BROWSERS_PATH=/ms-playwright.
#
# Uso (stack lab no ar):
#   chmod +x lab-playwright-check.sh   # uma vez
#   ./lab-playwright-check.sh
#
# Exit: 0 = PASS | 1 = FAIL | 2 = stack/indisponível
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE=(docker compose -f docker-compose.lab-isolated.yml)
FAIL=0

echo "[pw] check PLAYWRIGHT_BROWSERS_PATH /ms-playwright como uid 10001"

if ! "${COMPOSE[@]}" exec -T artex true 2>/dev/null; then
  echo "[pw] FAIL: não foi possível exec no serviço artex (stack down?)" >&2
  exit 2
fi

set +e
out=$("${COMPOSE[@]}" exec -T -u 10001:10001 artex sh -c '
  id
  echo "PLAYWRIGHT_BROWSERS_PATH=${PLAYWRIGHT_BROWSERS_PATH:-}"
  if [ ! -d /ms-playwright ]; then
    echo "MISSING_DIR /ms-playwright"
    exit 10
  fi
  ls -la /ms-playwright | head -n 20
  if find /ms-playwright -type f \( -name chrome -o -name chromium -o -name headless_shell \) 2>/dev/null | head -n 3 | grep -q .; then
    echo "FOUND_BROWSER_BIN"
    find /ms-playwright -type f \( -name chrome -o -name chromium -o -name headless_shell \) 2>/dev/null | head -n 3
    exit 0
  fi
  echo "NO_BROWSER_BIN"
  exit 11
' 2>&1)
ec=$?
set -e

echo "$out"

if echo "$out" | grep -q 'MISSING_DIR'; then
  echo "[pw] FAIL: /ms-playwright ausente — rebuild da imagem com P4?"
  FAIL=1
elif echo "$out" | grep -q 'NO_BROWSER_BIN'; then
  echo "[pw] FAIL: diretório existe mas sem binário chrome/chromium/headless_shell"
  FAIL=1
elif [[ "$ec" -ne 0 ]]; then
  echo "[pw] FAIL: exec exit=$ec"
  FAIL=1
elif ! echo "$out" | grep -q 'PLAYWRIGHT_BROWSERS_PATH=/ms-playwright'; then
  echo "[pw] FAIL: ENV não é /ms-playwright (imagem antiga?)"
  FAIL=1
elif ! echo "$out" | grep -q 'FOUND_BROWSER_BIN'; then
  echo "[pw] FAIL: browser não encontrado"
  FAIL=1
else
  echo "[pw] OK path + ENV + binário legível como 10001"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "[pw] FAIL Playwright/Chromium check"
  exit 1
fi
echo "[pw] PASS Playwright path ok para uid 10001"
exit 0
