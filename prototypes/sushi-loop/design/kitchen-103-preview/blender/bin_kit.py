"""#103 Bin, in the #100/#101 kitchen kit's family (steel, amber trim, approved faceted
finish, square top-front oblique camera, 0.7 height ratio). Red is the kitchen's sign for
throwing away (the clearing hatch), so the hoop is red.

One open can, the same from every side: belt may run into it from any of the four. Its rim
sits just under the belt's deck, so a plate slides off the belt and drops in.
A side a belt feeds gets a chute (user, 2026-12-25: a connected belt must show it at a
glance): a steel tray from the belt's edge over the rim, between amber cheeks that carry
the belt's rails on and funnel in, reaching over the hoop. It belongs to the belt and stays still when the can bumps. No chute, no connection.
Run: blender -b --python bin_kit.py            Writes ../kit/bin-S.png, ../kit/bin-chute-<D>.png, ../kit/kit.json, ./bin-kit.blend
"""
import bpy, json, math, importlib.util
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / 'kit'
spec = importlib.util.spec_from_file_location('k100', HERE.parents[1] / 'kitchen-100-preview/blender/kitchen_kit.py')
K = importlib.util.module_from_spec(spec); spec.loader.exec_module(K)
P, style, cap = K.P, K.style, K.cap
cap.SCENE_NAME = 'Sushi103 Bin Kit'
P.PALETTE.update({'amber': 'E39A35', 'steel_light': 'AEBAC0', 'bag': '3B4152', 'bag_light': '565E73', 'pit': '1B1E28',
                  'hoop': 'D8402F', 'mush': '9A78A6', 'mush_green': 'A9B94E', 'bone': 'F4EFE2'})
RIM, HOLE, FLOOR = .60, .345, .26      # rim height, radius of the opening, height of the rubbish


def lathe(b, name, profile, color, n=24, wave=None):
    """A surface turned round Z from (radius, z) points; `wave` ripples the last ring's height."""
    verts = []
    for j, (r, z) in enumerate(profile):
        for i in range(n):
            a = 2 * math.pi * i / n
            verts.append((r * math.cos(a), r * math.sin(a), z + (wave if wave and j == len(profile) - 1 and i % 2 else 0)))
    faces = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(len(profile) - 1) for i in range(n)]
    return b.mesh(name, verts, faces, color)


def bin_(b):
    b.height = 1.06
    b.cyl('foot', (0, 0, .035), .37, .07, 'steel_dark', 24)
    lathe(b, 'can', [(.345, .05), (.405, RIM - .03)], 'steel')
    for i in range(12):                                    # pressed ribs
        a = 2 * math.pi * (i + .5) / 12
        b.box('rib_%d' % i, (.385 * math.cos(a), .385 * math.sin(a), .24), (.03, .05, .3), 'steel_light', .008, (0, 0, a))
    lathe(b, 'band', [(.368, .09), (.385, .09), (.392, .15), (.375, .15)], 'amber')
    # The bag: down inside, over the rim, and hanging outside under a red hoop.
    lathe(b, 'bag_in', [(HOLE, RIM), (HOLE - .02, RIM - .16), (.29, FLOOR - .02)], 'bag')
    lathe(b, 'bag_lip', [(HOLE, RIM), (HOLE + .03, RIM + .025), (.425, RIM + .015), (.44, RIM - .03)], 'bag_light')
    lathe(b, 'bag_out', [(.44, RIM - .03), (.435, RIM - .2)], 'bag', wave=.045)
    lathe(b, 'hoop', [(.44, RIM - .055), (.462, RIM - .055), (.462, RIM - .115), (.438, RIM - .115)], 'hoop')
    b.cyl('pit', (0, 0, FLOOR - .02), .3, .02, 'pit', 24)
    # Rubbish at the bottom: a fish bone and two lumps of mush.
    b.ico('lump_a', (-.13, -.1, FLOOR), (.1, .09, .06), 'mush', 2)
    b.ico('lump_b', (.15, .13, FLOOR), (.08, .07, .05), 'mush_green', 2)
    t = .5
    b.box('spine', (.02, .02, FLOOR + .05), (.32, .026, .02), 'bone', .004, (0, 0, t))
    for i, x in enumerate((-.07, 0, .07)):
        b.box('bone_%d' % i, (.02 + x * math.cos(t), .02 + x * math.sin(t), FLOOR + .05), (.024, .15 - .025 * i, .02), 'bone', .004, (0, 0, t))
    b.ico('head', (.02 - .17 * math.cos(t), .02 - .17 * math.sin(t), FLOOR + .05), (.055, .05, .03), 'bone', 2)
    return b.finish()


def prism(b, name, outline, z0, z1, color):
    """A flat outline (x, y, dz) raised from z0 to z1, each corner dropped by its dz."""
    n = len(outline)
    verts = [(x, y, z0 + d) for x, y, d in outline] + [(x, y, z1 + d) for x, y, d in outline]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return b.mesh(name, verts, faces, color)


def chute(b):         # the south side; the others are this one turned
    b.height = 1.06
    y0, y1, dip = -.505, -.315, -.03                         # the belt's edge, the lip over the hole, the slope down
    prism(b, 'tray', [(-.37, y0, 0), (.37, y0, 0), (.27, y1, dip), (-.27, y1, dip)], .60, .645, 'steel_dark')
    prism(b, 'lip', [(-.27, y1, dip), (.27, y1, dip), (.255, y1 + .035, dip * 1.3), (-.255, y1 + .035, dip * 1.3)], .60, .65, 'steel_light')
    for s in (-1, 1):
        prism(b, 'cheek_%d' % s, [(s * .455, y0, 0), (s * .36, y0, 0), (s * .26, y1, dip), (s * .335, y1, dip)][::s], .57, .755, 'amber')
        b.box('clamp_%d' % s, (s * .2, -.475, .5), (.09, .05, .2), 'steel_dark', .01)
    b.box('apron', (0, -.487, .575), (.86, .03, .11), 'amber', .008)
    return b.finish()


PIECES = {'bin': (bin_, ['S']), 'bin-chute': (chute, ['N', 'E', 'S', 'W'])}
FRAME, ROOT, SCALE = (192, 352), (96, 256), 2


def main():
    sc = cap.scene(); OUT.mkdir(exist_ok=True)
    built, info = {}, {}
    for pid, (fn, dirs) in PIECES.items():
        b = P.Builder('kitchen103-' + pid); a = fn(b); style.apply(a, 'kitchen103-' + pid); built[pid] = a
    for pid, (fn, dirs) in PIECES.items():
        for o in built.values(): o['collection'].hide_render = o is not built[pid]
        for d in dirs:
            built[pid]['root'].rotation_euler.z = K.ROT[d]
            cap.configure_camera('square-top-front-oblique', FRAME, ROOT, SCALE)
            sc.render.filepath = str(OUT / f'{pid}-{d}.png'); bpy.ops.render.render(write_still=True, scene=sc.name)
        built[pid]['root'].rotation_euler.z = 0
        info[pid] = {'directions': dirs, 'frameSize': FRAME, 'root': ROOT}
    for a in built.values(): a['collection'].hide_render = False
    (OUT / 'kit.json').write_text(json.dumps({'cellSize': 128, 'scale': SCALE, 'pieces': info,
        'source': 'blender/bin_kit.py', 'rim': RIM, 'hole': HOLE, 'floor': FLOOR}, indent=1) + '\n')
    bpy.data.libraries.write(str(HERE / 'bin-kit.blend'), {sc}, fake_user=True, compress=True)


main()
