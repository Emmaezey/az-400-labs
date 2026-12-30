// No external dependencies, so the build needs no npm install.
const http = require('node:http');

function handler(req, res) {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({ status: 'ok' }));
  }
  res.writeHead(200, { 'Content-Type': 'text/html' });
  res.end(`<h1>Project 6: bug-count gate demo</h1>
<p>Build: ${process.env.BUILD_ID || 'local'}</p>
<p>If you can read this in Azure, the pipeline found 0 active bugs.</p>`);
}

function createServer() {
  return http.createServer(handler);
}

module.exports = { createServer };
