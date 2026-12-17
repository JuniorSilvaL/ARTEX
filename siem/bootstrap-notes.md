# Bootstrap SIEM (referência — usuário)

Agent **NÃO** executa estes passos. Só documentação.

Com `xpack.security.enabled=true`, o primeiro `up` exige alinhar senhas:

1. Copiar `.env.example` → `.env` e definir senhas fortes.
2. `docker compose up -d` (**usuário**).
3. Se Kibana não autenticar no ES: no container ES, resetar `kibana_system` para o valor de `KIBANA_SYSTEM_PASSWORD` (comando oficial `elasticsearch-reset-password` — **usuário**).
4. Abrir `http://127.0.0.1:5602` → login `elastic` / `ELASTIC_PASSWORD`.
5. Ativar/usar **Elastic Security** + **Fleet** conforme necessidade; enroll Agent no host (ver `elastic-agent/README.md`).

**Publish no host (`siem-publish`):** redes com `internal: true` não materializam `ports` no host (containers sobem healthy mas `docker compose ps` só mostra `5601/tcp` e `9200/tcp`). Por isso `kibana` e `elasticsearch` usam também a bridge `siem-publish` (espelho de `net-publish` no IE). `filebeat-lab-next` permanece só em `siem-internal`.

**VPS:** remover publish de `9201`/`5602` e `siem-publish` do compose (ou firewall drop); acessar só via SSH tunnel.

**Lab-next defesa:** o serviço `filebeat-lab-next` precisa do bind `../../lab-next-sqlite/data/app-logs`. Suba o lab (ou pelo menos crie o dir) para haver NDJSON; senão o Filebeat fica ocioso.

**RAM:** se a VM já roda IE + lab-next + SIEM, pode OOM — sizing no plano Fase D.
