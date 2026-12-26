"""Draws the ground surfaces for the level editor in assets/surfaces. Needs Pillow
and numpy:

    python tools/draw_surfaces.py

Each is a picture of 256x256 pixels that repeats without a visible seam. Any other
picture of that size in the folder can be painted with too. dirt.png is the ground
of the caves.
"""
import random
from pathlib import Path

import numpy as np

from draw_cave import FLOOR, FLOOR_SIZE as SIZE, MOSS, OLD_MOSS, ground, paint, soft_noise

OUT = Path(__file__).resolve().parent.parent / "assets" / "surfaces"

# Dark to light, like the colours in draw_cave.py.
MUD = ["3b2a2e", "453235", "4f3a3a", "594341", "664e49", "7d6259"]
GRAVEL = ["4a3c40", "5a494b", "6a5757", "7a6663", "8f7a72", "ab9585"]
SAND = ["a06d48", "b27d52", "c08b5c", "cb9868", "d8a978", "e8c193"]
STONE = ["3a2d35", "4c3d44", "5d4c52", "68565a", "766363", "8f7b76"]
GRASS = ["33502f", "3f6135", "4b723b", "578141", "6e9a4c", "8fb85f"]
DRY_GRASS = ["5f5634", "716639", "82753f", "918347", "aa9b55", "c6b66d"]


def blotches(seed, dark=0.3, light=0.7):
    """Large, calm patches of three tones."""
    noise = soft_noise(SIZE, 4, seed) * 0.7 + soft_noise(SIZE, 1.2, seed + 1) * 0.3
    tones = np.full((SIZE, SIZE), 2)
    tones[noise < dark] = 1
    tones[noise > light] = 3
    return tones


def dot(tones, x, y, tone):
    tones[y % SIZE, x % SIZE] = tone


def places(rng, count):
    return ((rng.randrange(SIZE), rng.randrange(SIZE)) for _ in range(count))


def blades(seed, count):
    """Short grass: little strokes with a lit tip, standing in loose groups."""
    rng = random.Random(seed)
    tones = blotches(seed)
    for x, y in places(rng, count):
        for i in range(rng.randint(1, 3)):
            left, tall = x + i * 2 + rng.randint(0, 1), rng.randint(2, 4)
            for up in range(tall):
                dot(tones, left, y - up, 4 if up == tall - 1 else 3)
            dot(tones, left + 1, y, 0 if rng.random() < 0.6 else 1)
    for x, y in places(rng, count // 9):
        dot(tones, x, y, 5)
    return tones


def tufts(seed, count):
    """Moss: round cushions, lit from the top left."""
    rng = random.Random(seed)
    tones = np.minimum(blotches(seed), 2)
    for x, y in places(rng, count):
        wide = rng.randint(2, 5)
        for i in range(wide):
            dot(tones, x + i, y, 3)
            dot(tones, x + i + 1, y + 1, 1)
        dot(tones, x, y - 1, 3)
        if rng.random() < 0.3:
            dot(tones, x + 1, y - 1, 4)
        dot(tones, x + wide, y + 1, 0)
    return tones


def pebbles(seed, count, sizes):
    rng = random.Random(seed)
    tones = blotches(seed)
    for x, y in places(rng, count):
        wide, tall = rng.choice(sizes)
        for dy in range(tall):
            for dx in range(wide):
                corner = dx in (0, wide - 1) and dy in (0, tall - 1) and wide > 2
                if not corner:
                    dot(tones, x + dx, y + dy, 5 if dy == 0 and dx < wide - 1 else 4 if dx < wide - 1 else 3)
        for dx in range(wide):
            dot(tones, x + dx, y + tall, 0)
    return tones


def ripples(seed):
    """Sand: short crests that catch the light, with grains between them."""
    rng = random.Random(seed)
    tones = blotches(seed)
    for x, y in places(rng, 150):
        for i in range(rng.randint(5, 14)):
            dot(tones, x + i, y + (i // 5) % 2, 4)
            dot(tones, x + i, y + 1 + (i // 5) % 2, 1)
    for x, y in places(rng, 300):
        dot(tones, x, y, rng.choice((0, 4, 5)))
    return tones


def slabs(seed):
    """Bare rock: big plates with cracks where they meet."""
    rng = np.random.default_rng(seed)
    points = rng.uniform(0, SIZE, (46, 2))
    y, x = np.mgrid[:SIZE, :SIZE]
    wave = soft_noise(SIZE, 9, seed + 3) * 26
    away = []
    for px, py in points:
        dx = np.abs(x + wave - px) % SIZE
        dy = np.abs(y + wave - py) % SIZE
        away.append(np.hypot(np.minimum(dx, SIZE - dx), np.minimum(dy, SIZE - dy) * 1.5))
    away = np.stack(away)
    order = np.sort(away, axis=0)
    edge = order[1] - order[0]
    tones = np.where(away.argmin(axis=0) % 3 == 0, 3, 2)
    tones[blotches(seed) == 1] -= 1
    crack = edge < 1.6
    tones[np.roll(crack, 1, 0) & ~crack] = 4
    tones[crack] = 0
    return tones


def wet(seed):
    """Mud: smooth, with a few wet glints."""
    rng = random.Random(seed)
    tones = blotches(seed, 0.35, 0.72)
    for x, y in places(rng, 130):
        for i in range(rng.randint(3, 9)):
            dot(tones, x + i, y, 4)
            dot(tones, x + i + 1, y + 1, 0)
    for x, y in places(rng, 45):
        dot(tones, x, y, 5)
        dot(tones, x + 1, y, 5)
    return tones


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, picture in {
        "dirt": ground(),
        "mud": paint(wet(11), MUD),
        "gravel": paint(pebbles(21, 900, ((2, 1), (3, 2), (2, 2), (4, 3), (3, 3))), GRAVEL),
        "sand": paint(ripples(31), SAND),
        "stone": paint(slabs(41), STONE),
        "moss": paint(tufts(51, 1500), OLD_MOSS),
        "grass": paint(blades(61, 1100), GRASS),
        "dry_grass": paint(blades(71, 900), DRY_GRASS),
    }.items():
        picture.save(OUT / f"{name}.png", optimize=True)
