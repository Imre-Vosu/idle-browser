---
tags: [tech, art]
status: done
---
# Art Style

Simple pixel art seen from a three-quarter view above, a little like Stardew Valley.

## Rules

- Tiles are 16x16 pixels. A character is about 30 pixels tall.
- A dark, tinted outline around everything, never pure black.
- Light comes from the top left, in a few flat tones. Shadows fall to one side only: below a wall at the back and beside a wall on the left, never on both sides of a room.
- **Never draw light as a glow.** No soft circles around lamps, no visible rings.
- Add only what was asked for. An empty floor is better than random props.
- Nothing is scaled or rotated, so all pixels are the same size.
- No long straight edges where two things meet. Break them up with ragged pixels, rubble or grass.

## Characters

- Plain white, with a small simple head narrower than the shoulders, and small arms and legs.
- From the side it is a true profile, with one eye near the front of the face.
- [[Helmets]] are the only gear that shows.
- `character.png` has a row for front, right side and back. Two columns are standing and four are walking. Left is the right side mirrored.
- If the head moves in a new frame, update `HEAD_OFFSET` in `scripts/character.gd` so that helmets follow it.

## Places

| Place | Look |
| --- | --- |
| [[Desert Town]] | Warm sand, red sandstone, pale clay, patched grey metal |
| [[Mining Cave]] | Brown earth, walls of purple-brown rock pillars in different heights, patches of moss, vines and grass |
| Green planet, later | Rounded, leafy trees and low bushes, already drawn |

## Rock pillars

Cave walls are pillars standing side by side. What makes them work:

- One clean dark outline around the whole pillar, and a flat, calm top. Nothing may show behind the corners of the top.
- Texture on the faces: blotches, broken layers and a few cracks.
- Neighbours differ in width and height, but stay tidy. Interlocking chunks were tried and looked messy.
- Heights change gradually, and pillars don't crowd together.
- Every bottom is jagged. A mix of jagged and straight ends looks like a mistake.

## Adding a prop

Save the picture in `assets/sprites/props/`, then copy a similar scene in `scenes/props/`. Props that can hide a player belong in the group `tall`, which makes them see-through when you walk behind them.

The font is Jersey 10.
