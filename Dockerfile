FROM node:22-bookworm-slim
ENV PUPPETEER_SKIP_DOWNLOAD=true PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium
RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium chromium-sandbox fonts-liberation libplack-perl coreutils \
    && rm -rf /var/lib/apt/lists/* \
    && npm install -g @mermaid-js/mermaid-cli@11.12.0 && npm cache clean --force
WORKDIR /app
COPY app.psgi ./
COPY lib ./lib
COPY t ./t
USER node
EXPOSE 5000
CMD ["plackup","-E","deployment","-p","5000","app.psgi"]
