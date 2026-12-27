"""#104 Wasabi and Roe, #105 Sear, #106 Press, in the #100/#101 kitchen kit's family (steel,
amber trim, approved faceted finish, square top-front oblique camera, 0.7 height ratio).

Every station works on the plate on one belt tile (its work tile). That tile is #101's own
pieces (steel block, amber rail on each side no belt uses, corner posts); what stands beside
and over it is new here:
  wasabi-bar, wasabi-tool      a wasabi root in an amber collar, held in #101's ring of posts
  roe-body-D, roe-arm-D        a bowl of roe on a cabinet beside the belt, a spout over the plate
  sear-body-D, sear-arm-D      a red gas bottle beside the belt, a burner over the plate
  press-side-D, press-tower-D  the Press's two low sides and the tower on its far corner
  press-arm-D, press-tool      the tower's arm, and the wooden block it brings down
D is the way the machine stands from its work tile (the Press: the first of its two sides,
clockwise). Bodies are rooted on their own floor tile, arms and tools on the work tile.
Plates: the add-ons as layers, seared salmon, and pressed rice and tuna cut in three.

Run: blender -b --python stations_kit.py        Writes ../kit/*.png, ../kit/kit.json, ./stations-kit.blend
"""
import bpy, json, math, random, importlib.util
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'kit'
spec = importlib.util.spec_from_file_location('k100', HERE.parents[1] / 'kitchen-100-preview/blender/kitchen_kit.py')
K = importlib.util.module_from_spec(spec); spec.loader.exec_module(K)
P, style, cap = K.P, K.style, K.cap
cap.SCENE_NAME = 'Sushi104 Stations Kit'
P.PALETTE.update({'amber': 'E39A35', 'amber_light': 'F3C46E', 'amber_dark': 'B96A2A', 'steel_light': 'AEBAC0',
                  'wasabi': '86B93C', 'wasabi_light': 'B4DB5E', 'wasabi_dark': '5C8A2C', 'stalk': 'D9E8A0',
                  'roe': 'F2541B', 'roe_light': 'FF9A4A', 'gas': 'D8402F', 'gas_dark': 'A62C24', 'burner': '39424C', 'glow': 'FF9B2E',
                  'seared': 'C77743', 'seared_light': 'E3A574', 'char': '4E2A1C', 'plank': 'C98B4A', 'plank_light': 'E2AC68', 'plank_dark': '8A5628',
                  'rice_press': 'F1EBD8', 'tuna_press': 'B91F38'})
TOP = 1.06
E = .44               # #101's ring posts, from the tile centre
ZP = .061             # a plate's face


def lathe(b, name, profile, color, n=20, at=(0, 0)):
    verts = [(at[0] + r * math.cos(2 * math.pi * i / n), at[1] + r * math.sin(2 * math.pi * i / n), z) for r, z in profile for i in range(n)]
    faces = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(len(profile) - 1) for i in range(n)]
    return b.mesh(name, verts, faces, color)


def cabinet(b, w=.94, d=.94, h=.6):
    """The steel cabinet every body stands on, with the kitchen's amber stripe."""
    b.box('kick', (0, 0, .04), (w - .05, d - .05, .08), 'steel_dark', 0)
    b.box('cabinet', (0, 0, h / 2 + .04), (w, d, h - .08), 'steel', .025)
    b.box('stripe', (0, 0, h - .16), (w + .012, d + .012, .09), 'amber', 0)
    b.box('top', (0, 0, h + .02), (w + .03, d + .03, .06), 'steel', .02)


# ------------------------------------------------------------------ Wasabi
def wasabi_bar(b):
    b.height = TOP
    b.box('bar', (0, 0, 1.0), (2 * E, .09, .07), 'steel_light', .012)
    b.cyl('collar', (0, 0, 1.0), .24, .08, 'amber', 16)
    return b.finish()


