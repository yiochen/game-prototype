"""#89 guest room kit: concept-style wood walls (no blue coping), the street door
and the pipe hatches, modelled natively and captured with the game's catalog
camera (square top-front oblique, 0.7 height ratio, approved faceted finish).

Run inside Blender (Blender MCP):
    exec(open(PATH).read()); build_and_render()
Writes one PNG per piece and direction to ../kit/ and the source to ./room-kit.blend.
Axes: X right, -Y toward the viewer, Z up; one unit per floor tile. Every piece
is modelled facing south (-Y); directions rotate the root like catalog assets.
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


P = _load('s89_props', 'prop_builders.py')
style = _load('s89_style', 'catalog_style.py')
cap = _load('s89_capture', 'capture_runtime.py')
cap.SCENE_NAME = 'Sushi89 Room Kit'

WALL_T = .26      # wall thickness
WALL_H = .80      # plank panel height
CAP_Z = .80       # top rail
P.PALETTE['shoji'] = 'F1D9AE'
GLASS = {'in': ('blue', '6FB8FF'), 'out': ('green', '6FE08C')}


def glass_mat(kind):
    key = 'S89_glass_' + kind
    m = bpy.data.materials.get(key)
    if m: return m
    m = P.mat('glass_' + kind, GLASS[kind][1]).copy(); m.name = key
    p = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs['Alpha'].default_value = .5
    if hasattr(m, 'blend_method'): m.blend_method = 'BLEND'
    return m


def crest_mat():
    m = bpy.data.materials.get('S89_noren_crest')
    if m: return m
    m = P.mat('red').copy(); m.name = 'S89_noren_crest'
    nt = m.node_tree; p = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(HERE / 'noren-fish.png'), check_existing=True)
    nt.links.new(tex.outputs['Color'], p.inputs['Base Color'])
    return m


# ------------------------------------------------------------------ walls
def _planks(b, length, along_x):
    """A low plank wall centred on the root, `length` long."""
    def box(name, c, along, across, h, color, bevel=.012):
        size = (along, across, h) if along_x else (across, along, h)
        loc = c if along_x else (c[1], c[0], c[2])
        return b.box(name, loc, size, color, bevel)
    box('panel', (0, 0, WALL_H / 2), length, WALL_T, WALL_H, 'wood_light', .01)
    for i, z in enumerate((.16, .34, .52, .70)):
        box('groove_' + str(i), (0, 0, z), length, WALL_T + .02, .022, 'wood')
    box('base', (0, 0, .045), length, WALL_T + .05, .09, 'wood', .01)
    box('rail', (0, 0, CAP_Z + .035), length, WALL_T + .08, .07, 'wood', .015)


def _post(b, name, x, y, h=1.0, square=False):
    """A post through the wall, deeper than it so its front face runs to the floor."""
    d = WALL_T + .10
    w = d if square else .16
    b.box(name, (x, y, h / 2), (w, d, h), 'wood', .02)
    b.box(name + '_cap', (x, y, h + .03), (w + .04, d + .04, .06), 'wood_dark', .015)


def build_wall(b, post=False):
    b.height = 1.06
    _planks(b, 1.0, True)
    if post: _post(b, 'post', 0, 0, 1.0)
    return b.finish()


def build_corner(b):
    b.height = 1.06
    _post(b, 'corner_post', 0, 0, 1.0, True)
    return b.finish()


def build_door(b):
    """Street door: posts, lintel, red noren with a fish crest. 1 tile wide."""
    b.height = 1.75
    for x in (-.5, .5):
        b.box('door_post_' + str(x), (x, 0, .8), (.14, .18, 1.6), 'wood', .02)
    b.box('lintel', (0, 0, 1.62), (1.26, .22, .12), 'wood', .02)
    b.box('lintel_rail', (0, 0, 1.52), (1.04, .14, .06), 'wood_dark', .01)
    for i, x in enumerate((-.31, 0, .31)):
        b.box('noren_' + str(i), (x, -.02, 1.17), (.29, .03, .66), 'red', .006)
    # Fish crest: an image texture on the centre panel's face (noren-fish.png).
    y = -.0365
    o = b.mesh('crest', [(-.145, y, .84), (.145, y, .84), (.145, y, 1.50), (-.145, y, 1.50)], [(0, 1, 2, 3)], 'red')
    uv = o.data.uv_layers.new(name='UVMap')
    for loop, xy in zip(o.data.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]): uv.data[loop.index].uv = xy
    o.data.materials[0] = crest_mat()
    b.box('threshold', (0, 0, .02), (1.0, .26, .04), 'wood_dark', .006)
    return b.finish()


def build_north_wall(b):
    """One tile of the tall back wall: the side walls' plank wainscot and rail,
    then a cream shoji panel in a maple frame up to the roof line (2.78, where
    the game's backdrop roof starts). Front face on the root line, body behind it.
    Half posts at both edges, so neighbouring tiles make one full post."""
    b.height = 1.06   # shading ramp span: same as the side walls, so the wainscots match
    T = .2
    b.box('wainscot', (0, T / 2, WALL_H / 2), (1.0, T, WALL_H), 'wood_light', .006)
    for i, z in enumerate((.16, .34, .52, .70)):
        b.box('groove_' + str(i), (0, T / 2 - .01, z), (1.0, T + .02, .022), 'wood', 0)
    b.box('base', (0, T / 2 - .02, .045), (1.0, T + .04, .09), 'wood', .006)
    b.box('rail', (0, T / 2 - .03, CAP_Z + .035), (1.0, T + .08, .07), 'wood', .01)
    b.box('shoji', (0, T / 2 + .03, 1.78), (1.0, T, 1.84), 'shoji', 0)
    for x in (-.47, .47):
        b.box('half_post_' + str(x), (x, T / 2 - .02, 1.39), (.06, T + .04, 2.78), 'wood', 0)
    b.box('head_beam', (0, T / 2 - .03, 2.68), (1.0, T + .06, .2), 'wood', .01)
    for z in (1.02, 2.50):
        b.box('panel_rail_%s' % z, (0, T / 2 - .005, z), (1.0, T + .01, .05), 'wood_light', 0)
    for x in (-.17, .17):
        b.box('mullion_%s' % x, (x, T / 2 - .005, 1.76), (.035, T + .01, 1.48), 'wood_light', 0)
    b.box('transom', (0, T / 2 - .005, 2.26), (1.0, T + .01, .035), 'wood_light', 0)
    return b.finish()


# ------------------------------------------------------------------ street
def build_boardwalk(b):
    """One tile of the boardwalk street outside the room (grid-view streets,
    so it fits any plot, inner or on the edge):
    four planks running east-west, deck top at ground level."""
    b.height = .3
    for i in range(4):
        y = -.375 + i * .25
        b.box('plank_' + str(i), (0, y, -.04), (1.0, .235, .08), 'wood_light' if i % 2 else 'wood', .012)
    for x in (-.3, .3):
        for y in (-.375, .125):
            b.cyl('nail_%s_%s' % (x, y), (x, y, .002), .014, .006, 'wood_dark', 6)
    return b.finish()


# ------------------------------------------------------------------ street props
def build_street_lantern(b):
    """A post lantern for the street: glowing paper box on a wood post."""
    b.height = 1.15
    b.box('foot', (0, 0, .04), (.26, .26, .08), 'wood_dark', .01)
    b.box('post', (0, 0, .4), (.11, .11, .72), 'wood', .01)
    b.box('paper', (0, 0, .9), (.28, .28, .3), 'yellow_light', .01)
    for x in (-.14, .14):
        for y in (-.14, .14):
            b.box('rib_%s_%s' % (x, y), (x, y, .9), (.04, .04, .32), 'wood_dark', 0)
    b.box('cap', (0, 0, 1.08), (.36, .36, .06), 'wood_dark', .012)
    b.box('knob', (0, 0, 1.14), (.1, .1, .06), 'wood_dark', .01)
    return b.finish()


def build_doormat(b):
    b.height = .1
    b.box('mat', (0, 0, .012), (.72, .4, .024), 'wood_dark', .006)
    b.box('mat_face', (0, 0, .02), (.62, .3, .02), 'red', .004)
    return b.finish()


def build_planter(b):
    b.height = .7
    b.box('box', (0, 0, .15), (.5, .4, .3), 'wood', .015)
    for x in (-.26, .26):
        b.box('slat_%s' % x, (x, 0, .15), (.03, .42, .3), 'wood_dark', 0)
    b.box('soil', (0, 0, .29), (.44, .34, .02), 'wood_dark', 0)
    for i, (x, y, r) in enumerate([(-.12, .04, .14), (.1, -.02, .15), (0, .08, .13), (.14, .1, .11), (-.1, -.08, .1)]):
        b.ico('leaf_%d' % i, (x, y, .34 + r * .6), (r, r, r * .9), 'leaf', 1)
    return b.finish()


def build_bench(b):
    b.height = .45
    b.box('seat', (0, 0, .34), (1.0, .32, .07), 'wood', .015)
    for x in (-.4, .4):
        b.box('leg_%s' % x, (x, 0, .16), (.08, .26, .3), 'wood_dark', .01)
    return b.finish()


# ------------------------------------------------------------------ hatch
def build_hatch(b, kind):
    """A glass pipe hatch standing in a wall, belt mouth toward -Y (the room)."""
    b.height = 1.0
    frame = GLASS[kind][0]
    W, y0, y1, H = .80, .20, -.36, .92      # width, back face, front face, height
    b.box('plinth', (0, (y0 + y1) / 2, .07), (W + .06, y0 - y1 + .06, .14), 'wood_dark', .02)
    b.box('back', (0, y0 - .03, .55), (W, .06, .82), 'wood', .01)
    for x in (-W / 2 + .04, W / 2 - .04):
        for y in (y0 - .04, y1 + .04):
            b.box('post_%s_%s' % (x, y), (x, y, .52), (.08, .08, .76), frame, .012)
    for y in (y0 - .04, y1 + .04):
        b.box('rail_x_%s' % y, (0, y, .88), (W, .08, .08), frame, .012)
        b.box('sill_x_%s' % y, (0, y, .18), (W, .08, .06), frame, .01)
    for x in (-W / 2 + .04, W / 2 - .04):
        b.box('rail_y_%s' % x, (x, (y0 + y1) / 2, .88), (.08, y0 - y1, .08), frame, .012)
    # Roof frame: an open wooden ring so the top glass and the plate show.
    cy, D = (y0 + y1) / 2, y0 - y1
    for y in (y0 + .0, y1 - .0):
        b.box('roof_x_%s' % y, (0, y, H - .01), (W + .08, .09, .06), 'wood', .02)
    for x in (-W / 2, W / 2):
        b.box('roof_y_%s' % x, (x, cy, H - .01), (.09, D + .08, .06), 'wood', .02)
    # Plate with salmon nigiri waiting inside.
    b.cyl('plate', (0, (y0 + y1) / 2 + .02, .24), .21, .04, 'white', 16)
    b.box('rice', (0, (y0 + y1) / 2 + .02, .29), (.22, .11, .07), 'cream', .02)
    b.box('salmon', (0, (y0 + y1) / 2 + .02, .335), (.26, .13, .035), 'orange', .012)
    # Belt mouth on the room side.
    b.box('mouth', (0, y1 - .005, .1), (.52, .02, .14), 'board', .004)
    b.box('lip', (0, y1 - .06, .035), (.56, .12, .05), 'metal_dark', .01)
    # Glass panes: top, front and sides.
    for name, loc, size in [('glass_top', (0, (y0 + y1) / 2, .86), (W - .1, y0 - y1 - .1, .02)),
                            ('glass_front', (0, y1 + .04, .53), (W - .1, .02, .64)),
                            ('glass_l', (-W / 2 + .04, (y0 + y1) / 2, .53), (.02, y0 - y1 - .1, .64)),
                            ('glass_r', (W / 2 - .04, (y0 + y1) / 2, .53), (.02, y0 - y1 - .1, .64))]:
        o = b.box(name, loc, size, None, 0); o.data.materials.append(glass_mat(kind))
    return b.finish()


PIECES = {
    'wall':        (lambda b: build_wall(b), ['S', 'E']),
    'wall-post':   (lambda b: build_wall(b, True), ['S', 'E']),
    'corner':      (build_corner, ['S']),
    'north-wall':  (build_north_wall, ['S']),
    'door':        (build_door, ['N', 'E', 'S', 'W']),
    'boardwalk':   (build_boardwalk, ['S']),
    'street-lantern': (build_street_lantern, ['S']),
    'doormat':     (build_doormat, ['S', 'E']),
    'planter':     (build_planter, ['S']),
    'bench':       (build_bench, ['S']),
    'hatch-in':    (lambda b: build_hatch(b, 'in'), ['N', 'E', 'S', 'W']),
    'hatch-out':   (lambda b: build_hatch(b, 'out'), ['N', 'E', 'S', 'W']),
}
FRAME, ROOT, SCALE = (192, 352), (96, 256), 2
TALL = {'north-wall': ((192, 448), (96, 416))}   # same frame as the game's backdrop-wall
ROT = {'S': 0, 'E': math.pi / 2, 'N': math.pi, 'W': -math.pi / 2}


def build_and_render(only=None):
    previous = bpy.context.window.scene
    sc = cap.scene()
    # Rebuild from scratch: drop earlier kit objects, collections and materials.
    for o in [o for o in bpy.data.objects if o.name.startswith('room89-')]:
        bpy.data.objects.remove(o, do_unlink=True)
    for c in [c for c in bpy.data.collections if c.name.startswith('S33_PROP_room89-')]:
        bpy.data.collections.remove(c)
    for m in [m for m in bpy.data.materials if m.name.startswith(('room89-', 'S89_'))]:
        bpy.data.materials.remove(m)
    OUT.mkdir(exist_ok=True)
    report = {}
    built = {}
    for pid, (fn, dirs) in PIECES.items():
        b = P.Builder('room89-' + pid)
        a = fn(b)
        style.apply(a, 'room89-' + pid)
        built[pid] = (a, dirs)
    for pid, (a, dirs) in built.items():
        if only and pid not in only: continue
        for other, _ in built.values():
            other['collection'].hide_render = other is not a
        for d in dirs:
            a['root'].rotation_euler.z = ROT[d]
            frame, root = TALL.get(pid, (FRAME, ROOT))
            cap.configure_camera('square-top-front-oblique', frame, root, SCALE)
            sc.render.filepath = str(OUT / f'{pid}-{d}.png')
            bpy.ops.render.render(write_still=True, scene=sc.name)
        a['root'].rotation_euler.z = 0
        frame, root = TALL.get(pid, (FRAME, ROOT))
        report[pid] = {'directions': dirs, 'frameSize': frame, 'root': root}
    (OUT / 'kit.json').write_text(json.dumps({'frameSize': FRAME, 'root': ROOT, 'scale': SCALE,
        'cellSize': 128, 'pieces': report, 'source': 'blender/room_kit.py'}, indent=2) + '\n')
    for a, _ in built.values(): a['collection'].hide_render = False
    bpy.data.libraries.write(str(HERE / 'room-kit.blend'), {sc}, fake_user=True, compress=True)
    bpy.context.window.scene = previous
    return report
