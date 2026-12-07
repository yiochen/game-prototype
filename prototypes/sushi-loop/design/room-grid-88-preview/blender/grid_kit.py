"""#88 grid home kit: the pier and the plot pieces of the room grid, modelled
natively and captured with the game's catalog camera (square top-front oblique,
0.7 height ratio, approved faceted finish), following the approved concept
design/room-grid-ia/concept/grid-view.png.

Run inside Blender (Blender MCP):
    exec(open(PATH).read()); build_and_render()
Writes one PNG per piece to ../kit/ plus kit.json, and the source to ./grid-kit.blend.

Units: one world unit = one grid unit. A plot is PLOT (3) units square and the
streets between plots are STREET (1) unit wide. Axes: X right, -Y toward the
viewer (south), Z up. Every plot piece is rendered with its root at the plot
centre in one shared frame, so a piece placed at a plot centre lines up.
"""
import bpy, math, json, random, importlib.util, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE.parents[2] / 'assets/production/source/blender'
OUT = HERE.parent / 'kit'
NOREN = HERE.parents[1] / 'guest-room-89-preview/blender/noren-fish.png'


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, SRC / file)
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    sys.modules[name] = mod
    return mod


P = _load('s88_props', 'prop_builders.py')
style = _load('s88_style', 'catalog_style.py')
cap = _load('s88_capture', 'capture_runtime.py')
cap.SCENE_NAME = 'Sushi88 Grid Kit'

PLOT, STREET = 3.0, 1.0
OWN_COLOURS = {
    'plaster': 'F4E2BE', 'plaster_dark': 'D9BF92',
    'stone': '9CA3A8', 'stone_dark': '6F7980', 'stone_light': 'BFC5C8',
    'slate': '55606B', 'slate_light': '6E7B87', 'slate_dark': '3A434C',
    'shutter': '8E99A1', 'shutter_dark': '6B767E',
    'dirt': 'A0794F', 'dirt_dark': '7E5C3B',
    'tarp': '77727F', 'tarp_light': '8C8794', 'tarp_dark': '5E5A68',
    'bag': '2F3136', 'tyre': '33302E', 'salmon': 'F08A5D',
    'water': '2F8FD0', 'water_light': '5FB6E8',
    'rope': 'E3CFA0', 'weed': '7C9A45',
}
P.PALETTE.update(OWN_COLOURS)


def _mat_emit(key, color, strength):
    return P.mat(key, color, strength)


def crest_mat():
    m = bpy.data.materials.get('S88_noren_crest')
    if m: return m
    m = P.mat('red').copy(); m.name = 'S88_noren_crest'
    nt = m.node_tree; p = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(NOREN), check_existing=True)
    nt.links.new(tex.outputs['Color'], p.inputs['Base Color'])
    return m


def _uv_front(o):
    """Project the front (-Y) face UVs flat so the noren crest fills the panel."""
    me = o.data
    if not me.uv_layers: me.uv_layers.new()
    xs = [v.co.x for v in me.vertices]; zs = [v.co.z for v in me.vertices]
    x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv[li].uv = ((co.x - x0) / (x1 - x0 or 1), (co.z - z0) / (z1 - z0 or 1))


# ------------------------------------------------------------------ shared pieces
def _pad(b, color='stone', size=2.86, h=.12, top='stone_light'):
    """A low foundation pad that fills the plot."""
    b.box('pad', (0, 0, h / 2 - .02), (size, size, h), color, .02)
    b.box('pad_top', (0, 0, h - .015), (size - .14, size - .14, .03), top, .01)


