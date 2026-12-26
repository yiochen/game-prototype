"""Split a side hatch's floor lip from its body, so belt can draw between them.

The approved hatch sprites carry a dark metal lip lying on the floor at the belt
mouth. Facing east or west it sticks out sideways past the body, and drawn with
the hatch it covered the belt running into it (user, 2026-12-25). The pixels are
unchanged; they only move to a sprite of their own, drawn under the belt.
"""
from __future__ import annotations
import struct, zlib
from pathlib import Path

# In the 384 x 704 east-facing render: the roof ends at row 462 and the body at
# column 291; everything past column 295 is lip. West is the mirror image.
SIZE = (384, 704)
BODY_RIGHT, ROOF_RIGHT, ROOF_BOTTOM = 292, 296, 463


def read_rgba(path: Path) -> tuple[int, int, bytearray]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit(f"{path} is not a PNG.")
    at, packed = 8, b""
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if (depth, colour, interlace) != (8, 6, 0):
                raise SystemExit(f"{path} must be a plain 8-bit RGBA PNG.")
        elif kind == b"IDAT":
            packed += body
        at += 12 + length
    raw, stride = zlib.decompress(packed), width * 4
    pixels, before = bytearray(), bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        method, line = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            left = line[i - 4] if i >= 4 else 0
            up, corner = before[i], before[i - 4] if i >= 4 else 0
            if method == 1: guess = left
            elif method == 2: guess = up
            elif method == 3: guess = (left + up) // 2
            elif method == 4:
                p = left + up - corner
                a, b, c = abs(p - left), abs(p - up), abs(p - corner)
                guess = left if a <= b and a <= c else up if b <= c else corner
            else: guess = 0
            line[i] = (line[i] + guess) & 255
        pixels += line
        before = line
    return width, height, pixels


def write_rgba(path: Path, width: int, height: int, pixels: bytes) -> None:
    stride = width * 4
    raw = b"".join(b"\0" + bytes(pixels[y * stride:(y + 1) * stride]) for y in range(height))
    chunk = lambda kind, body: struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def split(source: Path, direction: str, body: Path | None, lip: Path | None) -> None:
    """Writes the east- or west-facing hatch without its lip, and/or the lip alone."""
    width, height, pixels = read_rgba(source)
    if (width, height) != SIZE:
        raise SystemExit(f"{source} is {width} x {height}; measure the lip again.")
    kept, cut = bytearray(pixels), bytearray(pixels)
    for y in range(height):
        for x in range(width):
            column = x if direction == "E" else width - 1 - x
            is_lip = column >= (ROOF_RIGHT if y < ROOF_BOTTOM else BODY_RIGHT)
            at = (y * width + x) * 4
            (kept if is_lip else cut)[at:at + 4] = b"\0\0\0\0"
    if body: write_rgba(body, width, height, kept)
    if lip: write_rgba(lip, width, height, cut)
