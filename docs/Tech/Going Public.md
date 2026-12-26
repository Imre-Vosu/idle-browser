---
tags: [tech]
status: planned
---
# Going Public

What the game needs before strangers play it.

- [ ] Put the server behind HTTPS, which gives you `wss://`. Browsers require it.
- [ ] Limit new accounts per address, and add account recovery. See [[Multiplayer]].
- [ ] Back up the database, `server/data/game.db`.
- [ ] Set **Project Settings > Game > Network > Server Url** to the public address before exporting desktop and phone builds.
- [ ] Replace the placeholder Android package name, `com.example.browseridle`.
- [ ] Try it on real phones.

> [!info] How far one server goes
> It is one process with SQLite, which goes a long way for an idle game. More than one machine would need a shared database such as Postgres.
