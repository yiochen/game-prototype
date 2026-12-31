"""#94 Plater, coloured plates and paper, in the kitchen kit's family (#100, #101, #104).

  paper-<item>        one ingredient as an inlet sends it, on a sheet of kraft paper (no plate)
  stack-paper         the empty sheet, under a dish of several layers
  plate-<colour>      the five plates (docs/plate-color-tiers.md): colour and rim pattern
  plater-dome-<colour> the Plater's silver dome, its brim in the colour it is set to
  stack-<item>        layers for the ingredients a catch unlocks: eel, squid, parrotfish
The Plater's ring and posts are #101's.

Run: blender -b --python plater_kit.py        Writes ../kit/*.png, ../kit/kit.json, ./plater-kit.blend
"""
import bpy, json, math, importlib.util
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'kit'
spec = importlib.util.spec_from_file_location('k100', HERE.parents[1] / 'kitchen-100-preview/blender/kitchen_kit.py')
K = importlib.util.module_from_spec(spec); spec.loader.exec_module(K)
P, style, cap = K.P, K.style, K.cap
cap.SCENE_NAME = 'Sushi94 Plater Kit'
P.PALETTE.update({'kraft': 'C79A62', 'kraft_dark': 'A67A45', 'kraft_light': 'DDB680',
                  'silver': '8FA5B8', 'silver_light': 'F7FBFF', 'silver_mid': 'A9BDCC', 'silver_dark': '71879B', 'gold': 'F4B52C', 'gold_dark': 'C98A1C',
                  'p_white': 'FFF9EC', 'p_brown': '8A4A20', 'p_yellow': 'FFC61A', 'p_red': 'E3342B', 'p_blue': '1C6FE0', 'p_black': '2A2A33', 'p_mark': 'FFFFFF',
                  'eel': '8C5A3C', 'eel_light': 'D9B08C', 'eel_sear': '7A3A18', 'eel_glaze': 'C9692A', 'char': '4E2A1C',
                  'squid': 'F3E9F4', 'squid_light': 'C9A7DD', 'budai': '7FD0C2', 'budai_light': 'F7A8B4', 'seared': 'C77743'})
ZP = .061             # a sheet's or small plate's face, before the .6 scale (as #101)
TIERS = ['white', 'yellow', 'red', 'blue', 'black']


# ------------------------------------------------------------------ paper
def paper(b):
    """A crumpled-square sheet, a corner turned up."""
    b.box('sheet', (0, 0, .045), (.56, .46, .026), 'kraft', .008, (0, 0, .1))
    b.box('crease', (-.02, 0, .0595), (.012, .44, .003), 'kraft_dark', 0, (0, 0, .1))
    b.box('corner', (.235, -.17, .066), (.11, .1, .014), 'kraft_light', .004, (.25, -.35, .1))


class OnPaper(P.Builder):      # #100's plates of one ingredient, their plate swapped for paper
    def cyl(self, name, *a, **k):
        if name == 'plate_foot': return paper(self)
        if name == 'plate': return None
        return super().cyl(name, *a, **k)


def small(b):
    b.root.scale = (.6, .6, .6); return b.finish()


def loose(b, item):
    b.height = .3; paper(b)
    if item == 'salmon.sear':
        for i, x in enumerate((-.1, .1)):
            t = .18 * (1 if i else -1)
            b.box('slice_%d' % i, (x, 0, .1), (.17, .3, .075), 'seared', .03).rotation_euler.y = t
            for j, y in enumerate((-.09, .01, .1)): b.box('char_%d_%d' % (i, j), (x, y, .14), (.16, .036, .005), 'char', .001).rotation_euler.y = t
        return small(b)
    fish(b, item, .02)
    return small(b)


