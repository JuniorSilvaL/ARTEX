#!/usr/bin/env bash
# Ingress+Egress — orquestrador de validações na VM (Passo 25).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso (stack IE no ar — tipicamente após ./ie-up.sh):
#   chmod +x ie-validate.sh ie-s10-check.sh   # uma vez
#   ./ie-validate.sh
#
# Host-exposure roda no PC (não nesta VM): ./ie-host-exposure-check.sh
#
# Exit: propaga o de ie-s10-check.sh (0 PASS | 1 FAIL | 2 stack)
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE=(docker compose -f docker-compose.ingress-egress.yml)
S10="./ie-s10-check.sh"

echo "[ie-validate] pré-check stack ingress-egress"

if ! "${COMPOSE[@]}" ps >/dev/null 2>&1; then
  echo "[ie-validate] FAIL: compose indisponível ou YAML inválido" >&2
  exit 2
fi

if ! "${COMPOSE[@]}" exec -T artex true 2>/dev/null; then
  echo "[ie-validate] FAIL: serviço artex não responde (rode ./ie-up.sh primeiro?)" >&2
  exit 2
fi

if [[ ! -x "$S10" ]]; then
  if [[ -f "$S10" ]]; then
    echo "[ie-validate] WARN: $S10 sem +x — tentando bash"
    S10=(bash "$S10")
  else
    echo "[ie-validate] FAIL: $S10 ausente" >&2
    exit 2
  fi
else
  S10=("$S10")
fi

echo "[ie-validate] rodando ie-s10-check.sh …"
set +e
"${S10[@]}"
ec=$?
set -e

echo ""
echo "[ie-validate] lembrete PC (não roda aqui):"
echo "  ./ie-host-exposure-check.sh          # esperado: PASS :28787 nao exposto na LAN"
echo "  UI só em http://127.0.0.1:28787"

if [[ "$ec" -eq 0 ]]; then
  echo "[ie-validate] PASS (VM). Preencha docs/analises/2026-12-08-ie-prova-template.md com a saída."
  exit 0
elif [[ "$ec" -eq 2 ]]; then
  echo "[ie-validate] FAIL stack/indisponível (exit=2)"
  exit 2
else
  echo "[ie-validate] FAIL checks (exit=$ec)"
  exit 1
fi
