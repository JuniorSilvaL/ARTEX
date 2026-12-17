#!/usr/bin/env bash
# egress-guard.sh — stubs nft DOCKER-USER (ARTEX IE)
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Texto em docs/planos NÃO autoriza. Rodar = usuário (sudo).
#
# Uso (referência):
#   sudo EGRESS_MODE=monitor ./egress-guard.sh apply
#   sudo EGRESS_MODE=enforce ./egress-guard.sh apply
#   sudo EGRESS_MODE=off ./egress-guard.sh apply
#   ./egress-guard.sh status

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${EGRESS_MODE:-monitor}"
COMMENT="${EGRESS_NFT_COMMENT:-artex-egress-guard}"
ALLOWLIST="${EGRESS_ALLOWLIST:-$ROOT/allowlist.txt}"
DENY_IPS="${EGRESS_DENY_IPS:-$ROOT/deny-ips.txt}"
DENY_IMDS="${EGRESS_DENY_IMDS:-1}"

if [[ -f "$ROOT/config.env" ]]; then
  # shellcheck disable=SC1091
  set -a
  # shellcheck source=/dev/null
  source "$ROOT/config.env"
  set +a
  MODE="${EGRESS_MODE:-$MODE}"
  COMMENT="${EGRESS_NFT_COMMENT:-$COMMENT}"
fi

cmd="${1:-status}"

log() { echo "[egress-guard] $*"; }

need_nft() {
  if ! command -v nft >/dev/null 2>&1; then
    log "FAIL — nft não encontrado (instale nftables)."
    exit 1
  fi
}

ensure_allowlist() {
  if [[ ! -f "$ALLOWLIST" ]]; then
    log "FAIL — falta $ALLOWLIST (cp allowlist.txt.example allowlist.txt)"
    exit 1
  fi
}

# Resolve hostname → IPv4 (best-effort). Falha não aborta a linha.
resolve_host() {
  local h="$1"
  if [[ "$h" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]]; then
    echo "$h"
    return 0
  fi
  getent ahostsv4 "$h" 2>/dev/null | awk '{print $1; exit}' || true
}

flush_ours() {
  need_nft
  # Remove regras com nosso comment na chain Docker (se existir).
  # Stub: list + delete por handle é frágil entre hosts — documentado.
  log "off/flush: removendo regras com comment \"$COMMENT\" (melhor esforço)"
  if nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    # Não automatizar delete em massa aqui sem revisão — só avisa.
    log "Revise: sudo nft list chain ip filter DOCKER-USER"
    log "Remova manualmente linhas com comment \"$COMMENT\" ou use tooling do host."
  else
    log "Chain ip filter DOCKER-USER ausente (Docker não criou ainda?)."
  fi
}

apply_monitor() {
  need_nft
  ensure_allowlist
  log "MODE=monitor — NÃO drop; apenas documenta allowlist e (se possível) LOG stub"
  log "Allowlist file: $ALLOWLIST"
  while read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    ip="$(resolve_host "$line")"
    log "  allow candidate: $line -> ${ip:-UNRESOLVED}"
  done < "$ALLOWLIST"
  if [[ "$DENY_IMDS" == "1" ]]; then
    log "  deny IMDS: 169.254.169.254 (documentado; enforce aplicará)"
  fi
  if [[ -f "$DENY_IPS" ]]; then
    log "  deny-ips file present: $DENY_IPS (FW6; monitor não dropa)"
  fi
  log "Para regras LOG reais no DOCKER-USER, refine este stub no host após OK (usuário)."
  log "monitor PASS (dry-run documental)"
}

apply_enforce() {
  need_nft
  ensure_allowlist
  log "MODE=enforce — STUB: não aplica drop automático neste arquivo sem revisão humana."
  log "Motivo: regras nft host-específicas; risco de lockout."
  log "Passos manuais sugeridos (usuário):"
  log "  1) nft list chain ip filter DOCKER-USER"
  log "  2) inserir accepts para IPs da allowlist (saída)"
  log "  3) drop 169.254.169.254 se EGRESS_DENY_IMDS=1"
  log "  4) drop default para tráfego Docker WAN não listado"
  log "  5) comment=$COMMENT em cada regra"
  log "Re-execute resolve da allowlist:"
  while read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    ip="$(resolve_host "$line")"
    log "  ACCEPT $line (${ip:-UNRESOLVED})"
  done < "$ALLOWLIST"
  log "enforce STUB concluído — zero nft add neste script até hardening explícito no chat."
}

status() {
  log "MODE=$MODE COMMENT=$COMMENT"
  log "ALLOWLIST=$ALLOWLIST"
  if command -v nft >/dev/null 2>&1; then
    if nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
      nft list chain ip filter DOCKER-USER | head -n 80 || true
    else
      log "DOCKER-USER não listável (sem Docker/nft filter?)."
    fi
  else
    log "nft ausente"
  fi
}

case "$cmd" in
  apply)
    case "$MODE" in
      monitor) apply_monitor ;;
      enforce) apply_enforce ;;
      off) flush_ours ;;
      *) log "FAIL — EGRESS_MODE inválido: $MODE"; exit 1 ;;
    esac
    ;;
  status) status ;;
  *)
    echo "Uso: $0 {apply|status}"
    exit 2
    ;;
esac
