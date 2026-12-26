import { WebSocket, type RawData } from 'ws';
import { config } from './config.ts';
import type { Account, Db } from './db.ts';
import { checkMaps, isFree, type Exit, type GameMap } from './maps.ts';
import { CLOSE, cleanName, guestName, isHelmet, parseMessage, type ClientMessage, type ServerMessage } from './protocol.ts';
import { Player, Zone, type Receiver } from './zone.ts';

/** Milliseconds. */
export const TIMINGS = {
  joinTimeout: 10_000,
  saveInterval: 30_000,
  heartbeat: 15_000,
  /** Clients ping every 5 s. Quiet for longer means a hidden tab or locked phone. */
  sleepAfter: 15_000,
};
const MAX_UNSENT_BYTES = 1_000_000;
const MESSAGES_PER_SECOND = 60;
const MESSAGE_BURST = 120;

class Connection implements Receiver {
  readonly socket: WebSocket;
  player: Player | null = null;
  zone: Zone | null = null;
  lastHeard = Date.now();
  asleep = false;
  answeredHeartbeat = true;
  #allowance = MESSAGE_BURST;

  constructor(socket: WebSocket) {
    this.socket = socket;
  }

  /** World updates. Skipped while asleep; a sync catches the client up. */
  send(text: string) {
    if (!this.asleep) this.sendNow(text);
  }

  sendNow(text: string) {
    if (this.socket.readyState !== WebSocket.OPEN) return;
    if (this.socket.bufferedAmount > MAX_UNSENT_BYTES) this.socket.terminate();
    else this.socket.send(text);
  }

  tell(message: ServerMessage) {
    this.sendNow(JSON.stringify(message));
  }

  /** False once the client sends far more than the game ever would. */
  spendAllowance(now: number): boolean {
    const refill = ((now - this.lastHeard) / 1000) * MESSAGES_PER_SECOND;
    this.#allowance = Math.min(this.#allowance + refill, MESSAGE_BURST) - 1;
    return this.#allowance >= 0;
  }
}

export class Game {
  readonly #db: Db;
  readonly #maps: ReadonlyMap<string, GameMap>;
  readonly #zones: Zone[] = [];
  readonly #connections = new Set<Connection>();
  readonly #online = new Map<number, Connection>();
  readonly #timers: NodeJS.Timeout[] = [];
  #loop: NodeJS.Timeout | undefined;
  #nextTick = 0;
  readonly #timings: typeof TIMINGS;

