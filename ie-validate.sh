#!/usr/bin/env bash
# Ingress+Egress — orquestrador de validações na VM (Passo 25).
# Referência para o USUÁRIO. Agent NUNCA executa este script sem permissão no chat.
#
# Uso (stack IE no ar — tipicamente após ./ie-up.sh):
#   chmod +x ie-validate.sh ie-s10-check.sh ie-publish-check.sh   # uma vez
#   ./ie-validate.sh
#
# Roda: ie-s10-check.sh (isolamento + egress:4000) + ie-publish-check.sh (curl :28787).
# Host-exposure roda no PC: ./ie-host-exposure-check.sh
#
# Exit: 0 PASS | 1 FAIL checks | 2 stack/indisponível
set -euo pipefail
cd "$(dirname "$0")"

COMPOSE=(docker compose -f docker-compose.ingress-egress.yml)

run_helper() {
  local script="$1"
  local label="$2"
  if [[ ! -f "$script" ]]; then
    echo "[ie-validate] FAIL: $script ausente" >&2
    return 2
  fi
  if [[ -x "$script" ]]; then
    "$script"
  else
    echo "[ie-validate] WARN: $script sem +x — tentando bash"
    bash "$script"
  fi
}

echo "[ie-validate] pré-check stack ingress-egress"

if ! "${COMPOSE[@]}" ps >/dev/null 2>&1; then
  echo "[ie-validate] FAIL: compose indisponível ou YAML inválido" >&2
  exit 2
fi

if ! "${COMPOSE[@]}" exec -T artex true 2>/dev/null; then
  echo "[ie-validate] FAIL: serviço artex não responde (rode ./ie-up.sh primeiro?)" >&2
  exit 2
fi

echo "[ie-validate] rodando ie-s10-check.sh …"
set +e
run_helper "./ie-s10-check.sh" s10
ec_s10=$?
set -e

echo ""
echo "[ie-validate] rodando ie-publish-check.sh …"
set +e
run_helper "./ie-publish-check.sh" pub
ec_pub=$?
set -e

echo ""
echo "[ie-validate] lembrete PC (não roda aqui):"
echo "  ./ie-host-exposure-check.sh          # esperado: PASS :28787 nao exposto na LAN"
echo "  UI só em http://127.0.0.1:28787"
echo "[ie-validate] logs: ./ie-logs.sh caddy|egress|artex|postgres|all"

# Preferir exit 2 se stack; senão 1 se qualquer check falhou
if [[ "$ec_s10" -eq 2 || "$ec_pub" -eq 2 ]]; then
  echo "[ie-validate] FAIL stack/indisponível (s10=$ec_s10 pub=$ec_pub)"
  exit 2
fi
if [[ "$ec_s10" -ne 0 || "$ec_pub" -ne 0 ]]; then
  echo "[ie-validate] FAIL checks (s10=$ec_s10 pub=$ec_pub)"
  echo "[ie-validate] nota: s10=isolamento/egress; pub=publish efetivo :28787"
  exit 1
fi

echo "[ie-validate] PASS (VM: s10 + publish). Atualize docs/analises evidência IE com a saída."
exit 0
