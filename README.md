# Browser Idle

A multiplayer pixel-art idle game for browsers, phones and desktop. One Godot 4.7
project is the game; a small Node server runs the world and saves players.

There is no gameplay yet: you start in a desert town, can walk into its mining cave,
and see everyone else.

**The game's design, todos and technical notes are in [docs](docs/Home.md).** Open the
`docs` folder as a vault in [Obsidian](https://obsidian.md) to follow the links. This
page only covers running, exporting and testing.

## Run it

You need Godot 4.7 and Node 22.18 or newer. Open a terminal in this folder and go to
the server:

```powershell
cd server
```

The first time only:

```powershell
npm install
```

Start it, and leave the window open while you play:

```powershell
npm run dev
```

Then press F5 in Godot, or open <http://localhost:8080> to play the exported web build.

**Several players on one PC:** each window needs its own account.

- Browser: add `?profile=2`, `?profile=3` and so on to the address.
- Godot: Debug > Customize Run Instances, and give each one `--profile=2` and so on
  as a launch argument.
- Bots: `npm run bots -- 20`, in a second terminal in `server`, adds 20 wandering
  players. They are saved as real accounts, so only use them on a test database.

## Edit levels

Press **Level Editor** at the top right in Godot, or run:

```powershell
godot --path . res://tools/level_editor/level_editor.tscn
```

See [Level Editor](docs/Tech/Level%20Editor.md) for what everything does.

## Export the web build

Project > Export > Web, to `build/web/index.html`. The server hosts that folder, and
the web build plays on whichever server it was loaded from.

Other builds connect to **Project Settings > Game > Network > Server Url**. Set it to
your public `wss://` address before exporting them. To try a phone on your own
network, use `ws://<your PC's IP>:8080/ws`.

## Where things are

| Path | What |
| --- | --- |
| `docs/` | Vision, world, systems, todos and technical notes |
| `levels/` | The caves, made in the [Level Editor](docs/Tech/Level%20Editor.md) |
| `scenes/maps/` | The town, and other maps made in Godot. See [Maps](docs/Tech/Maps.md) before editing one |
| `scenes/props/` | Buildings, rocks, trees and so on, with their solid area |
| `scripts/` | The client |
| `shared/` | Rules and map collisions, read by both client and server |
| `server/` | The server. See [Multiplayer](docs/Tech/Multiplayer.md) |

## Tests

In `server`:

```powershell
npm test
```

```powershell
npm run check
```

In this folder:

```powershell
godot --headless --path . --script tests/test_movement.gd
```

```powershell
godot --headless --path . --script tests/test_levels.gd
```

The first of these replays a walk recorded by the server, to prove that both copies of
the movement code match, and tries routes on every map. The other checks that every level
can be read and written, has no mistakes, and that the game knows its latest walls.

Before letting strangers play, see [Going Public](docs/Tech/Going%20Public.md).

The font is [Jersey 10](https://fonts.google.com/specimen/Jersey+10), under the
license in `assets/fonts/OFL.txt`.
