# Detecção — lab-next login fail (stub)

Agent **NÃO** cria a regra via API/UI. Usuário aplica no Kibana SOC (`http://127.0.0.1:5602`) quando o SIEM estiver up.

Plano: [`../../../docs/planos/2026-12-17-lab-next-defesa-via-siem.md`](../../../docs/planos/2026-12-17-lab-next-defesa-via-siem.md)

## Sinal

Eventos NDJSON do alvo indexados em `lab-next-defense-*` pelo `filebeat-lab-next`, com:

| Campo | Valor típico |
|-------|----------------|
| `lab.name` | `lab-next-sqlite` |
| `lab.role` | `defense` |
| `event` | `login_fail` |
| `status` | `401` |
| `route` | `/api/login` |

## Query de descoberta (KQL / Lucene — ajustar na UI)

```text
lab.name: "lab-next-sqlite" and (event: "login_fail" or status: 401)
```

## Regra sugerida (Elastic Security — manual)

| Campo | Sugestão |
|-------|----------|
| Nome | `lab-next-login-fail-spike` |
| Tipo | Custom query / Threshold |
| Índice | `lab-next-defense-*` |
| Condição | ≥ N hits de `login_fail` ou `status:401` em M minutos (ex.: 5 em 5m) |
| Severidade | low / medium (lab) |
| Tags | `lab-next`, `defense`, `auth` |

Passos na UI (referência): **Security → Rules → Create rule → Custom query** → colar query → threshold → save. **Sem** execução pelo Agent.

## Prova

Ver [`../../../lab-next-sqlite/defense-check.sh`](../../../lab-next-sqlite/defense-check.sh) (usuário).
