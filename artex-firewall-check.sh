#!/usr/bin/env bash
# artex-firewall-check.sh — FW7 / Passo 30
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Verifica:
#   - UI IE publicada só em 127.0.0.1:28787
#   - lab publicado só em 127.0.0.1:3100 (quando o container existe)
#   - LiteLLM :4000 sem publish no host
#   - egress-guard em monitor com regras LOG (comment artex-egress-guard)
#   - --i8: ./ie-target-lab-check.sh
#
# Uso:
#   chmod +x artex-firewall-check.sh
#   ./artex-firewall-check.sh
#   ./artex-firewall-check.sh --i8

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

COMMENT="${EGRESS_NFT_COMMENT:-artex-egress-guard}"
CHECK_I8=0
FAILS=0

usage() {
  echo "Uso: ./artex-firewall-check.sh [--i8]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --i8) CHECK_I8=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

fail() {
  echo "[artex-firewall-check] FAIL — $*"
  FAILS=$((FAILS + 1))
}

ok() {
  echo "[artex-firewall-check] OK — $*"
}

published_ports() {
  local name="$1"
  docker port "$name" 2>/dev/null || true
}

echo "[artex-firewall-check] publishes do host"

INGRESS="$(docker ps --filter "name=artex-ingress-egress-ingress" --format '{{.Names}}' | head -n 1)"
if [[ -z "$INGRESS" ]]; then
  INGRESS="$(docker ps --format '{{.Names}}' | grep -E 'ingress' | grep -E 'artex' | head -n 1 || true)"
fi

if [[ -z "$INGRESS" ]]; then
  fail "container ingress do ARTEX não está em execução"
else
  PORTS_IN="$(published_ports "$INGRESS")"
  echo "$PORTS_IN"
  if printf '%s\n' "$PORTS_IN" | grep -Eq '0\.0\.0\.0:28787|:::28787|\[::\]:28787'; then
    fail "ingress :28787 exposto fora de loopback"
  elif printf '%s\n' "$PORTS_IN" | grep -q '127.0.0.1:28787'; then
    ok "ingress em 127.0.0.1:28787 ($INGRESS)"
  else
    fail "ingress sem publish 127.0.0.1:28787"
  fi
fi

LAB="$(docker ps --format '{{.Names}}' | grep -E 'next-target' | head -n 1 || true)"
if [[ -z "$LAB" ]]; then
  echo "[artex-firewall-check] WARN — next-target não está em execução (publish :3100 não verificado)"
else
  PORTS_LAB="$(published_ports "$LAB")"
  echo "$PORTS_LAB"
  if printf '%s\n' "$PORTS_LAB" | grep -Eq '0\.0\.0\.0:3100|:::3100|\[::\]:3100'; then
    fail "lab :3100 exposto fora de loopback"
  elif printf '%s\n' "$PORTS_LAB" | grep -q '127.0.0.1:3100'; then
    ok "lab em 127.0.0.1:3100 ($LAB)"
  else
    fail "lab sem publish 127.0.0.1:3100"
  fi
fi

EGRESS="$(docker ps --format '{{.Names}}' | grep -E 'ingress-egress-egress' | head -n 1 || true)"
if [[ -z "$EGRESS" ]]; then
  EGRESS="$(docker ps --format '{{.Names}}' | grep -E '(^|-)egress(-|$)' | grep -v guard | grep -v siem | head -n 1 || true)"
fi

if [[ -z "$EGRESS" ]]; then
  fail "container LiteLLM (egress) não está em execução"
else
  PORTS_EG="$(published_ports "$EGRESS")"
  if printf '%s\n' "$PORTS_EG" | grep -q '4000'; then
    fail "LiteLLM :4000 publicado no host ($EGRESS): $PORTS_EG"
  else
    ok "LiteLLM :4000 sem publish no host ($EGRESS)"
  fi
fi

echo "[artex-firewall-check] egress-guard monitor"

GUARD_STATE="$(docker inspect -f '{{.State.Status}}' artex-egress-guard 2>/dev/null || true)"
if [[ -z "$GUARD_STATE" ]]; then
  fail "container artex-egress-guard ausente (rode EGRESS_MODE=monitor ./ie-firewall-up.sh)"
else
  ok "container artex-egress-guard presente (estado: $GUARD_STATE)"
fi

GUARD_LOGS="$(docker logs artex-egress-guard 2>&1 || true)"
if printf '%s\n' "$GUARD_LOGS" | grep -q 'monitor PASS'; then
  ok "log do guard: monitor PASS"
elif printf '%s\n' "$GUARD_LOGS" | grep -q 'FAIL'; then
  fail "log do guard contém FAIL"
  printf '%s\n' "$GUARD_LOGS" | tail -n 20
else
  echo "[artex-firewall-check] WARN — log do guard sem 'monitor PASS'"
fi

NFT_HIT=0
if command -v nft >/dev/null 2>&1; then
  if nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    if nft -a list chain ip filter DOCKER-USER | grep -F "comment \"$COMMENT\"" | grep -q 'log'; then
      NFT_HIT=1
      ok "nft DOCKER-USER tem LOG com comment \"$COMMENT\""
    elif nft -a list chain ip filter DOCKER-USER | grep -Fq "comment \"$COMMENT\""; then
      NFT_HIT=1
      ok "nft DOCKER-USER tem regras com comment \"$COMMENT\""
    fi
  fi
fi

if [[ "$NFT_HIT" -eq 0 ]]; then
  if command -v sudo >/dev/null 2>&1 && sudo -n nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    if sudo -n nft -a list chain ip filter DOCKER-USER | grep -Fq "comment \"$COMMENT\""; then
      NFT_HIT=1
      ok "nft DOCKER-USER (sudo -n) tem comment \"$COMMENT\""
    fi
  fi
fi

if [[ "$NFT_HIT" -eq 0 ]]; then
  if printf '%s\n' "$GUARD_LOGS" | grep -q 'regras LOG instaladas'; then
    ok "log do container confirma regras LOG instaladas"
  else
    fail "não achei regras LOG com comment \"$COMMENT\" (nft pode exigir sudo; confira: sudo nft list chain ip filter DOCKER-USER)"
  fi
fi

if printf '%s\n' "$GUARD_LOGS" | grep -Eq 'drop adicionado|ACTION.*drop'; then
  fail "log sugere drop — monitor não deve dropar"
fi

if [[ "$CHECK_I8" -eq 1 ]]; then
  echo "[artex-firewall-check] I8"
  if bash "$ROOT/ie-target-lab-check.sh"; then
    ok "I8 PASS"
  else
    fail "I8 não passou"
  fi
fi

if [[ "$FAILS" -gt 0 ]]; then
  echo "[artex-firewall-check] FAIL — $FAILS problema(s)"
  exit 1
fi

echo "[artex-firewall-check] PASS — publishes em loopback, LiteLLM sem publish, guard monitor"
exit 0
