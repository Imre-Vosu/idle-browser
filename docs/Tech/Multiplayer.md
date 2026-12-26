---
tags: [tech]
status: done
---
# Multiplayer

One Node server runs the world and saves players. The game itself is a Godot client that shows it.

## The basics

- **The server decides everything.** Clients send the direction they want to walk, never a position, and sending faster doesn't make anyone faster.
- **Your own player moves at once,** and is corrected if the server disagrees. Others are shown about 0.1 s in the past so that they move smoothly.
- **Each copy of a map holds 50 players.** When one is full, another opens.
- **Players are saved** when they leave, every 30 seconds and when the server stops. When they were last online is saved too, ready for [[Idle Progress]].
- **Hidden tabs** stop receiving updates and catch up when they return.

## Accounts

A new player gets an account and a secret token, which is stored on their device. There is no password and no recovery yet, so clearing browser data loses the account. See [[Going Public]].

## Walking through a doorway

1. After every step, the server checks whether the player stands in a doorway of their map.
2. It takes them out of the old map, puts them at the arrival point of the new one, and sends them the new map with everyone in it.
3. It ignores their steps until the client answers that it has arrived. Steps still on their way were meant for the old map.

Doorways are part of the map: see [[Maps]].

## Where the code is

| Path | What |
| --- | --- |
| `server/src/game.ts` | Sign-in, sessions and travel between maps |
| `server/src/zone.ts` | One running copy of a map |
| `server/src/maps.ts` | Loads maps and checks that they connect |
| `server/src/movement.ts` | Walking. `scripts/movement.gd` is an exact copy |
| `server/src/protocol.ts` | Every message between client and server |
| `scripts/net.gd` | The client's connection |
| `scripts/world.gd` | Shows the map and everyone in it |

## Changing things

- **Movement** exists twice so that the client can predict it. Change both copies, then run `npm run fixtures` in `server` and both test suites.
- **Messages:** raise `protocol` in `shared/config.json` when a change would break older clients. They are then asked to update.
