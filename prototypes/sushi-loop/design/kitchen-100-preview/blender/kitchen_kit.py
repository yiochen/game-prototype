"""#100 kitchen kit: the kitchen's floor, walls and wall connectors, modelled natively
and captured with the game's catalog camera (square top-front oblique, 0.7 height
ratio, approved faceted finish), in the family of the #89 guest room kit.

The kitchen reads as the grid view's kitchen building (gray stone under a slate roof,
maple frame): gray stone block wainscots with the guest room's maple posts and rail,
a white tiled back wall, and a pale ceramic tile floor. Connectors are steel hatches
with the guest room's glass colours: blue = inlet, green = outlet serving, red =
outlet clearing. Hatches are empty: the game draws the inlet's ingredient inside.

Run inside Blender (Blender MCP):
    exec(open(PATH).read()); build_and_render()
Writes one PNG per piece and direction to ../kit/ and the source to ./kitchen-kit.blend.
Axes: X right, -Y toward the viewer, Z up; one unit per floor tile. Every piece is
modelled facing south (-Y); directions rotate the root like catalog assets.
"""
import bpy, math, json, importlib.util, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE.parents[2] / 'assets/production/source/blender'
OUT = HERE.parent / 'kit'


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, SRC / file)
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    sys.modules[name] = mod
    return mod


P = _load('k100_props', 'prop_builders.py')
style = _load('k100_style', 'catalog_style.py')
cap = _load('k100_capture', 'capture_runtime.py')
cap.SCENE_NAME = 'Sushi100 Kitchen Kit'

WALL_T = .26      # wall thickness (as #89)
WALL_H = .80      # wainscot height
CAP_Z = .80       # top rail
P.PALETTE.update({
    'stone': '7D8B98', 'stone_light': '97A5B1', 'stone_dark': '5D6A77',
    'tile_white': 'EEF0EA', 'grout': 'B9C0C2',
    'floor_a': 'CDD3D4', 'floor_b': 'BCC4C7', 'floor_grout': '8E989D',
    'steel': 'A9B6BD', 'steel_dark': '6E7D87',
})
GLASS = {'in': ('blue', '6FB8FF'), 'out': ('green', '6FE08C'), 'clear': ('red', 'FF7A66')}


def glass_mat(kind):
    key = 'K100_glass_' + kind
    m = bpy.data.materials.get(key)
    if m: return m
    m = P.mat('glass_' + kind, GLASS[kind][1]).copy(); m.name = key
    p = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs['Alpha'].default_value = .5
    if hasattr(m, 'blend_method'): m.blend_method = 'BLEND'
    return m


# ------------------------------------------------------------------ floor
def build_floor(b):
    """One floor tile: four square ceramic tiles in gray grout, top at ground level."""
    b.height = .12
    b.box('slab', (0, 0, -.03), (1.0, 1.0, .06), 'floor_grout', 0)
    for i, (x, y) in enumerate([(-.25, -.25), (.25, -.25), (-.25, .25), (.25, .25)]):
        b.box('tile_%d' % i, (x, y, -.012), (.47, .47, .028), 'floor_a' if i in (0, 3) else 'floor_b', .01)
    return b.finish()


# ------------------------------------------------------------------ walls
def _stone(b, length, along_x):
    """A low stone block wall centred on the root, `length` long, with the guest
    room's maple base and top rail."""
    def box(name, c, along, across, h, color, bevel=.012):
        size = (along, across, h) if along_x else (across, along, h)
        loc = c if along_x else (c[1], c[0], c[2])
        return b.box(name, loc, size, color, bevel)
    box('core', (0, 0, WALL_H / 2), length, WALL_T - .02, WALL_H, 'stone_dark', 0)
    rows = 3; h = (WALL_H - .1) / rows
    for r in range(rows):
        z = .09 + h * r + h / 2
        n = 2 if r % 2 == 0 else 3
        w = length / n if r % 2 == 0 else length / 2
        xs = [(-length / 2 + w * (i + .5)) for i in range(n)] if r % 2 == 0 else [-length / 2 + w / 4, 0, length / 2 - w / 4]
        ws = [w] * n if r % 2 == 0 else [w / 2, w, w / 2]
        for i, (x, ww) in enumerate(zip(xs, ws)):
            box('block_%d_%d' % (r, i), (x, 0, z), ww - .035, WALL_T, h - .035, 'stone_light' if (r + i) % 2 else 'stone', .018)
    box('base', (0, 0, .045), length, WALL_T + .05, .09, 'wood', .01)
    box('rail', (0, 0, CAP_Z + .035), length, WALL_T + .08, .07, 'wood', .015)


