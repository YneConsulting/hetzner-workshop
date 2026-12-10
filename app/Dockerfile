# --- Stage 1: test the code and record when it was built ---
FROM node:24-alpine AS build
WORKDIR /app
COPY package.json ./
COPY src ./src
COPY test ./test
RUN node --test
RUN date -u +"%Y-%m-%d %H:%M:%S UTC" > build-time.txt

# --- Stage 2: the image that runs on the server (no tests) ---
FROM node:24-alpine
WORKDIR /app
COPY --from=build /app/package.json /app/build-time.txt ./
COPY --from=build /app/src ./src

# Coolify passes the commit SHA as a build argument
ARG SOURCE_COMMIT=unknown
ENV SOURCE_COMMIT=$SOURCE_COMMIT \
    NODE_ENV=production \
    PORT=3000

# Run as the unprivileged "node" user that ships with the image
USER node
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=3s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1
# Node 24 runs TypeScript directly by stripping the types, so there is no compile step
CMD ["node", "src/server.ts"]