def _roof(b, cx, cy, z, width, depth, rise, c1, c2, ridge, prefix='roof'):
    verts = [(cx - width / 2, cy - depth / 2, z), (cx + width / 2, cy - depth / 2, z),
             (cx - width / 2, cy, z + rise), (cx + width / 2, cy, z + rise),
             (cx - width / 2, cy + depth / 2, z), (cx + width / 2, cy + depth / 2, z)]
    b.mesh(prefix + '_structure', verts, [(0, 1, 3, 2), (2, 3, 5, 4)], c1)
    n = max(5, int(width / .2))
    for i in range(n):
        x = cx - width / 2 + (i + .5) * width / n
        for side in (-1, 1):
            b.beam(prefix + '_tile_%d_%d' % (i, side), (x, cy, z + rise + .02),
                   (x, cy + side * depth * .53, z - .02), width / n * .9, c1 if i % 2 else c2, .07)
    b.beam(prefix + '_ridge', (cx - width * .53, cy, z + rise + .05), (cx + width * .53, cy, z + rise + .05), .17, ridge)
    # gable ends: triangular wall fills so the roof reads as closed
    for s in (-1, 1):
        x = cx + s * (width / 2 - .08)
        b.mesh(prefix + '_gable_%d' % s, [(x, cy - depth / 2 + .1, z), (x, cy + depth / 2 - .1, z), (x, cy, z + rise - .03)], [(0, 1, 2)], ridge)


def _lantern(b, name, loc, scale=1.):
    x, y, z = loc
    b.cyl(name + '_glow', (x, y, z), .14 * scale, .3 * scale, 'red', 8)
    b.parts[name + '_glow'].data.materials.clear()
    b.parts[name + '_glow'].data.materials.append(_mat_emit('grid_lantern_red', 'F4503F', .6))
    for dz in (-.16, .16):
        b.cyl(name + '_cap_%s' % dz, (x, y, z + dz * scale), .09 * scale, .05 * scale, 'wood_dark', 8)


def _fence(b, size=2.7, h=.42, color='wood', rope='rope', gap=None):
    """Posts round a square lot with a sagging rope between them."""
    half = size / 2
    n = 4
    pts = []
    for i in range(n):
        t = -half + i * size / n
        pts += [(t, -half), (half, t), (-t, half), (-half, -t)]
    for i, (x, y) in enumerate(pts):
        b.box('fence_post_%d' % i, (x, y, h / 2), (.12, .12, h), color, .015)
        b.box('fence_cap_%d' % i, (x, y, h + .02), (.15, .15, .04), 'wood_dark', .01)
    corners = [(-half, -half), (half, -half), (half, half), (-half, half)]
    for k in range(4):
        a, c = corners[k], corners[(k + 1) % 4]
        for j in range(n):
            p0 = (a[0] + (c[0] - a[0]) * j / n, a[1] + (c[1] - a[1]) * j / n)
            p1 = (a[0] + (c[0] - a[0]) * (j + 1) / n, a[1] + (c[1] - a[1]) * (j + 1) / n)
            mid = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
            b.beam('rope_%d_%d_a' % (k, j), (p0[0], p0[1], h - .05), (mid[0], mid[1], h - .13), .035, rope)
            b.beam('rope_%d_%d_b' % (k, j), (mid[0], mid[1], h - .13), (p1[0], p1[1], h - .05), .035, rope)


def _dirt(b, size=2.8, color='dirt', seed=1):
    b.box('dirt', (0, 0, .03), (size, size, .1), color, .03)
    rng = random.Random(seed)
    for i in range(14):
        x, y = rng.uniform(-1.2, 1.2), rng.uniform(-1.2, 1.2)
        b.ico('pebble_%d' % i, (x, y, .09), (rng.uniform(.04, .09),) * 2 + (.03,), rng.choice(['stone', 'stone_light', 'dirt_dark']))


def _bag(b, name, loc, s=1.):
    x, y, z = loc
    b.ico(name, (x, y, z + .2 * s), (.26 * s, .23 * s, .22 * s), 'bag', 2)
    b.cyl(name + '_tie', (x, y, z + .45 * s), .06 * s, .1 * s, 'bag', 6, r2=.02 * s)


def _tyre(b, name, loc, s=1.):
    x, y, z = loc
    bpy.ops.mesh.primitive_torus_add(major_radius=.24 * s, minor_radius=.1 * s, major_segments=14, minor_segments=6, location=(x, y, z + .1 * s))
    b.add(bpy.context.object, name, 'tyre')
    b.cyl(name + '_hub', (x, y, z + .06 * s), .13 * s, .05 * s, 'metal_dark', 10)


def _weed(b, name, loc):
    x, y, z = loc
    for i, a in enumerate((-.5, 0, .5)):
        b.beam(name + '_%d' % i, (x, y, z), (x + .12 * math.sin(a), y, z + .22 - abs(a) * .1), .04, 'weed')


