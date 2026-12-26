import { config } from './config.ts';
import type { Account } from './db.ts';
import { exitAt, type Exit, type GameMap } from './maps.ts';
import { facingOf, step, FACING } from './movement.ts';
import type { Movement, PublicPlayer, ServerMessage } from './protocol.ts';

/** Inputs a player may catch up on after the network stalls: one second. */
export const MAX_BUDGET = config.tick_rate;
/** Above one input per tick, so any backlog that is left soon drains. */
export const BUDGET_PER_TICK = 1.1;
const MAX_QUEUE = config.tick_rate;

export interface Receiver {
  send(text: string): void;
}

export class Player {
  readonly account: Account;
  readonly receiver: Receiver;
  facing: number = FACING.down;
  ack = 0;
  budget = MAX_BUDGET;
  /** Sent to another map and not there yet. Moves until then are for the old one. */
  travelling = false;
  readonly queue: { seq: number; angle: number }[] = [];

  constructor(account: Account, receiver: Receiver) {
    this.account = account;
    this.receiver = receiver;
  }

  /** Puts the player on another map, to stand still until the client has it too. */
  travelTo(map: string, x: number, y: number) {
    Object.assign(this.account, { map, x, y });
    this.queue.length = 0;
    this.ack = 0;
    this.travelling = true;
  }

  toPublic(): PublicPlayer {
    const { id, name, helmet, x, y } = this.account;
    return { id, name, helmet, x, y, f: this.facing };
  }
}

/** One running copy of a map, with everyone who can see each other in it. */
export class Zone {
  readonly map: GameMap;
  readonly players = new Map<number, Player>();

  constructor(map: GameMap) {
    this.map = map;
  }

  get isFull() {
    return this.players.size >= config.zone_capacity;
  }

  add(player: Player) {
    this.broadcast({ t: 'joined', p: player.toPublic() });
    this.players.set(player.account.id, player);
  }

  remove(player: Player) {
    if (this.players.delete(player.account.id)) this.broadcast({ t: 'left', id: player.account.id });
  }

  everyone(): PublicPlayer[] {
    return Array.from(this.players.values(), (p) => p.toPublic());
  }

  queueMove(player: Player, seq: number, angle: number) {
    if (player.travelling) return;
    const newest = player.queue.at(-1)?.seq ?? player.ack;
    if (seq > newest) player.queue.push({ seq, angle });
  }

  /** Moves everyone, and returns those who walked into a doorway. */
  tick(): { player: Player; exit: Exit }[] {
    const moves: Movement[] = [];
    const leaving: { player: Player; exit: Exit }[] = [];
    for (const player of this.players.values()) {
      if (this.#advance(player)) {
        const { id, x, y } = player.account;
        moves.push([id, x, y, player.facing, player.ack]);
        const exit = exitAt(this.map, x, y);
        if (exit) leaving.push({ player, exit });
      }
    }
    if (moves.length > 0) this.broadcast({ t: 'moves', m: moves });
    return leaving;
  }

  /** Applies queued inputs at the rate real time allows. True if any were used. */
  #advance(player: Player): boolean {
    player.budget = Math.min(player.budget + BUDGET_PER_TICK, MAX_BUDGET);
    const { queue, account } = player;
    let used = false;
    while (queue.length > 0) {
      const overflowing = queue.length > MAX_QUEUE;
      if (player.budget < 1 && !overflowing) break;
      const { seq, angle } = queue.shift()!;
      player.ack = seq;
      used = true;
      if (player.budget < 1) continue; // Sent too fast: acknowledged, not applied.
      player.budget -= 1;
      [account.x, account.y] = step(this.map, account.x, account.y, angle);
      player.facing = facingOf(angle);
    }
    return used;
  }

  broadcast(message: ServerMessage) {
    const text = JSON.stringify(message);
    for (const player of this.players.values()) player.receiver.send(text);
  }
}
