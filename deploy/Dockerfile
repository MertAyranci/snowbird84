# One container: Caddy serves the game and proxies the API and socket to Nakama.
FROM node:22-slim AS build
WORKDIR /src
COPY server/package*.json server/
RUN cd server && npm ci
COPY shared shared
COPY server server
COPY deploy deploy
RUN cd server && npm run check && node build.mjs && node ../deploy/unpack.mjs ../deploy/web /web

FROM caddy:2 AS caddy

FROM heroiclabs/nakama:3.43.1
COPY --from=caddy /usr/bin/caddy /usr/local/bin/caddy
COPY --from=build /src/server/build /game/modules
COPY --from=build /web /srv
COPY deploy/Caddyfile deploy/start.sh /game/
ENTRYPOINT ["/bin/sh", "/game/start.sh"]
