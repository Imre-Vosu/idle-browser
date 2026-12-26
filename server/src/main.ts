import { fileURLToPath } from 'node:url';
import { loadMaps } from './maps.ts';
import { startServer } from './server.ts';

const pathOf = (relative: string) => fileURLToPath(new URL(relative, import.meta.url));

const port = Number(process.env.PORT ?? 8080);

const server = await startServer({
  port,
  dbPath: process.env.DB_PATH ?? pathOf('../data/game.db'),
  webRoot: process.env.WEB_ROOT ?? pathOf('../../build/web'),
  maps: loadMaps(),
}).catch((error: NodeJS.ErrnoException) => {
  if (error.code !== 'EADDRINUSE') throw error;
  console.error(`Port ${port} is already in use. The game server is probably running in another window.`);
  process.exit(1);
});
console.log(`Game server running on http://localhost:${server.port}`);

let closing = false;
for (const signal of ['SIGINT', 'SIGTERM'] as const) {
  process.on(signal, async () => {
    if (closing) return;
    closing = true;
    console.log('Saving players and shutting down...');
    await server.close();
    process.exit(0);
  });
}
