#!/usr/bin/env python3
"""Diff the native shared widgets against the HTML UI kit, cell by cell.

Inputs: review/ui-kit/html.png (design/ui-kit/compare/capture.cjs) and review/ui-kit/native.png
(tests/capture_ui_kit.gd), both 2 px per kit px, laid out from content/ui_playground.json.
Writes review/ui-kit/compare.png (HTML | native | difference per cell) and report.md.
  python3 tools/compare_ui_kit.py
"""
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw
import numpy as np

HERE = Path(__file__).resolve().parents[1]
OUT = HERE / 'review' / 'ui-kit'
SCALE = 2
spec = json.loads((HERE / 'content' / 'ui_playground.json').read_text())
html = Image.open(OUT / 'html.png').convert('RGB')
native = Image.open(OUT / 'native.png').convert('RGB')

rows, report, y = [], [], 0
def expanded(cells):
    """Each playground demo, then its extra states (`compare`): props merged, None deletes a key."""
    for cell in cells:
        yield cell
        for extra in cell.get('compare', []):
            props = {k: v for k, v in {**cell['props'], **extra['props']}.items() if v is not None}
            yield {**cell, **extra, 'props': props}


for cell in expanded(spec['cells']):
    w, h = cell['w'] * SCALE, cell['h'] * SCALE
    box = (0, y, w, y + h)
    a, b = html.crop(box), native.crop(box)
    y += h
    d = np.abs(np.asarray(a, dtype=np.int16) - np.asarray(b, dtype=np.int16)).max(axis=2)
    mean = float(d.mean())
    off = float((d > 32).mean() * 100)
    report.append((cell['id'], mean, off, int(d.max())))
    heat = Image.fromarray(np.clip(d * 4, 0, 255).astype(np.uint8)).convert('RGB')
    rows.append((cell['id'], a, b, heat, mean, off))

label_h = 22
width = max(r[1].width for r in rows) * 3 + 40
height = sum(r[1].height + label_h + 10 for r in rows)
sheet = Image.new('RGB', (width, height), (30, 30, 30))
draw = ImageDraw.Draw(sheet)
y = 0
for cid, a, b, heat, mean, off in rows:
    draw.text((8, y + 4), f'{cid}   mean {mean:.2f}   pixels off {off:.2f}%', fill=(255, 220, 160))
    y += label_h
    for i, im in enumerate((a, b, heat)): sheet.paste(im, (10 + i * (a.width + 10), y))
    y += a.height + 10
sheet.save(OUT / 'compare.png')
lines = ['# Native widgets vs the HTML kit', '', 'Per cell: mean absolute difference (0-255, max channel) and the share of pixels off by more than 32.', '',
         '| Cell | Mean | Pixels off | Max |', '|---|---:|---:|---:|']
lines += [f'| {c} | {m:.2f} | {o:.2f}% | {x} |' for c, m, o, x in sorted(report, key=lambda r: -r[2])]
(OUT / 'report.md').write_text('\n'.join(lines) + '\n')
print('\n'.join(lines[4:]))
