# LUTANGAI v1.0.0 combined Flutter Web + /ws Multiplayer Relay image.
# Build Flutter Web first on the host:
#   flutter build web --release
# Then build the image from the lutangai_flutter root:
#   docker build -f deploy/Dockerfile -t lutangai:1.0.0 .

FROM node:22-alpine

WORKDIR /app/server
COPY server/package.json server/package-lock.json* ./
RUN npm ci --omit=dev && npm cache clean --force

COPY server/index.mjs server/rooms.mjs ./
COPY build/web /app/build/web

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=9000
ENV WS_PATH=/ws
ENV WEB_DIR=/app/build/web
ENV PROXIED=true
ENV LOG_FORMAT=json

RUN addgroup -S lutangai && adduser -S lutangai -G lutangai
USER lutangai

EXPOSE 9000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:9000/health | grep -q '"ok":true' || exit 1

CMD ["node", "index.mjs", "--proxied"]
