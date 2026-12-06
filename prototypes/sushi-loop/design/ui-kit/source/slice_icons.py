"""Slice source/icons-v2.png (one ImageGen family: bubbles, HUD currency, bubble contents) into the kit.
Every item is scaled by ONE factor onto a 192 px canvas, so the shared outline keeps one width.
Run from design/ui-kit: python source/slice_icons.py"""
from PIL import Image
import numpy as np

SHEET = Image.open('source/icons-v2.png').convert('RGBA')
NAMES = [['bubbles/bubble', 'bubbles/bubble-alert', 'currency/cash', 'currency/salvage', 'bubbles/cash'],
         ['bubbles/anchor', 'bubbles/flame', 'bubbles/warning', 'bubbles/dish']]
CANVAS, MARGIN = 192, 1
alpha = np.array(SHEET.getchannel('A')) > 8
H = SHEET.height // 2
items = []
for r, names in enumerate(NAMES):
    band = alpha[r * H:(r + 1) * H]
    cols = band.any(axis=0)
    runs, start = [], None
    for x, on in enumerate(list(cols) + [False]):
        if on and start is None: start = x
        if not on and start is not None:
            if x - start > 20: runs.append((start, x))
            start = None
    assert len(runs) == len(names), (r, runs)
    for (x0, x1), name in zip(runs, names):
        rows = band[:, x0:x1].any(axis=1).nonzero()[0]
        items.append((name, SHEET.crop((x0, r * H + rows[0], x1, r * H + rows[-1] + 1))))
scale = (CANVAS - 2 * MARGIN) / max(max(im.size) for _, im in items)
for name, im in items:
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    c = Image.new('RGBA', (CANVAS, CANVAS))
    c.alpha_composite(im, ((CANVAS - im.width) // 2, (CANVAS - im.height) // 2))
    c.save(f'{name}.png')
    print(name, im.size)
print('scale', round(scale, 3))
