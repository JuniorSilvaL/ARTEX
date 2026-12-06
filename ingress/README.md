# Ingress (Caddy)

Única **entrada** do perfil `docker-compose.ingress-egress.yml` a partir do host.

| Item | Valor |
|------|--------|
| Ferramenta | Caddy 2 (`caddy:2-alpine`) |
| Rede | `net-front` `172.28.67.0/24` `internal: true` |
| IP | `172.28.67.2` |
| Host | `127.0.0.1:28787` → container `:80` → `artex:8787` |
| Config | `Caddyfile` |

ARTEX **não** tem `ports:` neste perfil.  
Não executar `up` sem autorização. Ver passo 18 no step-by-step.