def fish(b, item, z=0):
    """A slab of the ingredient, .08 high from ZP + z."""
    c = 'eel_sear' if item == 'eel.sear' else item
    b.box('slab', (0, 0, ZP + z + .04), (.44, .24, .08), c, .03)
    top = ZP + z + .082
    if item == 'eel':
        b.box('belly', (0, 0, top), (.4, .05, .004), 'eel_light', .001)
    elif item == 'eel.sear':
        for i, x in enumerate((-.15, -.05, .05, .15)): b.box('glaze_%d' % i, (x, 0, top), (.05, .21, .005), 'eel_glaze', .001).rotation_euler.z = -.2
    elif item == 'squid':
        for i, x in enumerate((-.14, -.047, .047, .14)): b.box('score_%d' % i, (x, 0, top), (.018, .2, .004), 'squid_light', .001).rotation_euler.z = .5
        for i, x in enumerate((-.14, -.047, .047, .14)): b.box('cross_%d' % i, (x, 0, top + .001), (.018, .2, .004), 'squid_light', .001).rotation_euler.z = -.5
    else:
        for i, x in enumerate((-.13, 0, .13)): b.box('blush_%d' % i, (x, 0, top), (.05, .2, .004), 'budai_light', .001).rotation_euler.z = -.3


def layer(b, item):
    b.height = .3; fish(b, item); return small(b)


# ------------------------------------------------------------------ plates (full size: a plated dish is bigger than one on paper)
R = .3                # rim
FACE = .046           # where the food stands


def lathe(b, name, profile, color, n=40, z=0):
    verts = [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), h + z) for r, h in profile for i in range(n)]
    faces = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(len(profile) - 1) for i in range(n)]
    return b.mesh(name, verts, faces, color)


def rim_z(r): return FACE + (r - .19) / (R - .19) * .022 + .0025      # just above the sloping rim


def patch(b, name, pts, color):
    """A flat mark on the rim: a strip between two lines of (x, y) points."""
    a, c = pts; n = len(a)
    verts = [(x, y, rim_z(math.hypot(x, y))) for x, y in a + c]
    return b.mesh(name, verts, [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], color)


def arc(cx, cy, r, a0, a1, n=14): return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]
def ring(b, name, r0, r1, color, a0=0, a1=2 * math.pi, n=40): return patch(b, name, (arc(0, 0, r1, a0, a1, n), arc(0, 0, r0, a0, a1, n)), color)


def waves(b, color):
    """Half rounds standing on the rim's edge, all the way round."""
    n, rr = 12, R - .006
    for i in range(n):
        t = 2 * math.pi * (i + .5) / n; cx, cy = rr * math.cos(t), rr * math.sin(t)
        for j, (o, w) in enumerate(((.07, .016), (.036, .016))):
            patch(b, 'wave_%d_%d' % (i, j), (arc(cx, cy, o, t + math.pi * .56, t + math.pi * 1.44), arc(cx, cy, o - w, t + math.pi * .56, t + math.pi * 1.44)), color)


def plate(b, tier):
    b.height = .3
    c = 'p_' + tier
    b.cyl('foot', (0, 0, .01), .17, .02, c, 32)
    lathe(b, 'dish', [(.001, FACE), (.185, FACE), (.2, FACE + .004), (R, FACE + .022), (R + .008, FACE + .014), (.2, .015), (.001, .015)], c)
    if tier == 'white':
        ring(b, 'line_a', .268, .284, 'p_brown'); ring(b, 'line_b', .232, .242, 'p_brown')
    elif tier == 'yellow':
        for i in range(12):
            t = 2 * math.pi * i / 12; patch(b, 'dot_%d' % i, (arc(.25 * math.cos(t), .25 * math.sin(t), .024, 0, math.pi), [(x, 2 * .25 * math.sin(t) - y) for x, y in arc(.25 * math.cos(t), .25 * math.sin(t), .024, 0, math.pi)]), 'p_mark')
    elif tier == 'red':
        for i in range(12):
            t = 2 * math.pi * i / 12; ring(b, 'dash_%d' % i, .238, .264, 'p_mark', t - .15, t + .15, 6)
    elif tier == 'blue':
        waves(b, 'p_mark')
    else:
        waves(b, 'gold'); ring(b, 'line', .284, .298, 'gold')
    return b.finish()