def _post(b, name, x, y, h=1.0, square=False):
    """A post through the wall, deeper than it so its front face runs to the floor (#89)."""
    d = WALL_T + .10
    w = d if square else .16
    b.box(name, (x, y, h / 2), (w, d, h), 'wood', .02)
    b.box(name + '_cap', (x, y, h + .03), (w + .04, d + .04, .06), 'wood_dark', .015)


def build_wall(b, post=False):
    b.height = 1.06
    _stone(b, 1.0, True)
    if post: _post(b, 'post', 0, 0, 1.0)
    return b.finish()


def build_corner(b):
    b.height = 1.06
    _post(b, 'corner_post', 0, 0, 1.0, True)
    return b.finish()


def build_north_wall(b):
    """One tile of the tall back wall: the side walls' stone wainscot and rail, then
    white tiles in a maple frame up to the roof line (2.78, as #89), with a steel
    rail across. Half posts at both edges, so neighbouring tiles make one full post."""
    b.height = 1.06
    T = .2
    b.box('wainscot_core', (0, T / 2, WALL_H / 2), (1.0, T, WALL_H), 'stone_dark', 0)
    h = (WALL_H - .1) / 3
    for r in range(3):
        z = .09 + h * r + h / 2
        for i, (x, w) in enumerate([(-.25, .5), (.25, .5)] if r % 2 == 0 else [(-.375, .25), (0, .5), (.375, .25)]):
            b.box('block_%d_%d' % (r, i), (x, T / 2 - .01, z), (w - .035, T, h - .035), 'stone_light' if (r + i) % 2 else 'stone', .015)
    b.box('base', (0, T / 2 - .02, .045), (1.0, T + .04, .09), 'wood', .006)
    b.box('rail', (0, T / 2 - .03, CAP_Z + .035), (1.0, T + .08, .07), 'wood', .01)
    # Tiles: a grout backing with raised white tiles, three columns of half-tile courses.
    b.box('grout', (0, T / 2 + .03, 1.78), (1.0, T, 1.84), 'grout', 0)
    rows = 9; th = 1.84 / rows
    for r in range(rows):
        z = .86 + th * r + th / 2
        for i, (x, w) in enumerate([(-.333, .333), (0, .333), (.333, .333)] if r % 2 == 0 else [(-.4165, .167), (-.1665, .333), (.1665, .333), (.4165, .167)]):
            b.box('tile_%d_%d' % (r, i), (x, T / 2 + .02, z), (w - .022, T, th - .022), 'tile_white', .008)
    for x in (-.47, .47):
        b.box('half_post_' + str(x), (x, T / 2 - .02, 1.39), (.06, T + .04, 2.78), 'wood', 0)
    b.box('head_beam', (0, T / 2 - .03, 2.68), (1.0, T + .06, .2), 'wood', .01)
    b.box('steel_rail', (0, T / 2 - .06, 1.62), (1.0, .03, .035), 'steel', .008)
    for x in (-.25, .25):
        b.box('rail_bracket_%s' % x, (x, T / 2 - .035, 1.62), (.03, .06, .06), 'steel_dark', .006)
    return b.finish()


# ------------------------------------------------------------------ street (#89 boardwalk, for a self-contained kit)
def build_boardwalk(b):
    b.height = .3
    for i in range(4):
        y = -.375 + i * .25
        b.box('plank_' + str(i), (0, y, -.04), (1.0, .235, .08), 'wood_light' if i % 2 else 'wood', .012)
    for x in (-.3, .3):
        for y in (-.375, .125):
            b.cyl('nail_%s_%s' % (x, y), (x, y, .002), .014, .006, 'wood_dark', 6)
    return b.finish()


