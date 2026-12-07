#!/usr/bin/env python3
"""Bake the #88 grid home's small sea shapes into one white atlas (assets/grid/sea-fx.png).

grid_art.gd used to build every wave crest, caustic squiggle, glint, fish and ripple ring
as GDScript geometry each frame, which cost most of a phone frame. It now stamps these
pre-drawn shapes, tinted per draw, from one texture so they batch into a few draw calls.
The shapes are the same curves grid_art.gd drew, in kit px (1 kit px = 1/390 of the phone
width) at SCALE atlas px per kit px, supersampled for smooth edges.

Writes sea-fx.png and sea-fx.json: name -> [x, y, w, h, origin_x, origin_y] in atlas px,
where the origin is the point grid_art.gd places at the draw position.
Needs Pillow:  python3 tools/bake_sea_fx.py
"""
from pathlib import Path
import json
import math
from PIL import Image, ImageDraw

SCALE = 4          # atlas px per kit px
SS = 4             # supersampling on top of SCALE
PAD = 16           # atlas px of clear space around each shape (mipmaps sample nearby)
OUT = Path(__file__).resolve().parent.parent / 'assets' / 'grid'


def wave(w, humps):
    points = []
    for i in range(humps * 6 + 1):
        t = i / 6.0
        sign = 1.0 if math.fmod(t, 2.0) < 1.0 else -1.0
        points.append((t * w, -math.sin(math.fmod(t, 1.0) * math.pi) * w * 0.35 * sign))
    return points


def squiggle():
    return [(2.0 + i / 12 * 60.0, 20.0 + math.sin(i / 12 * math.tau * 1.5) * 7.0) for i in range(13)]


def ellipse(rx, ry, n=64):
    return [(math.cos(i / n * math.tau) * rx, math.sin(i / n * math.tau) * ry) for i in range(n + 1)]


def fish(direction):
    body = [(math.cos(i / 16 * math.tau) * 6.0, math.sin(i / 16 * math.tau) * 2.4) for i in range(16)]
    tail = [(5.0 * direction, 0.0), (10.0 * direction, -3.0), (10.0 * direction, 3.0)]
    return body, tail


# name -> (kind, geometry, stroke in kit px)
SHAPES = {
    'wave2': ('line', wave(15.0, 2), 2.0),
    'wave1': ('line', wave(10.0, 1), 1.2),
    'squiggle': ('line', squiggle(), 1.4),
    'ring-pile': ('line', ellipse(7.5, 2.88), 1.6),
    'ring-mid': ('line', ellipse(10.0, 3.8), 1.4),
    'ring-wide': ('line', ellipse(25.0, 9.5), 1.4),
    'dot': ('fill', [ellipse(8.0, 8.0)], 0.0),
    'fish-r': ('fill', list(fish(1)), 0.0),
    'fish-l': ('fill', list(fish(-1)), 0.0),
}


def bounds(kind, geometry, stroke):
    points = geometry if kind == 'line' else [p for poly in geometry for p in poly]
    margin = stroke / 2.0 + 0.5
    xs = [p[0] for p in points]; ys = [p[1] for p in points]
    return min(xs) - margin, min(ys) - margin, max(xs) + margin, max(ys) + margin


def render(kind, geometry, stroke):
    x0, y0, x1, y1 = bounds(kind, geometry, stroke)
    k = SCALE * SS
    w = math.ceil((x1 - x0) * SCALE) + 2 * PAD
    h = math.ceil((y1 - y0) * SCALE) + 2 * PAD
    big = Image.new('L', (w * SS, h * SS), 0)
    draw = ImageDraw.Draw(big)
    ox = PAD * SS - x0 * k; oy = PAD * SS - y0 * k
    to = lambda p: (ox + p[0] * k, oy + p[1] * k)
    if kind == 'line':
        points = [to(p) for p in geometry]
        width = max(1, round(stroke * k))
        draw.line(points, fill=255, width=width, joint='curve')
        r = width / 2.0
        for end in (points[0], points[-1]):
            draw.ellipse([end[0] - r, end[1] - r, end[0] + r, end[1] + r], fill=255)
    else:
        for poly in geometry:
            draw.polygon([to(p) for p in poly], fill=255)
    alpha = big.resize((w, h), Image.LANCZOS)
    image = Image.new('RGBA', (w, h), (255, 255, 255, 0))
    image.putalpha(alpha)
    return image, (ox / SS, oy / SS)


def main():
    pieces = {name: render(*shape) for name, shape in SHAPES.items()}
    width = max(img.width for img, _ in pieces.values())
    height = sum(img.height for img, _ in pieces.values())
    atlas = Image.new('RGBA', (width, height), (255, 255, 255, 0))
    regions = {}
    y = 0
    for name, (img, origin) in pieces.items():
        atlas.paste(img, (0, y))
        regions[name] = [0, y, img.width, img.height, round(origin[0], 2), round(origin[1], 2)]
        y += img.height
    atlas.save(OUT / 'sea-fx.png', optimize=True)
    (OUT / 'sea-fx.json').write_text(json.dumps({'scale': SCALE, 'regions': regions}, indent=1) + '\n')
    print(f'sea-fx.png {width}x{height}, {len(regions)} shapes')


if __name__ == '__main__':
    main()
