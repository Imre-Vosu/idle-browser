import assert from 'node:assert/strict';
import { after, describe, test } from 'node:test';
import { config } from '../src/config.ts';
import { CLOSE } from '../src/protocol.ts';
import { BUDGET_PER_TICK, MAX_BUDGET } from '../src/zone.ts';
import { TestClient, sleep, start } from './helpers.ts';

type Server = Awaited<ReturnType<typeof start>>;

describe('multiplayer', { concurrency: true }, () => {
  // Each test gets its own server so they can run side by side.
  const servers: Server[] = [];
  const fresh = async (timings = {}) => {
    const server = await start({ timings });
    servers.push(server);
    return server;
  };
  after(() => Promise.all(servers.map((s) => s.close())));

  test('players see each other join, move, change helmet and leave', async () => {
    const { port } = await fresh();
    const a = new TestClient(port);
    const b = new TestClient(port);
    const first = await a.join({ name: 'Anna', helmet: 'viking' });
    const second = await b.join({ name: 'Ben' });
    assert.deepEqual(second.players.map((p) => p.name).sort(), ['Anna', 'Ben']);
    assert.equal(second.players.find((p) => p.id === first.id)?.helmet, 'viking');
    assert.equal((await a.next('joined')).p.name, 'Ben');

    await a.send({ t: 'move', s: 1, a: 64 });
    const { m } = await b.next('moves');
    assert.deepEqual(m, [[first.id, first.me.x, first.me.y + config.step_units, 0, 1]]);

    await a.send({ t: 'look', helmet: 'crown' });
    assert.deepEqual(await b.next('look'), { t: 'look', id: first.id, helmet: 'crown' });

    a.socket.close();
    assert.equal((await b.next('left')).id, first.id);
  });

  test('sending moves too fast does not make a player faster', async () => {
    const { port } = await fresh();
    const client = new TestClient(port);
    const { me } = await client.join();
    const seconds = 2;
    let seq = 0;
    const started = Date.now();
    // 55 a second against 20 for an honest client, but below the flood limit.
    // Counted from the clock, because timers fall behind on a busy machine.
    while (Date.now() - started < seconds * 1000) {
      while (seq < ((Date.now() - started) / 1000) * 55) await client.send({ t: 'move', s: ++seq, a: 192 });
      await sleep(20);
    }
    await sleep(200);
    const last = client.inbox.filter((m) => m.t === 'moves').at(-1)!.m[0]!;
    const steps = (me.y - last[2]) / config.step_units;
    const allowed = (seconds + 0.5) * config.tick_rate * BUDGET_PER_TICK + MAX_BUDGET;
    assert.ok(seq > allowed, `the test must try to cheat (sent ${seq}, allowed ${allowed})`);
    assert.ok(steps <= allowed, `moved ${steps} steps, allowed ${allowed}`);
    assert.ok(steps >= seconds * config.tick_rate * 0.8, `moved only ${steps} steps`);
  });

  test('disconnects bad messages, floods and outdated games', async () => {
    const { port } = await fresh();
    const bad = new TestClient(port);
    await bad.send('hello');
    assert.equal(await bad.closed, CLOSE.misbehaved);

    const flood = new TestClient(port);
    await flood.join();
    for (let i = 0; i < 400; i++) flood.socket.send('{"t":"ping","c":1}');
    assert.equal(await flood.closed, CLOSE.misbehaved);

    const old = new TestClient(port);
    await old.send({ t: 'join', v: 0, token: null, name: 'Old', helmet: 'retired' });
    assert.equal(await old.closed, CLOSE.outdated);
  });

  test('a full zone opens another copy of the map', async () => {
    const { port, game } = await fresh();
    const clients = Array.from({ length: config.zone_capacity + 1 }, () => new TestClient(port));
    const joined = await Promise.all(clients.map((c) => c.join()));
    assert.deepEqual(game.status, { players: config.zone_capacity + 1, zones: 2 });
    assert.equal(joined.filter((j) => j.players.length === 1).length, 2);
    for (const client of clients) client.socket.close();
    await Promise.all(clients.map((c) => c.closed));
    await sleep(100);
    assert.deepEqual(game.status, { players: 0, zones: 0 });
  });

  test('a hidden client stops getting updates and is caught up when it returns', async () => {
    const { port } = await fresh({ heartbeat: 500, sleepAfter: 600 });
    const hidden = new TestClient(port);
    const active = new TestClient(port);
    await hidden.join();
    const { id, me } = await active.join();
    await hidden.next('joined');
    const moving = setInterval(() => active.send({ t: 'ping', c: 0 }), 50);
    await sleep(1800); // Heartbeats also drop dead connections, so leave slack.
    hidden.inbox.length = 0;
    await active.send({ t: 'move', s: 1, a: 64 });
    await active.next('moves');
    await sleep(100);
    assert.deepEqual(hidden.inbox, []);

    await hidden.send({ t: 'ping', c: 7 });
    const sync = await hidden.next('sync');
    assert.equal(sync.players.find((p) => p.id === id)?.y, me.y + config.step_units);
    assert.equal((await hidden.next('pong')).c, 7);
    clearInterval(moving);
  });

  test('drops connections that never join or stop answering', async () => {
    const { port } = await fresh({ joinTimeout: 500, heartbeat: 500 });
    const silent = new TestClient(port);
    assert.equal(await silent.closed, 1006);
    const dead = new TestClient(port);
    await dead.join();
    dead.socket.pause();
    const watcher = new TestClient(port);
    await watcher.join();
    await watcher.next('left');
    dead.socket.terminate();
  });
});
