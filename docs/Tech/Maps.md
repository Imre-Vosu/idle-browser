---
tags: [tech]
status: done
---
# Maps

Every place in [[Zones and Planets]] is a scene in `scenes/maps/`, edited in Godot.

When you save a map, the `map_export` plugin also writes `shared/maps/<name>.json`. The server and the client read that file to know what is solid and where the doorways are. Export the web build again after changing a map.

## What a map contains

| Node | What it is |
| --- | --- |
| `Ground` | Floor tiles. Decides the size of the map. Required, except in caves |
| `Room` | Takes the place of `Ground` in a cave: see [[Cave Rooms]] |
| `Path`, `Details`, `Rails` | Decoration on the floor |
| `Rock` | Cliffs |
| `Spawn` | Where new players appear. Required |
| `Arrivals` | A marker for every doorway that leads here |
| `Exits` | The doorways out, as `MapExit` nodes |
| `Things` | Props and characters, sorted so that nearer ones are in front |

Solid things are tiles marked `solid` in the tile set, rectangle `CollisionShape2D`s on props, and everything around the floor of a cave room.

## Drawing cliffs

This is for places outside. Caves are made as [[Cave Rooms]].

1. On `Rock`, paint the **Cliff** terrain. Its edges are drawn for you.
2. Below every lower edge, place the wall by hand: three rows from **Cliff Face**. The first column is a left end, the sixth a right end, and the last a pillar one tile wide.
3. On `Details`, put a **Wall Shade** tile on the floor right under the wall.

## Zoom

The world is always shown at a whole-number zoom, so the pixels stay even. The game picks the biggest one that still shows about 70% of a cave room, or half of one on a small screen. The numbers are `ROOM` and `VISIBLE_PART` in `scripts/world.gd`. Buttons and texts have their own size, in `scripts/main.gd`.

A map that is smaller than the screen is shown in the middle. The tiles at its edge go on outside it.

## Connecting two maps

1. In the map you leave, add a `MapExit` under `Exits`, or a `CaveDoorway` under `Room` in a cave. Set its size, `to_map` (the scene's file name) and `arrive_at`.
2. In the map you enter, add a `Marker2D` under `Arrivals` with that same name.
3. Do the same in the other direction.

Make a doorway at least 14 pixels deep, so that tapping it always walks into it. Keep arrival markers outside doorways.

> [!warning] If the server won't start
> It checks every doorway first. The message names the map and the doorway that leads nowhere, or the marker that is inside something solid.