  constructor(db: Db, maps: GameMap[], timings = TIMINGS) {
    this.#db = db;
    this.#timings = timings;
    this.#maps = new Map(maps.map((m) => [m.name, m]));
    checkMaps(this.#maps);
  }

  get status() {
    return { players: this.#online.size, zones: this.#zones.length };
  }

  start() {
    this.#nextTick = performance.now();
    this.#runLoop();
    this.#timers.push(
      setInterval(() => this.#saveAll(), this.#timings.saveInterval),
      setInterval(() => this.#heartbeat(), this.#timings.heartbeat),
    );
  }

  stop() {
    clearTimeout(this.#loop);
    for (const timer of this.#timers) clearInterval(timer);
    for (const connection of this.#connections) {
      this.#leave(connection); // Saves now: the socket may close after the database has.
      connection.socket.close(CLOSE.shutdown, 'Server restarting');
    }
  }

  connect(socket: WebSocket) {
    const connection = new Connection(socket);
    this.#connections.add(connection);
    const joinTimer = setTimeout(() => {
      if (!connection.player) socket.terminate();
    }, this.#timings.joinTimeout);
    socket.on('message', (data, isBinary) => this.#receive(connection, data, isBinary));
    socket.on('pong', () => (connection.answeredHeartbeat = true));
    socket.on('error', () => socket.terminate());
    socket.on('close', () => {
      clearTimeout(joinTimer);
      this.#connections.delete(connection);
      this.#leave(connection);
    });
  }

  #runLoop = () => {
    const tickMs = 1000 / config.tick_rate;
    const now = performance.now();
    // Catch up after a hiccup, but give up on long stalls instead of spiralling.
    if (now - this.#nextTick > tickMs * 5) this.#nextTick = now;
    while (this.#nextTick <= now) {
      const leaving = this.#zones.flatMap((zone) => zone.tick());
      for (const { player, exit } of leaving) this.#travel(player, exit);
      this.#nextTick += tickMs;
    }
    this.#loop = setTimeout(this.#runLoop, Math.max(1, this.#nextTick - performance.now()));
  };

  #receive(connection: Connection, data: RawData, isBinary: boolean) {
    const now = Date.now();
    const withinLimit = connection.spendAllowance(now);
    const message = withinLimit && !isBinary ? parseMessage(data.toString()) : null;
    connection.lastHeard = now;
    if (!message) return connection.socket.close(CLOSE.misbehaved, withinLimit ? 'Bad message' : 'Too many messages');
    if (message.t === 'join') return this.#join(connection, message);

    const { player, zone } = connection;
    if (!player || !zone) return;
    if (connection.asleep) this.#wake(connection, player, zone);
    switch (message.t) {
      case 'move':
        zone.queueMove(player, message.s, message.a);
        break;
      case 'look':
        player.account.helmet = message.helmet;
        zone.broadcast({ t: 'look', id: player.account.id, helmet: message.helmet });
        break;
      case 'arrived':
        player.travelling = false;
        break;
      case 'ping':
        connection.tell({ t: 'pong', c: message.c });
        break;
    }
  }

  #join(connection: Connection, message: Extract<ClientMessage, { t: 'join' }>) {
    const { socket } = connection;
    if (connection.player) return;
    if (message.v !== config.protocol) return socket.close(CLOSE.outdated, 'Please update the game');
    if (!isHelmet(message.helmet)) return socket.close(CLOSE.misbehaved, 'Unknown helmet');

    const { helmet } = message;
    const name = cleanName(message.name);
    let account: Account | null;
    let newToken: string | undefined;
    if (message.token === null) {
      const map = this.#maps.get(config.start_map)!;
      const [x, y] = findSpawn(map);
      ({ account, token: newToken } = this.#db.create({ name: name || guestName(), helmet, map: map.name, x, y }));
    } else {
      account = this.#db.findByToken(message.token);
      if (!account) return socket.close(CLOSE.unknownToken, 'Unknown account');
      const previous = this.#online.get(account.id);
      if (previous) {
        this.#leave(previous); // Saves, so read the account again afterwards.
        previous.socket.close(CLOSE.replaced, 'Signed in somewhere else');
        account = this.#db.findByToken(message.token)!;
      }
      account.name = name || account.name;
      account.helmet = helmet;
    }

    const map = this.#maps.get(account.map) ?? this.#maps.get(config.start_map)!;
    if (account.map !== map.name || !isFree(map, account.x, account.y)) {
      account.map = map.name;
      [account.x, account.y] = findSpawn(map);
    }

    const player = new Player(account, connection);
    connection.player = player;
    const zone = this.#enter(connection, player, map);
    this.#online.set(account.id, connection);
    connection.tell({ t: 'welcome', id: account.id, token: newToken, map: map.name, players: zone.everyone() });
  }

  #leave(connection: Connection) {
    const { player, zone } = connection;
    if (!player || !zone) return;
    connection.player = null;
    this.#exit(connection, player, zone);
    this.#online.delete(player.account.id);
    player.account.lastSeenAt = Date.now();
    this.#db.save([player.account]);
  }

  #travel(player: Player, exit: Exit) {
    const connection = this.#online.get(player.account.id)!;
    this.#exit(connection, player, connection.zone!);
    const map = this.#maps.get(exit.map)!;
    player.travelTo(map.name, ...map.arrivals[exit.to]!);
    const zone = this.#enter(connection, player, map);
    connection.tell({ t: 'map', map: map.name, players: zone.everyone() });
  }

  /** Joins a copy of the map that has room, opening one if needed. */
  #enter(connection: Connection, player: Player, map: GameMap): Zone {
    let zone = this.#zones.find((z) => z.map === map && !z.isFull);
    if (!zone) this.#zones.push((zone = new Zone(map)));
    zone.add(player);
    connection.zone = zone;
    return zone;
  }

  #exit(connection: Connection, player: Player, zone: Zone) {
    connection.zone = null;
    zone.remove(player);
    if (zone.players.size === 0) this.#zones.splice(this.#zones.indexOf(zone), 1);
  }

  #wake(connection: Connection, player: Player, zone: Zone) {
    connection.asleep = false;
    connection.tell({ t: 'sync', players: zone.everyone(), ack: player.ack });
  }

  #heartbeat() {
    const now = Date.now();
    for (const connection of this.#connections) {
      if (!connection.answeredHeartbeat) {
        connection.socket.terminate();
        continue;
      }
      connection.answeredHeartbeat = false;
      connection.socket.ping();
      if (connection.player && now - connection.lastHeard > this.#timings.sleepAfter) connection.asleep = true;
    }
  }

  #saveAll() {
    const now = Date.now();
    const accounts = Array.from(this.#online.values(), (c) => c.player!.account);
    for (const account of accounts) account.lastSeenAt = now;
    if (accounts.length > 0) this.#db.save(accounts);
  }
}

/** A free spot near the map's spawn, so new players don't stack up. */
function findSpawn(map: GameMap): [number, number] {
  const spread = 40 * config.units_per_pixel;
  for (let attempt = 0; attempt < 30; attempt++) {
    const x = map.spawn[0] + Math.round((Math.random() * 2 - 1) * spread);
    const y = map.spawn[1] + Math.round((Math.random() * 2 - 1) * spread);
    if (isFree(map, x, y)) return [x, y];
  }
  return [...map.spawn];
}
