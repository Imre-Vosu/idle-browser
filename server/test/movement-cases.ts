import { createMap } from '../src/maps.ts';
import { ANGLES, STEPS, step } from '../src/movement.ts';

// A long scripted walk through obstacles. The recorded result is replayed by
// both the server tests and tests/test_movement.gd to prove the two copies of
// the movement code agree.

const WIDTH = 320;
const HEIGHT = 240;
const SPAWN = [160, 120] as const;
const SOLIDS = [
  [40, 40, 72, 56], [120, 60, 136, 120], [136, 60, 200, 76], [220, 130, 260, 138],
  [60, 150, 76, 166], [76, 166, 92, 182], [180, 180, 188, 240], [280, 20, 300, 90],
] as const;

export function walk() {
  const map = createMap('test', { width: WIDTH, height: HEIGHT, spawn: SPAWN, solids: SOLIDS });
  let [x, y] = map.spawn;
  let random = 12345;
  const next = () => (random = (random * 48271) % 2147483647);
  const angles: number[] = [];
  const path: [number, number][] = [];
  while (angles.length < 4000) {
    const angle = next() % ANGLES;
    for (let n = 5 + (next() % 40); n > 0; n--) {
      [x, y] = step(map, x, y, angle);
      angles.push(angle);
      path.push([x, y]);
    }
  }
  return { width: WIDTH, height: HEIGHT, spawn: SPAWN, solids: SOLIDS, steps: STEPS, angles, path };
}
