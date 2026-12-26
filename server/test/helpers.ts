import { WebSocket } from 'ws';
import { config } from '../src/config.ts';
import { TIMINGS } from '../src/game.ts';
import { createMap } from '../src/maps.ts';
import type { ClientMessage, ServerMessage } from '../src/protocol.ts';
import { startServer } from '../src/server.ts';

type Of<T extends ServerMessage['t']> = Extract<ServerMessage, { t: T }>;

const testMap = createMap(config.start_map, {
  width: 1024,
  height: 768,
  spawn: [512, 384],
  solids: [[600, 0, 616, 768]],
  exits: [{ area: [0, 460, 1024, 470], map: 'cellar', to: 'Stairs' }],
  arrivals: { Hatch: [512, 420] },
});
const cellar = createMap('cellar', {
  width: 200,
  height: 200,
  spawn: [100, 100],
  solids: [],
  exits: [{ area: [0, 0, 200, 10], map: config.start_map, to: 'Hatch' }],
  arrivals: { Stairs: [100, 40] },
});

export const testMaps = [testMap, cellar];

export const start = (options: { dbPath?: string; timings?: Partial<typeof TIMINGS> } = {}) =>
  startServer({
    port: 0,
    dbPath: options.dbPath ?? ':memory:',
    webRoot: 'missing',
    maps: testMaps,
    timings: { ...TIMINGS, ...options.timings },
  });

export const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

export class TestClient {
  readonly socket: WebSocket;
  readonly inbox: ServerMessage[] = [];
  readonly closed: Promise<number>;
  #wake: () => void = () => {};

  constructor(port: number) {
    this.socket = new WebSocket(`ws://localhost:${port}/ws`);
    this.socket.on('message', (data) => {
      this.inbox.push(JSON.parse(data.toString()));
      this.#wake();
    });
    this.closed = new Promise((resolve) => this.socket.on('close', (code) => resolve(code)));
  }

  async send(message: ClientMessage | string) {
    if (this.socket.readyState === WebSocket.CONNECTING) {
      await new Promise((resolve) => this.socket.once('open', resolve));
    }
    this.socket.send(typeof message === 'string' ? message : JSON.stringify(message));
  }

  /** Removes and returns the first matching message, waiting for it if needed. */
  async next<T extends ServerMessage['t']>(type: T, matches: (m: Of<T>) => boolean = () => true): Promise<Of<T>> {
    const deadline = Date.now() + 3000;
    while (true) {
      const index = this.inbox.findIndex((m) => m.t === type && matches(m as Of<T>));
      if (index >= 0) return this.inbox.splice(index, 1)[0] as Of<T>;
      const left = deadline - Date.now();
      if (left <= 0) throw new Error(`No "${type}" message arrived`);
      await Promise.race([sleep(left), new Promise<void>((resolve) => (this.#wake = resolve))]);
    }
  }

  async join(details: { name?: string; helmet?: string; token?: string | null } = {}) {
    await this.send({ t: 'join', v: config.protocol, token: null, name: 'Tester', helmet: 'none', ...details });
    const welcome = await this.next('welcome');
    return { ...welcome, me: welcome.players.find((p) => p.id === welcome.id)! };
  }
}
