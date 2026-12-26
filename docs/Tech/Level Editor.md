---
tags: [tech]
status: done
---
# Level Editor

Where the rooms of the [[Mining Cave]] are made, and any place after them. Press **Level Editor** at the top right in Godot. It opens in a window of its own and works on the files in `levels/`.

What you see is drawn by the same code as the game. **Save** writes the level, and also `shared/maps/<name>.json`, which tells the server and the game what is solid. Export the web build again after changing a level.

## Moving around

| | |
| --- | --- |
| Mouse wheel | Zoom |
| Middle button, or Space and drag | Move the view |
| F | Show the whole level |
| 1 to 9 | Pick a tool |
| Ctrl + wheel, or [ and ] | Size of the brush |
| Ctrl+Z, Ctrl+Y | Undo, redo |
| Ctrl+C, X, V, D, A | Copy, cut, paste (also in another level), duplicate, pick everything |
| G, N, C | Grid, snap, show what is solid |

## The tools

1. **Select and move.** Drag things, or nudge them with the arrow keys. Up is back into the scene, down is forward. Ctrl + up/down changes the height of pillars, and Page up/down what is drawn in front without moving it. Double-click picks a whole wall. With several pillars picked, **Slope from left/to right** makes them rise from one end to the other.
2. **Ground.** Left adds ground, right takes it away. *Paint only on ground* changes the surface and keeps the shape. Less than 100% **Cover** paints natural patches, for example grass on dirt. *Smooth the edge* rounds off a ragged shape.
3. **Paint walls.** Drag along the edge of the ground. **Height** and **Slope** decide how high the wall starts and how much it rises along the way. **Forward / back** moves it off the edge, and **Rows** puts higher rows behind it. *Fit to the room* keeps the front low, so that walls never hide anyone. Turn off *Follow the edge* to build anywhere. **Build walls around all ground** does a whole room at once.
4. **Single pillars.** Left places one, right removes one.
5. **Shape walls.** A brush for walls that are there: raise, lower, even out, push back, pull forward, more or less moss, other looks.
6. **Scatter.** Plants, stones and moss patches.
7. **Steps.** Drag from an upper floor to a lower one.
8. **Place things.** Props, doorways, arrival markers, the start point, invisible walls.
9. **Walk around.** Try the level with the game's own rules. Red is solid.

Under the tool are the settings of whatever is picked. Below that you can hide or lock layers, change the colour of the darkness, and use **stamps**: things you saved to use again in any level.

## What is solid

Everything without ground, and the foot of every pillar and prop. So a wall you move takes its collision along. A pillar at the edge of the ground *runs into the dark*, others stand on their foot. That is picked for you when you place or move one.

## Connecting levels

1. In the level you leave, place an *Opening in a wall* (at the back), a *Passage into the dark* (the other sides) or an *Exit area* (anywhere).
2. In the level you enter, place an *Arrival marker* outside its doorways, and save that level.
3. Back in the first one, pick where the doorway leads and arrives. Until then it stays closed.

Problems show up on the right. The ones in yellow are safe to leave. The ones in red would keep the server from starting, so the level is saved, but the game keeps the last version of its walls until they are put right.

## Adding to it

| New | Do this |
| --- | --- |
| Surface | Put a picture of 256x256 pixels that repeats in `assets/surfaces/`. `tools/draw_surfaces.py` draws the ones that are there |
| Prop | As in [[Art Style]]. Every scene in `scenes/props/` can be placed |
| Setting on a thing | Add a field to its kind in `scripts/level/level_kinds.gd`, and use it where it matters. The panel and the file follow by themselves, and levels that don't have it get its usual value |
| Kind of thing | An entry in `level_kinds.gd`, its look in `level_art.gd` and, if it is solid, a line in `level_solids.gd` |
| Tool | A script in `tools/level_editor/tools/` that extends `tool.gd`, listed in `level_editor.gd` |

## Where the code is

| Path | Does |
| --- | --- |
| `scripts/level/level.gd` | Reads and writes a level |
| `scripts/level/level_view.gd` | Draws it, in the game and in the editor |
| `scripts/level/level_solids.gd` | Finds what is solid, and what is wrong |
| `tools/level_editor/` | The editor. Never part of an exported game |

Work that wasn't saved is kept every 20 seconds, and offered the next time you open that level.
