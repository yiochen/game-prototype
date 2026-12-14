"""#97 shore kit: the Workshop on the sea shore in front of the pier, off the 5x4 plot
grid, and the submarine floating beside it. This is the Blender block-out; the shipped
look is the ImageGen refinement of it (../imagegen/), which keeps its camera and layout.
Built with the #88 grid kit's builders, palette and catalog camera (square top-front
oblique, 0.7 height ratio).

Run inside Blender (Blender MCP):
    g = {'__file__': PATH}; exec(open(PATH).read(), g); g['build_and_render']()
Writes one PNG per piece to ../kit/ plus kit.json, and the source to ./shore-kit.blend.

Units: one world unit = one grid unit. Axes: X right, -Y toward the viewer (out to
sea), Z up; z 0 is the pier deck. The Workshop's root is the middle of its back edge,
where it meets the pier front. The submarine's root is its waterline centre.
"""
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
GRID = HERE.parents[1] / 'room-grid-88-preview/blender/grid_kit.py'
g = {'__file__': str(GRID)}
exec(open(GRID).read(), g)
P, bpy = g['P'], g['bpy']

DECK_Z = 0.0       # top of the pier deck
WATER_Z = -.42     # the sea surface, below the deck
W_X0, W_X1, W_Y0, W_Y1 = -1.6, 1.6, -3.0, 0.0   # the Workshop's deck


def _piles(b, name, xs, ys, top=DECK_Z - .06):
    for x in xs:
        for y in ys:
            b.cyl('%s_%s_%s' % (name, x, y), (x, y, (top + WATER_Z - .3) / 2), .09, top - WATER_Z + .3, 'wood_end', 8)


def _planks(b, name, x0, x1, y0, y1, z=DECK_Z - .06):
    n = max(1, round((y1 - y0) / .19))
    for i in range(n):
        b.box('%s_%d' % (name, i), ((x0 + x1) / 2, y0 + (i + .5) * (y1 - y0) / n, z), (x1 - x0, (y1 - y0) / n - .01, .1),
              'wood_light' if i % 3 == 0 else 'wood', .01)


def _lamp_mat(name, on):
    return g['_mat_emit'](name + ('_on' if on else '_off'), 'FFD98A' if on else '6B6250', 1.6 if on else 0.)


