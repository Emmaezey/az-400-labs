# This is the "existing Dockerfile" from the exam scenario.
# The pipeline does not generate it; it just points Docker@2 at it.
FROM node:22-alpine

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} \
    NODE_ENV=production \
    PORT=8080

WORKDIR /app
COPY package.json ./
COPY server.js ./

# Run as the non-root user that ships with the node image
USER node
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://localhost:8080/healthz || exit 1

CMD ["node", "server.js"]