# ------------------------------------------------------------------ hatch
def build_hatch(b, kind):
    """A steel connector hatch standing in a wall, belt mouth toward -Y (the room).
    The guest room's hatch shape in kitchen steel; empty inside."""
    b.height = 1.0
    frame = GLASS[kind][0]
    W, y0, y1, H = .80, .20, -.36, .92      # width, back face, front face, height (as #89)
    cy, D = (y0 + y1) / 2, y0 - y1
    b.box('plinth', (0, cy, .07), (W + .06, D + .06, .14), 'steel_dark', .02)
    b.box('back', (0, y0 - .03, .55), (W, .06, .82), 'steel_dark', .01)
    b.box('floor', (0, cy, .155), (W - .1, D - .1, .03), 'metal_dark', .004)
    for x in (-W / 2 + .04, W / 2 - .04):
        for y in (y0 - .04, y1 + .04):
            b.box('post_%s_%s' % (x, y), (x, y, .52), (.08, .08, .76), 'steel', .012)
    for y in (y0 - .04, y1 + .04):
        b.box('rail_x_%s' % y, (0, y, .88), (W, .08, .08), frame, .012)
        b.box('sill_x_%s' % y, (0, y, .18), (W, .08, .06), 'steel', .01)
    for x in (-W / 2 + .04, W / 2 - .04):
        b.box('rail_y_%s' % x, (x, cy, .88), (.08, D, .08), frame, .012)
    for y in (y0, y1):
        b.box('roof_x_%s' % y, (0, y, H - .01), (W + .08, .09, .06), 'steel_dark', .02)
    for x in (-W / 2, W / 2):
        b.box('roof_y_%s' % x, (x, cy, H - .01), (.09, D + .08, .06), 'steel_dark', .02)
    if kind == 'clear':
        # A dark chute with a red lip: whatever arrives drops out of sight.
        b.box('chute', (0, cy + .02, .18), (.44, .3, .02), 'board', .004)
        b.box('chute_lip', (0, cy - .14, .2), (.48, .03, .04), 'red', .006)
    b.box('mouth', (0, y1 - .005, .1), (.52, .02, .14), 'board', .004)
    b.box('lip', (0, y1 - .06, .035), (.56, .12, .05), 'metal_dark', .01)
    for name, loc, size in [('glass_top', (0, cy, .86), (W - .1, D - .1, .02)),
                            ('glass_front', (0, y1 + .04, .53), (W - .1, .02, .64)),
                            ('glass_l', (-W / 2 + .04, cy, .53), (.02, D - .1, .64)),
                            ('glass_r', (W / 2 - .04, cy, .53), (.02, D - .1, .64))]:
        o = b.box(name, loc, size, None, 0); o.data.materials.append(glass_mat(kind))
    return b.finish()


# ------------------------------------------------------------------ plated ingredients
P.PALETTE.update({'salmon': 'F58A5A', 'salmon_light': 'FFC4A0', 'tuna': 'C8283E', 'tuna_light': 'E86070',
                  'rice': 'F7F4EA', 'egg': 'FFD24A', 'egg_dark': 'E8A92A', 'nori': '23312C'})


def build_plate(b, item):
    """A plate with one ingredient on it, as an inlet sends it (the dish-salmon plate's size)."""
    b.height = .3
    b.cyl('plate_foot', (0, 0, .018), .22, .036, 'cream', 20)
    b.cyl('plate', (0, 0, .045), .285, .032, 'white', 24)
    if item == 'salmon' or item == 'tuna':
        for i, x in enumerate((-.1, .1)):
            o = b.box('slice_%d' % i, (x, 0, .1), (.17, .3, .075), item, .03); o.rotation_euler.y = .18 * (1 if i else -1)
            for j, y in enumerate((-.08, .02, .11)):
                st = b.box('fat_%d_%d' % (i, j), (x, y, .14), (.16, .014, .004), item + '_light', .001); st.rotation_euler.y = o.rotation_euler.y
    elif item == 'rice':
        b.box('rice', (0, 0, .11), (.34, .26, .13), 'rice', .06)
    elif item == 'egg':
        b.box('tamago', (0, 0, .12), (.36, .24, .15), 'egg', .03)
        for z in (.08, .13, .18):
            b.box('layer_%s' % z, (0, -.121, z), (.355, .004, .006), 'egg_dark', 0)
    b.root.scale = (.6, .6, .6)
    return b.finish()


