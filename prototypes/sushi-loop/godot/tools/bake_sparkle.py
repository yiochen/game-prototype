#!/usr/bin/env python3
"""Bake the #94 sparkle textures: assets/kitchen/star.png (the four-point star every glint
and burst uses, white so it can be tinted) and assets/kitchen/rays.png (the gold rays
behind a new dish or ingredient). Shapes and colours: design/plater-94-preview/app.js
`star` and style.css `.rays`. Drawn code stays cheap on a phone: one textured quad each.
"""
import math, struct, zlib
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets/kitchen"
SAMPLES = 4


def png(path: Path, size: int, pixel) -> None:
    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for x in range(size):
            r = g = b = a = 0.0
            for j in range(SAMPLES):
                for i in range(SAMPLES):
                    c = pixel((x + (i + 0.5) / SAMPLES) / size * 2 - 1, (y + (j + 0.5) / SAMPLES) / size * 2 - 1)
                    r += c[0] * c[3]; g += c[1] * c[3]; b += c[2] * c[3]; a += c[3]
            rows += bytes((*(round(v / a) if a else 255 for v in (r, g, b)), round(a / SAMPLES ** 2 * 255)))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


POINTS = [(math.cos(i * math.pi / 4) * (0.26 if i % 2 else 1.0), math.sin(i * math.pi / 4) * (0.26 if i % 2 else 1.0)) for i in range(8)]
RADIUS = 0.8  # of the picture's half side; scripts/kitchen/plate_art.gd STAR_RADIUS


def star(x: float, y: float):
    x /= RADIUS; y /= RADIUS
    inside, near = False, 9.0
    for i in range(8):
        (ax, ay), (bx, by) = POINTS[i], POINTS[(i + 1) % 8]
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax: inside = not inside
        f = max(0.0, min(1.0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)))
        near = min(near, math.hypot(x - ax - f * (bx - ax), y - ay - f * (by - ay)))
    if inside: return (255, 255, 255, 1.0)
    return (110, 62, 10, 0.55) if near < 0.07 else (0, 0, 0, 0.0)


def rays(x: float, y: float):
    # The CSS mask runs to the corner, so its stops are of the half diagonal.
    away = math.hypot(x, y) / math.sqrt(2)
    fade = max(0.0, min(1.0, (0.70 - away) / 0.25))
    turn = math.degrees(math.atan2(x, -y)) % 30
    return (*((255, 209, 90) if turn < 14 else (255, 233, 173)), fade)


if __name__ == "__main__":
    png(OUT / "star.png", 64, star)
    png(OUT / "rays.png", 320, rays)
    print("star.png, rays.png")
