import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { config } from '../src/config.ts';
import { createMap, isFree } from '../src/maps.ts';
import { FACING, facingOf, step } from '../src/movement.ts';
import { walk } from './movement-cases.ts';

const map = createMap('test', { width: 100, height: 100, spawn: [50, 50], solids: [[60, 40, 70, 60]] });
const units = (px: number) => px * config.units_per_pixel;

test('matches the recorded walk that the Godot client is tested against', () => {
  const recorded = readFileSync(new URL('../../tests/movement_cases.json', import.meta.url), 'utf8');
  assert.equal(JSON.stringify(walk()), recorded, 'Movement changed. Run `npm run fixtures`.');
});

test('the recorded walk never enters a solid', () => {
  const { width, height, spawn, solids, path } = walk();
  const walked = createMap('test', { width, height, spawn, solids });
  assert.ok(path.every(([x, y]) => isFree(walked, x, y)));
});

test('stops at solids and slides along them', () => {
  let [x, y] = [units(50), units(50)];
  for (let i = 0; i < 20; i++) [x, y] = step(map, x, y, 0);
  assert.deepEqual([x, y], [units(55), units(50)]);
  const [, slid] = step(map, x, y, 32);
  assert.ok(slid > y);
});

test('stays inside the map', () => {
  let [x, y] = [units(10), units(10)];
  for (let i = 0; i < 20; i++) [x, y] = step(map, x, y, 160);
  assert.deepEqual([x, y], [config.foot_half_width, config.foot_height]);
});

test('faces the way it walks', () => {
  assert.deepEqual([0, 64, 128, 192].map(facingOf), [FACING.right, FACING.down, FACING.left, FACING.up]);
});
