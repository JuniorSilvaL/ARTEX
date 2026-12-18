# Bootstrap SIEM (referência — usuário)

Agent **NÃO** executa estes passos. Só documentação.

Com `xpack.security.enabled=true`, o primeiro `up` exige alinhar senhas:

1. Copiar `.env.example` → `.env` e definir senhas fortes (`ELASTIC_PASSWORD`, `KIBANA_SYSTEM_PASSWORD`, `KIBANA_ENCRYPTION_KEY` ≥ 32 chars).
2. `docker compose up -d` (**usuário**) e conferir `127.0.0.1:9201->9200/tcp` e `127.0.0.1:5602->5601/tcp` no `docker compose ps`.
3. Se Kibana mostrar `Kibana server is not ready yet.` (`unable to authenticate user [kibana_system]`): rodar o script de bootstrap (**usuário**):
   ```bash
   chmod +x siem-bootstrap-kibana.sh   # uma vez
   ./siem-bootstrap-kibana.sh
   ```
   *(Lê as senhas do `.env` sem `source`, chama `POST /_security/user/kibana_system/_password` no ES `:9201` e reinicia o Kibana.)*
4. Aguardar ~30–60s e abrir `http://127.0.0.1:5602` → login `elastic` / `ELASTIC_PASSWORD`.
5. Ativar/usar **Elastic Security** + **Fleet** conforme necessidade; enroll Agent no host (ver `elastic-agent/README.md`).

Evidência PASS (VM, 2026-12-17): [`../../docs/analises/2026-12-17-siem-bootstrap-pass.md`](../../docs/analises/2026-12-17-siem-bootstrap-pass.md).

**Publish no host (`siem-publish`):** redes com `internal: true` não materializam `ports` no host (containers sobem healthy mas `docker compose ps` só mostra `5601/tcp` e `9200/tcp`). Por isso `kibana` e `elasticsearch` usam também a bridge `siem-publish` (espelho de `net-publish` no IE). `filebeat-lab-next` permanece só em `siem-internal`.

**VPS:** remover publish de `9201`/`5602` e `siem-publish` do compose (ou firewall drop); acessar só via SSH tunnel.

**Lab-next defesa:** o serviço `filebeat-lab-next` precisa do bind `../../lab-next-sqlite/data/app-logs`. Suba o lab (ou pelo menos crie o dir) para haver NDJSON; senão o Filebeat fica ocioso.

**RAM:** se a VM já roda IE + lab-next + SIEM, pode OOM — sizing no plano Fase D.
