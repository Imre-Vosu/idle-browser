import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { WebSocketServer } from 'ws';
import { Db } from './db.ts';
import { Game, type TIMINGS } from './game.ts';
import type { GameMap } from './maps.ts';
import { WebBuild } from './web.ts';

export interface ServerOptions {
  port: number;
  dbPath: string;
  webRoot: string;
  maps: GameMap[];
  timings?: typeof TIMINGS;
}

/** Game, website and health check on one port. */
export async function startServer({ port, dbPath, webRoot, maps, timings }: ServerOptions) {
  const db = new Db(dbPath);
  const game = new Game(db, maps, timings);
  const web = new WebBuild(webRoot);

  const http = createServer((request, response) => {
    if (request.url === '/health') {
      response.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(game.status));
      return;
    }
    web.handle(request, response).catch((error) => {
      console.error(error);
      if (!response.headersSent) response.writeHead(500);
      response.end();
    });
  });
  const sockets = new WebSocketServer({ server: http, path: '/ws', maxPayload: 2048 });
  sockets.on('connection', (socket) => game.connect(socket));

  await new Promise<void>((resolve, reject) => {
    sockets.once('error', reject);
    http.listen(port, resolve);
  });
  game.start();

  return {
    port: (http.address() as AddressInfo).port,
    game,
    async close() {
      game.stop();
      const closed = new Promise<void>((resolve) => http.close(() => resolve()));
      // Closing handshakes normally finish at once. Don't wait on dead ones.
      const force = setTimeout(() => {
        for (const socket of sockets.clients) socket.terminate();
        http.closeAllConnections();
      }, 1000);
      sockets.close();
      http.closeIdleConnections();
      await closed;
      clearTimeout(force);
      db.close();
    },
  };
}
