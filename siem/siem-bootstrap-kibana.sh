#!/usr/bin/env bash
# siem-bootstrap-kibana.sh — ARTEX/siem
#
# Agent NUNCA executa este script sem OK explícito no chat.
# Texto em docs/planos NÃO autoriza. Rodar = usuário.
#
# Problema resolvido (1º bootstrap com xpack.security.enabled=true):
#   Kibana exibe "Kibana server is not ready yet." e loga:
#     security_exception: unable to authenticate user [kibana_system]
#
# O que faz:
#   1. Lê ELASTIC_PASSWORD e KIBANA_SYSTEM_PASSWORD do .env (sem `source .env`,
#      evitando o pitfall de ES_JAVA_OPTS com espaço sem aspas).
#   2. Confere se o Elasticsearch responde em 127.0.0.1:9201 (siem-publish).
#   3. Define a senha do usuário built-in `kibana_system` via API REST do ES.
#   4. Reinicia o container `kibana` (docker compose restart kibana).
#
# Uso (usuário):
#   chmod +x siem-bootstrap-kibana.sh   # uma vez
#   ./siem-bootstrap-kibana.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

ENV_FILE="${SIEM_ENV_FILE:-$ROOT/.env}"
SIEM_ES="${SIEM_ES:-http://127.0.0.1:9201}"
COMPOSE="${COMPOSE:-docker compose}"

read_env_var() {
  local key="$1"
  local file="$2"
  local val
  val="$(grep -E "^${key}=" "$file" | head -1 | cut -d= -f2- || true)"
  val="${val%$'\r'}"
  # Remove aspas externas simples ou duplas, se houver
  if [[ "$val" =~ ^\".*\"$ ]]; then
    val="${val:1:${#val}-2}"
  elif [[ "$val" =~ ^\'.*\'$ ]]; then
    val="${val:1:${#val}-2}"
  fi
  printf '%s' "$val"
}

if [[ ! -f "$ENV_FILE" ]]; then
  echo "[siem-bootstrap] FAIL — arquivo não encontrado: $ENV_FILE"
  echo "[siem-bootstrap] Rode: cp -n .env.example .env && nano .env"
  exit 1
fi

ELASTIC_PASSWORD="${ELASTIC_PASSWORD:-$(read_env_var ELASTIC_PASSWORD "$ENV_FILE")}"
KIBANA_SYSTEM_PASSWORD="${KIBANA_SYSTEM_PASSWORD:-$(read_env_var KIBANA_SYSTEM_PASSWORD "$ENV_FILE")}"

if [[ -z "$ELASTIC_PASSWORD" ]]; then
  echo "[siem-bootstrap] FAIL — ELASTIC_PASSWORD vazio em $ENV_FILE"
  exit 1
fi
if [[ -z "$KIBANA_SYSTEM_PASSWORD" ]]; then
  echo "[siem-bootstrap] FAIL — KIBANA_SYSTEM_PASSWORD vazio em $ENV_FILE"
  exit 1
fi

echo "[siem-bootstrap] 1/3 checando Elasticsearch em ${SIEM_ES}"
ES_CODE="$(curl -sS -o /dev/null -w '%{http_code}' -u "elastic:${ELASTIC_PASSWORD}" "${SIEM_ES}" || true)"
if [[ "$ES_CODE" != "200" ]]; then
  echo "[siem-bootstrap] FAIL — ES retornou HTTP ${ES_CODE:-000} em ${SIEM_ES}"
  echo "[siem-bootstrap] Confira: docker compose ps (porta 127.0.0.1:9201->9200/tcp + siem-publish) e ELASTIC_PASSWORD."
  exit 1
fi
echo "[siem-bootstrap] ES OK (HTTP 200)"

# Escapa \ e " para montar JSON seguro sem depender de jq/python
KIBANA_PASS_JSON="${KIBANA_SYSTEM_PASSWORD//\\/\\\\}"
KIBANA_PASS_JSON="${KIBANA_PASS_JSON//\"/\\\"}"

echo "[siem-bootstrap] 2/3 atualizando senha de kibana_system no Elasticsearch"
TMP_BODY="$(mktemp)"
trap 'rm -f "$TMP_BODY"' EXIT

SET_CODE="$(curl -sS -o "$TMP_BODY" -w '%{http_code}' \
  -u "elastic:${ELASTIC_PASSWORD}" \
  -X POST "${SIEM_ES}/_security/user/kibana_system/_password" \
  -H 'content-type: application/json' \
  -d "{\"password\":\"${KIBANA_PASS_JSON}\"}" || true)"

if [[ "$SET_CODE" != "200" ]]; then
  echo "[siem-bootstrap] FAIL — _password retornou HTTP ${SET_CODE:-000}:"
  cat "$TMP_BODY"
  echo
  exit 1
fi
echo "[siem-bootstrap] senha de kibana_system atualizada: $(cat "$TMP_BODY")"

echo "[siem-bootstrap] 3/3 reiniciando Kibana"
$COMPOSE restart kibana

echo "[siem-bootstrap] PASS — aguarde ~30–60s e abra: http://127.0.0.1:5602"
echo "[siem-bootstrap] Login UI: usuário 'elastic' + ELASTIC_PASSWORD do .env"