# ------------------------------------------------------------------ plot pieces
def build_guest(b):
    """Guest shop: cream walls, blue tiled roof with a sushi-plate sign, red noren, two lanterns."""
    b.footprint = (3, 3); b.height = 2.5
    _pad(b, 'wood', top='wood_light')
    wy, w, d, h = .45, 2.2, 1.3, 1.3
    b.box('walls', (0, wy, h / 2 + .1), (w, d, h), 'plaster', .03)
    b.box('skirt', (0, wy, .2), (w + .06, d + .06, .2), 'wood_dark', .02)
    for x in (-w / 2, w / 2):
        for y in (wy - d / 2, wy + d / 2):
            b.box('post_%s_%s' % (x, y), (x, y, h / 2 + .1), (.12, .12, h + .05), 'wood', .015)
    b.box('beam_front', (0, wy - d / 2 - .02, h + .08), (w + .1, .1, .1), 'wood', .015)
    # doorway with noren
    b.box('door_dark', (0, wy - d / 2 - .01, .55), (.8, .04, .9), 'navy', .01)
    n = b.box('noren', (0, wy - d / 2 - .07, .9), (.86, .03, .48), None, .004)
    n.data.materials.append(crest_mat()); _uv_front(n)
    for i, x in enumerate((-.29, 0, .29)):
        b.box('noren_slit_%d' % i, (x + .145, wy - d / 2 - .09, .72), (.015, .01, .22), 'plaster', 0) if i < 2 else None
    b.box('noren_rod', (0, wy - d / 2 - .07, 1.15), (.98, .05, .05), 'wood_dark', .01)
    # windows
    for x in (-.78, .78):
        b.box('window_%s' % x, (x, wy - d / 2 - .02, .8), (.42, .04, .34), 'yellow_light', .01)
        b.parts['window_%s' % x].data.materials.clear()
        b.parts['window_%s' % x].data.materials.append(_mat_emit('grid_window', 'FFE6A0', .25))
        for k in (-.07, .07):
            b.box('window_bar_%s_%s' % (x, k), (x + k, wy - d / 2 - .05, .8), (.025, .02, .34), 'wood_dark', 0)
    _lantern(b, 'lantern_l', (-.6, wy - d / 2 - .22, .95))
    _lantern(b, 'lantern_r', (.6, wy - d / 2 - .22, .95))
    for x in (-.6, .6):
        b.beam('lantern_arm_%s' % x, (x, wy - d / 2, 1.16), (x, wy - d / 2 - .22, 1.16), .04, 'wood_dark')
    _roof(b, 0, wy, h + .1, w + .36, d + .3, .5, 'blue', 'blue_light', 'blue_dark')
    # sushi-plate sign on the ridge
    rz = h + .1 + .5 + .05
    b.box('sign_post', (0, wy, rz + .02), (.06, .06, .12), 'wood_dark', .01)
    b.cyl('sign_plate', (0, wy - .02, rz + .3), .26, .06, 'white', 16, (math.pi / 2, 0, 0))
    b.cyl('sign_rim', (0, wy + .005, rz + .3), .3, .04, 'blue_dark', 16, (math.pi / 2, 0, 0))
    b.box('sign_rice', (0, wy - .07, rz + .26), (.3, .06, .1), 'chalk', .03)
    b.box('sign_fish', (0, wy - .1, rz + .33), (.34, .06, .08), 'salmon', .03)
    # planter and bench out front, like the concept's street dressing
    P._plant(b, (1.1, -.95, .1), .42, 'planter')
    P._plant(b, (-1.1, -.95, .1), .42, 'planter2')
    return b.finish()


