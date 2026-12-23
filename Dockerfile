FROM node:24-bookworm-slim AS deps
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential carton ca-certificates libperl-dev
COPY cpanfile cpanfile.snapshot ./
RUN carton install --deployment && test -x local/bin/plackup
COPY package.json package-lock.json ./
RUN PUPPETEER_SKIP_DOWNLOAD=true npm ci --omit=dev --no-audit --no-fund

FROM node:24-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium chromium-sandbox fonts-liberation perl coreutils \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV PERL5LIB=/app/local/lib/perl5 \
    PATH="/app/local/bin:/app/node_modules/.bin:${PATH}" \
    PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium
COPY --from=deps /app/local ./local
COPY --from=deps /app/node_modules ./node_modules
COPY app.psgi ./
COPY lib ./lib
COPY t ./t
USER node
EXPOSE 5000
CMD ["plackup","-E","deployment","-p","5000","app.psgi"]
