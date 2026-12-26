import { readFileSync, readdirSync } from 'node:fs';
import { config, sharedDir } from './config.ts';

/** Rectangle in units: [left, top, right, bottom]. */
export type Rect = readonly [number, number, number, number];
export type Point = readonly [number, number];

export interface Exit {
  area: Rect;
  /** The map it leads to, and which of that map's arrival points. */
  map: string;
  to: string;
}

export interface GameMap {
  name: string;
  width: number;
  height: number;
  spawn: Point;
  solids: readonly Rect[];
  exits: readonly Exit[];
  arrivals: Readonly<Record<string, Point>>;
}

/** A map in pixels, as written by addons/map_export. */
export interface MapFile {
  width: number;
  height: number;
  spawn: Point;
  solids: readonly Rect[];
  exits?: readonly Exit[];
  arrivals?: Readonly<Record<string, Point>>;
}

const mapsDir = new URL('maps/', sharedDir);

export function createMap(name: string, file: MapFile): GameMap {
  const u = config.units_per_pixel;
  const point = ([x, y]: Point): Point => [x * u, y * u];
  const rect = ([l, t, r, b]: Rect): Rect => [l * u, t * u, r * u, b * u];
  return {
    name,
    width: file.width * u,
    height: file.height * u,
    spawn: point(file.spawn),
    solids: file.solids.map(rect),
    exits: (file.exits ?? []).map((exit) => ({ ...exit, area: rect(exit.area) })),
    arrivals: Object.fromEntries(Object.entries(file.arrivals ?? {}).map(([name, at]) => [name, point(at)])),
  };
}

export function loadMaps(): GameMap[] {
  return readdirSync(mapsDir)
    .filter((file) => file.endsWith('.json'))
    .map((file) => createMap(file.slice(0, -'.json'.length), JSON.parse(readFileSync(new URL(file, mapsDir), 'utf8'))));
}

/** True if someone standing here would overlap this rectangle. */
export const hits = (s: Rect, x: number, y: number) =>
  x - config.foot_half_width < s[2] &&
  x + config.foot_half_width > s[0] &&
  y - config.foot_height < s[3] &&
  y > s[1];

export const isFree = (map: GameMap, x: number, y: number): boolean =>
  x >= config.foot_half_width &&
  x <= map.width - config.foot_half_width &&
  y >= config.foot_height &&
  y <= map.height &&
  !map.solids.some((s) => hits(s, x, y));

/** The doorway someone standing here has walked into. */
export const exitAt = (map: GameMap, x: number, y: number): Exit | undefined =>
  map.exits.find(({ area: [l, t, r, b] }) => x >= l && x <= r && y >= t && y <= b);

/** Finds doorways that lead nowhere now, rather than when a player walks in. */
export function checkMaps(maps: ReadonlyMap<string, GameMap>) {
  if (!maps.has(config.start_map)) throw new Error(`The start map "${config.start_map}" is missing`);
  for (const map of maps.values()) {
    for (const exit of map.exits) {
      const target = maps.get(exit.map);
      if (!target) throw new Error(`${map.name} has a doorway to "${exit.map}", which is not a map`);
      if (!target.arrivals[exit.to]) throw new Error(`${map.name} leads to "${exit.to}", which ${target.name} does not have`);
    }
    for (const [name, [x, y]] of Object.entries(map.arrivals)) {
      if (!isFree(map, x, y)) throw new Error(`"${name}" in ${map.name} is inside something solid`);
      if (exitAt(map, x, y)) throw new Error(`"${name}" in ${map.name} is inside a doorway`);
    }
  }
}
