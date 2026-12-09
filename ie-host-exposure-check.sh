#!/usr/bin/env bash
# Host (PC) — verifica se a porta IE 28787 NÃO está exposta na rede.
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso (no PC, não precisa da VM/Docker):
#   chmod +x ie-host-exposure-check.sh   # uma vez
#   ./ie-host-exposure-check.sh              # IP LAN detectado automaticamente
#   ./ie-host-exposure-check.sh 192.0.2.10   # override
#   IE_PROBE_IP=192.0.2.10 ./ie-host-exposure-check.sh
#
# Exit: 0 = não exposto (PASS) | 1 = exposição (FAIL) | 2 = sem IP / erro de uso
set -euo pipefail
cd "$(dirname "$0")"

PORT="${IE_PROBE_PORT:-28787}"
FAIL=0
PROBE_IP=""
IP_SRC=""

if [[ -n "${1:-}" ]]; then
  PROBE_IP="$1"
  IP_SRC="arg"
elif [[ -n "${IE_PROBE_IP:-}" ]]; then
  PROBE_IP="$IE_PROBE_IP"
  IP_SRC="env"
elif [[ -n "${LAB_PROBE_IP:-}" ]]; then
  PROBE_IP="$LAB_PROBE_IP"
  IP_SRC="LAB_PROBE_IP"
elif command -v ip >/dev/null 2>&1; then
  PROBE_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i=="src") {print $(i+1); exit}}' || true)
  if [[ -n "$PROBE_IP" && "$PROBE_IP" != "127.0.0.1" ]]; then
    IP_SRC="ip-route-src"
  else
    PROBE_IP=""
  fi
fi

if [[ -z "$PROBE_IP" ]] && command -v hostname >/dev/null 2>&1; then
  PROBE_IP=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | grep -v '^127\.' | head -n1 || true)
  if [[ -n "$PROBE_IP" ]]; then
    IP_SRC="hostname-I"
  fi
fi

if [[ -z "$PROBE_IP" ]]; then
  echo "[ie-host] FAIL: não foi possível obter IP (passe \$1 ou IE_PROBE_IP)" >&2
  exit 2
fi

echo "[ie-host] probe IP=$PROBE_IP (fonte=$IP_SRC) porta=$PORT"

ss_out=$(ss -ltn 2>/dev/null | grep ":${PORT}" || true)
if [[ -z "$ss_out" ]]; then
  echo "[ie-host] OK ss: nenhum listener em :$PORT"
elif echo "$ss_out" | grep -qE "0\\.0\\.0\\.0:${PORT}|\\[::\\]:${PORT}"; then
  echo "[ie-host] FAIL ss: listener em todas as interfaces:"
  echo "$ss_out"
  FAIL=1
elif echo "$ss_out" | grep -q "127.0.0.1:${PORT}"; then
  echo "[ie-host] OK ss: só loopback 127.0.0.1:$PORT (não LAN)"
  echo "$ss_out"
else
  echo "[ie-host] WARN ss: linhas inesperadas:"
  echo "$ss_out"
fi

if command -v curl >/dev/null 2>&1; then
  set +e
  code=$(curl -sS -o /dev/null -w "%{http_code}" --connect-timeout 2 "http://${PROBE_IP}:${PORT}/" 2>/dev/null)
  curl_ec=$?
  set -e
  case "$code" in
    2??|3??)
      echo "[ie-host] FAIL curl: HTTP $code em http://${PROBE_IP}:${PORT}/"
      FAIL=1
      ;;
    *)
      echo "[ie-host] OK curl: sem HTTP útil (code=${code:-000} exit=$curl_ec)"
      ;;
  esac
else
  echo "[ie-host] SKIP curl: não instalado"
fi

if command -v nc >/dev/null 2>&1; then
  set +e
  nc_out=$(nc -zv -w 2 "$PROBE_IP" "$PORT" 2>&1)
  nc_ec=$?
  set -e
  if [[ "$nc_ec" -eq 0 ]]; then
    echo "[ie-host] FAIL nc: conectou em ${PROBE_IP}:${PORT}"
    echo "$nc_out"
    FAIL=1
  else
    echo "[ie-host] OK nc: não conectou (exit=$nc_ec)"
  fi
else
  echo "[ie-host] SKIP nc: não instalado"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "[ie-host] FAIL exposicao detectada em $PROBE_IP:$PORT"
  exit 1
fi
echo "[ie-host] PASS $PORT nao exposto em $PROBE_IP"
exit 0