def build_kitchen(b):
    """Kitchen: stone-and-timber workshop, slate roof, steaming chimney, roll-up door, knife-and-fish sign."""
    b.footprint = (3, 3); b.height = 2.7
    _pad(b, 'stone_dark', top='stone')
    wy, w, d, h = .45, 2.25, 1.3, 1.35
    b.box('stone_base', (0, wy, .32), (w + .04, d + .04, .44), 'stone', .03)
    for i in range(7):
        for j in range(2):
            x = -w / 2 + .17 + i * (w - .34) / 6 + (j * .12)
            b.box('stone_block_%d_%d' % (i, j), (min(x, w / 2 - .14), wy - d / 2 - .02, .2 + j * .2), (.3, .04, .16), 'stone_light' if (i + j) % 2 else 'stone_dark', .01)
    b.box('timber', (0, wy, .54 + (h - .44) / 2), (w, d, h - .44), 'wood', .02)
    for x in (-w / 2, -w / 4, w / 4, w / 2):
        b.box('timber_post_%s' % x, (x, wy - d / 2 - .02, .56 + (h - .44) / 2), (.1, .06, h - .44), 'wood_dark', .01)
    # roll-up door
    b.box('door_frame', (0, wy - d / 2 - .03, .55), (.96, .06, .92), 'stone_dark', .015)
    b.box('door', (0, wy - d / 2 - .05, .5), (.8, .04, .8), 'shutter', .01)
    for k in range(6):
        b.box('door_rib_%d' % k, (0, wy - d / 2 - .075, .16 + k * .13), (.8, .02, .025), 'shutter_dark', 0)
    b.box('door_handle', (0, wy - d / 2 - .09, .2), (.2, .03, .04), 'metal_dark', .005)
    # sign: knife and fish
    b.box('sign_board', (.0, wy - d / 2 - .07, 1.2), (.9, .05, .3), 'wood_light', .015)
    b.box('sign_knife_blade', (-.18, wy - d / 2 - .1, 1.2), (.32, .02, .07), 'metal_light', .005, rot=(0, .25, 0))
    b.box('sign_knife_handle', (-.38, wy - d / 2 - .1, 1.15), (.12, .02, .05), 'wood_dark', .005, rot=(0, .25, 0))
    b.ico('sign_fish', (.2, wy - d / 2 - .1, 1.2), (.17, .02, .07), 'navy')
    b.cyl('sign_fish_tail', (.38, wy - d / 2 - .1, 1.2), .07, .02, 'navy', 3, (math.pi / 2, 0, math.pi / 2))
    _roof(b, 0, wy, h + .1, w + .3, d + .3, .48, 'slate', 'slate_light', 'slate_dark')
    # chimney with steam
    cx, cy = .7, wy + .25
    b.box('chimney', (cx, cy, h + .75), (.34, .34, .9), 'stone', .02)
    b.box('chimney_cap', (cx, cy, h + 1.22), (.42, .42, .08), 'stone_dark', .01)
    for i, (dx, dz, s) in enumerate(((0, 1.42, .14), (.08, 1.62, .18), (.18, 1.86, .2))):
        b.ico('steam_%d' % i, (cx + dx, cy, h + dz), (s, s, s * .85), 'white', 2)
    # crates by the door
    P._crate(b, (1.12, -.9, .1), .34, 'door_crate')
    b.cyl('bin', (-1.1, -.9, .32), .16, .44, 'metal', 10)
    return b.finish()


