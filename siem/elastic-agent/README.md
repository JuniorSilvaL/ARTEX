# Elastic Agent (stub) — coleta para Elastic Security

Agent **NUNCA** instala/enroll o Elastic Agent sem OK no chat.

## Papel

No diagrama de defesa: Ubuntu/VPS + Caddy + Docker ARTEX → **Elastic Agent** → Elastic Security → Kibana SOC.

Este diretório só tem **exemplo** de config. Enroll real = **usuário** (Fleet no Kibana `:5602` ou instalação standalone).

## Ordem sugerida (usuário)

1. Subir `../compose.yaml` (ES + Kibana) e acessar `http://127.0.0.1:5602`.
2. No Kibana: **Fleet** → criar policy com integrações desejadas (ex.: Custom Logs para Caddy, Docker, System).
3. Instalar Elastic Agent no **host** (ou VPS) com o token da policy — **não** colocar o Agent na rede `net-wan` do ARTEX sem desenho.
4. Fontes alinhadas à matriz:
   - access log Caddy (ingress / lab-proxy)
   - logs containers IE (`ie-logs` como referência de caminhos)
   - system/auth (especialmente VPS)

## Arquivo

- `elastic-agent.example.yml` — placeholder standalone; ajustar outputs para `https`/`http://127.0.0.1:9201` conforme bootstrap.

## Não fazer

- Abrir Kibana/ES em `0.0.0.0` na VPS.
- Misturar com Filebeat do `lab-next-sqlite`.
- Agent executar `elastic-agent install` por conta própria.
