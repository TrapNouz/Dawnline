#!/usr/bin/env python3
"""Draws the app icons.

    pip install cairosvg
    python3 Tools/make_icons.py

The app's own icon comes from `make_glass_icons.py`. The four looks of the Rising switch are Icon Composer files, so iOS adds the glass itself. iOS stores each of those many times over
(about 5 MB), so the further ones are flat pictures. After changing it, renew its previews with
`--previews <folder>`, the pictures the workflow's "icons only" run makes.
"""
import io
import json
import math
import pathlib
import shutil
import sys

APP = pathlib.Path(__file__).parent.parent / "App"
ASSETS = APP / "Assets.xcassets"


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}</svg>\n'


def colour(hex_value, alpha=1.0):
    parts = [int(hex_value[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return "srgb:" + ",".join(f"{p:.5f}" for p in parts + [alpha])


def gradient(top, bottom, start=0.0, stop=1.0, alphas=(1.0, 1.0)):
    return {"linear-gradient": [colour(top, alphas[0]), colour(bottom, alphas[1])],
            "orientation": {"start": {"x": 0.5, "y": start}, "stop": {"x": 0.5, "y": stop}}}


def varied(key, light, dark, tinted=None):
    """Always both: without a dark value iOS makes one up on a dark Home Screen.
    `tinted` is for a clear or tinted Home Screen, which only keeps how bright each part is: a dark part would vanish."""
    return {f"{key}-specializations": [{"value": light}, {"appearance": "dark", "value": dark}] + ([{"appearance": "tinted", "value": tinted}] if tinted else [])}


# Rising switch, the app's icon before 2.1: steps from night to morning, and the last one is switched on.

CREAM, NAVY, ORANGE = "FFF6EA", "141A33", "F58A3C"


def pill(x, y, width, height, paint=None):
    return f'<rect x="{x}" y="{y}" width="{width}" height="{height}" rx="{height / 2:g}"' + (f' fill="{paint}"' if paint else "") + "/>"


def solid(value, alpha=1.0):
    return {"solid": colour(value, alpha)}


# In front first.
SHAPES = {"knob": '<circle cx="768" cy="306" r="54"/>', "day": pill(446, 228, 400, 156), "dusk": pill(312, 434, 400, 156), "night": pill(178, 640, 400, 156)}
STEPS = {"day": gradient("FFC873", "F2762E"), "dusk": gradient("D06A86", "A94A74"), "night": gradient("46539A", "333D74")}
DARK = {"sky": gradient("0A0D1A", "1B2142"), "knob": solid(CREAM), **STEPS}
LIGHT = {"sky": gradient("FFFFFF", CREAM), "knob": solid("FFFFFF"), **STEPS}
GLASS = {"sky": gradient("7FA6F2", "FFBE94"), "knob": solid("FFFFFF"), "day": solid("FF9A3C", 0.95), "dusk": solid("FFFFFF", 0.7), "night": solid("FFFFFF", 0.45)}
GLASS_DARK = {"sky": gradient("141F4A", "8A4B3A"), "knob": solid("FFFFFF"), "day": solid("FF9D3C", 0.95), "dusk": solid("FFFFFF", 0.45), "night": solid("FFFFFF", 0.26)}
# How bright each part is on a clear or tinted Home Screen.
TINTED = {"knob": solid("FFFFFF"), "day": solid("A6A6A6"), "dusk": solid("7C7C7C"), "night": solid("5A5A5A")}


def layered(name, look, dark, glass=False):
    def layer(part):
        return {"image-name": f"{part}.svg", "name": part, "glass": True, **varied("fill", look[part], dark[part], TINTED[part])}

    def group(title, *parts):
        return {"name": title, "layers": [layer(part) for part in parts],
                "specular": True, "blur-material": 0.6 if glass else None, "shadow": {"kind": "layer-color" if glass else "neutral", "opacity": 0.5},
                "translucency": {"enabled": glass, "value": 0.5}}

    document = varied("fill", look["sky"], dark["sky"])
    # The first group is in front.
    document["groups"] = [group("Knob", "knob"), group("Steps", "day", "dusk", "night")]
    document["supported-platforms"] = {"squares": ["iOS"]}
    folder = APP / f"{name}.icon"
    shutil.rmtree(folder, ignore_errors=True)
    (folder / "Assets").mkdir(parents=True)
    for part, body in SHAPES.items():
        (folder / "Assets" / f"{part}.svg").write_text(svg(body))
    (folder / "icon.json").write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")


# The Sun timer: a ring for the time, and the sun on its way around it.

RING, THICKNESS, GAP, PLACE = 262, 62, 0.52, math.radians(-52)


def spot(angle, radius):
    return f"{512 + radius * math.cos(angle):.1f} {512 + radius * math.sin(angle):.1f}"


def ring():
    outer, inner, cap = RING + THICKNESS / 2, RING - THICKNESS / 2, THICKNESS / 2
    first, last = PLACE + GAP, PLACE - GAP
    return (f"M{spot(first, outer)}A{outer} {outer} 0 1 1 {spot(last, outer)}A{cap} {cap} 0 0 1 {spot(last, inner)}"
            f"A{inner} {inner} 0 1 0 {spot(first, inner)}A{cap} {cap} 0 0 1 {spot(first, outer)}Z")


# Sunrise, the app's first icon.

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


# The flat ones.

def fill(name, top, bottom, x=0, y=1):
    return f'<linearGradient id="{name}" x1="0" y1="0" x2="{x}" y2="{y}"><stop stop-color="#{top}"/><stop offset="1" stop-color="#{bottom}"/></linearGradient>'


def across(name, start, end, *stops):
    parts = "".join(f'<stop offset="{at}" stop-color="#{value}" stop-opacity="{alpha}"/>' for at, value, alpha in stops)
    return (f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="{start[0]}" y1="{start[1]}" x2="{end[0]}" y2="{end[1]}">{parts}</linearGradient>')


def stroke(path, paint, width):
    return f'<path d="{path}" fill="none" stroke="{paint}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


def night(defs, body, top="0A0D1A", bottom="1B2142"):
    return svg(f'<defs>{fill("sky", top, bottom)}{defs}</defs><rect width="1024" height="1024" fill="url(#sky)"/>{body}')


def dawn_lines():
    y, body = 268, ""
    for paint, height in (("39447E", 26), ("7A5A9E", 44), ("D9657A", 66), (ORANGE, 92), ("FFD08A", 122)):
        body += pill(262, y, 500, height, f"#{paint}")
        y += height + 36
    return night("", body)


def comet():
    head, radius, tip = (388, 636), 148, (838, 186)
    towards = math.atan2(tip[1] - head[1], tip[0] - head[0])
    side = math.acos(radius / math.dist(head, tip))
    left, right = ((head[0] + radius * math.cos(towards + a), head[1] + radius * math.sin(towards + a)) for a in (-side, side))
    return night(across("tail", head, tip, (0, "FF9A4A", 1), (0.95, "FF9A4A", 0)),
                 f'<path d="{points([left, tip, right, head])}Z" fill="url(#tail)"/><circle cx="{head[0]}" cy="{head[1]}" r="{radius}" fill="#FFF1D6"/>', bottom="1F2450")


def dawn_crystal():
    """The crystal of level 50, as the app draws it (Core/CometArt.swift), over the hill at dawn."""
    middle, size, turned, lean = (512, 492), 336, 0.52 + math.tau / 12, 0.16
    corners = [(0, -1, 0), (0, 1.06, 0)] + [(math.cos(i * math.tau / 6) * r, y, math.sin(i * math.tau / 6) * r) for r, y in ((0.56, -0.36), (0.5, 0.4)) for i in range(6)]
    sides = [side for i in range(6) for j in [(i + 1) % 6] for side in ((0, 2 + i, 2 + j), (2 + i, 2 + j, 8 + j, 8 + i), (1, 8 + i, 8 + j))]

    def turn(corner):
        x, y, z = corner
        x, z = x * math.cos(turned) + z * math.sin(turned), z * math.cos(turned) - x * math.sin(turned)
        return x, y * math.cos(lean) - z * math.sin(lean), y * math.sin(lean) + z * math.cos(lean)

    def mixed(a, b, part):
        return "#" + "".join(f"{round(int(a[k:k + 2], 16) * (1 - part) + int(b[k:k + 2], 16) * part):02x}" for k in (0, 2, 4))

    points_, body = [turn(c) for c in corners], ""
    for side in sides:
        a, b, c = (points_[k] for k in side[:3])
        u, w = [b[k] - a[k] for k in range(3)], [c[k] - a[k] for k in range(3)]
        out = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]
        if sum(out[k] * sum(points_[i][k] for i in side) for k in range(3)) < 0:
            out = [-k for k in out]
        if out[2] <= 0:
            continue
        lit = min(1, max(0, 0.36 + 0.6 * sum(o * s for o, s in zip(out, (-0.45, -0.62, 0.64))) / math.hypot(*out)))
        paint = mixed("f0826e", "ffc094", lit / 0.55) if lit < 0.55 else mixed("ffc094", "fffaf2", (lit - 0.55) / 0.45)
        place = " ".join(f"{middle[0] + points_[i][0] * size:.1f},{middle[1] + points_[i][1] * size:.1f}" for i in side)
        body += f'<polygon points="{place}" fill="{paint}" stroke="{paint}" stroke-width="2" stroke-linejoin="round"/><polygon points="{place}" fill="none" stroke="#fff" stroke-opacity="0.75" stroke-width="5" stroke-linejoin="round"/>'
    rays = "".join(f'<path d="M-20 0L0 {-377 if i % 2 else -500}L20 0Z" fill="url(#ray)" transform="translate({middle[0]} 500) rotate({i * 22.5})"/>' for i in range(16))
    lights = ('<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#7fb2f3"/><stop offset="0.62" stop-color="#ffc9a0"/><stop offset="1" stop-color="#ffe6bd"/></linearGradient>'
              '<linearGradient id="ray" x1="0" y1="0" x2="0" y2="-500" gradientUnits="userSpaceOnUse"><stop stop-color="#fff" stop-opacity="0.95"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>'
              '<radialGradient id="glow"><stop stop-color="#fff6df" stop-opacity="0.95"/><stop offset="0.25" stop-color="#fff6df" stop-opacity="0.52"/><stop offset="0.6" stop-color="#fff6df" stop-opacity="0.12"/>'
              '<stop offset="1" stop-color="#fff6df" stop-opacity="0"/></radialGradient>')
    return svg(f'<defs>{lights}</defs><rect width="1024" height="1024" fill="url(#sky)"/>{rays}<circle cx="512" cy="500" r="614" fill="url(#glow)"/>{body}'
               '<path d="M0 909Q512 762 1024 909V1024H0Z" fill="#fffaf3"/>')


FLAT = {
    "DawnCrystal": dawn_crystal(),
    "SunTimer": night("", f'<path d="{ring()}" fill="#{CREAM}"/>' + '<circle cx="{}" cy="{}" r="74" fill="#{}"/>'.format(*spot(PLACE, RING).split(), ORANGE)),
    "DSwitch": night(fill("sun", "FFC873", "F2762E"), '<path d="M298 236H500A276 276 0 0 1 500 788H298A46 46 0 0 1 252 742V282A46 46 0 0 1 298 236Z" fill="url(#sun)"/>'
                     f'<circle cx="548" cy="512" r="148" fill="#{CREAM}"/>'),
    "DawnLines": dawn_lines(),
    "NewPage": night(across("dawn", (1024, 1024), (205, 205), (0, "FFD48A", 1), (0.55, "F9893F", 1), (1, "E0564A", 1)) + fill("flap", "3A4478", "20284F", 1, 1),
                     '<path d="M1024 300V1024H300Z" fill="url(#dawn)"/><path d="M1024 300L300 1024V390A90 90 0 0 1 390 300Z" fill="url(#flap)"/>'),
    "HalfSun": night(fill("sun", "FFD58A", ORANGE), '<path d="M272 560A240 240 0 0 1 752 560Z" fill="url(#sun)"/>' + stroke("M212 668H812", f"#{CREAM}", 56)),
    "LetterD": night(fill("sun", "FFC772", "F27F33", 1, 0), '<path d="M452 222A290 290 0 0 1 452 802Z" fill="url(#sun)"/>' + stroke("M318 250V774", f"#{CREAM}", 60)),
    "OneLine": night(across("line", (150, 0), (874, 0), (0, "F2752F", 1), (0.5, "FFD58A", 1), (1, "F2752F", 1)),
                     stroke("M170 630H272.8A60 60 0 0 0 332.6 575A180 180 0 0 1 691.4 575A60 60 0 0 0 751.2 630H854", "url(#line)", 70)),
    "FirstLight": night('<radialGradient id="glow" cx="512" cy="1290" r="830" gradientUnits="userSpaceOnUse"><stop offset="0.78" stop-color="#FF9A4A" stop-opacity="0.85"/>'
                        '<stop offset="1" stop-color="#FF9A4A" stop-opacity="0"/></radialGradient>',
                        '<rect width="1024" height="1024" fill="url(#glow)"/><circle cx="512" cy="1290" r="660" fill="#05070F" stroke="#FFE9C4" stroke-width="26"/>', "05070F", "0E1430"),
    "Done": night("", stroke("M262 566L446 744L786 404", f"#{CREAM}", 78) + f'<circle cx="452" cy="372" r="104" fill="#{ORANGE}"/>'),
    "Comet": comet(),
    "Reflection": night(across("sun", (0, 290), (0, 800), (0, "FFD58A", 1), (1, "F2752F", 1)),
                        '<g fill="url(#sun)"><path d="M272 530A240 240 0 0 1 752 530Z"/><rect x="272" y="600" width="480" height="58" rx="29"/>'
                        '<rect x="372" y="718" width="280" height="58" rx="29"/></g>'),
    "Sunrise": night('<radialGradient id="glow"><stop stop-color="#fff3d6" stop-opacity="0.95"/><stop offset="0.45" stop-color="#ffdca6" stop-opacity="0.55"/>'
                     '<stop offset="1" stop-color="#ffd7a0" stop-opacity="0"/></radialGradient>' + across("sun", (0, 369), (0, 737), (0, "FFF3CF", 1), (1, "FFB84F", 1)),
                     f'<circle cx="512" cy="640" r="470" fill="url(#glow)"/><path d="{sun()}" fill="url(#sun)"/><path d="{ground()}" fill="#fff"/><path d="{line()}" fill="#FF8A2B"/>',
                     "8FA9E6", "FFD0A3"),
}


def picture(body, size):
    import cairosvg
    from PIL import Image
    # Drawn larger and made smaller, for smooth edges.
    drawn = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=body.encode(), output_width=2048, output_height=2048)))
    return drawn.convert("RGB").resize((size, size), Image.LANCZOS)