def build_dock(b):
    """Dock: boathouse hut with a crane, the submarine moored in a water slip."""
    b.footprint = (3, 3); b.height = 2.6
    # deck on the right, open water slip on the left reaching the shore edge
    for i in range(6):
        b.box('plank_%d' % i, (.42 + i * .19, 0, .03), (.18, 2.9, .12), 'wood_light' if i % 3 == 0 else 'wood', .012)
    b.box('deck_back', (-.55, 1.12, .03), (1.86, .66, .12), 'wood', .012)
    b.box('water', (-.6, -.35, -.06), (1.78, 2.2, .04), 'water', 0)
    b.parts['water'].data.materials.clear(); b.parts['water'].data.materials.append(_mat_emit('grid_water', '2F8FD0', .15))
    for i, (x, y) in enumerate(((-1.0, -.9), (-.25, .2), (-.9, .35))):
        b.box('ripple_%d' % i, (x, y, -.03), (.36, .04, .01), 'water_light', 0)
    for x in (-1.45, .25):
        for y in (-1.42, .75):
            b.cyl('pile_%s_%s' % (x, y), (x, y, .12), .09, .4, 'wood_end', 8)
    b.beam('slip_rope', (-1.45, -1.42, .28), (-1.45, .75, .28), .04, 'rope')
    # hut
    hx, hy = .85, .6
    b.box('hut', (hx, hy, .62), (1.05, 1.15, 1.0), 'wood', .03)
    for x in (hx - .5, hx + .5):
        b.box('hut_corner_%s' % x, (x, hy, .62), (.1, 1.19, 1.06), 'wood_dark', .012)
    b.box('hut_door', (hx - .12, hy - .6, .5), (.38, .05, .76), 'wood_dark', .015)
    b.box('hut_window', (hx + .3, hy - .6, .78), (.22, .05, .24), 'yellow_light', .01)
    b.parts['hut_window'].data.materials.clear(); b.parts['hut_window'].data.materials.append(_mat_emit('grid_window', 'FFE6A0', .25))
    _roof(b, hx, hy, 1.12, 1.2, 1.3, .42, 'red', 'orange', 'wood_dark', 'hut_roof')
    # crane
    b.box('crane_base', (.25, -.75, .2), (.3, .3, .3), 'metal_dark', .02)
    b.box('crane_mast', (.25, -.75, .95), (.14, .14, 1.3), 'yellow', .015)
    b.beam('crane_arm', (.25, -.75, 1.55), (-.55, -.5, 1.78), .1, 'yellow')
    b.beam('crane_cable', (-.55, -.5, 1.78), (-.55, -.5, 1.2), .02, 'metal_dark')
    b.box('crane_hook', (-.55, -.5, 1.15), (.1, .05, .12), 'metal_dark', .01)
    P._submarine(b, (-.62, -.45, -.12), .95, 'sub')
    b.cyl('life_ring', (1.2, -.85, .35), .18, .07, 'white', 12, (math.pi / 2, 0, 0))
    b.cyl('life_ring_hole', (1.2, -.89, .35), .095, .03, 'wood', 12, (math.pi / 2, 0, 0))
    return b.finish()


def build_locked(b):
    """Locked plot: fenced dirt lot, junk under a tarp, a little desaturated."""
    b.footprint = (3, 3); b.height = 1.3
    _dirt(b, color='dirt_dark', seed=3)
    _fence(b, 2.62)
    P._crate(b, (.55, .1, .05), .6, 'crate_a')
    P._crate(b, (-.35, .55, .05), .5, 'crate_b')
    b.cyl('barrel', (.75, -.65, .35), .28, .6, 'wood', 10)
    for z in (.15, .55): b.cyl('barrel_band_%s' % z, (.75, -.65, z), .29, .05, 'blue_dark', 10)
    # draped tarp: a bumpy grid over the junk
    rng = random.Random(7); n = 8; verts = []; faces = []
    for j in range(n + 1):
        for i in range(n + 1):
            x = -1.0 + 2.0 * i / n; y = -.85 + 1.9 * j / n
            hump = max(0, .9 - .6 * math.hypot(x - .15, y - .15)) * 1.3
            hump += max(0, .5 - .9 * math.hypot(x + .35, y - .5)) * .7
            verts.append((x, y, .08 + hump + rng.uniform(-.03, .03)))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i; faces.append((a, a + 1, a + n + 2, a + n + 1))
    b.mesh('tarp', verts, faces, 'tarp')
    for i, (x, y, c) in enumerate(((-.45, -.3, 'tarp_light'), (.35, .45, 'tarp_dark'))):
        b.box('tarp_patch_%d' % i, (x, y, .75 if i else .62), (.4, .36, .02), c, .004)
    b.box('plank_poke', (-.9, -.6, .2), (.8, .14, .06), 'wood_light', .01, rot=(0, .3, .5))
    _weed(b, 'weed_a', (-1.05, -1.0, .06)); _weed(b, 'weed_b', (1.0, .95, .06))
    return b.finish()


TRASH = [  # (kind, loc, scale) in clearing order: the first piece is cleared first
    ('crate', (.7, .55, .06), .5),
    ('tyre', (.65, -.55, .06), 1.1),
    ('bag', (-.55, -.45, .06), 1.0),
    ('bag', (-.1, -.75, .06), .85),
    ('bag', (-.6, .55, .06), 1.05),
]


