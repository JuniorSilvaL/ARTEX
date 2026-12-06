# Egress (LiteLLM)

Container **único** com internet no perfil `docker-compose.ingress-egress.yml`.

| Item | Valor |
|------|--------|
| Ferramenta | LiteLLM (`ghcr.io/berriai/litellm:main-stable`) |
| Redes | `net-app` (internal) + `net-wan` (egress) |
| IP app | `172.28.66.2` |
| Porta interna | `4000` (sem publish no host) |
| Config | `litellm_config.yaml` |

ARTEX chama `http://egress:4000` com `LITELLM_MASTER_KEY`.  
`DEEPSEEK_API_KEY` existe **só** neste serviço.

Não executar `up` sem autorização explícita. Ver passo 18 no step-by-step.
