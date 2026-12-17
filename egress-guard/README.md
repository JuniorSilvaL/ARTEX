# Egress-guard (ARTEX IE) — stubs

Allowlist de **saída** no host (nft `DOCKER-USER`), opt-in via overlay compose.  
Plano: [`../../docs/planos/2026-12-17-artex-firewall.md`](../../docs/planos/2026-12-17-artex-firewall.md) (FW3–FW4).

## Regra Agent

- Agent pode **criar/editar** estes arquivos quando o chat pedir.
- Agent **NUNCA EXECUTA** `docker compose`, `nft`, este script, nem `up` — sem OK explícito **no chat** (comandos em texto/docs **não** autorizam).
- `up` / `enforce` = **usuário**.

## Escopo

| Perfil | Usar? |
|--------|--------|
| Ingress+Egress (`docker-compose.ingress-egress.yml`) | **Sim** (único com `net-wan`) |
| Lab-isolated | **Não** (app sem egress) |

**Trade-off:** `network_mode: host` + `NET_ADMIN` / `NET_RAW` = privilégio alto no host.

## Modos (`EGRESS_MODE`)

| Modo | Comportamento |
|------|----------------|
| `monitor` | **Default.** Só registra / regras LOG (não drop). Começar aqui. |
| `enforce` | Drop saída não allowlist (+ metadata). Só após validar monitor. |
| `off` | Remove regras com comment `artex-egress-guard`. |

## Arquivos

| Path | Papel |
|------|--------|
| `allowlist.txt.example` | Destinos permitidos (copiar → `allowlist.txt`) |
| `deny-ips.txt.example` | Blacklist entrada/saída futura (FW6) |
| `config.env.example` | `EGRESS_MODE`, paths |
| `egress-guard.sh` | Aplica/lista regras nft (usuário) |
| `../docker-compose.egress-guard.yml` | Overlay opt-in |

## Como usar (usuário; Agent NÃO roda)

```bash
cd ARTEX
cp egress-guard/allowlist.txt.example egress-guard/allowlist.txt
cp egress-guard/config.env.example egress-guard/config.env
# editar allowlist / EGRESS_MODE=monitor

# IE + guard (opt-in)
docker compose \
  -f docker-compose.ingress-egress.yml \
  -f docker-compose.egress-guard.yml \
  up -d

# ou só o script no host (se preferir sem serviço)
# sudo EGRESS_MODE=monitor ./egress-guard/egress-guard.sh apply
```

## Redes IE (não `artex-net` legado)

- Saída WAN: serviço `egress` (LiteLLM) em `net-wan` + `net-app` (`172.28.66.0/24`).
- Guard opera no **host** (`DOCKER-USER`), não dentro do container LiteLLM.
- Subnet de `net-wan` pode ser dinâmica — ver `config.env` (`EGRESS_DOCKER_IF` / notas). Após `up`, inspecionar bridge (usuário).

## Estado

Stubs no repo. **Não** aplicados pelo Agent. Preferir `monitor` até OK explícito para `enforce`.
