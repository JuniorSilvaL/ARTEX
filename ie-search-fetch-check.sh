#!/usr/bin/env bash
# ie-search-fetch-check.sh — Passo 32: search-egress + fetch-egress
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Verifica:
#   - search-egress e fetch-egress em execução, sem publish no host
#   - artex sem net-wan e sem net-publish
#   - conexão direta do artex para a internet falha
#   - fetch-egress alcança https://example.com
#   - search-egress permite api.search.brave.com e nega example.com
#   - fetch-egress nega o metadata 169.254.169.254
#   - NO_PROXY do artex inclui next-target
#   - pastas de log dos proxies
#   - I8: ./ie-target-lab-check.sh
#   - firewall: ./artex-firewall-check.sh --i8
#
# Uso:
#   ./ie-search-fetch-check.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

FAILS=0

COMPOSE=(docker compose
  -f "$ROOT/docker-compose.ingress-egress.yml"
  -f "$ROOT/docker-compose.ie-target-lab.yml"
  -f "$ROOT/docker-compose.egress-guard.yml"
  -f "$ROOT/docker-compose.search-fetch-egress.yml")

fail() {
  echo "[ie-search-fetch-check] FAIL — $*"
  FAILS=$((FAILS + 1))
}

ok() {
  echo "[ie-search-fetch-check] OK — $*"
}

warn() {
  echo "[ie-search-fetch-check] WARN — $*"
}

container_running() {
  local name="$1"
  local state
  state="$(docker inspect -f '{{.State.Status}}' "$name" 2>/dev/null || true)"
  [[ "$state" == "running" ]]
}

echo "[ie-search-fetch-check] proxies"

for name in artex-search-egress artex-fetch-egress; do
  if container_running "$name"; then
    ok "$name em execução"
  else
    fail "$name não está em execução (rode ./ie-search-fetch-up.sh)"
  fi

  ports="$(docker port "$name" 2>/dev/null || true)"
  if [[ -n "$ports" ]]; then
    fail "$name publica porta no host: $ports"
  else
    ok "$name sem publish no host"
  fi
done

echo "[ie-search-fetch-check] redes do artex"

ARTEX_ID="$("${COMPOSE[@]}" ps -q artex 2>/dev/null || true)"
if [[ -z "$ARTEX_ID" ]]; then
  fail "container artex do IE não encontrado"
else
  NETS="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$ARTEX_ID" 2>/dev/null || true)"
  echo "  redes: $NETS"
  if printf '%s\n' "$NETS" | grep -Eq '(^|[[:space:]])[^[:space:]]*net-wan([[:space:]]|$)'; then
    fail "artex está ligado à net-wan"
  else
    ok "artex sem net-wan"
  fi
  if printf '%s\n' "$NETS" | grep -Eq '(^|[[:space:]])[^[:space:]]*net-publish([[:space:]]|$)'; then
    fail "artex está ligado à net-publish"
  else
    ok "artex sem net-publish"
  fi

  NOPROXY="$("${COMPOSE[@]}" exec -T artex sh -c 'printf "%s" "${NO_PROXY:-}"' 2>/dev/null || true)"
  if printf '%s' "$NOPROXY" | grep -q 'next-target'; then
    ok "NO_PROXY do artex inclui next-target"
  else
    fail "NO_PROXY do artex não inclui next-target: ${NOPROXY:-<vazio>}"
  fi
fi

echo "[ie-search-fetch-check] saída direta e saída pelos proxies (de dentro do artex)"

if [[ -n "$ARTEX_ID" ]]; then
  DIRECT="$("${COMPOSE[@]}" exec -T artex sh -c 'curl --noproxy "*" -sS -o /dev/null -m 8 -w "%{http_code}" https://example.com/ 2>/dev/null || true' || true)"
  if [[ -z "$DIRECT" || "$DIRECT" == "000" ]]; then
    ok "conexão direta do artex para https://example.com falhou (http_code=${DIRECT:-000})"
  else
    fail "conexão direta do artex para https://example.com respondeu http_code=$DIRECT"
  fi

  FETCH="$("${COMPOSE[@]}" exec -T artex sh -c 'curl --proxy http://fetch-egress:3128 -sS -o /dev/null -m 20 -w "%{http_code}" https://example.com/ 2>/dev/null || true' || true)"
  if [[ "$FETCH" == "200" ]]; then
    ok "fetch-egress alcançou https://example.com (http_code=200)"
  else
    fail "fetch-egress não alcançou https://example.com (http_code=${FETCH:-000})"
  fi

  BRAVE="$("${COMPOSE[@]}" exec -T artex sh -c 'curl --proxy http://search-egress:3128 -sS -o /dev/null -m 20 -w "%{http_code}" https://api.search.brave.com/ 2>/dev/null || true' || true)"
  if [[ -n "$BRAVE" && "$BRAVE" != "000" && "$BRAVE" != "403" ]]; then
    ok "search-egress chegou a api.search.brave.com (http_code=$BRAVE; resposta da API sem chave pode ser erro de autenticação)"
  else
    fail "search-egress não chegou a api.search.brave.com (http_code=${BRAVE:-000})"
  fi

  SEARCH_DENY="$("${COMPOSE[@]}" exec -T artex sh -c 'curl --proxy http://search-egress:3128 -sS -o /dev/null -m 15 -w "%{http_code}" https://example.com/ 2>/dev/null || true' || true)"
  if [[ -z "$SEARCH_DENY" || "$SEARCH_DENY" == "000" || "$SEARCH_DENY" == "403" ]]; then
    ok "search-egress negou https://example.com (http_code=${SEARCH_DENY:-000})"
  else
    fail "search-egress permitiu https://example.com (http_code=$SEARCH_DENY)"
  fi

  IMDS="$("${COMPOSE[@]}" exec -T artex sh -c 'curl --proxy http://fetch-egress:3128 -sS -o /dev/null -m 15 -w "%{http_code}" http://169.254.169.254/ 2>/dev/null || true' || true)"
  if [[ "$IMDS" == "403" || -z "$IMDS" || "$IMDS" == "000" ]]; then
    ok "fetch-egress não liberou o metadata 169.254.169.254 (http_code=${IMDS:-000})"
  else
    fail "fetch-egress respondeu ao metadata 169.254.169.254 com http_code=$IMDS"
  fi
fi

echo "[ie-search-fetch-check] logs dos proxies"

for dir in search-egress fetch-egress; do
  if [[ -d "$ROOT/data/ie-logs/$dir" ]]; then
    ok "pasta data/ie-logs/$dir existe"
  else
    fail "pasta data/ie-logs/$dir ausente"
  fi
  if [[ -f "$ROOT/data/ie-logs/$dir/access.log" ]]; then
    ok "access.log de $dir presente"
  else
    warn "access.log de $dir ainda não apareceu; confira depois de uma requisição pelo proxy"
  fi
done

echo "[ie-search-fetch-check] I8"
if bash "$ROOT/ie-target-lab-check.sh"; then
  ok "I8 PASS"
else
  fail "I8 não passou"
fi

echo "[ie-search-fetch-check] firewall Passo 30"
if bash "$ROOT/artex-firewall-check.sh" --i8; then
  ok "firewall monitor PASS"
else
  fail "check do firewall não passou"
fi

if [[ "$FAILS" -gt 0 ]]; then
  echo "[ie-search-fetch-check] FAIL — $FAILS problema(s)"
  exit 1
fi

echo "[ie-search-fetch-check] PASS — proxies search/fetch, artex sem saída direta, I8 e firewall monitor"
exit 0
