"""Draws the cave art in assets/cave. Needs Pillow and numpy:

    python tools/draw_cave.py

Change a colour or shape here and run it again rather than editing the pictures:
the pillars have to keep the layout that scripts/cave/cave_walls.gd expects.
"""
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "cave"

# Dark to light. Shadows lean purple and highlights lean warm.
ROCK = ["1b121c", "2a1d29", "382834", "46333f", "56414a", "665157", "796362", "8f766f", "ad917f", "cbb096"]
FLOOR = ["614539", "735141", "7a5745", "815d49", "8f6b52", "a07b5f"]
MOSS = ["27332b", "394d33", "526d3a", "728d43", "97ab55"]
# Older moss, for patches and plants that shouldn't all be the same green.
OLD_MOSS = ["232f2c", "33483a", "47623f", "5f7c45", "84994f"]
VOID = "15101a"

# Tones of a rock, as places in ROCK. The light comes from the top left.
OUTLINE, CRACK, RIGHT, FRONT_SIDE, LEFT, TOP_SIDE, EDGE, GLINT = 0, 1, 3, 5, 6, 7, 8, 9

# Every pillar has a cell of this width in each row of pillars.png.
CELL = 32
WIDTHS = [18, 22, 15, 25, 19, 16, 23, 20, 14, 26, 17, 21]
TOP, BODY, FRONT, MOSSY = 30, 120, 52, 52


def rgb(colour):
    return tuple(int(colour[i:i + 2], 16) for i in (0, 2, 4))


def paint(tones, ramp):
    """Turns a grid of tone numbers into a picture. -1 is see-through."""
    picture = np.zeros((*tones.shape, 4), np.uint8)
    for i, colour in enumerate(ramp):
        picture[tones == i] = (*rgb(colour), 255)
    return Image.fromarray(picture)


def steps(rng, length, low, high, reach=1):
    """An offset that holds still for a while and then jumps, like broken rock."""
    result, at = [], 0
    while len(result) < length:
        result += [at] * rng.randint(low, high)
        at = max(-reach, min(reach, at + rng.choice((-1, 1))))
    return result[:length]


def grain(height, width, seed):
    """Uneven blotches from 0 to 1, a little taller than wide, like split stone."""
    noise = np.random.default_rng(seed).normal(size=(height + 16, width + 16))
    smooth = sum(np.roll(noise, i, 0) * w for i, w in zip(range(-2, 3), (1, 2, 3, 2, 1)))
    smooth = sum(np.roll(smooth, i, 1) * w for i, w in zip(range(-1, 2), (1, 2, 1)))
    smooth = smooth[8:8 + height, 8:8 + width]
    return smooth.argsort(axis=None).argsort().reshape(height, width) / smooth.size


