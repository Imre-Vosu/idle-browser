---
tags: [tech]
status: replaced
---
# Cave Rooms

> [!warning] Replaced by the [[Level Editor]]
> This is how the cave rooms were generated at first. All four are levels now, and the game no longer uses the scenes described here. Saving one of those scenes changes nothing. `tools/port_caves.gd` made the levels out of them.

The rooms of the [[Mining Cave]] are not painted with tiles. You draw the outline of the floor, and the game puts the ground, walls, shadows, plants and solid edges around it. Everything is drawn again as soon as you change something in the editor.

## What a room contains

A map with a `Room` node (`CaveRoom`) instead of a `Ground` layer. The rest is the same as in any other map: see [[Maps]].

| Under `Room` | What it does |
| --- | --- |
| `CaveShape`, kind Floor | Ground you can walk on. Shapes that overlap become one floor |
| `CaveShape`, kind Rock | Cut out of the floor: islands, and walls inside a room |
| `CaveDoorway` | A way out. Up is an opening in the back wall, the other directions are passages into the dark |
| `CaveStairs` | Worn steps between two floors. `bend` moves the top to the side, so they wind |
| `Marker2D` | Makes the back wall higher at that spot |

`variation` on the room changes the rocks and plants, but not the shape.

## Making a new room

1. Copy one of the rooms in `scenes/maps/` and drag the points of its shapes. Corners are rounded off, so a few points are enough.
2. Set `size` on the room. Leave about 60 pixels around the floor and 100 above it, so the camera doesn't show too much darkness.
3. Place the doorways on the edge of the floor, and set `to_map` and `arrive_at`. While `to_map` is empty the opening is there, but nobody can leave through it.
4. Save. The collision map is written like for every other map.

## Two levels

Draw two floors above each other with a gap, and join them with `CaveStairs`. Give the lower floor a `wall_height` of about the gap. Its wall then reaches exactly up to the upper floor.

A wall over 60 pixels high is built as three rows of pillars. The row at the back goes all the way up, and the rows in front change height every few pillars. The numbers are at the top of `scripts/cave/cave_walls.gd`.

## How the walls are put together

- **Heights** change bit by bit along the wall, never in one jump. Where a wall has to reach the floor above it, or go over a doorway, the rest comes up to meet it (`_even_out`).
- **Pillars** keep some distance from each other. Pointed tips of rock still look crowded, so keep them blunt.
- **Bottoms** are never straight. Pillars that end in the dark crumble away, and the ones on the floor are half buried in dirt.
- **Edges** are hidden by rubble, moss on the ground and grass along the foot of the walls.
- **Shadows** are thrown by every bit of wall that keeps the light out, so corners are always filled. Doorways throw none.
- **Moss** grows in patches that go on from one pillar to the next.

| Script in `scripts/cave/` | Does |
| --- | --- |
| `cave_room.gd` | Joins the shapes, and finds what is solid |
| `cave_outline.gd` | Knows what is floor, and follows its edge |
| `cave_ground.gd` | Paints dirt, moss, steps and shadows |
| `cave_walls.gd` | Stands the pillars, plants and rubble around it |

## The pictures

`tools/draw_cave.py` draws everything in `assets/cave/`: the pillars with their moss, doorway rocks, plants, rubble, ground and steps. Change the script rather than the pictures, then run `python tools/draw_cave.py`. It needs Pillow and numpy.
