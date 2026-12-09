# syntax=docker/dockerfile:1
#
# Imagem de runtime (não compila dentro da imagem): só instala ferramentas
# comuns e coloca um **binário Linux único pré-compilado**.
# O binário é gerado pelo job de CI "binaries" via cross-compile (Go puro,
# sem QEMU) e fica no contexto de build em dist/<TARGETARCH>/artex.
# Assim, em build multi-arch, o arm64 só precisa emular a camada apt —
# não emula a compilação Next/Go, o que fica bem mais rápido.
#
# Para build manual local, prepare o binário antes:
#   cd web && npm run build:static && cd ..
#   cp -r web/out server/webui/dist
#   CGO_ENABLED=0 GOARCH=amd64 go build -tags embedui -o dist/amd64/artex ./cmd/artex
#   docker build -t artex:local .
# Base Python pinada por digest (índice multi-arch). Versão: 3.12.16-slim-bookworm.
# Digest consultado em 2026-12-05 via: docker buildx imagetools inspect python:3.12-slim-bookworm
# (só leitura do registry — sem build da nossa imagem).
FROM python:3.12-slim-bookworm@sha256:44cf1793efa7c7a476bb0f2cff81443f4a072c90c1cb127e2924933daa3e8c64
ARG TARGETARCH
# Ferramentas comuns: ripgrep / curl / vim, mais utilitários de recon (adicione/remova conforme precisar).
# xz-utils: necessário para extrair o tarball oficial do Node.
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates openssl ripgrep curl wget vim git jq unzip xz-utils \
      dnsutils iputils-ping netcat-openbsd inetutils-telnet whois nmap \
    && rm -rf /var/lib/apt/lists/*
# Node 22.23.5 (Maintenance LTS / security release 2026-11-11).
# Não usa NodeSource 20.x (EOL) nem o nodejs 18 do apt do bookworm.
# Digest pinado no Dockerfile (não confiar só no SHASUMS256.txt baixado no build).
# Fonte: https://nodejs.org/dist/v22.23.5/SHASUMS256.txt
ARG NODE_VERSION=22.23.5
ARG NODE_SHA256_AMD64=cdeb8670a0c81f51b4dc4ac61919f9b1ad917b304bf8221eb939570663d240f8
ARG NODE_SHA256_ARM64=2babb9eb5264860d540849f4b064a6fbdebcdc323657d9d382ce23d313fd5e09
RUN set -eux; \
    case "${TARGETARCH:-amd64}" in \
      amd64) NODE_ARCH=x64; want="$NODE_SHA256_AMD64" ;; \
      arm64) NODE_ARCH=arm64; want="$NODE_SHA256_ARM64" ;; \
      *) echo "arquitetura não suportada: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    base="https://nodejs.org/dist/v${NODE_VERSION}"; \
    asset="node-v${NODE_VERSION}-linux-${NODE_ARCH}.tar.xz"; \
    curl -fsSL "$base/$asset" -o "/tmp/$asset"; \
    got="$(sha256sum "/tmp/$asset" | cut -d' ' -f1)"; \
    if [ "$want" != "$got" ]; then echo "checksum mismatch for $asset: want $want got $got" >&2; exit 1; fi; \
    tar -xJf "/tmp/$asset" -C /usr/local --strip-components=1 --no-same-owner; \
    rm -f "/tmp/$asset"; \
    node --version; npm --version
# Pré-instala Playwright MCP e CLI (global), para não baixar via npx em runtime.
# Versões pinadas (Chromium 159.0.8154.6 / rev 1255) — corrigem CVE-2026-125350;
# não usar @latest. Integrity SRI (sha512) do registry.npmjs.org em 2026-12-05.
# CFT linux64 zip SHA (Passo 24 digests-inspect --chromium; 2026-12-08):
#   CFT_ZIP_SHA256=370601106c1b5619aae5f06f7a3fdc60836486135934779461e2a208d777f596
#   URL: https://storage.googleapis.com/chrome-for-testing-public/159.0.8154.6/linux64/chrome-linux64.zip
ARG PLAYWRIGHT_MCP_VERSION=0.0.86
ARG PLAYWRIGHT_CLI_VERSION=0.1.25
ARG PLAYWRIGHT_VERSION=1.65.1
ARG PLAYWRIGHT_MCP_INTEGRITY=sha512-4SL9OSINmik3+EObCYJIxH8BkhcqqGU6CM8XIgztW015iBVR9WR6Q0xF180Ery+xuEVyyK5r6nC2bOg3zjgCoA==
ARG PLAYWRIGHT_CLI_INTEGRITY=sha512-v1qjq3/ssK2lf9z/+Cu0gHGXm2uDgAQwq5fWPCBM1SxkJqcB0FOyvbbsTrpPn4j4WJey8bLTYT4tEB8o4FbwBw==
ARG PLAYWRIGHT_INTEGRITY=sha512-vJ1FuoOrNwOKHUIVEvSt3jT1L+wjjDpwhwIstKtfvTh8XIG4FG4bIFuvNdMxi81LGfAhUgUZleVFaOLY4RIUUw==
# P4 / Passo 23: path fixo legível por uid 10001 (Compose), não /root/.cache/ms-playwright
ENV PLAYWRIGHT_BROWSERS_PATH=/ms-playwright
RUN set -eux; \
    verify_npm_tgz() { \
      url="$1"; dest="$2"; want="$3"; \
      curl -fsSL "$url" -o "$dest"; \
      algo="${want%%-*}"; b64="${want#*-}"; \
      got="$(openssl dgst "-$algo" -binary "$dest" | openssl base64 -A)"; \
      if [ "$b64" != "$got" ]; then echo "integrity mismatch for $dest: want $want got ${algo}-${got}" >&2; exit 1; fi; \
    }; \
    mkdir -p /tmp/pw; \
    verify_npm_tgz \
      "https://registry.npmjs.org/@playwright/mcp/-/mcp-${PLAYWRIGHT_MCP_VERSION}.tgz" \
      /tmp/pw/mcp.tgz "$PLAYWRIGHT_MCP_INTEGRITY"; \
    verify_npm_tgz \
      "https://registry.npmjs.org/@playwright/cli/-/cli-${PLAYWRIGHT_CLI_VERSION}.tgz" \
      /tmp/pw/cli.tgz "$PLAYWRIGHT_CLI_INTEGRITY"; \
    verify_npm_tgz \
      "https://registry.npmjs.org/playwright/-/playwright-${PLAYWRIGHT_VERSION}.tgz" \
      /tmp/pw/playwright.tgz "$PLAYWRIGHT_INTEGRITY"; \
    npm install -g /tmp/pw/mcp.tgz /tmp/pw/cli.tgz /tmp/pw/playwright.tgz; \
    rm -rf /tmp/pw; \
    playwright-cli --help; \
    playwright install --with-deps chromium; \
    "$(npm root -g)/@playwright/mcp/node_modules/.bin/playwright-core" install chromium; \
    rm -rf /var/lib/apt/lists/*
# Browsers em PLAYWRIGHT_BROWSERS_PATH legíveis pelo user 10001 do Compose
RUN chmod -R a+rX /ms-playwright
WORKDIR /app
# Binário pré-compilado da arquitetura correspondente (dist/amd64/artex ou dist/arm64/artex)
COPY dist/${TARGETARCH}/artex /app/artex
# Script de supervisão: se o processo sair, decide pelo código de saída se reinicia;
# a atualização "one-click" da UI depende dele para trocar o binário.
# Também encaminha SIGTERM ao artex — docker stop só sinaliza o PID 1;
# sem o forward, o artex não recebe o sinal, não faz shutdown gracioso e é morto com SIGKILL após ~10s.
COPY start.sh /app/start.sh
RUN chmod +x /app/artex /app/start.sh
COPY skills/ /app/skills/
# Usuário não-root 10001 (compose usa user: "10001:10001"). Entrada em passwd
# evita falhas de programas que resolvem uid; vale após o próximo build da imagem.
RUN groupadd --gid 10001 artex \
    && useradd --uid 10001 --gid 10001 --no-create-home \
       --home-dir /app/data --shell /usr/sbin/nologin artex \
    && mkdir -p /app/data /app/secrets \
    && chown -R 10001:10001 /app
# data/ = SQLite / workspace; secrets/ = jwt.key (Compose: ARTEX_JWT_DIR=/app/secrets)
VOLUME ["/app/data", "/app/secrets"]
EXPOSE 8787 8788
# USER efetivo no Compose: 10001:10001 (não fixar USER aqui para o entrypoint
# continuar alinhado ao override do compose).
ENTRYPOINT ["/app/start.sh"]
CMD ["-addr", ":8787", "-proxy", ":8788"]