def build_trash(b, pieces=5):
    """Plot being cleared: dirt lot with the pieces still left."""
    b.footprint = (3, 3); b.height = 1.0
    _dirt(b, seed=5)
    for i, (kind, loc, s) in enumerate(TRASH[len(TRASH) - pieces:]):
        name = 'trash_%d' % i
        if kind == 'crate': P._crate(b, loc, .5 * s / .5, name)
        elif kind == 'tyre': _tyre(b, name, loc, s)
        else: _bag(b, name, loc, s)
    _weed(b, 'weed', (1.05, -1.05, .06))
    return b.finish()


def build_empty(b):
    """Cleared empty lot: swept planks with a build stake."""
    b.footprint = (3, 3); b.height = 1.0
    for i in range(11):
        b.box('lot_plank_%d' % i, (0, -1.3 + i * .26, .02), (2.8, .245, .08), 'wood_light' if i % 2 else 'wood', .012)
    for x in (-.7, .7):
        b.box('marker_%s' % x, (x, -.55, .22), (.08, .08, .36), 'wood_dark', .01)
    b.beam('marker_rope', (-.7, -.55, .34), (.7, -.55, .34), .03, 'rope')
    b.box('stake', (0, .15, .35), (.08, .08, .66), 'wood_dark', .01)
    b.box('stake_sign', (0, .1, .62), (.5, .05, .3), 'wood_light', .015, rot=(0, .08, 0))
    return b.finish()


# ------------------------------------------------------------------ pier pieces
def build_deck(b):
    """One street unit of pier deck: four flush planks east-west (tiles seamlessly)."""
    b.height = .1
    for i in range(4):
        y = -.375 + i * .25
        b.box('plank_%d' % i, (0, y, -.02), (1.0, .24, .04), 'wood_light' if i % 2 else 'wood', .006)
        b.cyl('nail_%d' % i, (-.35 + .7 * (i % 2), y, .001), .014, .004, 'wood_dark', 6)
    return b.finish()


def build_street_lamp(b):
    b.height = 1.2
    b.box('foot', (0, 0, .04), (.24, .24, .08), 'wood_dark', .01)
    b.box('post', (0, 0, .42), (.1, .1, .74), 'wood', .01)
    b.box('paper', (0, 0, .92), (.26, .26, .28), None, .01)
    b.parts['paper'].data.materials.append(_mat_emit('grid_lamp', 'FFE08A', .5))
    for x in (-.13, .13):
        for y in (-.13, .13):
            b.box('rib_%s_%s' % (x, y), (x, y, .92), (.035, .035, .3), 'wood_dark', 0)
    b.box('cap', (0, 0, 1.09), (.34, .34, .06), 'wood_dark', .012)
    return b.finish()


def build_rail_post(b):
    """Back-edge railing post; the rope between posts is drawn by the screen."""
    b.height = .7
    b.box('post', (0, 0, .3), (.18, .18, .6), 'wood', .02)
    b.box('cap', (0, 0, .62), (.22, .22, .06), 'wood_dark', .015)
    return b.finish()


def build_pile(b):
    """Front-edge pile standing in the sea, with a rope band."""
    b.height = .7
    b.cyl('pile', (0, 0, -.1), .16, 1.0, 'wood_end', 10)
    b.cyl('band', (0, 0, .25), .17, .07, 'rope', 10)
    b.cyl('top', (0, 0, .41), .13, .03, 'wood_dark', 10)
    return b.finish()


def build_life_ring(b):
    b.height = .6
    b.box('board', (0, 0, .28), (.5, .06, .56), 'wood', .01)
    bpy.ops.mesh.primitive_torus_add(major_radius=.18, minor_radius=.06, major_segments=16, minor_segments=6,
                                     location=(0, -.07, .3), rotation=(math.pi / 2, 0, 0))
    b.add(bpy.context.object, 'ring', 'white')
    for i, a in enumerate((0, math.pi / 2, math.pi, 3 * math.pi / 2)):
        b.box('ring_red_%d' % i, (.18 * math.cos(a), -.08, .3 + .18 * math.sin(a)), (.08, .07, .08), 'red', .01)
    return b.finish()