def build_workshop(b, on):
    """An open-air boatyard workshop: no roof, a timber gantry with a chain hoist and
    string lights over the work floor, a workbench, a welding cart, salvage crates,
    a spare propeller, lamp posts, and stairs down into the water on the left where
    the submarine moors."""
    b.footprint = (3.2, 3.0); b.height = 2.2
    _planks(b, 'deck', W_X0, W_X1, W_Y0, W_Y1)
    _piles(b, 'pile', (W_X0 + .1, 0, W_X1 - .1), (-.2, -1.5, W_Y0 + .1))
    # stairs down into the water outside the left edge, running toward the viewer
    steps, sx, sw, y_top = 6, W_X0 - .45, .7, -1.2
    rise = (DECK_Z - WATER_Z + .2) / steps
    for i in range(steps):
        y = y_top - .1 - i * .22
        b.box('step_%d' % i, (sx, y, DECK_Z - .06 - (i + 1) * rise), (sw, .23, .06), 'wood_light' if i % 2 else 'wood', .008)
    b.box('landing', (sx, y_top + .15, DECK_Z - .06), (sw, .5, .1), 'wood', .01)
    for x in (sx - sw / 2, sx + sw / 2):
        b.beam('stair_string_%s' % x, (x, y_top, DECK_Z - .06), (x, y_top - steps * .22 - .1, WATER_Z - .3), .06, 'wood_dark')
    b.beam('stair_rail', (sx - sw / 2, y_top + .3, DECK_Z + .5), (sx - sw / 2, y_top - (steps - 1) * .22, WATER_Z + .45), .04, 'wood_dark')
    b.box('stair_post', (sx - sw / 2, y_top + .3, DECK_Z + .25), (.07, .07, .5), 'wood_dark', .008)
    _piles(b, 'stair_pile', (sx - sw / 2, sx + sw / 2), (y_top + .35, y_top - steps * .22))
    # a low rail round the open edges (front and right), with a gap at the stairs
    for x0, y0, x1, y1 in ((W_X0 + .05, W_Y0 + .05, W_X1 - .05, W_Y0 + .05), (W_X1 - .05, W_Y0 + .05, W_X1 - .05, -.1),
                           (W_X0 + .05, W_Y0 + .05, W_X0 + .05, -.1)):
        b.beam('rail_%s_%s' % (x0, y0), (x0, y0, DECK_Z + .42), (x1, y1, DECK_Z + .42), .05, 'wood_dark')
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / .7))
        for i in range(n + 1):
            t = i / n
            b.box('rail_post_%s_%s_%d' % (x0, y0, i), (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, DECK_Z + .2), (.06, .06, .44), 'wood_dark', .006)
    # the open gantry over the work floor: four posts, two beams, a cross beam with a chain hoist
    gx, gy0, gy1, gz = 1.25, -2.2, -.6, 1.35
    for x in (-gx, gx):
        for y in (gy0, gy1):
            b.box('gantry_post_%s_%s' % (x, y), (x, y, gz / 2), (.14, .14, gz), 'wood_dark', .015)
        b.box('gantry_beam_%s' % x, (x, (gy0 + gy1) / 2, gz + .05), (.16, gy1 - gy0 + .2, .14), 'wood', .015)
    b.box('gantry_cross', (0, -1.35, gz + .14), (2 * gx + .3, .16, .14), 'red', .015)
    b.box('hoist', (.3, -1.35, gz - .08), (.2, .16, .18), 'metal_dark', .015)
    b.beam('hoist_chain', (.3, -1.35, gz - .16), (.3, -1.35, .75), .03, 'metal')
    b.box('hoist_hook', (.3, -1.35, .7), (.1, .05, .1), 'metal_dark', .01)
    # a hull plate hanging from the hoist, being worked on
    b.box('hull_plate', (.3, -1.35, .52), (.5, .06, .3), 'yellow', .02)
    # string lights along the beams
    lamp = _lamp_mat('ws_bulb', on)
    for x in (-gx, gx):
        for i in range(6):
            y = gy0 + (i + .5) * (gy1 - gy0) / 6
            o = b.ico('bulb_%s_%d' % (x, i), (x + (.08 if x > 0 else -.08), y, gz - .07 - .06 * math.sin(math.pi * (i + .5) / 6)), (.05, .05, .06), None, 1)
            o.data.materials.append(lamp)
    # workbench at the back with a vice, tools and a desk lamp
    b.box('bench_top', (-.55, -.45, .5), (1.2, .42, .08), 'wood_light', .01)
    for x in (-1.08, -.02):
        b.box('bench_leg_%s' % x, (x, -.45, .23), (.07, .38, .46), 'wood_dark', .005)
    b.box('vice', (-.9, -.5, .6), (.16, .14, .12), 'metal', .01)
    b.box('toolboard', (-.55, -.2, .95), (1.1, .05, .62), 'sand', .006)
    for i, x in enumerate((-.95, -.75, -.55, -.35, -.15)):
        b.box('tool_%d' % i, (x, -.24, .98), (.05, .03, .32 - .06 * (i % 2)), 'metal_dark' if i % 2 else 'red', .004)
    b.beam('desk_lamp_arm', (-.2, -.5, .54), (-.35, -.6, .85), .03, 'metal_dark')
    o = b.box('desk_lamp', (-.38, -.62, .82), (.14, .12, .08), None, .01)
    o.data.materials.append(_lamp_mat('ws_desk', on))
    # welding cart with gas bottles, beside the hanging plate
    b.box('cart', (1.0, -1.2, .25), (.36, .3, .3), 'metal_dark', .015)
    for i, x in enumerate((.92, 1.08)):
        b.cyl('bottle_%d' % i, (x, -1.12, .62), .07, .48, 'red' if i else 'navy', 10)
    # salvage: crates and a heap of golden bolts at the front
    P._crate(b, (.95, -2.55, DECK_Z), .38, 'crate_a')
    P._crate(b, (.5, -2.7, DECK_Z), .3, 'crate_b')
    for i in range(7):
        a = i * 2.4
        b.cyl('bolt_%d' % i, (-.2 + .14 * math.cos(a), -2.55 + .1 * math.sin(a), .05 + .03 * (i % 3)), .05, .14, 'gold', 6,
              (math.pi / 2, 0, a))
    # spare propeller on a stand and a coil of hose
    for i in range(3):
        a = i * 2 * math.pi / 3 + .3
        b.box('prop_blade_%d' % i, (-.85 + .16 * math.cos(a), -2.5, .38 + .16 * math.sin(a)), (.26, .04, .1), 'gold', .02, rot=(0, -a, 0))
    b.cyl('prop_hub', (-.85, -2.52, .38), .07, .08, 'metal_dark', 8, (math.pi / 2, 0, 0))
    b.box('prop_stand', (-.85, -2.45, .13), (.3, .14, .26), 'wood_dark', .01)
    bpy.ops.mesh.primitive_torus_add(major_radius=.16, minor_radius=.04, major_segments=14, minor_segments=6, location=(1.25, -1.85, .04))
    b.add(bpy.context.object, 'hose', 'yellow')
    # lamp posts at the front corners
    for x in (W_X0 + .2, W_X1 - .2):
        b.box('post_%s' % x, (x, W_Y0 + .2, .5), (.08, .08, 1.0), 'wood_dark', .01)
        o = b.box('lantern_%s' % x, (x, W_Y0 + .2, 1.06), (.2, .2, .22), None, .01)
        o.data.materials.append(_lamp_mat('ws_lantern', on))
        b.box('lantern_cap_%s' % x, (x, W_Y0 + .2, 1.2), (.26, .26, .05), 'wood_dark', .01)
    return b.finish()


def build_sub(b):
    """The submarine afloat, its waterline at the root."""
    b.height = 1.0
    P._submarine(b, (0, 0, -.32), 1.0, 'sub')
    return b.finish()


WS_FRAME, WS_ROOT = (640, 704), (352, 224)   # root: middle of the back edge at deck height; room on the left for the stairs
SUB_FRAME, SUB_ROOT = (192, 224), (96, 128)
g['OUT'] = HERE.parent / 'kit'
g['HERE'] = HERE
g['PIECES'] = {
    'workshop-off': (lambda b: build_workshop(b, False), WS_FRAME, WS_ROOT),
    'workshop-on': (lambda b: build_workshop(b, True), WS_FRAME, WS_ROOT),
    'sub': (build_sub, SUB_FRAME, SUB_ROOT),
}


def build_and_render(only=None):
    report = g['build_and_render'](only)
    src = HERE / 'grid-kit.blend'
    if src.exists(): src.replace(HERE / 'shore-kit.blend')
    return report
