# LLM Gateway (legado — passo 17)

**Superseded** pelo perfil **Ingress + Egress** (passo 18):

- Compose: [`../docker-compose.ingress-egress.yml`](../docker-compose.ingress-egress.yml)
- Egress (LiteLLM): [`../egress/`](../egress/)
- Ingress (Caddy): [`../ingress/`](../ingress/)

`docker-compose.llm-gw.yml` agora faz `include` do compose segregado.

Config antiga `litellm_config.yaml` nesta pasta pode ser ignorada; a canônica é `egress/litellm_config.yaml`.
