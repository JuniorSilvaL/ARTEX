#!/usr/bin/env bash
# ie-search-fetch-up.sh — Passo 32: IE + I8 + guard monitor + search-egress + fetch-egress
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Autorização em docs/planos NÃO basta. Rodar = usuário na VM.
#
# Uso:
#   chmod +x ie-search-fetch-up.sh ie-search-fetch-check.sh
#   EGRESS_MODE=monitor ./ie-search-fetch-up.sh
#   ./ie-search-fetch-up.sh --check

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

LAB_DIR="${LAB_DIR:-$ROOT/../lab-next-sqlite}"
NET_NAME="${LAB_TARGET_NET:-lab-target-net}"
MODE="${EGRESS_MODE:-monitor}"
RUN_CHECK=0

usage() {
  echo "Uso: EGRESS_MODE=monitor ./ie-search-fetch-up.sh [--check]" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) RUN_CHECK=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [[ "$MODE" == "enforce" ]]; then
  echo "[ie-search-fetch-up] FAIL — enforce não faz parte do Passo 32. Use EGRESS_MODE=monitor." >&2
  exit 1
fi

if [[ "$MODE" != "monitor" && "$MODE" != "off" ]]; then
  echo "[ie-search-fetch-up] FAIL — EGRESS_MODE inválido: $MODE (use monitor)" >&2
  exit 1
fi

if [[ ! -d "$LAB_DIR" ]]; then
  echo "[ie-search-fetch-up] FAIL — pasta do lab não encontrada: $LAB_DIR" >&2
  exit 1
fi

if ! docker network inspect "$NET_NAME" >/dev/null 2>&1; then
  echo "[ie-search-fetch-up] FAIL — rede $NET_NAME ausente." >&2
  echo "  Crie com: ./ie-target-lab-up.sh --create-net" >&2
  exit 1
fi

if [[ ! -f "$ROOT/egress-guard/allowlist.txt" ]]; then
  cp "$ROOT/egress-guard/allowlist.txt.example" "$ROOT/egress-guard/allowlist.txt"
  echo "[ie-search-fetch-up] criado egress-guard/allowlist.txt a partir do example"
elif ! grep -Eq '^[[:space:]]*html\.duckduckgo\.com[[:space:]]*$' "$ROOT/egress-guard/allowlist.txt"; then
  printf '\n# Passo 32 — DuckDuckGo (ddgs) via search-egress\nhtml.duckduckgo.com\nduckduckgo.com\n' >> "$ROOT/egress-guard/allowlist.txt"
  echo "[ie-search-fetch-up] acrescentado html.duckduckgo.com e duckduckgo.com em egress-guard/allowlist.txt"
fi

if [[ ! -f "$ROOT/egress-guard/config.env" ]]; then
  cp "$ROOT/egress-guard/config.env.example" "$ROOT/egress-guard/config.env"
  echo "[ie-search-fetch-up] criado egress-guard/config.env a partir do example"
fi

mkdir -p "$ROOT/data/ie-logs/search-egress" "$ROOT/data/ie-logs/fetch-egress"
chmod 1777 "$ROOT/data/ie-logs/search-egress" "$ROOT/data/ie-logs/fetch-egress"

export EGRESS_MODE="$MODE"

COMPOSE=(docker compose
  -f "$ROOT/docker-compose.ingress-egress.yml"
  -f "$ROOT/docker-compose.ie-target-lab.yml"
  -f "$ROOT/docker-compose.egress-guard.yml"
  -f "$ROOT/docker-compose.search-fetch-egress.yml")

echo "[ie-search-fetch-up] 1/2 lab-next-sqlite com compose.target-net.yml (I8)"
(
  cd "$LAB_DIR"
  docker compose -f compose.yaml -f compose.target-net.yml up -d
)

echo "[ie-search-fetch-up] 2/2 ARTEX IE + I8 + guard (EGRESS_MODE=$MODE) + search-egress + fetch-egress"
"${COMPOSE[@]}" up -d

echo "[ie-search-fetch-up] status:"
"${COMPOSE[@]}" ps

if [[ "$RUN_CHECK" -eq 1 ]]; then
  echo "[ie-search-fetch-up] executando ./ie-search-fetch-check.sh…"
  exec bash "$ROOT/ie-search-fetch-check.sh"
fi

echo "[ie-search-fetch-up] pronto. Próximo: ./ie-search-fetch-check.sh"
echo "[ie-search-fetch-up] Na UI: web_search_proxy=http://search-egress:3128 e global_proxy=http://fetch-egress:3128"
echo "[ie-search-fetch-up] monitor não dropa. Não use enforce neste passo."