def weather(tones, rng, seed, layers=True):
    """Adds the texture of stone to flat planes: blotches, broken layers and cracks.
    Leaves outlines alone, and never strays far from the tone that is there."""
    height, width = tones.shape
    rock = tones > CRACK
    streaks = grain(height, width, seed)
    tones[rock & (streaks > 0.78)] += 1
    tones[rock & (streaks < 0.22)] -= 1
    y = rng.randint(7, 13)
    while layers and y < height - 5: # A layer that broke off: a lit ledge over a shadow.
        at = rng.randint(1, max(1, width // 3))
        end = min(width - 1, at + rng.randint(width // 3, width * 2 // 3))
        row = y
        for x in range(at, end):
            if x % 5 == 4:
                row = max(1, min(height - 3, row + rng.choice((-1, 0, 0, 1))))
            if tones[row, x] > CRACK and tones[row + 1, x] > CRACK:
                tones[row - 1, x] = min(EDGE - 1, tones[row - 1, x] + 1) if tones[row - 1, x] > CRACK else tones[row - 1, x]
                tones[row, x] = max(CRACK + 1, tones[row, x] - 2)
                tones[row + 1, x] = max(CRACK + 1, tones[row + 1, x] - 1)
        y += rng.randint(8, 15)
    for _ in range(max(1, height // 34)): # Cracks that wander down.
        x, y = rng.randint(3, width - 4), rng.randint(2, max(2, height - 16))
        for i in range(rng.randint(6, 13)):
            if y + i >= height - 2 or not 1 < x < width - 2 or tones[y + i, x] <= CRACK:
                break
            tones[y + i, x] = CRACK + (1 if i < 2 else 0)
            if tones[y + i, x + 1] > CRACK:
                tones[y + i, x + 1] = min(EDGE - 1, tones[y + i, x + 1] + 1)
            if rng.random() < 0.35:
                x += rng.choice((-1, 1))
    tones[rock] = np.clip(tones[rock], CRACK, GLINT)


def outlined(tones):
    """Gives the whole shape one outline, a single pixel wide."""
    mask = np.pad(tones >= 0, 1)
    inner = mask[1:-1, 1:-1] & mask[:-2, 1:-1] & mask[2:, 1:-1] & mask[1:-1, :-2] & mask[1:-1, 2:]
    tones[(tones >= 0) & ~inner] = OUTLINE
    return tones


class Pillar:
    """A rock pillar: a flat top seen from above, and three faces below it."""

    def __init__(self, width, seed):
        rng = self.rng = random.Random(seed)
        self.width, self.seed = width, seed
        self.depth = depth = round(width * 0.36) + rng.randint(2, 3)
        a, b = round(width * rng.uniform(0.2, 0.32)), round(width * rng.uniform(0.68, 0.8))
        self.folds = (a, b)
        mask = Image.new("1", (width, depth))
        ImageDraw.Draw(mask).polygon([
            (0, round(depth * rng.uniform(0.4, 0.6))), (a, 0), (b, rng.choice((0, 0, 1))),
            (width - 1, round(depth * rng.uniform(0.4, 0.55))), (b, depth - 1), (a, depth - 1),
        ], fill=1, outline=1)
        self.top = np.array(mask)

    def lip(self, x):
        """The row where the top ends and the faces begin."""
        return int(np.flatnonzero(self.top[:, x])[-1])

    def faces(self, height, seed):
        rng, width = self.rng, self.width
        tones = np.zeros((height, width), int)
        a, b = self.folds
        left, right = steps(rng, height, 5, 14), steps(rng, height, 5, 14)
        for y in range(height):
            x1, x2 = a + left[y], b + right[y]
            tones[y, :x1], tones[y, x1:x2], tones[y, x2:] = LEFT, FRONT_SIDE, RIGHT
        weather(tones, rng, seed)
        for y in range(height): # The folds between the faces.
            x1, x2 = a + left[y], b + right[y]
            if tones[y, x1] > CRACK and (y // 6 + self.seed) % 4:
                tones[y, x1] = TOP_SIDE
            if tones[y, x2] > CRACK:
                tones[y, x2] = RIGHT - 1
        tones[:, 0] = tones[:, -1] = OUTLINE
        return tones

    def capped(self, tones):
        """Puts the flat top on the faces, and cuts away what is beside it."""
        rng, width = self.rng, self.width
        a, b = self.folds
        for x in range(width):
            tones[:self.lip(x) + 1, x] = -1
        flat = np.full(self.top.shape, -1)
        flat[self.top] = TOP_SIDE
        for y, x in np.argwhere(self.top):
            if x > b - 1 + (y % 3 == 0):
                flat[y, x] = TOP_SIDE - 1
        for _ in range(2 + width // 9): # Pits and scratches.
            x, y = rng.randint(3, width - 6), rng.randint(2, self.depth - 3)
            tone = rng.choice((LEFT, LEFT, EDGE))
            for dx in range(rng.randint(2, 4)):
                if flat[y, x + dx] > 0:
                    flat[y, x + dx] = tone
        area = tones[:self.depth]
        area[self.top] = flat[self.top]
        outlined_top = outlined(tones.copy())
        for x in range(1, width - 1): # The front edge catches the light.
            lip = self.lip(x)
            if outlined_top[lip, x] != OUTLINE:
                tones[lip, x] = GLINT if a <= x <= (a + b) // 2 else EDGE if x < b else TOP_SIDE
                tones[lip + 1, x] = max(CRACK + 1, tones[lip + 1, x] - 2)
        for x in range(2, width - 2): # So does the far edge, a little.
            first = int(np.flatnonzero(self.top[:, x])[0])
            if first + 1 < self.lip(x) - 1 and x < (a + b) // 2:
                tones[first + 1, x] = EDGE
        # The bottom row goes on into the next piece, so it gets no outline.
        closed = outlined(np.vstack([tones, tones[-1:]]))[:-1]
        return closed


def pillars():
    """A row each for the upper part, the faces from the floor up, whole pillars
    that run down into the dark, and three rows of moss: a little, a lot, and what
    climbs up from the floor."""
    rows = (TOP, BODY, FRONT, MOSSY, MOSSY, TOP)
    sheet = Image.new("RGBA", (CELL * len(WIDTHS), sum(rows)))
    for i, width in enumerate(WIDTHS):
        pillar = Pillar(width, 100 + i * 7)
        rng = pillar.rng
        x = i * CELL + (CELL - width) // 2

        sheet.paste(paint(pillar.capped(pillar.faces(TOP, i)), ROCK), (x, 0))

        body = pillar.faces(BODY, 50 + i)
        edge = steps(rng, width, 2, 4, 2)
        for bx in range(1, width - 1): # Darker towards the floor, with a ragged edge.
            for by in range(BODY - 16 - edge[bx], BODY):
                if body[by, bx] > CRACK:
                    body[by, bx] = max(CRACK + 1, body[by, bx] - (2 if by > BODY - 8 - edge[bx] else 1))
        chips = steps(rng, width, 2, 5, 1)
        for bx in range(width): # The sides of the foot are further back than its front.
            a, b = pillar.folds
            back = (a - bx) / a if bx < a else (bx - b) / (width - b) if bx > b else 0
            body[BODY - 1 - round(back * pillar.depth * 0.5) - (chips[bx] == 1):, bx] = -1
        foot = outlined(np.vstack([body[:1], body]))[1:] # No outline at the top, it goes on there.
        sheet.paste(paint(foot, ROCK), (x, TOP))

        front = pillar.capped(pillar.faces(FRONT, 90 + i))
        sheet.paste(into_the_dark(front, pillar, rng), (x, TOP + BODY))

        y = TOP + BODY + FRONT
        sheet.paste(paint(mossy(pillar, rng, False), MOSS if i % 3 else OLD_MOSS), (x, y))
        sheet.paste(paint(mossy(pillar, rng, True), OLD_MOSS if i % 3 == 1 else MOSS), (x, y + MOSSY))
        sheet.paste(paint(climbing(pillar, rng), MOSS if i % 2 else OLD_MOSS), (x, y + MOSSY * 2))
    return sheet


def into_the_dark(tones, pillar, rng):
    """Lets the lower part of a pillar crumble away into the dark. Nowhere may this
    leave a straight line, so every few columns fade and end at their own height."""
    height, width = tones.shape
    fade, end = steps(rng, width, 1, 3, 4), steps(rng, width, 1, 2, 3)
    length = rng.randint(33, 40)
    for x in range(width):
        tones[max(pillar.depth + 6, length + end[x] - int(abs(x - width / 2) * 0.5)):, x] = -1
    picture = np.array(paint(outlined(tones), ROCK)).astype(float)
    speckle = grain(height, width, pillar.seed + 9)
    for x in range(width):
        for y in range(height):
            depth = y - pillar.depth - 5 - fade[x] + (speckle[y, x] - 0.5) * 9
            gone = min(1.0, max(0, depth // 4) / 6)
            picture[y, x, :3] += (np.array(rgb(VOID)) - picture[y, x, :3]) * gone
    return Image.fromarray(picture.round().astype(np.uint8))


def moss_tones(tones, rng):
    """Shades a flat shape of moss: lit tufts on top, dark along the lower edge."""
    height, width = tones.shape
    shape = tones >= 0
    clumps = grain(height, width, rng.randrange(999))
    for y, x in np.argwhere(shape):
        above = y > 0 and shape[y - 1, x]
        below = [y + i < height and shape[y + i, x] for i in (1, 2, 3)]
        if not below[0]:
            tones[y, x] = 0
        elif not below[1] or (clumps[y, x] < 0.2 and above):
            tones[y, x] = 1
        elif not above:
            tones[y, x] = 4 if clumps[y, x] > 0.4 else 3
        else:
            tones[y, x] = 3 if clumps[y, x] > 0.72 else 2 if clumps[y, x] < 0.5 or not below[2] else 3
    return tones


def mossy(pillar, rng, much):
    """Moss that lies on a top and hangs over its front edge."""
    width = pillar.width
    tones = np.full((MOSSY, width), -1)
    if much:
        start, end = rng.randint(1, 3), width - rng.randint(1, 3)
    else:
        start = rng.randint(1, width // 3)
        end = min(width - 1, start + rng.randint(width // 2, width * 3 // 4))
    back, hang, left = steps(rng, width, 2, 4, 2), 0, 0
    for x in range(start, end):
        if left == 0: # Hangs in strands that are a few pixels wide.
            left = rng.randint(2, 4)
            hang = rng.choice((3, 5, 8, 12, 17, 22) if much else (1, 2, 3, 5, 7))
        left -= 1
        lip = pillar.lip(x)
        edge = int(np.flatnonzero(pillar.top[:, x])[0]) + 1
        away = abs((x - start) / max(1, end - 1 - start) * 2 - 1) ** 2 # A small patch is round.
        first = max(edge, edge + 1 + back[x] + (2 if x in (start, end - 1) else 0) if much else round(lip - 6 + back[x] + away * 5))
        tones[first:min(MOSSY, lip + (hang if much else round(hang * (1 - away))) + 1), x] = 0
    return moss_tones(tones, rng)


def climbing(pillar, rng):
    """Moss on the lowest part of the faces, highest in the middle of the patch."""
    width = pillar.width
    tones = np.full((TOP, width), -1)
    middle, reach = rng.uniform(0.2, 0.8) * width, rng.randint(9, 20)
    ragged = steps(rng, width, 1, 3, 2)
    for x in range(1, width - 1):
        tall = round(reach * max(0.0, 1 - (abs(x - middle) / (width * 0.62)) ** 2)) + ragged[x]
        a, b = pillar.folds
        back = (a - x) / a if x < a else (x - b) / (width - b) if x > b else 0
        bottom = TOP - 1 - round(back * pillar.depth * 0.5)
        if tall > 2:
            tones[bottom - tall:bottom, x] = 0
    return moss_tones(tones, rng)


def block(width, height, seed):
    """A rough rock: a lit top, a front, and a side that faces away."""
    rng = random.Random(seed)
    w, h = width - 1, height - 1
    corner = lambda x, y: (x * w + rng.uniform(-1, 1), y * h + rng.uniform(-1, 1))
    outline = [corner(*at) for at in ((0.02, 0.3), (0.25, 0.02), (0.72, 0.0), (0.98, 0.25), (1.0, 0.75), (0.8, 1.0), (0.18, 1.0), (0.0, 0.72))]
    mask = Image.new("1", (width, height))
    ImageDraw.Draw(mask).polygon(outline, fill=1)
    mask = np.pad(np.array(mask), 1).astype(np.uint8) * 255
    mask = Image.fromarray(mask).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3)) # No loose pixels.
    mask = np.array(mask)[1:-1, 1:-1] > 0
    brow, turn = steps(rng, width, 3, 6), steps(rng, height, 3, 6)
    tones = np.full((height, width), -1)
    lip = [round(height * 0.3) + brow[x] + max(0, abs(x - w // 2) - w // 4) // 2 for x in range(width)]
    for y, x in np.argwhere(mask):
        tones[y, x] = RIGHT if x >= round(width * 0.7) + turn[y] else LEFT if x < width * 0.22 else FRONT_SIDE
        if y > height * 0.8:
            tones[y, x] -= 1
    weather(tones, rng, seed, height > 20)
    for y, x in np.argwhere(mask):
        if y < lip[x]:
            tones[y, x] = TOP_SIDE
        elif y == lip[x]:
            tones[y, x] = EDGE if x < width * 0.7 else LEFT
    return outlined(tones)


def place(tones, piece, x, y):
    part = tones[y:y + piece.shape[0], x:x + piece.shape[1]]
    part[piece >= 0] = piece[:part.shape[0], :part.shape[1]][piece >= 0]


# The doorway in the picture: 40 pixels wide, standing on the bottom edge.
DOOR = (92, 72)
# The part of the opening where the floor can still be seen.
DOOR_DARK = 16


def doorway():
    """The rocks around a doorway, and the darkness inside it."""
    width, height = DOOR
    rocks = np.full((height, width), -1)
    left, right = width // 2 - 20, width // 2 + 20
    for x, y, w, h, seed in (
        (left - 20, 26, 22, 22, 5), (right - 2, 24, 21, 24, 6),
        (left - 13, 9, 23, 21, 1), (right - 9, 11, 22, 20, 2),
        (left + 4, 5, 34, 17, 14),
        (left - 22, 44, 25, 28, 9), (right - 2, 46, 23, 26, 10),
    ):
        place(rocks, block(w, h, seed), x, y)
    inside = Image.new("RGBA", DOOR)
    draw = ImageDraw.Draw(inside)
    draw.rectangle((left - 6, 14, right + 6, height - 1), fill=(*rgb(VOID), 255))
    picture = np.array(inside)
    speckle = grain(DOOR_DARK, width, 3)
    for y in range(DOOR_DARK): # The floor fades into it, a few pixels at a time.
        light = np.clip((y + (speckle[y] - 0.5) * 5) / (DOOR_DARK - 3), 0, 1)
        row = picture[height - DOOR_DARK + y]
        row[:, 3] = np.where(row[:, 3] > 0, 255 - np.round(light * 5) * 51, 0)
    return paint(rocks, ROCK), Image.fromarray(picture)


def vine(length, seed):
    """A hanging strand with leaves on both sides."""
    rng = random.Random(seed)
    tones = np.full((PLANT, 11), -1)
    x, side = 5, 1
    for y in range(length):
        if y % 5 == 4:
            x = max(4, min(6, x + rng.choice((-1, 0, 1))))
        tones[y, x] = 1
        if y % 3 == 1 and y < length - 1:
            side = -side if rng.random() < 0.8 else side
            size = 3 if y < length * 0.35 else 2 if y < length * 0.75 else 1
            for i in range(1, size + 1):
                tones[y, x + side * i] = 3 if side < 0 else 2
                tones[y + 1, x + side * i] = 1 if i == size else 2
            if rng.random() < 0.5 and y > 0:
                tones[y - 1, x + side] = 4 if side < 0 else 3
    return tones


def tuft(seed, blades, tall, spread):
    """Grass at the foot of a wall: blades that bend away from the middle."""
    rng = random.Random(seed)
    tones = np.full((PLANT, 22), -1)
    order = list(range(blades))
    rng.shuffle(order)
    for i in order:
        lean = (i / max(1, blades - 1) - 0.5) * 2
        foot = 10.5 + lean * spread * 0.45
        reach, high = lean * spread * 0.6 + rng.uniform(-0.8, 0.8), tall * (1 - abs(lean) * 0.45) * rng.uniform(0.75, 1.1)
        for step in range(16):
            t = step / 15
            x, y = round(foot + reach * t * t), round(PLANT - 1 - high * (1.25 * t - 0.25 * t * t))
            if 0 <= x < 22 and y >= 0:
                tones[y, x] = 0 if t < 0.12 else 1 if t < 0.35 else 4 if t > 0.8 and lean < 0.3 else 3 if lean < 0.35 else 2
    return tones


def leaves(seed):
    """A low plant with round leaves."""
    rng = random.Random(seed)
    tones = np.full((PLANT, 22), -1)
    for i in range(rng.randint(6, 8)):
        x, y = round(11 + rng.uniform(-6, 6)), PLANT - 3 - rng.randint(0, 5)
        size = rng.choice((1, 1, 2))
        for dy in range(-size, size + 1):
            for dx in range(-size - 1, size + 2):
                if abs(dx) + abs(dy) <= size + 1:
                    tones[y + dy, x + dx] = 0 if dy == size else 4 if dy < 0 and dx < 0 else 3 if dy <= 0 else 1
    return tones


# Heights of the pictures in plants.png, and how many there are of each kind.
PLANT = 56
VINES = (14, 22, 30, 38, 47, 55, 26, 34)
TUFTS = ((5, 6, 7), (7, 9, 9), (9, 11, 12), (6, 14, 8), (11, 8, 16), (8, 16, 11), (4, 5, 5), (12, 13, 16))


def plants():
    """Vines of 11 pixels wide, then grass and low plants of 22, all standing on
    the bottom edge except for the vines, which hang from the top."""
    pictures = [paint(vine(length, 60 + i), OLD_MOSS if i % 3 == 1 else MOSS) for i, length in enumerate(VINES)]
    pictures += [paint(tuft(80 + i, *shape), OLD_MOSS if i % 3 == 2 else MOSS) for i, shape in enumerate(TUFTS)]
    pictures += [paint(leaves(95 + i), (MOSS, OLD_MOSS)[i % 2]) for i in range(4)]
    return side_by_side(pictures)


def side_by_side(pictures):
    sheet = Image.new("RGBA", (sum(p.width for p in pictures), max(p.height for p in pictures)))
    x = 0
    for picture in pictures:
        sheet.paste(picture, (x, 0))
        x += picture.width
    return sheet


# Stones that broke off the walls. Each stands on the bottom of its own 18x14 cell.
RUBBLE = ((16, 12), (14, 11), (13, 9), (12, 10), (11, 8), (10, 8), (10, 6), (9, 7), (8, 6), (7, 5), (7, 6), (6, 4), (6, 5), (5, 4), (4, 3), (5, 3))


def rubble():
    cells = []
    for i, (width, height) in enumerate(RUBBLE):
        cell = np.full((14, 18), -1)
        place(cell, stone(width, height, 300 + i), (18 - width) // 2, 14 - height)
        cells.append(paint(cell, ROCK))
    return side_by_side(cells)


def stone(width, height, seed):
    """A small stone: a corner or two knocked off, a lit top and a dark foot."""
    rng = random.Random(seed)
    tones = np.full((height, width), -1)
    cut = [rng.randint(1, max(1, height // 3)) for _ in range(4)]
    turn, brow = round(width * rng.uniform(0.6, 0.75)), max(1, round(height * rng.uniform(0.35, 0.5)))
    for y in range(height):
        up, down = max(0, cut[0] - y), max(0, cut[2] - (height - 1 - y))
        first, last = max(up, down), width - max(max(0, cut[1] - y), max(0, cut[3] - (height - 1 - y)))
        for x in range(first, last):
            slope = brow + (1 if x > turn else 0) - (1 if x < width // 4 and brow > 1 else 0)
            tones[y, x] = TOP_SIDE if y < slope else EDGE if y == slope and x < turn else RIGHT if x >= turn else FRONT_SIDE
    if height > 5:
        fine = grain(height, width, seed)
        tones[(tones > CRACK) & (fine < 0.2)] -= 1
        return outlined(tones)
    tones[-1][tones[-1] >= 0] = CRACK + 1 # Too small for an outline all the way round.
    return tones


def patches():
    """Moss that lies flat on the ground, in cells of 40x24."""
    cells = []
    for i in range(8):
        noise = soft_noise(64, 1.6, 40 + i)[:24, :40]
        y, x = np.mgrid[:24, :40]
        inside = 1 - np.hypot((x - 19.5) / 20, (y - 11.5) / 12)
        tones = np.where(noise * 0.75 + inside * 0.7 > 0.72, 1, -1)
        shape = tones >= 0
        fine = grain(24, 40, 70 + i)
        tones[shape & (fine > 0.55)] = 2
        tones[shape & (fine > 0.88)] = 3
        tones[~shape & (fine > 0.86) & (inside > 0.12)] = 1 # It thins out at the edge.
        cells.append(paint(tones, OLD_MOSS if i % 2 else MOSS))
    return side_by_side(cells)


def soft_noise(size, scale, seed):
    """Smooth noise from 0 to 1 that repeats at the edges."""
    noise = np.random.default_rng(seed).normal(size=(size, size))
    fx, fy = np.meshgrid(np.fft.fftfreq(size), np.fft.fftfreq(size))
    noise = np.fft.ifft2(np.fft.fft2(noise) * np.exp(-((fx ** 2 + fy ** 2) * scale ** 2) * 20)).real
    return noise.argsort(axis=None).argsort().reshape(size, size) / size ** 2


FLOOR_SIZE = 256


def ground():
    size = FLOOR_SIZE
    rng = random.Random(5)
    patches = soft_noise(size, 4, 1) * 0.7 + soft_noise(size, 1.2, 2) * 0.3
    tones = np.full((size, size), 2)
    tones[patches < 0.3] = 1
    tones[patches > 0.7] = 3
    def dot(x, y, tone):
        tones[y % size, x % size] = tone
    for _ in range(420): # Scuffs in the dirt.
        x, y, dark = rng.randrange(size), rng.randrange(size), rng.random() < 0.5
        for i in range(rng.randint(1, 4)):
            dot(x + i, y, 0 if dark else 4)
        if rng.random() < 0.4:
            dot(x + rng.randint(1, 3), y + 1, 0 if dark else 4)
    for _ in range(70): # Grit pressed into it.
        x, y = rng.randrange(size), rng.randrange(size)
        for i in range(3):
            dot(x + i, y + 1, 4)
            dot(x + i, y + 2, 0)
        dot(x, y, 5), dot(x + 1, y, 5)
    return paint(tones, FLOOR)


# Loose slabs, in cells of this size. The first half of each row is the widest.
SLAB = (48, 18)
SLABS = (44, 40, 36, 33, 30, 27, 24, 21, 18, 15)


def slab(width, seed):
    """A worn step: a flat tread with a broken front edge, and a low face under it."""
    rng = random.Random(seed)
    tread, face = 8, 5
    back, front = steps(rng, width, 3, 7, 1), steps(rng, width, 3, 8, 1)
    ends = [2, 1, 0] if rng.random() < 0.5 else [3, 1, 1, 0]
    tones = np.full((SLAB[1], width), -1)
    for x in range(width):
        near = min(x, width - 1 - x)
        off = ends[near] if near < len(ends) else 0
        first, lip = 2 + back[x] + off, 2 + tread + front[x] - off
        last = lip + face - (off + 1) // 2
        tones[first:last, x] = TOP_SIDE
        tones[lip:last, x] = LEFT if x < 3 else RIGHT if x > width - 5 else FRONT_SIDE - 1
    weather(tones, rng, seed, False)
    for x in range(1, width - 1):
        near = min(x, width - 1 - x)
        off = ends[near] if near < len(ends) else 0
        lip = 2 + tread + front[x] - off
        for y in range(2 + back[x] + off, lip): # Calm on top, with only a few scratches.
            tones[y, x] = TOP_SIDE
        tones[lip - 1, x] = GLINT if x < width * 0.6 and x % 7 else EDGE
        tones[lip, x] = RIGHT - 1
    for _ in range(width // 7):
        x, y = rng.randint(3, width - 6), rng.randint(4, 7)
        tones[y, x:x + rng.randint(2, 4)] = rng.choice((LEFT, LEFT, EDGE))
    return outlined(tones)


def slabs():
    """Two of every width."""
    cells = []
    for i, width in enumerate(SLABS * 2):
        cell = np.full((SLAB[1], SLAB[0]), -1)
        place(cell, slab(width, 200 + i), (SLAB[0] - width) // 2, 0)
        cells.append(paint(cell, ROCK))
    return side_by_side(cells)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    around, inside = doorway()
    for name, picture in {
        "pillars": pillars(), "plants": plants(), "door_rocks": around, "door_inside": inside,
        "floor": ground(), "rubble": rubble(), "patches": patches(), "slabs": slabs(),
    }.items():
        picture.save(OUT / f"{name}.png", optimize=True)
