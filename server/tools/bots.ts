// Fills the world with wandering players: npm run bots -- 20 [ws://host:port/ws]
// Bots play as real accounts, so point them at a throwaway database.
import { WebSocket } from 'ws';
import { config } from '../src/config.ts';
import { ANGLES } from '../src/movement.ts';

const count = Number(process.argv[2] ?? 10);
const url = process.argv[3] ?? 'ws://localhost:8080/ws';
let connected = 0;

function startBot(index: number) {
  const socket = new WebSocket(url);
  let seq = 0;
  let angle = 0;
  let ticksLeft = 0;
  let resting = true;
  let walker: NodeJS.Timeout | undefined;
  socket.on('open', () => {
    const helmet = config.helmets[index % config.helmets.length];
    socket.send(JSON.stringify({ t: 'join', v: config.protocol, token: null, name: `Bot ${index + 1}`, helmet }));
    const started = performance.now();
    let ticks = 0;
    // Timers drift, so count ticks from the clock to walk at full speed.
    walker = setInterval(() => {
      for (; ticks < ((performance.now() - started) / 1000) * config.tick_rate; ticks++) {
        if (ticksLeft-- <= 0) {
          resting = !resting;
          ticksLeft = 10 + Math.floor(Math.random() * 50);
          angle = Math.floor(Math.random() * ANGLES);
        }
        if (!resting) socket.send(JSON.stringify({ t: 'move', s: ++seq, a: angle }));
      }
    }, 1000 / config.tick_rate / 2);
    if (++connected === count) console.log(`${count} bots walking around on ${url}. Ctrl+C to stop.`);
  });
  socket.on('message', (data) => {
    if (JSON.parse(data.toString()).t !== 'map') return;
    seq = 0; // Walked through a doorway, where move numbers start again.
    socket.send(JSON.stringify({ t: 'arrived' }));
  });
  const keepAlive = setInterval(() => {
    if (socket.readyState === WebSocket.OPEN) socket.send(JSON.stringify({ t: 'ping', c: 0 }));
  }, 5000);
  socket.on('error', (error) => console.error(`Bot ${index + 1}: ${error.message || 'could not connect'}`));
  socket.on('close', () => {
    clearInterval(walker);
    clearInterval(keepAlive);
  });
}

for (let i = 0; i < count; i++) startBot(i);
