"""#101 Join and merged/ruined plates, in the #100 kitchen kit's family (steel frame,
approved faceted finish, square top-front oblique camera, 0.7 height ratio).

The Join is drawn per floor tile over the ordinary belt, from pieces that look the same
whichever way it is turned, so one set serves both ways round:
  join-base        a steel block under each of its three belt tiles
  join-rail-NESW   an amber rail closing a tile side no belt uses; join-skirt goes under a south one
  join-post        a stout corner post, for the machine's two front corners
  join-post-back   the same post from the belt's rim up, for the back corners: the belt
                   stands in front of the rest of it (user, 2026-12-25)
  join-frame-back / join-frame-front   the middle's steel ring on four posts, split so
                   plates and the cover draw between
  join-cover       the amber serving cover, modelled in its lowered place; the game lifts it
Plates: stack-plate and stack-<ingredient> layers (drawn in z order, each lifted by what is
under it), and plate-ruined.

Run: blender -b --python join_kit.py            Writes ../kit/*.png, ../kit/kit.json, ./join-kit.blend
"""
import bpy, json, math, importlib.util
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'kit'
spec = importlib.util.spec_from_file_location('k100', HERE.parents[1] / 'kitchen-100-preview/blender/kitchen_kit.py')
K = importlib.util.module_from_spec(spec); spec.loader.exec_module(K)
P, style, cap = K.P, K.style, K.cap
cap.SCENE_NAME = 'Sushi101 Join Kit'
P.PALETTE.update({'amber': 'E39A35', 'amber_light': 'F3C46E', 'amber_dark': 'B96A2A', 'steel_light': 'AEBAC0',
                  'mush': '9A78A6', 'mush_dark': '75588A', 'mush_green': 'A9B94E', 'plate_grey': 'CFC9C2', 'crack': '5A5054'})
TOP = 1.06            # shared height for the finish's light-to-dark ramp
E = .44               # frame posts, from the tile centre


def base(b):
    b.height = TOP
    b.box('block', (0, 0, .33), (.97, .97, .54), 'steel', .02)
    b.box('kick', (0, 0, .04), (.92, .92, .08), 'steel_dark', 0)
    return b.finish()


def rail(b):          # the south side; the others are this one turned
    b.height = TOP
    b.box('rail', (0, -.415, .68), (1.0, .14, .2), 'amber', .025)
    return b.finish()


def skirt(b):         # the front panel under a south rail
    b.height = TOP
    b.box('skirt', (0, -.475, .34), (1.0, .03, .5), 'steel', .006)
    b.box('stripe', (0, -.492, .44), (1.0, .012, .1), 'amber', 0)
    return b.finish()


RIM = .73             # the belt's rim: what stands behind the belt shows only above it


def post(b, back=False):
    b.height = TOP
    z = RIM if back else 0
    b.box('post', (0, 0, (z + .8) / 2), (.17, .17, .8 - z), 'steel_light', 0 if back else .02)
    if not back: b.box('foot', (0, 0, .05), (.21, .21, .1), 'steel_dark', .01)
    b.box('cap', (0, 0, .84), (.21, .21, .1), 'amber', .025)
    return b.finish()


def frame(b, front):
    b.height = TOP
    y = -E if front else E
    for x in (-E, E):
        z = 0 if front else RIM
        b.box('post_%s' % x, (x, y, (z + 1) / 2), (.11, .11, 1.0 - z), 'steel_light', .015)
        if front: b.box('foot_%s' % x, (x, y, .05), (.15, .15, .1), 'steel_dark', .01)
        b.box('knuckle_%s' % x, (x, y, 1.01), (.17, .17, .13), 'amber', .025)
    b.box('bar', (0, y, 1.0), (2 * E, .09, .09), 'steel_light', .015)
    if not front:
        for x in (-E, E): b.box('side_%s' % x, (x, 0, 1.0), (.09, 2 * E, .09), 'steel_light', .015)
    return b.finish()


def cover(b):
    b.height = TOP
    n, z0, r, h = 16, .67, .335, .27
    rings = [(r, 0), (r * .97, h * .32), (r * .80, h * .66), (r * .46, h * .92), (.001, h)]
    verts = [(rr * math.cos(2 * math.pi * i / n), rr * math.sin(2 * math.pi * i / n), z0 + z) for rr, z in rings for i in range(n)]
    def band(a): return [(a * n + i, a * n + (i + 1) % n, (a + 1) * n + (i + 1) % n, (a + 1) * n + i) for i in range(n)]
    b.mesh('dome', verts, band(0) + band(1) + band(2) + band(3), 'amber')
    b.cyl('rim', (0, 0, z0 + .015), r + .035, .045, 'amber_dark', n)
    b.cyl('shine', (0, 0, z0 + h * .93), .15, .015, 'amber_light', n)
    b.cyl('stem', (0, 0, z0 + h + .02), .045, .05, 'amber_dark', 10)
    b.ico('knob', (0, 0, z0 + h + .075), (.075, .075, .06), 'red', 2)
    return b.finish()


