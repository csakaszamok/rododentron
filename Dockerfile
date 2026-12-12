FROM node:22-alpine

# Az alap image Alpine-csomagjainak biztonsági javításai (openssl, busybox, zlib…) minden buildnél
RUN apk upgrade --no-cache

WORKDIR /app

COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund && npm cache clean --force

COPY server.ts mcp.ts mcp-core.ts ecosystem.config.cjs ./

EXPOSE 3000 3001 6274 6277

CMD ["node_modules/.bin/pm2-runtime", "ecosystem.config.cjs"]
