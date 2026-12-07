"""The dive's salvage pickup: a golden bolt (user, 2026-12-05), spinning in 12 frames.
bolt.py renders the bolt as real geometry (render/spin-NN.png at 4x); this reduces them onto the
old pickup canvas (84 x 67), so pieces.json and the drawing code stay unchanged.
gold-00 doubles as the salvage icon in the dive HUD, the Workshop and the iris loader.
The ImageGen icon (design/ui-kit/currency/salvage.png) is generated from bolt.py's render/ref.png.
Run from this folder after bolt.py: python make_frames.py"""
from pathlib import Path
from PIL import Image

HERE = Path(__file__).parent
KIT = HERE / '../../../godot/assets/expedition/kit'
W, H = 84, 67

for f in range(12):
    Image.open(HERE / f'render/spin-{f:02d}.png').convert('RGBA').resize((W, H), Image.LANCZOS).save(KIT / f'gold-{f:02d}.png')
print('wrote gold-00 ... gold-11')
