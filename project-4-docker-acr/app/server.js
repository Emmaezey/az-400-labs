// Minimal web app for the Project 4 lab. No npm dependencies, so the image builds fast.
const http = require("http");

const port = process.env.PORT || 8080;
const version = process.env.APP_VERSION || "dev";

const server = http.createServer((req, res) => {
  if (req.url === "/healthz") {
    res.writeHead(200, { "Content-Type": "text/plain" });
    return res.end("ok");
  }
  res.writeHead(200, { "Content-Type": "application/json" });
  res.end(JSON.stringify({
    message: "Hello from Project 4: Docker image built by a pipeline and pushed to ACR",
    version,
    host: require("os").hostname()
  }));
});

server.listen(port, () => console.log(`listening on ${port}, version ${version}`));
