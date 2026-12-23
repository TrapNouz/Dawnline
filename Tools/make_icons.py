#!/usr/bin/env python3
"""Draws the app icons as Icon Composer files, so iOS adds the glass itself.

    python3 Tools/make_icons.py

AppIcon and AppIconGlass follow the Home Screen (light or dark), the other two keep their look. All can be chosen in the app's settings.
"""
import json
import math
import pathlib
import shutil

APP = pathlib.Path(__file__).parent.parent / "App"
HORIZON, RADIUS = 668, 1365


def points(values):
    return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in values)


def horizon(x, lift=0.0):
    return HORIZON + RADIUS - math.sqrt((RADIUS + lift) ** 2 - (x - 512) ** 2)


def wave(x):
    return horizon(x, -17 * math.cos((x - 512) / 38))


def sun():
    ring = []
    for i in range(360):
        a = math.radians(i)
        r = 236 * (1 + 0.055 * math.cos(9 * a))
        ring.append((512 + r * math.sin(a), 640 - r * math.cos(a)))
    return points(ring) + "Z"


def ground():
    top = [(x, wave(x)) for x in range(-40, 1065, 4)]
    return points(top + [(1064, 1064), (-40, 1064)]) + "Z"


def line(width=42):
    upper, lower = [], []
    for x in range(-40, 1065, 4):
        slope = (wave(x + 1) - wave(x - 1)) / 2
        length = math.hypot(1, slope)
        dx, dy = -slope / length * width / 2, width / 2 / length
        upper.append((x - dx, wave(x) - dy))
        lower.append((x + dx, wave(x) + dy))
    return points(upper + lower[::-1]) + "Z"


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}</svg>\n'


GLOW = ('<defs><radialGradient id="g"><stop offset="0" stop-color="#fff3d6" stop-opacity="0.95"/>'
        '<stop offset="0.45" stop-color="#ffdca6" stop-opacity="0.55"/><stop offset="1" stop-color="#ffd7a0" stop-opacity="0"/>'
        '</radialGradient></defs><circle cx="512" cy="640" r="470" fill="url(#g)"/>')
SHAPES = {"line": f'<path d="{line()}"/>', "ground": f'<path d="{ground()}"/>', "sun": f'<path d="{sun()}"/>', "glow": GLOW}


def colour(hex_value, alpha=1.0):
    parts = [int(hex_value[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return "srgb:" + ",".join(f"{p:.5f}" for p in parts + [alpha])


def gradient(top, bottom, start=0.0, stop=1.0, alphas=(1.0, 1.0)):
    return {"linear-gradient": [colour(top, alphas[0]), colour(bottom, alphas[1])],
            "orientation": {"start": {"x": 0.5, "y": start}, "stop": {"x": 0.5, "y": stop}}}


LIGHT = {"sky": gradient("8FA9E6", "FFD0A3", 0, 0.72), "sun": gradient("FFF3CF", "FFB84F", 0.36, 0.72),
         "ground": {"solid": colour("FFFFFF")}, "line": {"solid": colour("FF8A2B")}, "glow": 1.0}
DARK = {"sky": gradient("0B1230", "7A4636", 0, 0.78), "sun": gradient("FFE9B4", "FF9D3C", 0.36, 0.72),
        "ground": {"solid": colour("121216")}, "line": {"solid": colour("FF8A2B")}, "glow": 0.45}
GLASS = {"sky": gradient("7FA6F2", "FFBE94", 0, 0.95), "sun": gradient("FFF1C6", "FFB04A", 0.36, 0.72, (0.8, 0.85)),
         "ground": {"solid": colour("FFFFFF", 0.3)}, "line": {"solid": colour("FFFFFF", 0.6)}, "glow": 0.6}
GLASS_DARK = {"sky": gradient("141F4A", "8A4B3A", 0, 0.95), "sun": gradient("FFE9B4", "FF9D3C", 0.36, 0.72, (0.8, 0.85)),
              "ground": {"solid": colour("FFFFFF", 0.14)}, "line": {"solid": colour("FFFFFF", 0.4)}, "glow": 0.4}


def varied(key, light, dark):
    """Always both: without a dark value iOS makes one up on a dark Home Screen."""
    return {f"{key}-specializations": [{"value": light}, {"appearance": "dark", "value": dark}]}


def icon(name, look, dark, glass=False):
    def layer(part, is_glass):
        result = {"image-name": f"{part}.svg", "name": part, "glass": is_glass}
        if part == "glow":
            result.update(varied("opacity", look[part], dark[part]))
        else:
            result.update(varied("fill", look[part], dark[part]))
        return result

    def group(name, layers, translucency):
        return {"name": name, "layers": layers, "specular": True, "blur-material": 0.6 if glass else None,
                "shadow": {"kind": "layer-color" if glass else "neutral", "opacity": 0.5},
                "translucency": {"enabled": glass, "value": translucency}}

    # The first group is in front.
    document = varied("fill", look["sky"], dark["sky"])
    document["groups"] = [
        group("Line", [layer("line", True)], 0.4),
        group("Ground", [layer("ground", glass)], 0.7),
        group("Sun", [layer("sun", True)], 0.5),
        group("Glow", [layer("glow", False)], 0.5),
    ]
    document["supported-platforms"] = {"squares": ["iOS"]}
    folder = APP / f"{name}.icon"
    shutil.rmtree(folder, ignore_errors=True)
    (folder / "Assets").mkdir(parents=True)
    for part, body in SHAPES.items():
        (folder / "Assets" / f"{part}.svg").write_text(svg(body))
    (folder / "icon.json").write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")


icon("AppIcon", LIGHT, DARK)
icon("AppIconLight", LIGHT, LIGHT)
icon("AppIconDark", DARK, DARK)
icon("AppIconGlass", GLASS, GLASS_DARK, glass=True)
