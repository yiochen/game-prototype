#!/usr/bin/env python3
"""Copy the #88 grid home art (design/room-grid-88-preview/) into the Godot project (assets/grid/).

The kit (kit/*.png and kit.json) is rendered by the preview's blender/grid_kit.py, plus the
ImageGen lots; the sheet headers are ImageGen (assets/ui/header-*.jpg, converted to PNG).
Only the pieces the home screen draws are copied (the Blender locked/trash pieces are
superseded by the ImageGen lots). The dock plot and the rowboat are gone (#97): the shore
Workshop (lights off and on) and the submarine come from design/dock-97-preview/art/ (ImageGen),
with their placement and the work loop's feature points in shore.json.
Rerun after changing the kit:  python3 tools/sync_grid_kit.py
"""
from pathlib import Path
import json
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
PREVIEW = HERE.parents[1] / 'design' / 'room-grid-88-preview'
SHORE = HERE.parents[1] / 'design' / 'dock-97-preview'
OUT = HERE.parent / 'assets' / 'grid'
UNUSED = {'locked', 'trash-1', 'trash-2', 'trash-3', 'trash-4', 'trash-5', 'dock', 'rowboat'}
UNUSED_HEADERS = {'header-dock'}

OUT.mkdir(parents=True, exist_ok=True)
kit = json.loads((PREVIEW / 'kit' / 'kit.json').read_text())
kit['pieces'] = {name: piece for name, piece in kit['pieces'].items() if name not in UNUSED}
kit['source'] = 'design/room-grid-88-preview/' + kit.get('source', 'blender/grid_kit.py') + ' (copied by tools/sync_grid_kit.py)'
(OUT / 'kit.json').write_text(json.dumps(kit, indent=1) + '\n')
for name in kit['pieces']:
    shutil.copyfile(PREVIEW / 'kit' / f'{name}.png', OUT / f'{name}.png')
    print((OUT / f'{name}.png').relative_to(HERE.parent))
for source in sorted((PREVIEW / 'assets' / 'ui').glob('header-*.jpg')):
    if source.stem in UNUSED_HEADERS:
        continue
    target = OUT / (source.stem + '.png')
    subprocess.run(['sips', '-s', 'format', 'png', str(source), '--out', str(target)], check=True, capture_output=True)
    print(target.relative_to(HERE.parent))

# The shore (#97): the preview's SHORE, ART and WS_FX (design/dock-97-preview/app.js).
for name in ['workshop-off', 'workshop-on', 'sub']:
    shutil.copyfile(SHORE / 'art' / f'{name}.png', OUT / f'{name}.png')
    print((OUT / f'{name}.png').relative_to(HERE.parent))
shore = {
    'source': 'design/dock-97-preview/app.js SHORE, ART and WS_FX (copied by tools/sync_grid_kit.py)',
    '_place': 'x: the root in grid units from the pier\'s left edge; y: grid units below the pier front; box: the tap area [x, y, w, h] in units from the root',
    'place': {
        'workshop': {'x': 18.5, 'y': 0.0, 'box': [-2.55, -0.6, 4.2, 4.0]},
        'sub': {'x': 14.85, 'y': 2.75, 'box': [-1.0, -1.55, 2.0, 1.85]},
    },
    '_art': 'each 512 px image: art px per grid unit and its root in art px (Workshop: middle of the deck\'s back edge; submarine: its waterline centre)',
    'art': {
        'workshop-off': {'px': 99, 'root': [287.5, 102.5]},
        'workshop-on': {'px': 99, 'root': [287.5, 102.5]},
        'sub': {'px': 185, 'root': [256, 358]},
    },
    '_fx': 'the work loop\'s feature points in workshop-on art px',
    'fx': {
        'bulbs': [[189, 146], [220, 150], [251, 147], [275, 141], [327, 147], [354, 147], [380, 142]],
        'lanterns': [[144, 326], [430, 326]],
        'weld': [307, 207],
        'anvil': [200, 280],
    },
}
(OUT / 'shore.json').write_text(json.dumps(shore, indent=1) + '\n')
print((OUT / 'shore.json').relative_to(HERE.parent))
