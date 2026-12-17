import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as delay } from 'node:timers/promises';

const port = process.env.PORT || '5500';
const origin = `http://127.0.0.1:${port}`;
const server = spawn(process.execPath, ['server.mjs'], {
  env: { ...process.env, PORT: port },
  stdio: 'inherit',
});

function request(path, options) {
  return fetch(origin + path, { ...options, signal: AbortSignal.timeout(3000) });
}

try {
  for (let attempt = 0; attempt < 30; attempt++) {
    assert.equal(server.exitCode, null, 'HTTP server exited before it was ready');
    try {
      const response = await request('/', { method: 'HEAD' });
      if (response.ok) break;
      throw new Error(`Homepage returned ${response.status} during startup`);
    } catch (error) {
      if (attempt === 29) throw error;
      await delay(1000);
    }
  }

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
  if (server.exitCode === null && server.signalCode === null) {
    const exit = once(server, 'exit');
    server.kill();
    await exit;
  }
}
