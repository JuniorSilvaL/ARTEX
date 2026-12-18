# SIEM — Elastic Security (defesa ARTEX + lab-next)

Ambiente de **defesa/SOC** para a infra ARTEX (IE / lab-proxy) e **detecção do alvo** [`../../lab-next-sqlite/`](../../lab-next-sqlite/).  
Observe didático do lab continua em Kibana `:5601` — **este** SOC é `:5602`.

Planos: [`../../docs/planos/2026-12-16-defesa-trafego-vps-elastic.md`](../../docs/planos/2026-12-16-defesa-trafego-vps-elastic.md) · lab-next defesa [`../../docs/planos/2026-12-17-lab-next-defesa-via-siem.md`](../../docs/planos/2026-12-17-lab-next-defesa-via-siem.md) · ARTEX IE defesa [`../../docs/planos/2026-12-17-artex-ie-defesa-via-siem.md`](../../docs/planos/2026-12-17-artex-ie-defesa-via-siem.md)  
Matriz: [`../../docs/analises/2026-12-16-defesa-matriz-trafego-elastic-security.md`](../../docs/analises/2026-12-16-defesa-matriz-trafego-elastic-security.md)

## Regra Agent

- Agent **só edita arquivos** quando o chat pedir.
- **NUNCA EXECUTAR** `docker compose`, curl, Elastic Agent install, SSH, nft — sem OK explícito nesta conversa.
- Texto neste README **não** autoriza run.
- `up` / enroll / provas = **usuário** (ou Agent só com OK).

## O que este diretório monta (arquivos)

| Peça | Arquivo | Papel |
|------|---------|--------|
| Elasticsearch | `compose.yaml` | Storage + base Elastic Security |
| Kibana | idem | UI SOC (alertas / Security) — **só** `127.0.0.1` |
| Filebeat lab-next | `observe-lab-next/filebeat.yml` + serviço `filebeat-lab-next` | NDJSON do alvo → índice `lab-next-defense-*` |
| Filebeat ARTEX IE | `observe-artex-ie/filebeat.yml` + serviço `filebeat-artex-ie` | Access log JSON Caddy (`../data/ie-logs/caddy`) → índice `artex-ie-defense-*` |
| Detecção lab-next | `detection/lab-next-login-fail.md` | Regra 401 / `login_fail` (**PASS** na VM) |
| Detecção ARTEX IE | `detection/artex-ie-ingress.md` | Stub regra 401 ingress `:28787` (usuário cria no Security) |
| Scripts ARTEX IE defesa | `../ie-defense-up.sh` · `../ie-defense-check.sh` · `../ie-defense-debug.sh` | Subida (`--check`), prova 401 e diagnóstico Caddy/Filebeat/ES (**usuário**) |
| Elastic Agent | `elastic-agent/elastic-agent.example.yml` | Stub coleta host/Caddy/Docker — enroll = usuário |
| Bootstrap Kibana | `siem-bootstrap-kibana.sh` | Alinha senha `kibana_system` no ES + reinicia Kibana (**usuário**) |
| Secrets | `.env.example` | Copiar para `.env` (**usuário**); não commitar `.env` |

## Portas (host)

| Serviço | Bind |
|---------|------|
| Kibana SOC | `127.0.0.1:5602` (evita conflito com lab-next `:5601`) |
| Elasticsearch | `127.0.0.1:9201` (lab local; na VPS preferir **sem** publish + túnel) |

ARTEX UI continua em `:28787` / `:18787` — **não** misturar redes deste compose com `net-wan` do IE neste v1.

## Isolamento (v1)

- Rede `siem-internal` (`internal: true`) — comunicação interna ES ↔ Kibana ↔ Filebeat.
- Rede `siem-publish` (bridge **sem** `internal: true`) **só** em `kibana` e `elasticsearch` — necessária para o Docker materializar o publish `127.0.0.1:5602` / `:9201` no host (espelho de `net-publish` do IE, Passo 25b). `filebeat-lab-next` fica **só** em `siem-internal`.
- Publish só loopback (`127.0.0.1`). Na VPS, remover publish/`siem-publish` e usar túnel SSH.
- **Não** anexar `artex` / `egress` a estas redes no v1 (coleta via Agent no **host**, não via NIC compartilhada).
- Sizing: ES+Kibana pedem RAM; não esmagar ARTEX na mesma VM pequena sem dimensionar (plano Fase D).

## Relação com a matriz

| Política | Como o SIEM entra |
|----------|-------------------|
| Allow localhost→Caddy | Agent lê access log → regras 401/scan |
| Deny ports ARTEX na LAN | Alertar se aparecer bind inesperado (futuro) |
| Allow só egress→DeepSeek | Logs LiteLLM / host (futuro) |
| Lab-next login fail | Filebeat → `lab-next-defense-*` → alerta (stub) |

## Lab-next → SIEM (bind)

- Host path: `lab-next-sqlite/data/app-logs` (montado no SIEM como `/var/log/app:ro`).
- Ordem sugerida (**usuário**): (1) `ARTEX/siem` up, (2) `lab-next-sqlite` up gerando NDJSON, (3) `./defense-check.sh` no lab.
- Sem o diretório/bind, o Filebeat sobe mas não indexa eventos.

## Como subir depois (usuário; Agent NÃO roda)

Runbook completo: [`../../docs/analises/2026-12-17-subir-defesa-runbook.md`](../../docs/analises/2026-12-17-subir-defesa-runbook.md)

```bash
cd ARTEX/siem
cp -n .env.example .env   # definir ELASTIC_PASSWORD / KIBANA_SYSTEM_PASSWORD / KIBANA_ENCRYPTION_KEY
docker compose up -d
# No 1º bootstrap (se Kibana exibir "not ready yet" / 401 kibana_system):
chmod +x siem-bootstrap-kibana.sh
./siem-bootstrap-kibana.sh
# Kibana SOC: http://127.0.0.1:5602  (login: elastic + ELASTIC_PASSWORD)
# Depois: lab-next up + ./defense-check.sh
```

Evidência PASS na VM: [`../../docs/analises/2026-12-17-siem-bootstrap-pass.md`](../../docs/analises/2026-12-17-siem-bootstrap-pass.md).

VPS: firewall só SSH; Kibana **não** público — só túnel (plano Fase C).

## Estado

| Item | Status |
|------|--------|
| Compose + Filebeat lab-next + stubs | **No repo** |
| `docker compose up` / Agent enroll | **Não** pelo Agent |
| Regra Security UI | Stub MD; criar no Kibana = usuário |
| VPS | Adiado |
