import { config } from './config.ts';
import { ANGLES } from './movement.ts';

export type ClientMessage =
  | { t: 'join'; v: number; token: string | null; name: string; helmet: string }
  | { t: 'move'; s: number; a: number }
  | { t: 'look'; helmet: string }
  /** The map we were sent to is on screen. Moves sent after this belong to it. */
  | { t: 'arrived' }
  | { t: 'ping'; c: number };

export interface PublicPlayer {
  id: number;
  name: string;
  helmet: string;
  x: number;
  y: number;
  f: number;
}

/** id, x, y, facing, last input the server has applied */
export type Movement = [number, number, number, number, number];

export type ServerMessage =
  | { t: 'welcome'; id: number; token?: string; map: string; players: PublicPlayer[] }
  /** You walked through a doorway. Move numbers start again from 1. */
  | { t: 'map'; map: string; players: PublicPlayer[] }
  | { t: 'sync'; players: PublicPlayer[]; ack: number }
  | { t: 'joined'; p: PublicPlayer }
  | { t: 'left'; id: number }
  | { t: 'look'; id: number; helmet: string }
  | { t: 'moves'; m: Movement[] }
  | { t: 'pong'; c: number };

/** WebSocket close codes. The client decides whether to reconnect from these. */
export const CLOSE = {
  shutdown: 1001,
  outdated: 4000,
  replaced: 4001,
  misbehaved: 4002,
  unknownToken: 4003,
} as const;

const isInt = (v: unknown, min: number, max: number): v is number =>
  typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max;

export const isHelmet = (v: unknown): v is string => typeof v === 'string' && config.helmets.includes(v);

/** Returns null for anything that is not a well-formed message. */
export function parseMessage(text: string): ClientMessage | null {
  let m: Record<string, unknown>;
  try {
    m = JSON.parse(text);
  } catch {
    return null;
  }
  if (typeof m !== 'object' || m === null) return null;
  switch (m.t) {
    case 'join': {
      const { v, token = null, name, helmet } = m;
      if (!isInt(v, 0, 1e6) || typeof name !== 'string') return null;
      if (token !== null && typeof token !== 'string') return null;
      // Checked against the helmet list after the version check, so an old
      // client is told to update rather than that it misbehaved.
      if (typeof helmet !== 'string') return null;
      return { t: 'join', v, token, name, helmet };
    }
    case 'move':
      return isInt(m.s, 1, Number.MAX_SAFE_INTEGER) && isInt(m.a, 0, ANGLES - 1) ? { t: 'move', s: m.s, a: m.a } : null;
    case 'look':
      return isHelmet(m.helmet) ? { t: 'look', helmet: m.helmet } : null;
    case 'arrived':
      return { t: 'arrived' };
    case 'ping':
      return isInt(m.c, 0, Number.MAX_SAFE_INTEGER) ? { t: 'ping', c: m.c } : null;
    default:
      return null;
  }
}

/** Keeps letters, digits, spaces, _ and -. May leave nothing. */
export function cleanName(raw: string): string {
  const cleaned = raw
    .slice(0, 200)
    .normalize('NFC')
    .replace(/[^\p{L}\p{N} _-]/gu, '')
    .replace(/ +/g, ' ')
    .trim();
  return [...cleaned].slice(0, config.name_max_length).join('').trim();
}

export const guestName = () => `Guest${1000 + Math.floor(Math.random() * 9000)}`;
