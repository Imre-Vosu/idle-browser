import { config } from './config.ts';
import { hits, type GameMap } from './maps.ts';

// The client predicts its own movement with a GDScript copy of this file
// (scripts/movement.gd). Everything is whole numbers so both get identical
// results. After changing either copy, run `npm run fixtures` and both test
// suites; see docs/Tech/Multiplayer.md.

export const ANGLES = 256;

export const FACING = { down: 0, left: 1, right: 2, up: 3 } as const;

const roundAwayFromZero = (v: number) => Math.sign(v) * Math.floor(Math.abs(v) + 0.5);

/** Movement per tick for each of the 256 angles. 0 is right, 64 is down. */
export const STEPS: ReadonlyArray<readonly [number, number]> = Array.from({ length: ANGLES }, (_, a) => {
  const radians = (a * 2 * Math.PI) / ANGLES;
  return [
    roundAwayFromZero(Math.cos(radians) * config.step_units),
    roundAwayFromZero(Math.sin(radians) * config.step_units),
  ] as const;
});

/** One tick of movement. Slides along anything solid. */
export function step(map: GameMap, x: number, y: number, angle: number): [number, number] {
  const [dx, dy] = STEPS[angle]!;
  let nx = Math.min(Math.max(x + dx, config.foot_half_width), map.width - config.foot_half_width);
  for (const s of map.solids) {
    if (hits(s, nx, y)) nx = dx > 0 ? s[0] - config.foot_half_width : s[2] + config.foot_half_width;
  }
  let ny = Math.min(Math.max(y + dy, config.foot_height), map.height);
  for (const s of map.solids) {
    if (hits(s, nx, ny)) ny = dy > 0 ? s[1] : s[3] + config.foot_height;
  }
  return [nx, ny];
}

export function facingOf(angle: number): number {
  const [dx, dy] = STEPS[angle]!;
  if (Math.abs(dx) >= Math.abs(dy)) return dx > 0 ? FACING.right : FACING.left;
  return dy > 0 ? FACING.down : FACING.up;
}
