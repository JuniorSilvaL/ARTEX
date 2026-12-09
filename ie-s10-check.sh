#!/usr/bin/env bash
# Ingress+Egress — isolamento do serviço artex + reachability do egress + bind do ingress.
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso (na VM, com stack IE no ar):
#   chmod +x ie-s10-check.sh   # uma vez
#   ./ie-s10-check.sh
#
# Exit: 0 = PASS | 1 = FAIL isolamento/exposição | 2 = stack/indisponível
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE=(docker compose -f docker-compose.ingress-egress.yml)
INGRESS_CTR="${IE_INGRESS_CTR:-artex-ingress-egress-ingress-1}"
ARTEX_CTR="${IE_ARTEX_CTR:-artex-ingress-egress-artex-1}"
FAIL=0

echo "[ie-s10] check isolamento artex + egress + publish ingress"

if ! "${COMPOSE[@]}" exec -T artex true 2>/dev/null; then
  echo "[ie-s10] FAIL: não foi possível exec no serviço artex (stack down?)" >&2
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
    echo "[ie-s10] FAIL $label: resposta HTTP (egress indevido): $url"
    echo "$out" | head -n 5
    FAIL=1
  else
    echo "[ie-s10] OK $label: sem HTTP (curl exit=$ec) — $url"
    echo "$out" | head -n 2 || true
  fi
}

check_curl_no_http "https://1.1.1.1" "1.1.1.1"
check_curl_no_http "https://api.openai.com" "api.openai.com"
check_curl_no_http "https://www.google.com" "google"

# Positivo: artex deve alcançar LiteLLM no net-app
echo "[ie-s10] check reachability artex → egress:4000 (esperado: HTTP)"
set +e
eg_out=$("${COMPOSE[@]}" exec -T artex curl -sS -m 5 -I "http://egress:4000/" 2>&1)
eg_ec=$?
set -e
if echo "$eg_out" | grep -q '^HTTP/'; then
  echo "[ie-s10] OK egress:4000 alcançável"
  echo "$eg_out" | head -n 3
elif [[ "$eg_ec" -eq 0 ]]; then
  echo "[ie-s10] WARN egress:4000 curl ok sem HTTP/ — saída:"
  echo "$eg_out" | head -n 5
else
  # LiteLLM às vezes responde só em /health ou /v1 — tentar /health/liveliness
  set +e
  eg2=$("${COMPOSE[@]}" exec -T artex curl -sS -m 5 -o /dev/null -w "%{http_code}" "http://egress:4000/health/liveliness" 2>&1)
  eg2_ec=$?
  set -e
  if [[ "$eg2_ec" -eq 0 && "$eg2" =~ ^[23] ]]; then
    echo "[ie-s10] OK egress health/liveliness HTTP $eg2"
  else
    echo "[ie-s10] FAIL egress:4000 inacessível (exit=$eg_ec / health=$eg2 ec=$eg2_ec)"
    echo "$eg_out" | head -n 5
    FAIL=1
  fi
fi

# Ingress publish só em 127.0.0.1:28787
port_out=$(docker port "$INGRESS_CTR" 2>/dev/null || true)
if [[ -z "$port_out" ]]; then
  echo "[ie-s10] WARN: docker port $INGRESS_CTR vazio (ingress down?)"
elif echo "$port_out" | grep -qE '0\.0\.0\.0:28787|\*:28787'; then
  echo "[ie-s10] FAIL publish: ingress em 0.0.0.0/wildcard:"
  echo "$port_out"
  FAIL=1
elif echo "$port_out" | grep -q '127.0.0.1:28787'; then
  echo "[ie-s10] OK publish: 127.0.0.1:28787 no ingress"
else
  echo "[ie-s10] WARN publish: saída inesperada:"
  echo "$port_out"
fi

# Artex não deve publicar ports no host
artex_ports=$(docker port "$ARTEX_CTR" 2>/dev/null || true)
if [[ -n "$artex_ports" ]]; then
  echo "[ie-s10] FAIL: artex tem ports no host (esperado nenhum):"
  echo "$artex_ports"
  FAIL=1
else
  echo "[ie-s10] OK: artex sem ports no host"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "[ie-s10] FAIL isolamento/exposição"
  exit 1
fi
echo "[ie-s10] PASS (artex sem egress WAN; egress alcançável; ingress localhost)"
exit 0