def wasabi_tool(b):   # a wasabi root, point down, its leaf stalks on top
    b.height = 1.3
    lathe(b, 'root', [(.045, .8), (.11, .88), (.14, .96), (.17, 1.05), (.18, 1.14), (.19, 1.22), (.14, 1.28), (.001, 1.3)], 'wasabi', 12)
    for i, z in enumerate((.92, 1.09, 1.18)):
        r = (.134, .188, .196)[i]
        b.cyl('ring_%d' % i, (0, 0, z), r, .022, 'wasabi_dark', 12)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .3
        b.beam('stalk_%d' % i, (.06 * math.cos(a), .06 * math.sin(a), 1.25), (.13 * math.cos(a), .13 * math.sin(a), 1.42), .05, 'stalk')
        b.ico('leaf_%d' % i, (.16 * math.cos(a), .16 * math.sin(a), 1.45), (.085, .085, .035), 'leaf' if i % 2 else 'green', 1)
    b.ico('tip', (0, 0, .8), (.055, .055, .04), 'wasabi_light', 2)
    return b.finish()


# ------------------------------------------------------------------ Roe      (its body stands south of the work tile)
def beads(b, name, n, spread, z, r, seed, dome=.5, at=(0, 0)):
    rnd = random.Random(seed)
    for i in range(n):
        q = math.sqrt((i + .5) / n); a = i * 2.39996
        x, y = at[0] + spread * q * math.cos(a), at[1] + spread * q * math.sin(a)
        b.ico('%s_%d' % (name, i), (x, y, z + dome * spread * (1 - q * q)), (r, r, r), 'roe_light' if rnd.random() < .16 else 'roe', 2)


def roe_body(b):
    b.height = TOP
    cabinet(b)
    lathe(b, 'bowl', [(.2, .65), (.33, .72), (.41, .86), (.43, .92), (.38, .92), (.34, .84)], 'cream', 24)
    lathe(b, 'band', [(.405, .82), (.418, .82), (.432, .87), (.415, .87)], 'blue', 24)
    b.cyl('fill', (0, 0, .85), .36, .06, 'roe', 24)
    beads(b, 'bead', 34, .31, .89, .066, 4, .28)
    return b.finish()


def roe_arm(b):       # a short spout from the bowl (south); it stops at the belt's edge, clear of the plate
    b.height = 1.15
    b.beam('trough', (0, -.78, 1.02), (0, -.33, .93), .24, 'steel_light', .05)
    for s in (-1, 1): b.beam('lip_%d' % s, (s * .13, -.8, 1.07), (s * .13, -.31, .97), .04, 'amber', .09)
    for i in range(8): b.ico('row_%d' % i, ((-.05, .05)[i % 2], -.74 + i * .055, 1.06 - i * .011), (.056, .056, .056), 'roe_light' if i % 3 == 0 else 'roe', 1)
    return b.finish()


# ------------------------------------------------------------------ Sear
def sear_body(b):
    b.height = TOP
    cabinet(b, h=.42)
    lathe(b, 'bottle', [(.29, .46), (.32, .5), (.32, .86), (.27, .97), (.13, 1.03), (.001, 1.03)], 'gas', 20)
    lathe(b, 'band', [(.325, .62), (.335, .62), (.335, .7), (.325, .7)], 'cream', 20)
    b.cyl('neck', (0, 0, 1.06), .085, .1, 'amber', 12)
    lathe(b, 'cradle', [(.33, .46), (.37, .46), (.37, .53), (.33, .53)], 'steel_dark', 20)
    # A small flame mark on the label's four sides, so it reads from every way round.
    for i in range(4):
        a = math.pi / 2 * i
        b.ico('mark_%d' % i, (.325 * math.cos(a), .325 * math.sin(a), .79), (.045, .045, .07), 'yellow', 1)
    return b.finish()


def sear_arm(b):      # the pipe goes round by the side, so it never crosses the plate
    b.height = 1.5
    Z = 1.38
    b.cyl('valve', (0, -1.0, 1.2), .1, .26, 'steel_dark', 12)
    b.cyl('knob', (0, -1.0, 1.36), .13, .07, 'amber', 10)
    pts = [(0, -1.0, 1.27), (.37, -.78, Z), (.37, -.12, Z), (0, 0, Z)]
    for i in range(3): b.beam('pipe_%d' % i, pts[i], pts[i + 1], .085, 'steel')
    for i in (1, 2): b.ico('elbow_%d' % i, pts[i], (.068, .068, .068), 'amber', 1)
    b.cyl('drop', (0, 0, 1.36), .065, .12, 'steel_light', 12)
    lathe(b, 'burner', [(.17, 1.16), (.18, 1.19), (.15, 1.27), (.075, 1.33), (.001, 1.33)], 'burner', 20)
    lathe(b, 'rim', [(.172, 1.15), (.195, 1.155), (.195, 1.195), (.175, 1.195)], 'amber', 20)
    b.cyl('glow', (0, 0, 1.155), .16, .012, 'glow', 20)
    return b.finish()


