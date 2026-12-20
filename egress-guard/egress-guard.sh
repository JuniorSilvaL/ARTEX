#!/usr/bin/env bash
# egress-guard.sh — nft DOCKER-USER (ARTEX IE), Passo 30 monitor
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Texto em docs/planos NÃO autoriza. Rodar = usuário (sudo ou container do overlay).
#
# Uso (referência):
#   sudo EGRESS_MODE=monitor ./egress-guard.sh apply
#   sudo EGRESS_MODE=enforce ./egress-guard.sh apply   # stub — sem drop
#   sudo EGRESS_MODE=off ./egress-guard.sh apply
#   ./egress-guard.sh status

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${EGRESS_MODE:-monitor}"
COMMENT="${EGRESS_NFT_COMMENT:-artex-egress-guard}"
ALLOWLIST="${EGRESS_ALLOWLIST:-$ROOT/allowlist.txt}"
DENY_IPS="${EGRESS_DENY_IPS:-$ROOT/deny-ips.txt}"
DENY_IMDS="${EGRESS_DENY_IMDS:-1}"
LOG_PREFIX="${EGRESS_LOG_PREFIX:-artex-eg: }"

if [[ -f "$ROOT/config.env" ]]; then
  # Ler só chaves conhecidas; não executar o arquivo como script arbitrário além do source controlado.
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    key="$(printf '%s' "$key" | tr -d '[:space:]')"
    case "$key" in
      EGRESS_MODE) MODE="$val" ;;
      EGRESS_NFT_COMMENT) COMMENT="$val" ;;
      EGRESS_DENY_IMDS) DENY_IMDS="$val" ;;
      EGRESS_ALLOWLIST) ALLOWLIST="$val" ;;
      EGRESS_DENY_IPS) DENY_IPS="$val" ;;
    esac
  done < "$ROOT/config.env"
fi

# Variáveis explícitas do ambiente vencem o config.env.
MODE="${EGRESS_MODE:-$MODE}"
COMMENT="${EGRESS_NFT_COMMENT:-$COMMENT}"
DENY_IMDS="${EGRESS_DENY_IMDS:-$DENY_IMDS}"
ALLOWLIST="${EGRESS_ALLOWLIST:-$ALLOWLIST}"
DENY_IPS="${EGRESS_DENY_IPS:-$DENY_IPS}"

cmd="${1:-status}"

log() { echo "[egress-guard] $*"; }

# nft exige string entre aspas na própria sintaxe. Aspas do shell somem
# antes do parse; sem isto, o ':' de "artex-eg: " vira unexpected colon.
nft_quote() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '"%s"' "$s"
}

need_nft() {
  if ! command -v nft >/dev/null 2>&1; then
    log "FAIL — nft não encontrado (instale nftables)."
    exit 1
  fi
}

need_chain() {
  need_nft
  if ! nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    log "FAIL — chain ip filter DOCKER-USER ausente."
    log "Suba o ARTEX IE antes (Docker cria a chain) e rode de novo."
    exit 1
  fi
}

ensure_allowlist() {
  if [[ ! -f "$ALLOWLIST" ]]; then
    log "FAIL — falta $ALLOWLIST (cp allowlist.txt.example allowlist.txt)"
    exit 1
  fi
}

resolve_host() {
  local h="$1"
  if [[ "$h" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]]; then
    echo "$h"
    return 0
  fi
  getent ahostsv4 "$h" 2>/dev/null | awk '{print $1; exit}' || true
}

print_allowlist() {
  log "Allowlist file: $ALLOWLIST"
  while read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [[ -z "$line" ]] && continue
    ip="$(resolve_host "$line")"
    log "  allow candidate: $line -> ${ip:-UNRESOLVED}"
  done < "$ALLOWLIST"
  if [[ "$DENY_IMDS" == "1" ]]; then
    log "  IMDS 169.254.169.254: em monitor só é observado; drop fica para enforce futuro"
  fi
  if [[ -f "$DENY_IPS" ]]; then
    log "  deny-ips presente: $DENY_IPS (FW6; monitor não dropa)"
  fi
}

# Remove somente regras cujo comment é o nosso.
flush_ours() {
  need_nft
  if ! nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    log "Chain ip filter DOCKER-USER ausente — nada a remover."
    return 0
  fi

  local handles
  handles="$(nft -a list chain ip filter DOCKER-USER | awk -v c="$COMMENT" '
    index($0, "comment \"" c "\"") {
      for (i = 1; i <= NF; i++) {
        if ($i == "handle") print $(i + 1)
      }
    }
  ')"

  if [[ -z "$handles" ]]; then
    log "Nenhuma regra com comment \"$COMMENT\"."
    return 0
  fi

  local h
  while read -r h; do
    [[ -z "$h" ]] && continue
    nft delete rule ip filter DOCKER-USER handle "$h"
    log "removida regra handle $h (comment \"$COMMENT\")"
  done <<< "$handles"
}

apply_monitor() {
  need_chain
  ensure_allowlist
  log "MODE=monitor — LOG em DOCKER-USER; sem drop"

  # Reaplicar sem duplicar regras antigas do mesmo comment.
  flush_ours

  nft add rule ip filter DOCKER-USER \
    limit rate 20/second counter log prefix "$(nft_quote "$LOG_PREFIX")" \
    comment "$(nft_quote "$COMMENT")"

  nft add rule ip filter DOCKER-USER \
    ip daddr 169.254.169.254 \
    counter log prefix "$(nft_quote "${LOG_PREFIX}imds ")" \
    comment "$(nft_quote "$COMMENT")"

  print_allowlist

  log "regras LOG instaladas (comment \"$COMMENT\")."
  log "ver: sudo nft list chain ip filter DOCKER-USER"
  log "monitor PASS — nenhuma regra drop adicionada"
}

apply_enforce() {
  need_nft
  ensure_allowlist
  log "MODE=enforce — STUB: não aplica drop automático."
  log "Motivo: regras nft dependem do host; risco de lockout e de cortar DeepSeek."
  log "Neste Passo 30 permaneça em monitor."
  print_allowlist
  log "enforce STUB concluído — zero nft add drop."
}

status() {
  log "MODE=$MODE COMMENT=$COMMENT"
  log "ALLOWLIST=$ALLOWLIST"
  if ! command -v nft >/dev/null 2>&1; then
    log "nft ausente"
    return 0
  fi
  if nft list chain ip filter DOCKER-USER >/dev/null 2>&1; then
    nft -a list chain ip filter DOCKER-USER | grep -F "comment \"$COMMENT\"" || log "sem regras com comment \"$COMMENT\""
  else
    log "DOCKER-USER não listável (Docker/nft filter ainda não criou a chain?)."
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