PIECES = {
    'floor':       (build_floor, ['S']),
    'wall':        (lambda b: build_wall(b), ['S', 'E']),
    'wall-post':   (lambda b: build_wall(b, True), ['S', 'E']),
    'corner':      (build_corner, ['S']),
    'north-wall':  (build_north_wall, ['S']),
    'boardwalk':   (build_boardwalk, ['S']),
    'hatch-in':    (lambda b: build_hatch(b, 'in'), ['N', 'E', 'S', 'W']),
    'hatch-out':   (lambda b: build_hatch(b, 'out'), ['N', 'E', 'S', 'W']),
    'hatch-clear': (lambda b: build_hatch(b, 'clear'), ['N', 'E', 'S', 'W']),
    'plate-salmon': (lambda b: build_plate(b, 'salmon'), ['S']),
    'plate-tuna':  (lambda b: build_plate(b, 'tuna'), ['S']),
    'plate-rice':  (lambda b: build_plate(b, 'rice'), ['S']),
    'plate-egg':   (lambda b: build_plate(b, 'egg'), ['S']),
}
FRAME, ROOT, SCALE = (192, 352), (96, 256), 2
TALL = {'north-wall': ((192, 448), (96, 416))}
ROT = {'S': 0, 'E': math.pi / 2, 'N': math.pi, 'W': -math.pi / 2}
ASSET = lambda pid: ('floor-kitchen100' if pid == 'floor' else 'kitchen100-' + pid)   # floor- ids take the floor finish


def build_and_render(only=None):
    previous = bpy.context.window.scene
    sc = cap.scene()
    for o in [o for o in bpy.data.objects if o.name.startswith(('kitchen100-', 'floor-kitchen100'))]:
        bpy.data.objects.remove(o, do_unlink=True)
    for c in [c for c in bpy.data.collections if c.name.startswith(('S33_PROP_kitchen100-', 'S33_PROP_floor-kitchen100'))]:
        bpy.data.collections.remove(c)
    for m in [m for m in bpy.data.materials if m.name.startswith(('kitchen100-', 'floor-kitchen100', 'K100_'))]:
        bpy.data.materials.remove(m)
    OUT.mkdir(exist_ok=True)
    report, built = {}, {}
    for pid, (fn, dirs) in PIECES.items():
        b = P.Builder(ASSET(pid))
        a = fn(b)
        style.apply(a, ASSET(pid))
        built[pid] = (a, dirs)
    for pid, (a, dirs) in built.items():
        if only and pid not in only: continue
        for other, _ in built.values():
            other['collection'].hide_render = other is not a
        frame, root = TALL.get(pid, (FRAME, ROOT))
        for d in dirs:
            a['root'].rotation_euler.z = ROT[d]
            cap.configure_camera('square-top-front-oblique', frame, root, SCALE)
            sc.render.filepath = str(OUT / f'{pid}-{d}.png')
            bpy.ops.render.render(write_still=True, scene=sc.name)
        a['root'].rotation_euler.z = 0
        report[pid] = {'directions': dirs, 'frameSize': frame, 'root': root}
    old = json.loads((OUT / 'kit.json').read_text()) if (OUT / 'kit.json').exists() else {}
    pieces = {**old.get('pieces', {}), **report}
    (OUT / 'kit.json').write_text(json.dumps({**old, 'frameSize': FRAME, 'root': ROOT, 'scale': SCALE,
        'cellSize': 128, 'pieces': pieces, 'source': 'blender/kitchen_kit.py'}, indent=2) + '\n')
    for a, _ in built.values(): a['collection'].hide_render = False
    bpy.data.libraries.write(str(HERE / 'kitchen-kit.blend'), {sc}, fake_user=True, compress=True)
    bpy.context.window.scene = previous
    return report
