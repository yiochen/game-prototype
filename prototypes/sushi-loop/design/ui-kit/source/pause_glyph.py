"""The kit's pause glyph (two rounded bars), drawn in code like a geometric mask.

The other glyphs are ImageGen (glyphs-v1); a pause sign is pure geometry, so it is drawn here
at 4x and reduced to the kit's 96 px canvas, filling it like menu and play do.
  python3 source/pause_glyph.py   (needs Pillow)  then  python3 ../../godot/tools/sync_ui_kit.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

S = 4
big = Image.new('RGBA', (96 * S, 96 * S), (0, 0, 0, 0))
draw = ImageDraw.Draw(big)
for left in (14, 56):
    draw.rounded_rectangle([left * S, 6 * S, (left + 26) * S, 90 * S], radius=10 * S, fill=(255, 255, 255, 255))
big.resize((96, 96), Image.LANCZOS).save(Path(__file__).resolve().parents[1] / 'glyphs' / 'pause.png')