def asset(folder, files, entries):
    path = ASSETS / folder
    shutil.rmtree(path, ignore_errors=True)
    path.mkdir()
    for name, image in files.items():
        image.save(path / name, optimize=True)
    (path / "Contents.json").write_text(json.dumps({"images": entries, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


DARK_ONLY = {"appearances": [{"appearance": "luminosity", "value": "dark"}]}


def flat(name, body):
    place = {"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    # Also for the dark Home Screen, where iOS would make up a look of its own.
    asset(f"AppIcon{name}.appiconset", {"icon.png": picture(body, 1024)}, [place, place | DARK_ONLY])
    asset(f"Icon{name}.imageset", {"icon.png": picture(body, 192)}, [{"filename": "icon.png", "idiom": "universal", "scale": "3x"}])


def previews(source):
    """The Rising switch as iOS draws it, with the glass."""
    from PIL import Image
    for name in ("Dark", "Light", "Automatic", "Glass"):
        icon = "AppIcon" if name == "Dark" else f"AppIcon{name}"
        looks = {"light.png": "Default", "dark.png": "Dark"} if name in ("Automatic", "Glass") else {"light.png": "Default"}
        place = {"idiom": "universal", "scale": "3x"}
        asset(f"Icon{name}.imageset", {file: Image.open(source / f"{icon}-{look}.png").convert("RGBA").resize((288, 288), Image.LANCZOS) for file, look in looks.items()},
              [{"filename": "light.png", **place}] + ([{"filename": "dark.png", **place, **DARK_ONLY}] if len(looks) > 1 else []))


if len(sys.argv) == 3 and sys.argv[1] == "--previews":
    previews(pathlib.Path(sys.argv[2]))
else:
    layered("AppIcon", DARK, DARK)
    layered("AppIconLight", LIGHT, LIGHT)
    layered("AppIconAutomatic", LIGHT, DARK)
    layered("AppIconGlass", GLASS, GLASS_DARK, glass=True)
    for name, body in FLAT.items():
        flat(name, body)
