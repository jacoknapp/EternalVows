import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { createInterface } from 'node:readline';

const server = spawn(process.execPath, ['server.mjs'], {
  env: { ...process.env, PORT: '0' },
  stdio: ['ignore', 'pipe', 'inherit'],
});
server.stdout.pipe(process.stdout, { end: false });
const output = createInterface({ input: server.stdout });

let startupTimeout;
const listeningPort = new Promise((resolve, reject) => {
  startupTimeout = setTimeout(() => reject(new Error('HTTP server did not start in 90 seconds')), 90_000);
  server.once('error', reject);
  output.once('close', () => reject(new Error('HTTP server exited before it was ready')));
  output.on('line', (line) => {
    const address = line.match(/Wedding site running at http:\/\/localhost:(\d+)$/);
    if (address) resolve(Number(address[1]));
  });
});

try {
  const port = await listeningPort;
  clearTimeout(startupTimeout);
  const origin = `http://127.0.0.1:${port}`;
  const request = (path) => fetch(origin + path, { signal: AbortSignal.timeout(15_000) });

  const homepage = await request('/');
  assert.equal(homepage.status, 200);
  assert.match(await homepage.text(), /<html/i);

  const configuration = await request('/config/config.json');
  assert.equal(configuration.status, 200);
  const settings = await configuration.json();
  assert.ok(settings && typeof settings === 'object' && !Array.isArray(settings));

  const photos = await request('/api/photos');
  assert.equal(photos.status, 200);
  assert.ok(Array.isArray((await photos.json()).files));

  const favicon = await request('/favicon.ico');
  assert.equal(favicon.status, 200);
  assert.ok((await favicon.arrayBuffer()).byteLength > 0);

  for (const path of ['/server.mjs', '/package.json', '/package-lock.json', '/node_modules/express/package.json']) {
    const response = await request(path);
    assert.equal(response.status, 404, path);
    await response.body?.cancel();
  }

  assert.equal(server.exitCode, null, 'HTTP server exited during testing');
  console.log(`HTTP smoke tests passed with Node ${process.version}`);
} finally {
  clearTimeout(startupTimeout);
  output.close();
  if (server.exitCode === null && server.signalCode === null) {
    const exit = once(server, 'exit');
    server.kill();
    await exit;
  }
}
