import assert from 'node:assert/strict';
import { test } from 'node:test';
import { config } from '../src/config.ts';
import { checkMaps, createMap, exitAt, isFree, loadMaps, type GameMap, type MapFile } from '../src/maps.ts';
import { step } from '../src/movement.ts';

const byName = (maps: GameMap[]) => new Map(maps.map((map) => [map.name, map]));

test('the real maps are linked correctly and have free spawn points', () => {
  const maps = loadMaps();
  checkMaps(byName(maps));
  for (const map of maps) assert.ok(isFree(map, ...map.spawn), map.name);
});

test('every doorway of the real maps can be reached on foot', () => {
  const stride = 8 * config.units_per_pixel;
  for (const map of loadMaps()) {
    const starts = [map.spawn, ...Object.values(map.arrivals)];
    for (const start of starts) {
      // Floods outwards in the four directions, using the real movement rules.
      const seen = new Set<string>();
      const found = new Set<unknown>();
      const queue = [start];
      while (queue.length > 0) {
        const [x, y] = queue.pop()!;
        const cell = `${Math.floor(x / stride)},${Math.floor(y / stride)}`;
        if (seen.has(cell)) continue;
        seen.add(cell);
        const exit = exitAt(map, x, y);
        if (exit) found.add(exit);
        for (const angle of [0, 64, 128, 192]) {
          let at: [number, number] = [x, y];
          for (let i = 0; i < 3; i++) at = step(map, ...at, angle);
          queue.push(at);
        }
      }
      assert.equal(found.size, map.exits.length, `${map.name} from ${start}`);
    }
  }
});

test('refuses maps with broken doorways', () => {
  const room: MapFile = { width: 100, height: 100, spawn: [50, 50], solids: [[0, 0, 20, 20]] };
  const check = (start: Partial<MapFile>, other: Partial<MapFile> = {}) => () =>
    checkMaps(byName([createMap(config.start_map, { ...room, ...start }), createMap('other', { ...room, ...other })]));
  const exits = [{ area: [80, 80, 100, 100] as const, map: 'other', to: 'Door' }];
  assert.doesNotThrow(check({ exits }, { arrivals: { Door: [50, 50] } }));
  assert.throws(check({ exits: [{ ...exits[0]!, map: 'nowhere' }] }), /"nowhere", which is not a map/);
  assert.throws(check({ exits }), /leads to "Door"/);
  assert.throws(check({ exits }, { arrivals: { Door: [10, 10] } }), /inside something solid/);
  assert.throws(check({ exits, arrivals: { Loop: [90, 90] } }, { arrivals: { Door: [50, 50] } }), /inside a doorway/);
  assert.throws(() => checkMaps(byName([createMap('other', room)])), /start map/);
});
