#!/usr/bin/env python3
"""Copy the shared UI kit's art (design/ui-kit/) into the Godot project (assets/ui/kit/).

The kit is the one reference for every shared widget; its HTML gallery and the native
widgets (scripts/ui/) draw the same files. Glyphs are written white with their alpha kept,
so the native widgets tint them by modulate as CSS tints them by mask.
Rerun after changing the kit's art:  python3 tools/sync_ui_kit.py
"""
from pathlib import Path
import shutil
from PIL import Image

HERE = Path(__file__).resolve().parent
KIT = HERE.parents[1] / 'design' / 'ui-kit'
OUT = HERE.parent / 'assets' / 'ui' / 'kit'

for folder in ('glyphs', 'bubbles', 'currency'):
    (OUT / folder).mkdir(parents=True, exist_ok=True)
    for source in sorted((KIT / folder).glob('*.png')):
        target = OUT / folder / source.name
        if folder == 'glyphs':
            image = Image.open(source).convert('RGBA')
            white = Image.new('RGBA', image.size, (255, 255, 255, 0))
            white.putalpha(image.getchannel('A'))
            white.save(target)
        else:
            shutil.copyfile(source, target)
        print(target.relative_to(HERE.parent))
