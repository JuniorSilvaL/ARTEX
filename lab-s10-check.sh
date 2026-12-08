#!/usr/bin/env bash
# Lab isolado — §10: verifica se o serviço artex está SEM egress.
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso (na VM, com stack lab no ar):
#   chmod +x lab-s10-check.sh   # uma vez
#   ./lab-s10-check.sh
#
# Exit: 0 = fechado (PASS) | 1 = egress detectado (FAIL) | 2 = stack/indisponível
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE=(docker compose -f docker-compose.lab-isolated.yml)
PROXY_CTR="${LAB_PROXY_CTR:-artex-lab-isolated-lab-proxy-1}"
FAIL=0

echo "[s10] check egress do serviço artex (esperado: sem HTTP externo)"

if ! "${COMPOSE[@]}" exec -T artex true 2>/dev/null; then
  echo "[s10] FAIL: não foi possível exec no serviço artex (stack down?)" >&2
  exit 2
fi

check_curl_no_http() {
  local url="$1"
  local label="$2"
  local out ec
  set +e
  out=$("${COMPOSE[@]}" exec -T artex curl -sS -m 3 -I "$url" 2>&1)
  ec=$?
  set -e
  if echo "$out" | grep -q '^HTTP/'; then
    echo "[s10] FAIL $label: resposta HTTP (egress): $url"
    echo "$out" | head -n 5
    FAIL=1
  else
    echo "[s10] OK $label: sem HTTP (curl exit=$ec) — $url"
    echo "$out" | head -n 2 || true
  fi
}

check_curl_no_http "https://1.1.1.1" "1.1.1.1"
check_curl_no_http "https://api.openai.com" "api.openai.com"

set +e
getent_out=$("${COMPOSE[@]}" exec -T artex getent hosts example.com 2>&1)
getent_ec=$?
set -e
if echo "$getent_out" | grep -qi 'executable file not found\|not found\|No such file'; then
  echo "[s10] SKIP getent: binário ausente no container"
elif [[ "$getent_ec" -eq 0 && -n "$(echo "$getent_out" | tr -d '[:space:]')" ]]; then
  echo "[s10] FAIL DNS: getent example.com retornou:"
  echo "$getent_out"
  FAIL=1
else
  echo "[s10] OK DNS: getent example.com vazio/falhou (exit=$getent_ec)"
fi

port_out=$(docker port "$PROXY_CTR" 2>/dev/null || true)
if [[ -z "$port_out" ]]; then
  echo "[s10] WARN: docker port $PROXY_CTR vazio (proxy down?)"
elif echo "$port_out" | grep -qE '0\.0\.0\.0:18787|\*:18787'; then
  echo "[s10] FAIL publish: lab-proxy em 0.0.0.0/wildcard:"
  echo "$port_out"
  FAIL=1
elif echo "$port_out" | grep -q '127.0.0.1:18787'; then
  echo "[s10] OK publish: 127.0.0.1:18787 no lab-proxy"
else
  echo "[s10] WARN publish: saída inesperada:"
  echo "$port_out"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "[s10] FAIL egress/exposição detectada"
  exit 1
fi
echo "[s10] PASS ambiente fechado (app sem egress)"
exit 0
