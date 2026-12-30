const test = require('node:test');
const assert = require('node:assert');
const { createServer } = require('../src/app');

test('/health returns ok', async () => {
  const server = createServer().listen(0);
  const { port } = server.address();
  const res = await fetch(`http://localhost:${port}/health`);
  assert.strictEqual(res.status, 200);
  assert.deepStrictEqual(await res.json(), { status: 'ok' });
  server.close();
});

test('home page renders', async () => {
  const server = createServer().listen(0);
  const { port } = server.address();
  const body = await (await fetch(`http://localhost:${port}/`)).text();
  assert.match(body, /bug-count gate demo/);
  server.close();
});