# ------------------------------------------------------------------ the Plater's dome
def dome(b, tier):
    b.height = 1.06
    n, z0, r, h = 24, .67, .32, .3
    prof = [(r, z0), (r * .98, z0 + h * .3), (r * .84, z0 + h * .64), (r * .5, z0 + h * .91), (.001, z0 + h)]
    for i, c in enumerate(('silver_dark', 'silver', 'silver_mid', 'silver')): lathe(b, 'dome_%d' % i, prof[i:i + 2], c, n)
    lathe(b, 'brim', [(r - .01, z0 - .02), (r + .075, z0 - .02), (r + .075, z0 + .025), (r - .01, z0 + .04)], 'p_' + tier, n)
    lathe(b, 'line', [(r + .02, z0 + .04), (r + .045, z0 + .036)], {'white': 'p_brown', 'black': 'gold'}.get(tier, 'p_mark'), n)
    for i, (a, s) in enumerate(((2.3, .055), (2.75, .03))):          # a glint on its shoulder
        b.ico('glint_%d' % i, (r * .72 * math.cos(a), r * .72 * math.sin(a), z0 + h * .74), (s * 1.3, s, s * .5), 'silver_light', 2)
    b.cyl('stem', (0, 0, z0 + h + .02), .05, .05, 'gold_dark', 12)
    b.ico('knob', (0, 0, z0 + h + .085), (.085, .085, .075), 'gold', 2)
    return b.finish()


FRAME, ROOT, SCALE = (192, 352), (96, 256), 2
PIECES = {'stack-paper': (lambda b: (paper(b), setattr(b, 'height', .2), small(b))[2])}
for i in ('salmon', 'tuna', 'rice', 'egg'): PIECES['paper-' + i] = (lambda i: lambda b: K.build_plate(b, i))(i)
for i in ('salmon.sear', 'eel', 'eel.sear', 'squid', 'budai'): PIECES['paper-' + i] = (lambda i: lambda b: loose(b, i))(i)
for i in ('eel', 'eel.sear', 'squid', 'budai'): PIECES['stack-' + i] = (lambda i: lambda b: layer(b, i))(i)
for t in TIERS:
    PIECES['plate-' + t] = (lambda t: lambda b: plate(b, t))(t)
    PIECES['plater-dome-' + t] = (lambda t: lambda b: dome(b, t))(t)


def main():
    sc = cap.scene(); OUT.mkdir(exist_ok=True); built, info = {}, {}
    for pid, fn in PIECES.items():
        b = (OnPaper if pid.startswith('paper-') else P.Builder)('plater94-' + pid); a = fn(b); style.apply(a, 'plater94-' + pid); built[pid] = a
    for pid in PIECES:
        for o in built.values(): o['collection'].hide_render = o is not built[pid]
        cap.configure_camera('square-top-front-oblique', FRAME, ROOT, SCALE)
        sc.render.filepath = str(OUT / f'{pid}-S.png'); bpy.ops.render.render(write_still=True, scene=sc.name)
        info[pid] = {'directions': ['S'], 'frameSize': FRAME, 'root': ROOT}
    for a in built.values(): a['collection'].hide_render = False
    (OUT / 'kit.json').write_text(json.dumps({'cellSize': 128, 'scale': SCALE, 'pieces': info, 'source': 'blender/plater_kit.py',
        'heights': {i: .08 * .6 for i in ('eel', 'eel.sear', 'squid', 'budai')}}, indent=1) + '\n')
    bpy.data.libraries.write(str(HERE / 'plater-kit.blend'), {sc}, fake_user=True, compress=True)


main()
