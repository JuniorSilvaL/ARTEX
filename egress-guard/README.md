# Egress-guard (ARTEX IE) — Passo 30 monitor

Allowlist de **saída** observada no host (nft `DOCKER-USER`), opt-in via overlay compose.  
Plano: [`../../docs/planos/2026-12-19-passo-30-firewall-monitor.md`](../../docs/planos/2026-12-19-passo-30-firewall-monitor.md)  
Runbook: [`../../docs/analises/2026-12-19-passo-30-runbook.md`](../../docs/analises/2026-12-19-passo-30-runbook.md)  
Base FW0–FW7: [`../../docs/planos/2026-12-17-artex-firewall.md`](../../docs/planos/2026-12-17-artex-firewall.md)

## Regra Agent

- Agent pode **criar/editar** estes arquivos quando o chat pedir.
- Agent **NUNCA EXECUTA** `docker compose`, `nft`, este script, nem `up` — sem OK explícito **no chat**.
- `up` / `enforce` = **usuário**.

## Escopo

| Perfil | Usar? |
|--------|--------|
| Ingress+Egress + I8 (`docker-compose.ingress-egress.yml` + `docker-compose.ie-target-lab.yml`) | **Sim** — combinação do Passo 30 |
| Lab-isolated | **Não** (app sem egress) |

**Trade-off:** `network_mode: host` + `NET_ADMIN` / `NET_RAW` = privilégio alto no host.

## Modos (`EGRESS_MODE`)

| Modo | Comportamento |
|------|----------------|
| `monitor` | **Default.** Insere regras `nft` `counter log prefix "artex-eg: "` em `DOCKER-USER`, comment `artex-egress-guard`. O script passa prefixo/comment **já entre aspas da sintaxe nft** (`nft_quote`). **Não dropa.** |
| `enforce` | Stub. Não adiciona drop. Não usar neste passo. |
| `off` | Remove somente regras com comment `artex-egress-guard`. |

## Arquivos

| Path | Papel |
|------|--------|
| `allowlist.txt.example` | Destinos permitidos (copiar → `allowlist.txt`) |
| `deny-ips.txt.example` | Blacklist futura (FW6); monitor não dropa |
| `config.env.example` | `EGRESS_MODE=monitor` |
| `egress-guard.sh` | Aplica LOG / remove comment / status |
| `../docker-compose.egress-guard.yml` | Overlay opt-in |
| `../ie-firewall-up.sh` | Sobe IE + I8 + guard |
| `../artex-firewall-check.sh` | FW7 |

`allowlist.txt`, `deny-ips.txt` e `config.env` ficam fora do git (`.gitignore`).

## Como usar (usuário; Agent NÃO roda)

```bash
cd ~/Documentos/ARTEX
chmod +x ie-firewall-up.sh artex-firewall-check.sh egress-guard/egress-guard.sh
./ie-target-lab-check.sh
EGRESS_MODE=monitor ./ie-firewall-up.sh
./artex-firewall-check.sh --i8
sudo nft list chain ip filter DOCKER-USER
```

Equivalente compose:

```bash
docker compose \
  -f docker-compose.ingress-egress.yml \
  -f docker-compose.ie-target-lab.yml \
  -f docker-compose.egress-guard.yml \
  up -d
```

## Redes IE

- Saída WAN: serviço `egress` (LiteLLM) em `net-wan` + `net-app`.
- Guard opera no **host** (`DOCKER-USER`), não dentro do container LiteLLM.
- `artex` continua sem WAN e alcança `next-target` pela `lab-target-net`.

## Estado

**PASS na VM (2026-12-19):** monitor LOG em `DOCKER-USER` após `nft_quote`. Evidência: [`../../docs/analises/2026-12-19-passo-30-monitor-pass.md`](../../docs/analises/2026-12-19-passo-30-monitor-pass.md). Agent **não** aplicou. Não passar a `enforce` neste passo.
