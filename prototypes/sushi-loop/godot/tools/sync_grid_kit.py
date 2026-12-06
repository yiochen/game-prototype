#!/usr/bin/env python3
"""Copy the #88 grid home art (design/room-grid-88-preview/) into the Godot project (assets/grid/).

The kit (kit/*.png and kit.json) is rendered by the preview's blender/grid_kit.py, plus the
ImageGen lots; the sheet headers are ImageGen (assets/ui/header-*.jpg, converted to PNG).
Only the pieces the home screen draws are copied (the Blender locked/trash pieces are
superseded by the ImageGen lots). Rerun after changing the kit:  python3 tools/sync_grid_kit.py
"""
from pathlib import Path
import json
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
PREVIEW = HERE.parents[1] / 'design' / 'room-grid-88-preview'
OUT = HERE.parent / 'assets' / 'grid'
UNUSED = {'locked', 'trash-1', 'trash-2', 'trash-3', 'trash-4', 'trash-5'}

OUT.mkdir(parents=True, exist_ok=True)
kit = json.loads((PREVIEW / 'kit' / 'kit.json').read_text())
kit['pieces'] = {name: piece for name, piece in kit['pieces'].items() if name not in UNUSED}
kit['source'] = 'design/room-grid-88-preview/' + kit.get('source', 'blender/grid_kit.py') + ' (copied by tools/sync_grid_kit.py)'
(OUT / 'kit.json').write_text(json.dumps(kit, indent=1) + '\n')
for name in kit['pieces']:
    shutil.copyfile(PREVIEW / 'kit' / f'{name}.png', OUT / f'{name}.png')
    print((OUT / f'{name}.png').relative_to(HERE.parent))
for source in sorted((PREVIEW / 'assets' / 'ui').glob('header-*.jpg')):
    target = OUT / (source.stem + '.png')
    subprocess.run(['sips', '-s', 'format', 'png', str(source), '--out', str(target)], check=True, capture_output=True)
    print(target.relative_to(HERE.parent))