def build_buoy(b):
    b.height = 1.0
    b.cyl('float', (0, 0, .05), .32, .3, 'red', 10, r2=.24)
    b.cyl('stripe', (0, 0, .25), .25, .12, 'white', 10)
    b.cyl('cone', (0, 0, .45), .22, .3, 'red', 10, r2=.08)
    b.ico('light', (0, 0, .66), (.09, .09, .09), None, 2)
    b.parts['light'].data.materials.append(_mat_emit('grid_buoy_light', 'FFE58A', 1.2))
    return b.finish()


# ------------------------------------------------------------------ sea pieces
def build_rowboat(b):
    """A little moored rowboat with oars, sitting at the waterline (z 0)."""
    b.height = .5
    hull = [(-.62, 0), (-.45, -.26), (.2, -.3), (.62, -.12), (.72, 0), (.62, .12), (.2, .3), (-.45, .26)]
    verts = [(x * .95, y * .95, -.08) for x, y in hull] + [(x, y, .22) for x, y in hull]
    n = len(hull)
    faces = [tuple(reversed(range(n)))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    b.mesh('hull', verts, faces, 'wood')
    inner = [(x * .82, y * .78, .2) for x, y in hull]
    b.mesh('inside', inner, [tuple(range(n))], 'wood_dark')
    b.mesh('stripe', [(x, y, .16) for x, y in hull] + [(x, y, .21) for x, y in hull],
           [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], 'white')
    for x in (-.2, .25):
        b.box('seat_%s' % x, (x, 0, .19), (.14, .5, .04), 'wood_light', .01)
    for s in (-1, 1):
        b.beam('oar_%d' % s, (.1, s * .22, .22), (-.3, s * .42, .04), .04, 'wood_end')
        b.box('blade_%d' % s, (-.36, s * .45, .03), (.18, .08, .02), 'wood_end', .01, rot=(0, 0, s * .45))
    return b.finish()


def build_islet(b):
    """A small rock islet with a seagull, foam is drawn by the screen."""
    b.height = .9
    for i, (x, y, sx, sy, sz, c) in enumerate(((0, .05, .45, .36, .4, 'stone'), (.4, -.12, .28, .24, .24, 'stone_light'),
                                                (-.4, .1, .24, .2, .18, 'stone_dark'), (.15, .25, .2, .18, .2, 'stone_dark'))):
        o = b.ico('rock_%d' % i, (x, y, 0), (sx, sy, sz), c, 1); o.rotation_euler = (0, 0, i * .9)
    b.ico('moss', (-.08, .1, .34), (.2, .15, .06), 'weed', 1)
    _gull(b, (.0, -.0, .38))
    return b.finish()


def _gull(b, loc, s=1., flying=False):
    x, y, z = loc
    b.ico('gull_body', (x, y, z + .1 * s), (.16 * s, .08 * s, .08 * s), 'white', 1)
    b.ico('gull_head', (x + .14 * s, y, z + .18 * s), (.06 * s,) * 3, 'white', 1)
    b.cyl('gull_beak', (x + .21 * s, y, z + .18 * s), .02 * s, .07 * s, 'yellow', 4, (0, math.pi / 2, 0), r2=0)
    if flying:
        for sd in (-1, 1):
            b.beam('gull_wing_%d' % sd, (x, y, z + .12 * s), (x - .05 * s, y + sd * .34 * s, z + .2 * s), .1 * s, 'white', .02 * s)
            b.box('gull_tip_%d' % sd, (x - .06 * s, y + sd * .32 * s, z + .2 * s), (.1 * s, .07 * s, .02 * s), 'metal_dark', .005)
    else:
        b.box('gull_wing', (x - .03 * s, y, z + .13 * s), (.18 * s, .17 * s, .04 * s), 'metal_light', .01)
        for sd in (-1, 1):
            b.beam('gull_leg_%d' % sd, (x, y + sd * .03 * s, z), (x, y + sd * .03 * s, z + .06 * s), .015 * s, 'orange')


def build_gull(b):
    """A seagull in flight, for the sky over the sea."""
    b.height = .4
    _gull(b, (0, 0, 0), 1.2, True)
    return b.finish()


def build_crate_float(b):
    """A crate bobbing half under the water."""
    b.height = .4
    P._crate(b, (0, 0, -.22), .42, 'crate')
    b.parts['crate_body'].rotation_euler = (0, 0, .4)
    return b.finish()


def build_kelp(b):
    """Kelp under the water: the screen draws it faint, below the surface."""
    b.height = .9
    P._kelp(b, (0, 0, 0), 1.0, 'kelp_a', 4)
    P._kelp(b, (.3, .15, 0), .7, 'kelp_b', 3)
    return b.finish()


PLOT_FRAME, PLOT_ROOT = (448, 704), (224, 448)
SMALL_FRAME, SMALL_ROOT = (96, 192), (48, 160)
DECK_FRAME, DECK_ROOT = (128, 128), (64, 64)
SEA_FRAME, SEA_ROOT = (224, 224), (112, 160)
PIECES = {
    'guest': (build_guest, PLOT_FRAME, PLOT_ROOT),
    'kitchen': (build_kitchen, PLOT_FRAME, PLOT_ROOT),
    'dock': (build_dock, PLOT_FRAME, PLOT_ROOT),
    'locked': (build_locked, PLOT_FRAME, PLOT_ROOT),
    'empty': (build_empty, PLOT_FRAME, PLOT_ROOT),
    **{'trash-%d' % n: ((lambda n: lambda b: build_trash(b, n))(n), PLOT_FRAME, PLOT_ROOT) for n in range(1, 6)},
    'deck': (build_deck, DECK_FRAME, DECK_ROOT),
    'lamp': (build_street_lamp, SMALL_FRAME, SMALL_ROOT),
    'rail-post': (build_rail_post, SMALL_FRAME, SMALL_ROOT),
    'pile': (build_pile, SMALL_FRAME, SMALL_ROOT),
    'life-ring': (build_life_ring, SMALL_FRAME, SMALL_ROOT),
    'buoy': (build_buoy, SMALL_FRAME, SMALL_ROOT),
    'rowboat': (build_rowboat, SEA_FRAME, SEA_ROOT),
    'islet': (build_islet, SEA_FRAME, SEA_ROOT),
    'gull': (build_gull, SEA_FRAME, SEA_ROOT),
    'crate-float': (build_crate_float, SMALL_FRAME, SMALL_ROOT),
    'kelp': (build_kelp, SEA_FRAME, SEA_ROOT),
}
SCALE = 1   # 128 px per grid unit


def build_and_render(only=None):
    previous = bpy.context.window.scene
    sc = cap.scene()
    for o in [o for o in bpy.data.objects if o.name.startswith('grid88-')]:
        bpy.data.objects.remove(o, do_unlink=True)
    for c in [c for c in bpy.data.collections if c.name.startswith('S33_PROP_grid88-')]:
        bpy.data.collections.remove(c)
    stale = tuple('S33_' + c for c in OWN_COLOURS)   # shared-material cache: drop our colours so edits apply
    for m in [m for m in bpy.data.materials if m.name.startswith(('grid88-', 'S88_')) or m.name in stale]:
        bpy.data.materials.remove(m)
    OUT.mkdir(exist_ok=True)
    built = {}
    for pid, (fn, frame, root) in PIECES.items():
        if only and pid not in only: continue
        b = P.Builder('grid88-' + pid)
        a = fn(b)
        style.apply(a, 'grid88-' + pid)
        built[pid] = (a, frame, root)
    report = {}
    for pid, (a, frame, root) in built.items():
        for other, _, _ in built.values():
            other['collection'].hide_render = other is not a
        cap.configure_camera('square-top-front-oblique', frame, root, SCALE)
        sc.render.filepath = str(OUT / f'{pid}.png')
        bpy.ops.render.render(write_still=True, scene=sc.name)
        report[pid] = {'frameSize': list(frame), 'root': list(root)}
    for a, _, _ in built.values(): a['collection'].hide_render = False
    manifest = OUT / 'kit.json'
    old = json.loads(manifest.read_text()).get('pieces', {}) if manifest.exists() else {}
    old.update(report)
    manifest.write_text(json.dumps({'pxPerUnit': 128 * SCALE, 'plot': PLOT, 'street': STREET,
        'heightRatio': .7, 'pieces': old, 'source': 'blender/grid_kit.py'}, indent=2) + '\n')
    bpy.data.libraries.write(str(HERE / 'grid-kit.blend'), {sc}, fake_user=True, compress=True)
    bpy.context.window.scene = previous
    return report
