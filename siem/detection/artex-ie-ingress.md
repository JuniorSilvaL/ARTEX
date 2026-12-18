# Detecção — ARTEX IE ingress (stub)

Agent **NÃO** cria a regra via API/UI. Usuário aplica no Kibana SOC (`http://127.0.0.1:5602`) quando o ARTEX IE + SIEM estiverem up.

Plano: [`../../../docs/planos/2026-12-17-artex-ie-defesa-via-siem.md`](../../../docs/planos/2026-12-17-artex-ie-defesa-via-siem.md)

## Sinal

Eventos NDJSON do ingress Caddy (`ARTEX/data/ie-logs/caddy/access.ndjson`) indexados em `artex-ie-defense-*` pelo `filebeat-artex-ie`, com sanitização de `Authorization`, `Cookie` e `?token=REDACTED`:

| Campo | Valor típico |
|-------|----------------|
| `artex.profile` | `ingress-egress` |
| `artex.component` | `ingress` |
| `artex.role` | `defense` |
| `http.response.status_code` (e `caddy.status`) | `401` / `403` / `404` / `500` |
| `http.request.method` (e `caddy.request.method`) | `GET` / `POST` |
| `url.path` (e `caddy.request.uri`) | `/api/stats`, `/api/auth/login`, … |
| `source.ip` (e `caddy.request.remote_ip`) | `172.28.67.1` / IP origem |

## Query de descoberta (KQL — Discover)

```text
artex.profile: "ingress-egress" and http.response.status_code: 401
```

*(Para incluir scans/erros 403/404: `artex.profile: "ingress-egress" and http.response.status_code: (401 or 403 or 404)`.)*

## Regra sugerida (Elastic Security — manual)

| Campo | Sugestão |
|-------|----------|
| Nome | `artex-ie-unauthorized-spike` |
| Tipo | `Threshold` |
| Index patterns | `artex-ie-defense-*` |
| Custom query (KQL) | `artex.profile: "ingress-egress" and http.response.status_code: 401` |
| Group by | `source.ip` *(campo ECS nativo)* |
| Threshold | `>= 5` |
| Schedule | `Runs every: 1m` / `Additional look-back time: 1m` |
| Severidade | `Medium` (lab) |
| Tags | `artex-ie`, `ingress`, `defense`, `auth` |

Passos na UI (referência): **Security → Rules → Detection rules (SIEM) → Create new rule** → **Threshold** → configurar campos acima → **Create & enable rule**. **Sem** execução pelo Agent.

## Prova

Ver [`../../ie-defense-check.sh`](../../ie-defense-check.sh) (usuário).
