"""Builds the #88 trash-clearing steps from two ImageGen images that line up:
trash-5-v1.png (five pieces) and plate-v1.png (the same ground with every piece removed).
Each piece is cut from trash-5 where it differs from the plate (its largest connected
region inside its box), and every step is the plate with the pieces still left on it,
so the ground never changes between steps. Writes trash-0.png ... trash-5.png."""
from collections import deque
from PIL import Image, ImageFilter, ImageDraw
import numpy as np

T = Image.open('trash-5-v1.png').convert('RGBA'); P = Image.open('plate-v1.png').convert('RGBA')
a = np.array(T).astype(int); p = np.array(P).astype(int)
diff = (np.abs(a[..., :3] - p[..., :3]).sum(2) > 90) & (a[..., 3] > 200) & (p[..., 3] > 200)
BOXES = {'net': (480, 560, 960, 950), 'barrel': (90, 530, 440, 860), 'crate': (580, 80, 900, 420),
         'bag': (120, 90, 410, 420), 'tyre': (350, 320, 680, 640)}
ORDER = ['tyre', 'bag', 'crate', 'barrel', 'net']      # the pieces left at 1 ... 5

def largest(mask):
    seen = np.zeros_like(mask); best = None
    for y, x in zip(*np.nonzero(mask)):
        if seen[y, x]: continue
        comp = []; q = deque([(y, x)]); seen[y, x] = True
        while q:
            cy, cx = q.popleft(); comp.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True; q.append((ny, nx))
        if best is None or len(comp) > len(best): best = comp
    out = np.zeros_like(mask)
    for y, x in best: out[y, x] = True
    return out

masks = {}
for name, (x0, y0, x1, y1) in BOXES.items():
    m = np.zeros_like(diff); m[y0:y1, x0:x1] = diff[y0:y1, x0:x1]
    closed = np.array(Image.fromarray((m * 255).astype('uint8')).filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.MinFilter(9))) > 128
    one = largest(closed)
    f = Image.fromarray((one * 255).astype('uint8')).copy(); ImageDraw.floodfill(f, (0, 0), 128)
    masks[name] = Image.fromarray(np.where(np.array(f) == 128, 0, 255).astype('uint8')).filter(ImageFilter.GaussianBlur(3))

for n in range(6):
    step = P.copy()
    for name in ORDER[:n]: step = Image.composite(T, step, masks[name])
    step.save(f'trash-{n}.png')
print('wrote trash-0 ... trash-5')
