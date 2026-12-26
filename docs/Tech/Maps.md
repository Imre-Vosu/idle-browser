---
tags: [tech]
status: done
---
# Maps

Every place in [[Zones and Planets]] is either a level in `levels/`, made in the [[Level Editor]], or an older scene in `scenes/maps/`, edited in Godot. If both exist with the same name, the game uses the level. The rest of this page is about the scenes, except for the zoom.

When you save a map, the `map_export` plugin also writes `shared/maps/<name>.json`. The server and the client read that file to know what is solid and where the doorways are. Export the web build again after changing a map.

## What a map contains

| Node | What it is |
| --- | --- |
| `Ground` | Floor tiles. Decides the size of the map. Required |
| `Path`, `Details`, `Rails` | Decoration on the floor |
| `Rock` | Cliffs |
| `Spawn` | Where new players appear. Required |
| `Arrivals` | A marker for every doorway that leads here |
| `Exits` | The doorways out, as `MapExit` nodes |
| `Things` | Props and characters, sorted so that nearer ones are in front |

Solid things are tiles marked `solid` in the tile set, rectangle `CollisionShape2D`s on props.

## Drawing cliffs

This is for places outside. Caves are made in the [[Level Editor]].

1. On `Rock`, paint the **Cliff** terrain. Its edges are drawn for you.
2. Below every lower edge, place the wall by hand: three rows from **Cliff Face**. The first column is a left end, the sixth a right end, and the last a pillar one tile wide.
3. On `Details`, put a **Wall Shade** tile on the floor right under the wall.

## Zoom

The world is always shown at a whole-number zoom, so the pixels stay even. The game picks the biggest one that still shows about 70% of a cave room, or half of one on a small screen. The numbers are `ROOM` and `VISIBLE_PART` in `scripts/world.gd`. Buttons and texts have their own size, in `scripts/main.gd`.

A map that is smaller than the screen is shown in the middle. The tiles at its edge go on outside it.

## Connecting two maps

1. In the map you leave, add a `MapExit` under `Exits`. Set its size, `to_map` (the scene's file name) and `arrive_at`.
2. In the map you enter, add a `Marker2D` under `Arrivals` with that same name.
3. Do the same in the other direction. If one of the two is a level, use a doorway or an arrival marker there.

Make a doorway at least 14 pixels deep, so that tapping it always walks into it. Keep arrival markers outside doorways.

> [!warning] If the server won't start
> It checks every doorway first. The message names the map and the doorway that leads nowhere, or the marker that is inside something solid.
