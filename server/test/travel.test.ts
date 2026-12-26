import assert from 'node:assert/strict';
import { test } from 'node:test';
import { config } from '../src/config.ts';
import { TestClient, sleep, start } from './helpers.ts';

const DOWN = 64;
const UP = 192;
const units = (px: number) => px * config.units_per_pixel;

/** Walks until the server says we are on another map. */
async function walkThrough(client: TestClient, angle: number) {
  let s = 0;
  const walking = setInterval(() => client.send({ t: 'move', s: ++s, a: angle }), 1000 / config.tick_rate);
  const map = await client.next('map').finally(() => clearInterval(walking));
  return { ...map, sent: s };
}

test('walking into a doorway moves a player to the other map and back', async () => {
  const server = await start();
  const stays = new TestClient(server.port);
  const goes = new TestClient(server.port);
  await stays.join({ name: 'Stays' });
  const { id, token, me } = await goes.join({ name: 'Goes' });

  const cellar = await walkThrough(goes, DOWN);
  assert.equal(cellar.map, 'cellar');
  assert.deepEqual(cellar.players, [{ ...me, x: units(100), y: units(40) }]);
  assert.equal((await stays.next('left')).id, id);
  assert.deepEqual(server.game.status, { players: 2, zones: 2 });

  // Steps for the old map that arrive late must not count on the new one.
  for (let s = cellar.sent + 1; s < cellar.sent + 5; s++) await goes.send({ t: 'move', s, a: DOWN });
  await sleep(200);
  goes.inbox.length = 0;
  await goes.send({ t: 'arrived' });
  await goes.send({ t: 'move', s: 1, a: DOWN });
  const { m } = await goes.next('moves');
  assert.deepEqual(m, [[id, units(100), units(40) + config.step_units, 0, 1]]);

  // The map is saved with the account.
  goes.socket.close();
  await goes.closed;
  const again = new TestClient(server.port);
  assert.equal((await again.join({ token })).map, 'cellar');

  const back = await walkThrough(again, UP);
  assert.equal(back.map, config.start_map);
  assert.equal(back.players.length, 2);
  const { p } = await stays.next('joined', (joined) => joined.p.y === units(420));
  assert.deepEqual([p.id, p.x], [id, units(512)]);
  await server.close();
});
