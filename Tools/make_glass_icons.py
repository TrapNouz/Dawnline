#!/usr/bin/env python3
"""Draws the icons of liquid glass: Dawn, the app's own, and White and Steps beside it. And the two made of lines.

    pip install numpy pillow scipy
    python3 Tools/make_glass_icons.py

Black, and one symbol in the middle. They are pictures, because Icon Composer draws its glass in a way of its own, and this look was chosen down to its last line.
"""
import json
import math
import pathlib
from multiprocessing import Pool

import numpy as np
from PIL import Image
from scipy import ndimage

ASSETS = pathlib.Path(__file__).parent.parent / "App" / "Assets.xcassets"
# Drawn twice as large, and in units of the finished picture.
SIZE, SCALE = 1024, 2
Y, X = (np.mgrid[0:SIZE * SCALE, 0:SIZE * SCALE].astype(np.float32) + 0.5) / SCALE


def light(colour):
    """Light adds up, the values of a screen do not. So everything is worked out in light."""
    return (np.array([int(colour[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255) ** 2.2


def ramp(start, end, x):
    t = np.clip((x - start) / (end - start), 0, 1)
    return t * t * (3 - 2 * t)


def gradient(t, stops):
    places, colours = [place for place, _ in stops], [light(colour) for _, colour in stops]
    return np.stack([np.interp(np.clip(t, 0, 1), places, [colour[c] for colour in colours]) for c in range(3)], -1).astype(np.float32)


def soft(values, radius):
    return ndimage.gaussian_filter(values, radius * SCALE)


def cover(depth):
    """How much of each point a shape covers. `depth` is how far inside of it the point is, less than nothing outside."""
    return np.clip(depth * SCALE + .5, 0, 1)


def over(below, above, amount):
    return below * (1 - amount)[..., None] + above * amount[..., None]


def black():
    """Not flat: the very top is a breath lighter, like the black of a screen in a lit room."""
    return (light("0D0D0F") * (1 - Y / SIZE)[..., None] ** 2.2).astype(np.float32)


# Shapes

def disc(x, y, radius):
    return radius - np.hypot(X - x, Y - y)


def bar(x, y, length, height, tilt=0):
    """A bar with round ends: how far inside of it a point is, and how far down across it."""
    c, s = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    along, across = (X - x) * c - (Y - y) * s, (X - x) * s + (Y - y) * c
    return height / 2 - np.hypot(np.clip(np.abs(along) - (length - height) / 2, 0, None), across), np.clip(across / height + .5, 0, 1)


def outward(depth):
    """Which way the edge of a shape faces."""
    dy, dx = np.gradient(soft(depth, 2.5))
    length = np.hypot(dx, dy) + 1e-6
    return -dx / length, -dy / length


def shape_of_icons(corner=290, bend=2.3):
    """The outline iOS 27 gives an icon."""
    x, y = np.abs(X - 512), np.abs(Y - 512)
    qx, qy = np.clip(x - (512 - corner), 0, None), np.clip(y - (512 - corner), 0, None)
    return np.where((qx > 0) & (qy > 0), corner - (qx ** bend + qy ** bend) ** (1 / bend), 512 - np.maximum(x, y))


def lobe(angle, middle, width):
    """Bright on one side, and falling off to both."""
    return np.exp(-(((angle - middle + 180) % 360 - 180) / width) ** 2)


# The icons

def sun_behind_the_line(sun, glow, close, wide, edge):
    """The sun, and a bar of frosted glass in front of it: dawn, and the line."""
    (sx, sy), radius, (bx, by), length, height = (512, 504), 214, (512, 630), 704, 160
    top, face = by - height / 2, disc(sx, sy, radius)
    # Its light hardly gets below the line.
    away, above = np.clip(-face, 0, None), 1 - .8 * ramp(top, top + height + 30, Y)
    ground = black() + ((np.exp(-away / 27) * close + np.exp(-away / 95) * wide) * above)[..., None] * light(glow)
    colours = gradient((Y - (sy - radius)) / (2 * radius), sun)
    # The glass hides where the sun ends below.
    picture = over(ground, colours, cover(face) * (Y < by))
    behind = over(ground, colours, cover(face))
    depth, down = bar(bx, by, length, height)
    glass, d, (nx, ny) = cover(depth), np.clip(depth, 0, None), outward(depth)
    # Frosted, and its round edge bends what lies behind it.
    bend = 66 * (1 - np.clip(d / 48, 0, 1)) ** 2.2
    place = [(Y - ny * bend) * SCALE - .5, (X - nx * bend) * SCALE - .5]
    body = np.stack([ndimage.map_coordinates(soft(behind[..., c], 25), place, order=1, mode="nearest") for c in range(3)], -1)
    body = body * (.74 - .34 * down)[..., None] + (.020 * (1.3 - down))[..., None]
    body *= (1 - .30 * np.exp(-((d - 9) / 6) ** 2))[..., None]
    # Fine lines of light along the edge, the brightest where the sun is.
    near, up, low = np.exp(-((X - sx) / 240) ** 2), np.clip(-ny, 0, 1), np.clip(ny, 0, 1)
    line = np.exp(-((d - 2.8) / 1.9) ** 2) * (.07 + up * (.20 + .95 * near) + low * (.13 + .50 * near) + nx ** 2 * .10)
    line += np.exp(-((d - 15) / 6) ** 2) * (up * .05 + low * .09) * near
    body += line[..., None] * light(edge)
    # It lies in front, so there is a soft shadow around it.
    picture *= (1 - .34 * soft(glass, 11) * (1 - glass))[..., None]
    return over(picture, body, glass)


def dawn():
    return sun_behind_the_line([(0, "FFFCF2"), (.28, "FFEBC0"), (.52, "FFBC70"), (.66, "FF8A57"), (.80, "EA4F72"), (1, "8E3FC4")], glow="FF8C4E", close=.19, wide=.012, edge="FFE8D0")


def white():
    return sun_behind_the_line([(0, "FFFFFF"), (.55, "F3F3F7"), (1, "C6C7D1")], glow="FFFFFF", close=.060, wide=.006, edge="FFFFFF")


def milky(below, depth, down, colours, lit):
    """Glass that is full of light, with a soft round edge."""
    glass, d, (nx, ny) = cover(depth), np.clip(depth, 0, None), outward(depth)
    angle, fall = np.degrees(np.arctan2(ny, nx)), (1 - np.clip(d / 30, 0, 1)) ** 2
    body = gradient(down, colours)
    body += lit[..., None] * (1 - np.clip(body, 0, 1))
    body *= (1 - fall * .30 * lobe(angle, 78, 75))[..., None]
    line = np.exp(-((d - 2.8) / 1.8) ** 2) * (.08 + .80 * lobe(angle, -112, 52) + .58 * lobe(angle, 62, 42))
    for shine in (fall * .16 * lobe(angle, -102, 70), line):
        body += (1 - np.clip(body, 0, 1)) * shine[..., None]
    return over(below, below * .03 + body * .97, glass)


def steps(size=1.25, tilt=28):
    """Three steps up to the sun, each one brighter than the one before."""
    length, height, radius, gap, rise, slide, cut = (value * size for value in (430, 126, 84, 20, 112, 64, 17))
    c, s = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    # Where they lie, seen from the sun: along the steps, and down across them.
    short = length - 2 * radius - gap
    parts = [(radius - length / 2 - 2 * slide, 2 * rise, length), (radius - length / 2 - slide, rise, length), (-radius - gap - short / 2, 0, short)]
    at = lambda along, across: (along * c + across * s, -along * s + across * c)
    ends = [(-radius, -radius), (radius, radius)]
    for along, across, long in parts:
        for end in (-1, 1):
            x, y = at(along + end * (long - height) / 2, across)
            ends += [(x - height / 2, y - height / 2), (x + height / 2, y + height / 2)]
    # In the middle, and a hair higher, which looks more like the middle.
    sx, sy = (centre - (min(end[i] for end in ends) + max(end[i] for end in ends)) / 2 for i, centre in ((0, 512), (1, 508)))
    shapes = [bar(sx + at(along, across)[0], sy + at(along, across)[1], long, height, tilt) for along, across, long in parts]
    shapes.append((disc(sx, sy, radius), np.clip((Y - sy) / (2 * radius) + .5, 0, 1)))
    away = np.clip(-shapes[-1][0], 0, None)
    picture = black() + (np.exp(-away / 27) * .050 + np.exp(-away / 95) * .005)[..., None]
    colours = [("73757F", "3F4048"), ("B9BBC5", "7C7E8A"), ("F4F4F8", "BFC0CA"), ("FFFFFF", "E4E5EC")]
    for index, ((depth, down), (first, last)) in enumerate(zip(shapes, colours)):
        # A clean gap to the one that lies on it, with corners that are not quite sharp.
        for other, _ in shapes[index + 1:]:
            round_ = 4 * size
            hole = -cut - other
            depth = np.minimum(depth, hole) - np.clip(round_ - np.abs(depth - hole), 0, None) ** 2 / round_ / 4
        picture = milky(picture, depth, down, [(0, first), (1, last)], np.exp(-away / 70) * .35)
    return picture


# Lines: a sun that sinks into water made of lines, like the time of a task in that theme

def waves(page, shine):
    """Only two colours, and nothing between them. The lines are close together at the top and get finer towards the bottom."""
    def line(number):
        deep = number * 1.5
        wave = .62 * np.sin(X / 1024 * 7.2 + 5.1 - deep * .5) + .38 * np.sin(X / 1024 * 13 + .9 + deep * .6)
        return 540 + 62 * number + 5.5 * number ** 2 + (15 + 7 * number) * wave
    picture = np.broadcast_to(light(page), (*X.shape, 3)).copy()
    sun = np.minimum(disc(512, 506, 204), line(0) - 26 - Y)
    picture = over(picture, light(shine), cover(sun))
    for number in range(6):
        # Along a slope a line would look thinner, so its height is measured across it.
        height = line(number)
        slope = np.gradient(height, axis=1) * SCALE
        near = np.abs(Y - height) / np.sqrt(1 + slope ** 2)
        picture = over(picture, light(shine), cover((13 - 1.35 * number) - near))
    return picture


def white_lines(): return waves("07070A", "FFFFFF")


def gold_lines(): return waves("0B0806", "EBCB8F")


# Files

def finish(picture):
    values = np.clip(picture, 0, None)
    values = np.clip(values / (1 + np.clip(values - .8, 0, None) * .35), 0, 1) ** (1 / 2.2)
    values = np.stack([ndimage.zoom(values[..., c], 1 / SCALE, order=1, grid_mode=True, mode="nearest") for c in range(3)], -1) if SCALE != 2 else values.reshape(SIZE, 2, SIZE, 2, 3).mean((1, 3))
    # A breath of noise, or the soft light on the black would show steps.
    noise = np.random.default_rng(1).uniform(-.5, .5, values.shape[:2])[..., None]
    return Image.fromarray(np.clip(values * 255 + .5 + noise, 0, 255).astype(np.uint8))


def in_shape(icon):
    """For the list in the app: cut out, with the fine line of light that iOS draws along the edge of an icon."""
    depth, angle = shape_of_icons(), np.degrees(np.arctan2(Y - 512, X - 512))
    line = np.exp(-((depth - 2.6) / 2.0) ** 2) * (.16 + .42 * lobe(angle, -125, 45) + .28 * lobe(angle, 55, 40))
    mask = lambda values: Image.fromarray((np.clip(values, 0, 1) * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.LANCZOS)
    picture = Image.composite(Image.new("RGB", icon.size, "white"), icon, mask(line)).convert("RGBA")
    picture.putalpha(mask(cover(depth)))
    return picture.resize((384, 384), Image.LANCZOS)


def write(folder, files, entries):
    path = ASSETS / folder
    path.mkdir(parents=True, exist_ok=True)
    for name, picture in files.items():
        picture.save(path / name, optimize=True)
    (path / "Contents.json").write_text(json.dumps({"images": entries, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


def make(draw):
    name, icon = draw.__name__.title().replace("_", ""), finish(draw())
    entry = {"idiom": "universal", "platform": "ios", "size": "1024x1024"}
    looks = [{**entry, "filename": file, **({"appearances": [{"appearance": "luminosity", "value": look}]} if look else {})}
             for file, look in (("icon.png", None), ("icon.png", "dark"), ("tinted.png", "tinted"))]
    # A tinted Home Screen colours it itself, and only wants to know how bright each part is.
    write(f"AppIcon{name}.appiconset", {"icon.png": icon, "tinted.png": icon.convert("L").convert("RGB")}, looks)
    write(f"Icon{name}.imageset", {"light.png": in_shape(icon)}, [{"idiom": "universal", "filename": "light.png", "scale": "3x"}])


if __name__ == "__main__":
    with Pool(3) as pool:
        pool.map(make, [dawn, white, steps, white_lines, gold_lines])
