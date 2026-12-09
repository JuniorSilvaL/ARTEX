#!/usr/bin/env bash
# Ingress+Egress — publish efetivo do ingress no host (127.0.0.1:28787).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Cobre o gap: HostConfig.PortBindings pode declarar o map enquanto
# docker port / curl no host falham (publish não efetivo).
#
# Uso (VM, stack IE no ar):
#   chmod +x ie-publish-check.sh   # uma vez
#   ./ie-publish-check.sh
#
# Exit: 0 = PASS | 1 = FAIL publish | 2 = container ausente
set -euo pipefail
cd "$(dirname "$0")"

INGRESS_CTR="${IE_INGRESS_CTR:-artex-ingress-egress-ingress-1}"
HOST_URL="${IE_PUBLISH_URL:-http://127.0.0.1:28787/}"
FAIL=0

echo "[ie-pub] check publish efetivo do ingress ($INGRESS_CTR → $HOST_URL)"

if ! docker inspect "$INGRESS_CTR" >/dev/null 2>&1; then
  echo "[ie-pub] FAIL: container $INGRESS_CTR não existe" >&2
  exit 2
fi

# 1) docker port (lista efetiva conhecida pela CLI)
port_out=$(docker port "$INGRESS_CTR" 2>/dev/null || true)
echo "[ie-pub] docker port:"
if [[ -z "$port_out" ]]; then
  echo "  (vazio)"
  echo "[ie-pub] FAIL: docker port vazio"
  FAIL=1
elif echo "$port_out" | grep -qE '0\.0\.0\.0:28787|\*:28787'; then
  echo "$port_out"
  echo "[ie-pub] FAIL: publish em 0.0.0.0/wildcard (esperado só 127.0.0.1)"
  FAIL=1
elif echo "$port_out" | grep -q '127.0.0.1:28787'; then
  echo "$port_out"
  echo "[ie-pub] OK docker port: 127.0.0.1:28787"
else
  echo "$port_out"
  echo "[ie-pub] FAIL: docker port sem 127.0.0.1:28787"
  FAIL=1
fi

# 2) HostConfig (desejado) vs NetworkSettings.Ports (efetivo)
bindings=$(docker inspect -f '{{json .HostConfig.PortBindings}}' "$INGRESS_CTR" 2>/dev/null || echo "null")
net_ports=$(docker inspect -f '{{json .NetworkSettings.Ports}}' "$INGRESS_CTR" 2>/dev/null || echo "null")
echo "[ie-pub] HostConfig.PortBindings=$bindings"
echo "[ie-pub] NetworkSettings.Ports=$net_ports"

if echo "$bindings" | grep -q '28787'; then
  echo "[ie-pub] OK HostConfig declara 28787"
else
  echo "[ie-pub] FAIL HostConfig sem 28787"
  FAIL=1
fi

# NetworkSettings.Ports null/{} ou sem HostPort 28787 = publish não efetivo
if [[ "$net_ports" == "null" || "$net_ports" == "{}" || -z "$net_ports" ]]; then
  echo "[ie-pub] FAIL NetworkSettings.Ports vazio/null (bind declarado mas não efetivo)"
  FAIL=1
elif echo "$net_ports" | grep -q '28787'; then
  echo "[ie-pub] OK NetworkSettings.Ports menciona 28787"
else
  echo "[ie-pub] FAIL NetworkSettings.Ports sem 28787: $net_ports"
  FAIL=1
fi

# 3) curl no loopback do host (prova empírica)
if command -v curl >/dev/null 2>&1; then
  set +e
  code=$(curl -sS -o /dev/null -w "%{http_code}" --connect-timeout 3 -m 5 "$HOST_URL" 2>/dev/null)
  curl_ec=$?
  set -e
  if [[ "$curl_ec" -ne 0 ]]; then
    echo "[ie-pub] FAIL curl: não conectou a $HOST_URL (exit=$curl_ec code=${code:-000})"
    FAIL=1
  else
    case "$code" in
      000)
        echo "[ie-pub] FAIL curl: HTTP 000 em $HOST_URL"
        FAIL=1
        ;;
      *)
        echo "[ie-pub] OK curl: HTTP $code em $HOST_URL"
        ;;
    esac
  fi
else
  echo "[ie-pub] FAIL: curl não instalado no host"
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "[ie-pub] FAIL publish efetivo :28787"
  echo "[ie-pub] dica: docker logs $INGRESS_CTR; ./ie-up.sh; conferir conflito de porta"
  exit 1
fi
echo "[ie-pub] PASS publish efetivo 127.0.0.1:28787"
exit 0
