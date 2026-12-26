import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { after, test } from 'node:test';
import { config } from '../src/config.ts';
import { CLOSE } from '../src/protocol.ts';
import { TestClient, sleep, start } from './helpers.ts';

const folder = mkdtempSync(join(tmpdir(), 'browser-idle-'));
after(() => rmSync(folder, { recursive: true, force: true }));

test('position and account survive a server restart', async () => {
  const dbPath = join(folder, 'restart.db');
  const before = await start({ dbPath });
  const client = new TestClient(before.port);
  const { id, token, me } = await client.join({ name: 'Anna' });
  assert.ok(token);
  for (let s = 1; s <= 5; s++) await client.send({ t: 'move', s, a: 64 });
  await client.next('moves', (m) => m.m[0]![4] === 5);
  await before.close(); // Still connected, so this also covers saving on shutdown.
  assert.equal(await client.closed, CLOSE.shutdown);

  const file = new DatabaseSync(dbPath);
  const row = file.prepare('SELECT token_hash, last_seen_at FROM players').get() as Record<string, unknown>;
  file.close();
  assert.notEqual(row.token_hash, token);
  assert.ok(Date.now() - Number(row.last_seen_at) < 5000);

  const restarted = await start({ dbPath });
  const again = await new TestClient(restarted.port).join({ token, name: 'Anna B', helmet: 'knight' });
  await restarted.close();
  assert.equal(again.id, id);
  assert.equal(again.token, undefined);
  assert.deepEqual(again.me, { ...me, name: 'Anna B', helmet: 'knight', y: me.y + 5 * config.step_units });
});

test('signing in twice hands the account over', async () => {
  const server = await start();
  const first = new TestClient(server.port);
  const { id, token, me } = await first.join();
  await first.send({ t: 'move', s: 1, a: 128 });
  await first.next('moves');

  const second = new TestClient(server.port);
  const joined = await second.join({ token });
  assert.equal(await first.closed, CLOSE.replaced);
  assert.equal(joined.id, id);
  assert.equal(joined.me.x, me.x - config.step_units);
  await sleep(50); // The old socket closing must not remove the new session.
  assert.deepEqual(server.game.status, { players: 1, zones: 1 });
  await second.send({ t: 'move', s: 1, a: 0 });
  assert.equal((await second.next('moves')).m[0]![1], me.x);
  await server.close();
});

test('players without a name get a guest name and keep it', async () => {
  const server = await start();
  const first = await new TestClient(server.port).join({ name: '' });
  assert.match(first.me.name, /^Guest\d{4}$/);
  const again = await new TestClient(server.port).join({ name: ' ', token: first.token });
  assert.equal(again.me.name, first.me.name);
  await server.close();
});

test('an unknown token is refused rather than silently replaced', async () => {
  const server = await start();
  const client = new TestClient(server.port);
  await client.send({ t: 'join', v: config.protocol, token: 'made-up', name: 'X', helmet: 'none' });
  assert.equal(await client.closed, CLOSE.unknownToken);
  await server.close();
});
