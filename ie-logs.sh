#!/usr/bin/env bash
# Ingress+Egress — logs fáceis (Caddy/ingress, egress, artex, postgres).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso:
#   chmod +x ie-logs.sh   # uma vez
#   ./ie-logs.sh                 # all
#   ./ie-logs.sh caddy           # alias de ingress
#   ./ie-logs.sh egress
#   ./ie-logs.sh --tail 120 caddy
#   ./ie-logs.sh -f egress
#
# Exit: 0 OK | 1 uso inválido | 2 container ausente
set -euo pipefail
cd "$(dirname "$0")"

INGRESS_CTR="${IE_INGRESS_CTR:-artex-ingress-egress-ingress-1}"
EGRESS_CTR="${IE_EGRESS_CTR:-artex-ingress-egress-egress-1}"
ARTEX_CTR="${IE_ARTEX_CTR:-artex-ingress-egress-artex-1}"
POSTGRES_CTR="${IE_POSTGRES_CTR:-artex-ingress-egress-postgres-1}"

TAIL=80
FOLLOW=0
TARGET=""

usage() {
  cat <<'EOF'
Uso: ./ie-logs.sh [-f|--follow] [--tail N] [caddy|ingress|egress|litellm|gw|artex|app|postgres|pg|all]
  default target: all
  default --tail: 80
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--follow)
      FOLLOW=1
      shift
      ;;
    --tail)
      if [[ $# -lt 2 ]]; then
        echo "[ie-logs] FAIL: --tail exige N" >&2
        usage >&2
        exit 1
      fi
      TAIL="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "[ie-logs] FAIL: flag desconhecida: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [[ -n "$TARGET" ]]; then
        echo "[ie-logs] FAIL: mais de um target ($TARGET e $1)" >&2
        usage >&2
        exit 1
      fi
      TARGET="$1"
      shift
      ;;
  esac
done

TARGET="${TARGET:-all}"

resolve_ctr() {
  case "$1" in
    caddy|ingress) echo "$INGRESS_CTR" ;;
    egress|litellm|gw) echo "$EGRESS_CTR" ;;
    artex|app) echo "$ARTEX_CTR" ;;
    postgres|pg) echo "$POSTGRES_CTR" ;;
    *) return 1 ;;
  esac
}

log_one() {
  local label="$1"
  local ctr="$2"
  echo "========== [ie-logs] $label → $ctr (tail=$TAIL follow=$FOLLOW) =========="
  if ! docker inspect "$ctr" >/dev/null 2>&1; then
    echo "[ie-logs] FAIL: container $ctr não existe" >&2
    return 2
  fi
  if [[ "$FOLLOW" -eq 1 ]]; then
    docker logs --tail "$TAIL" -f "$ctr"
  else
    docker logs --tail "$TAIL" "$ctr"
  fi
}

echo "[ie-logs] Agent NUNCA executa — script para o usuário. target=$TARGET"

case "$TARGET" in
  all)
    if [[ "$FOLLOW" -eq 1 ]]; then
      echo "[ie-logs] FAIL: -f/--follow com 'all' não é suportado (escolha um serviço)" >&2
      exit 1
    fi
    ec=0
    for pair in "caddy:$INGRESS_CTR" "egress:$EGRESS_CTR" "artex:$ARTEX_CTR" "postgres:$POSTGRES_CTR"; do
      label="${pair%%:*}"
      ctr="${pair#*:}"
      set +e
      log_one "$label" "$ctr"
      r=$?
      set -e
      if [[ "$r" -eq 2 ]]; then
        ec=2
      elif [[ "$r" -ne 0 && "$ec" -eq 0 ]]; then
        ec="$r"
      fi
      echo ""
    done
    exit "$ec"
    ;;
  caddy|ingress|egress|litellm|gw|artex|app|postgres|pg)
    ctr="$(resolve_ctr "$TARGET")"
    log_one "$TARGET" "$ctr"
    ;;
  *)
    echo "[ie-logs] FAIL: target desconhecido: $TARGET" >&2
    usage >&2
    exit 1
    ;;
esac