# ------------------------------------------------------------------ Press    (canonical: body to the east and south)
def press_side(b):    # the low side south of the work tile; its tower is to the east
    b.height = TOP
    b.box('kick', (.02, 0, .04), (.94, .9, .08), 'steel_dark', 0)
    b.box('block', (.02, 0, .31), (.96, .95, .5), 'steel', .02)
    b.box('stripe', (.02, 0, .44), (.97, .962, .09), 'amber', 0)
    b.box('top', (.02, 0, .6), (.98, .97, .08), 'steel', .02)
    for i in range(2):                                     # two moulds waiting on the side
        b.box('mould_%d' % i, (-.14, 0, .69 + .1 * i), (.42 - .05 * i, .5 - .05 * i, .09), 'plank_light' if i else 'plank_dark', .015)
    return b.finish()


def press_side_e(b):  # the low side east of the work tile; its tower is to the south
    b.height = TOP
    b.box('kick', (0, -.02, .04), (.9, .94, .08), 'steel_dark', 0)
    b.box('block', (0, -.02, .31), (.95, .96, .5), 'steel', .02)
    b.box('stripe', (0, -.02, .44), (.962, .97, .09), 'amber', 0)
    b.box('top', (0, -.02, .6), (.97, .98, .08), 'steel', .02)
    b.box('weight', (0, .12, .7), (.46, .3, .12), 'steel_dark', .02)
    b.box('grip', (0, .12, .79), (.2, .07, .06), 'amber', .015)
    return b.finish()


def press_tower(b):   # its arm leaves toward the work tile, north-west
    b.height = 1.3
    b.box('kick', (0, 0, .04), (.94, .94, .08), 'steel_dark', 0)
    b.box('block', (0, 0, .33), (.98, .98, .54), 'steel', .025)
    b.box('stripe', (0, 0, .44), (.992, .992, .09), 'amber', 0)
    b.box('column', (0, 0, .96), (.5, .5, .76), 'plank', .04)
    for z in (.72, 1.18): b.box('strap_%s' % z, (0, 0, z), (.53, .53, .07), 'amber', .015)
    b.box('cap', (0, 0, 1.37), (.6, .6, .09), 'plank_dark', .03)
    return b.finish()


def press_arm(b):
    b.height = 1.45
    b.beam('arm', (.92, -.92, 1.42), (-.02, .02, 1.42), .24, 'plank', .15)
    b.beam('plate', (.8, -.8, 1.505), (.1, -.1, 1.505), .09, 'steel', .03)
    b.cyl('head', (0, 0, 1.42), .19, .2, 'amber', 16)
    b.cyl('hub', (0, 0, 1.53), .12, .05, 'amber_dark', 16)
    return b.finish()


def press_tool(b):    # in its raised place; the game brings it down
    b.height = 1.45
    b.cyl('ram', (0, 0, 1.33), .07, .46, 'steel_light', 12)
    b.box('head', (0, 0, 1.15), (.34, .28, .05), 'steel_dark', .015)
    b.box('block', (0, 0, 1.045), (.6, .46, .16), 'plank_dark', .02)
    b.box('band', (0, 0, 1.0), (.612, .472, .04), 'amber', 0)
    return b.finish()


# ------------------------------------------------------------------ plates
def small(b):
    b.root.scale = (.6, .6, .6); return b.finish()


def add_wasabi(b):    # a dab, sitting on whatever is under it
    b.height = .25
    b.ico('dab', (.02, 0, ZP + .035), (.115, .1, .06), 'wasabi', 2)
    b.ico('swirl', (.03, .01, ZP + .085), (.07, .06, .04), 'wasabi_light', 2)
    return small(b)


def add_roe(b):
    b.height = .25
    beads(b, 'roe', 15, .135, ZP + .03, .046, 7, .3)
    return small(b)