ZP = .061             # the plate's face
def small(b):
    b.root.scale = (.6, .6, .6); return b.finish()

def stack_plate(b):
    b.height = .3
    b.cyl('plate_foot', (0, 0, .018), .22, .036, 'cream', 20)
    b.cyl('plate', (0, 0, .045), .285, .032, 'white', 24)
    return small(b)

def layer(b, item):
    b.height = .3 if item != 'rice' else .22
    if item == 'rice':
        b.box('rice', (0, 0, ZP + .065), (.37, .25, .13), 'rice', .05)
    elif item == 'egg':
        b.box('egg', (0, 0, ZP + .05), (.42, .22, .1), 'egg', .025)
        b.box('fold', (0, -.111, ZP + .05), (.41, .004, .012), 'egg_dark', 0)
    else:
        b.box('slab', (0, 0, ZP + .04), (.44, .23, .08), item, .03)
        for i, x in enumerate((-.13, -.04, .05, .14)):
            b.box('fat_%d' % i, (x, 0, ZP + .082), (.024, .2, .004), item + '_light', .001).rotation_euler.z = -.3
    return small(b)

def ruined(b):
    b.height = .3
    b.cyl('plate_foot', (0, 0, .018), .22, .036, 'plate_grey', 20)
    b.cyl('plate', (0, 0, .045), .285, .032, 'plate_grey', 24)
    for i, (x, y, l, a) in enumerate([(-.22, -.1, .11, .5), (.21, -.13, .12, -.8), (.2, .14, .1, .7)]):
        b.box('crack_%d' % i, (x, y, .0625), (l, .018, .004), 'crack', 0, (0, 0, a))
    for i, (x, y, z, s, c) in enumerate([(0, 0, .11, .2, 'mush'), (-.14, -.05, .09, .12, 'mush_dark'), (.14, -.04, .1, .13, 'mush'),
                                         (.03, .05, .19, .1, 'mush'), (-.06, -.08, .18, .085, 'mush_green'), (.11, .05, .19, .07, 'mush_green'), (.09, -.14, .11, .06, 'mush_green')]):
        b.ico('lump_%d' % i, (x, y, z), (s, s * .85, s * .7), c, 2)
    return small(b)


PIECES = {
    'join-base': (base, ['S']), 'join-rail': (rail, ['N', 'E', 'S', 'W']), 'join-skirt': (skirt, ['S']), 'join-post': (post, ['S']), 'join-post-back': (lambda b: post(b, True), ['S']),
    'join-frame-back': (lambda b: frame(b, False), ['S']), 'join-frame-front': (lambda b: frame(b, True), ['S']),
    'join-cover': (cover, ['S']), 'stack-plate': (stack_plate, ['S']), 'plate-ruined': (ruined, ['S']),
    **{'stack-' + i: ((lambda i: lambda b: layer(b, i))(i), ['S']) for i in ('rice', 'egg', 'salmon', 'tuna')},
}
FRAME, ROOT, SCALE = (192, 352), (96, 256), 2


def main():
    sc = cap.scene(); OUT.mkdir(exist_ok=True); built, info = {}, {}
    for pid, (fn, dirs) in PIECES.items():
        b = P.Builder('kitchen101-' + pid); a = fn(b); style.apply(a, 'kitchen101-' + pid); built[pid] = a
    for pid, (fn, dirs) in PIECES.items():
        for o in built.values(): o['collection'].hide_render = o is not built[pid]
        for d in dirs:
            built[pid]['root'].rotation_euler.z = K.ROT[d]
            cap.configure_camera('square-top-front-oblique', FRAME, ROOT, SCALE)
            sc.render.filepath = str(OUT / f'{pid}-{d}.png'); bpy.ops.render.render(write_still=True, scene=sc.name)
        built[pid]['root'].rotation_euler.z = 0
        info[pid] = {'directions': dirs, 'frameSize': FRAME, 'root': ROOT}
    (OUT / 'kit.json').write_text(json.dumps({'cellSize': 128, 'scale': SCALE, 'pieces': info, 'source': 'blender/join_kit.py',
        'heights': {'rice': .13 * .6, 'egg': .1 * .6, 'salmon': .08 * .6, 'tuna': .08 * .6}, 'frameCorner': E, 'coverLift': .27}, indent=1) + '\n')
    for a in built.values(): a['collection'].hide_render = False
    bpy.data.libraries.write(str(HERE / 'join-kit.blend'), {sc}, fake_user=True, compress=True)


main()
