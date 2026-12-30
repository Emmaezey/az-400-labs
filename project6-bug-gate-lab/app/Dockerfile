# Optional: run the app locally in a container (docker build -t bug-gate-demo . && docker run -p 8080:8080 bug-gate-demo)
FROM node:20-alpine
WORKDIR /app
COPY package.json ./
COPY src ./src
ENV PORT=8080
EXPOSE 8080
USER node
CMD ["node", "src/server.js"]