def seared_slab(b):
    b.height = .3
    b.box('slab', (0, 0, ZP + .04), (.44, .23, .08), 'seared', .03)
    for i, x in enumerate((-.14, -.03, .08)):
        b.box('char_%d' % i, (x, 0, ZP + .083), (.04, .21, .005), 'char', .001).rotation_euler.z = -.3
    b.box('edge', (.185, 0, ZP + .05), (.05, .2, .066), 'char', .015)
    return small(b)


def seared_plate(b):  # #100's salmon plate, seared
    b.height = .3
    b.cyl('plate_foot', (0, 0, .018), .22, .036, 'cream', 20)
    b.cyl('plate', (0, 0, .045), .285, .032, 'white', 24)
    for i, x in enumerate((-.1, .1)):
        t = .18 * (1 if i else -1)
        b.box('slice_%d' % i, (x, 0, .1), (.17, .3, .075), 'seared', .03).rotation_euler.y = t
        for j, y in enumerate((-.09, .01, .1)):
            b.box('char_%d_%d' % (i, j), (x, y, .14), (.16, .036, .005), 'char', .001).rotation_euler.y = t
    return small(b)


def pressed(b, item, h, w=.46):      # one block, cut in three
    b.height = .3 if item != 'rice_press' else .22
    for i in (-1, 0, 1):
        b.box('cut_%d' % i, (i * w / 3, 0, ZP + h / 2), (w / 3 - .022, .3, h), item, .008)
        if item == 'tuna_press':
            b.box('fat_%d' % i, (i * w / 3, 0, ZP + h + .001), (.02, .26, .004), 'tuna_light', .001)
    return small(b)


D4 = ['N', 'E', 'S', 'W']
WIDE = ((416, 480), (208, 320))       # arms reach past their own tile
TILE = ((192, 352), (96, 256))
PIECES = {
    'wasabi-bar': (wasabi_bar, ['S'], TILE), 'wasabi-tool': (wasabi_tool, ['S'], TILE),
    'roe-body': (roe_body, ['S'], TILE), 'roe-arm': (roe_arm, D4, WIDE),
    'sear-body': (sear_body, ['S'], TILE), 'sear-arm': (sear_arm, D4, WIDE),
    'press-side-a': (press_side_e, D4, TILE), 'press-side-b': (press_side, D4, TILE), 'press-tower': (press_tower, ['S'], TILE),
    'press-arm': (press_arm, D4, WIDE), 'press-tool': (press_tool, ['S'], TILE),
    'stack-wasabi': (add_wasabi, ['S'], TILE), 'stack-roe': (add_roe, ['S'], TILE),
    'stack-salmon.sear': (seared_slab, ['S'], TILE), 'plate-salmon.sear': (seared_plate, ['S'], TILE),
    'stack-rice.press': (lambda b: pressed(b, 'rice_press', .1), ['S'], TILE), 'stack-tuna.press': (lambda b: pressed(b, 'tuna_press', .06), ['S'], TILE),
}
SCALE = 2


def main():
    sc = cap.scene(); OUT.mkdir(exist_ok=True)
    built, info = {}, {}
    for pid, (fn, dirs, _) in PIECES.items():
        b = P.Builder('kitchen104-' + pid); a = fn(b); style.apply(a, 'kitchen104-' + pid); built[pid] = a
    for pid, (fn, dirs, (frame, root)) in PIECES.items():
        for o in built.values(): o['collection'].hide_render = o is not built[pid]
        for d in dirs:
            built[pid]['root'].rotation_euler.z = K.ROT[d]
            cap.configure_camera('square-top-front-oblique', frame, root, SCALE)
            sc.render.filepath = str(OUT / f'{pid}-{d}.png'); bpy.ops.render.render(write_still=True, scene=sc.name)
        built[pid]['root'].rotation_euler.z = 0
        info[pid] = {'directions': dirs, 'frameSize': frame, 'root': root}
    for a in built.values(): a['collection'].hide_render = False
    (OUT / 'kit.json').write_text(json.dumps({'cellSize': 128, 'scale': SCALE, 'pieces': info, 'source': 'blender/stations_kit.py',
        'heights': {'salmon.sear': .08 * .6, 'rice.press': .1 * .6, 'tuna.press': .06 * .6, 'wasabi': .1 * .6, 'roe': .08 * .6}}, indent=1) + '\n')
    bpy.data.libraries.write(str(HERE / 'stations-kit.blend'), {sc}, fake_user=True, compress=True)


main()
