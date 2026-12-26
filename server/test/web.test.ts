import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { startServer } from '../src/server.ts';
import { testMaps } from './helpers.ts';

const folder = mkdtempSync(join(tmpdir(), 'browser-idle-web-'));
after(() => rmSync(folder, { recursive: true, force: true }));

test('serves the web build and nothing outside it', async () => {
  const webRoot = join(folder, 'web');
  mkdirSync(webRoot);
  writeFileSync(join(webRoot, 'index.html'), '<h1>game</h1>');
  writeFileSync(join(webRoot, 'index.wasm'), 'engine');
  writeFileSync(join(folder, 'secret.txt'), 'secret');
  const server = await startServer({ port: 0, dbPath: ':memory:', webRoot, maps: testMaps });
  const base = `http://localhost:${server.port}`;

  const page = await fetch(base);
  assert.equal(await page.text(), '<h1>game</h1>');
  assert.equal(page.headers.get('content-encoding'), 'gzip');
  const wasm = await fetch(`${base}/index.wasm`);
  assert.equal(wasm.headers.get('content-type'), 'application/wasm');
  await wasm.text();
  const cached = await fetch(base, { headers: { 'if-none-match': page.headers.get('etag')! } });
  assert.equal(cached.status, 304);
  assert.deepEqual(await (await fetch(`${base}/health`)).json(), { players: 0, zones: 0 });

  // fetch tidies "..", so send these paths raw.
  for (const path of ['/../secret.txt', '/..%2fsecret.txt', '/..%5csecret.txt', '/%00', '/%', '/missing']) {
    const status = await new Promise((resolve, reject) => {
      request({ port: server.port, path }, (r) => (r.resume(), resolve(r.statusCode))).on('error', reject).end();
    });
    assert.equal(status, 404, path);
  }
  await server.close();
});
