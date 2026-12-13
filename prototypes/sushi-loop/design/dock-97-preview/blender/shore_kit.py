"""#97 shore kit: the dock and the Workshop as their own structures on the sea shore,
in front of the pier and off the 5x4 plot grid. Built with the #88 grid kit's
builders, palette and catalog camera (square top-front oblique, 0.7 height ratio).

Run inside Blender (Blender MCP):
    exec(open(PATH).read(), g := {'__file__': PATH}); g['build_and_render']()
Writes one PNG per piece to ../kit/ plus kit.json, and the source to ./shore-kit.blend.

Units: one world unit = one grid unit. Axes: X right, -Y toward the viewer (south,
out to sea), Z up; z 0 is the pier deck. Each piece's root is the middle of its back
edge, where it meets the pier front, so the screen places it at (x, pier front).
"""
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
GRID = HERE.parents[1] / 'room-grid-88-preview/blender/grid_kit.py'
g = {'__file__': str(GRID)}
exec(open(GRID).read(), g)
P, bpy, _roof = g['P'], g['bpy'], g['_roof']
P.PALETTE.update({'water_deep': '1E6FB0', 'tarp': '77727F', 'slate': '55606B', 'slate_light': '6E7B87'})

DECK_Z = 0.0       # top of the pier deck
WATER_Z = -.42     # the sea surface, below the deck


def _piles(b, name, xs, ys, top=DECK_Z - .06):
    for x in xs:
        for y in ys:
            b.cyl('%s_%s_%s' % (name, x, y), (x, y, (top + WATER_Z - .3) / 2), .09, top - WATER_Z + .3, 'wood_end', 8)


def _planks(b, name, x0, x1, y0, y1, along='y', z=DECK_Z - .06):
    """A plank deck from x0..x1, y0..y1; planks run along `along`."""
    w = .19
    if along == 'y':
        n = max(1, round((x1 - x0) / w))
        for i in range(n):
            b.box('%s_%d' % (name, i), (x0 + (i + .5) * (x1 - x0) / n, (y0 + y1) / 2, z), ((x1 - x0) / n - .01, y1 - y0, .1),
                  'wood_light' if i % 3 == 0 else 'wood', .01)
    else:
        n = max(1, round((y1 - y0) / w))
        for i in range(n):
            b.box('%s_%d' % (name, i), ((x0 + x1) / 2, y0 + (i + .5) * (y1 - y0) / n, z), (x1 - x0, (y1 - y0) / n - .01, .1),
                  'wood_light' if i % 3 == 0 else 'wood', .01)


def _fender(b, name, loc):
    bpy.ops.mesh.primitive_torus_add(major_radius=.12, minor_radius=.05, major_segments=12, minor_segments=6,
                                     location=loc, rotation=(0, math.pi / 2, 0))
    b.add(bpy.context.object, name, 'metal_dark')


def _bollard(b, name, loc):
    x, y, z = loc
    b.cyl(name, (x, y, z + .1), .07, .2, 'metal_dark', 8)
    b.cyl(name + '_cap', (x, y, z + .21), .09, .04, 'metal_dark', 8)


def build_shore_dock(b):
    """The dock: a U-shaped jetty out into the sea round an open slip, the submarine
    moored in it under a crane. The sea shows through the slip (the screen draws it)."""
    b.footprint = (3.2, 3.0); b.height = 2.2
    # back deck joining the pier, and two fingers reaching out to sea
    _planks(b, 'back', -1.55, 1.55, -.55, 0, along='x')
    _planks(b, 'left', -1.55, -1.1, -2.9, -.55)
    _planks(b, 'right', .45, 1.55, -2.9, -.55)
    _piles(b, 'pile_l', (-1.45, -1.2), (-1.2, -2.8))
    _piles(b, 'pile_r', (.55, 1.45), (-1.2, -2.8))
    _piles(b, 'pile_b', (-.3,), (-.5,))
    # stringers along the slip edge, fenders hanging into it
    for x in (-1.1, .45):
        b.box('edge_%s' % x, (x, -1.72, DECK_Z - .14), (.06, 2.36, .14), 'wood_dark', .01)
        for y in (-1.3, -2.3):
            _fender(b, 'fender_%s_%s' % (x, y), (x + (.06 if x < 0 else -.06), y, DECK_Z - .24))
    for x, y in ((-1.3, -2.75), (1.3, -2.75), (-1.3, -.75)):
        _bollard(b, 'bollard_%s_%s' % (x, y), (x, y, DECK_Z))
    b.beam('mooring_l', (-1.3, -2.75, .2), (-.55, -1.9, -.2), .035, 'rope')
    b.beam('mooring_r', (-1.3, -.75, .2), (-.45, -1.2, -.2), .035, 'rope')
    # crane on the right finger, its hook over the submarine
    b.box('crane_base', (1.0, -1.25, .15), (.46, .46, .3), 'metal_dark', .02)
    b.box('crane_mast', (1.0, -1.25, .95), (.16, .16, 1.4), 'yellow', .015)
    b.beam('crane_arm', (1.0, -1.25, 1.6), (-.3, -1.55, 1.85), .11, 'yellow')
    b.beam('crane_brace', (1.0, -1.25, 1.1), (.45, -1.4, 1.72), .06, 'yellow')
    b.box('crane_weight', (1.32, -1.2, 1.55), (.3, .3, .26), 'metal_dark', .02)
    b.beam('crane_cable', (-.3, -1.55, 1.85), (-.3, -1.55, .7), .02, 'metal_dark')
    b.box('crane_hook', (-.3, -1.55, .65), (.12, .06, .12), 'metal_dark', .01)
    # winch, crates and a fuel drum on the right finger
    P._crate(b, (1.15, -2.45, DECK_Z), .36, 'crate_a')
    P._crate(b, (.75, -2.55, DECK_Z), .3, 'crate_b')
    b.cyl('drum', (1.2, -1.9, .18), .14, .36, 'red', 10)
    b.cyl('drum_band', (1.2, -1.9, .24), .145, .04, 'metal_dark', 10)
    # a lamp at the end of the left finger
    b.box('lamp_post', (-1.33, -2.5, .42), (.07, .07, .84), 'wood_dark', .01)
    b.box('lamp', (-1.33, -2.5, .9), (.18, .18, .2), None, .01)
    b.parts['lamp'].data.materials.append(g['_mat_emit']('grid_lamp', 'FFE08A', .5))
    b.box('lamp_cap', (-1.33, -2.5, 1.02), (.24, .24, .05), 'wood_dark', .01)
    P._submarine(b, (-.32, -1.75, WATER_Z - .05), .95, 'sub')
    return b.finish()


def build_shore_workshop(b):
    """The Workshop: a timber shed on piles over the water beside the dock, its big
    doors open on a workbench, a gear sign over them and a spare propeller outside."""
    b.footprint = (3.0, 3.0); b.height = 2.6
    _planks(b, 'gangway', -.3, .3, -.45, 0)
    _planks(b, 'deck', -1.45, 1.45, -2.9, -.45, along='x')
    _piles(b, 'pile', (-1.35, 0, 1.35), (-.55, -1.7, -2.8))
    # shed
    sx, sy, sw, sd, sh = 0, -1.15, 2.3, 1.25, 1.15
    z0 = DECK_Z - .01
    b.box('shed_back', (sx, sy + sd / 2 - .05, z0 + sh / 2), (sw, .1, sh), 'wood', .02)
    for s in (-1, 1):
        b.box('shed_side_%d' % s, (sx + s * (sw / 2 - .05), sy, z0 + sh / 2), (.1, sd, sh), 'wood', .02)
        b.box('shed_post_%d' % s, (sx + s * (sw / 2 - .02), sy - sd / 2 + .04, z0 + sh / 2), (.14, .14, sh + .04), 'wood_dark', .015)
    for i, x in enumerate((-.85, .85)):   # front wall either side of the big door
        b.box('shed_front_%d' % i, (x, sy - sd / 2 + .05, z0 + sh / 2), (.5, .1, sh), 'wood', .02)
    b.box('door_lintel', (0, sy - sd / 2 + .05, z0 + sh - .12), (1.3, .12, .24), 'wood_dark', .015)
    b.box('shed_floor_shade', (0, sy, z0 + .005), (sw - .2, sd - .2, .01), 'wood_dark', 0)
    # inside: workbench with a vice and tools, glowing lamp
    b.box('bench', (0, sy + .3, z0 + .38), (1.1, .4, .08), 'wood_light', .01)
    for x in (-.5, .5):
        b.box('bench_leg_%s' % x, (x, sy + .3, z0 + .17), (.07, .36, .34), 'wood_dark', .005)
    b.box('vice', (-.3, sy + .25, z0 + .47), (.16, .14, .1), 'metal', .01)
    b.box('pegboard', (0, sy + sd / 2 - .12, z0 + .8), (1.0, .03, .45), 'sand', .005)
    for i, x in enumerate((-.32, -.1, .12, .34)):
        b.box('tool_%d' % i, (x, sy + sd / 2 - .15, z0 + .82), (.05, .03, .3 - .05 * (i % 2)), 'metal_dark' if i % 2 else 'red', .005)
    b.box('shed_lamp', (0, sy + .1, z0 + .95), (.14, .14, .1), None, .01)
    b.parts['shed_lamp'].data.materials.append(g['_mat_emit']('ws_lamp', 'FFE6A0', 1.0))
    # roof and sign
    _roof(b, sx, sy + .1, z0 + sh, sw + .2, sd + .1, .5, 'red', 'orange', 'wood_dark', 'ws_roof')
    b.box('sign_board', (0, sy - sd / 2 - .12, z0 + sh + .05), (.7, .06, .44), 'navy', .02)
    b.cyl('gear', (0, sy - sd / 2 - .17, z0 + sh + .05), .13, .05, 'yellow', 12, (math.pi / 2, 0, 0))
    for i in range(8):
        a = i * math.pi / 4
        b.box('gear_tooth_%d' % i, (.16 * math.cos(a), sy - sd / 2 - .17, z0 + sh + .05 + .16 * math.sin(a)), (.07, .05, .07), 'yellow', .005, rot=(0, -a, 0))
    b.cyl('gear_hole', (0, sy - sd / 2 - .2, z0 + sh + .05), .05, .02, 'navy', 8, (math.pi / 2, 0, 0))
    # outside on the deck: a spare propeller, a toolbox and a coil of hose
    for i in range(3):
        a = i * 2 * math.pi / 3 + .3
        b.box('prop_blade_%d' % i, (-.95 + .16 * math.cos(a), -2.35, .35 + .16 * math.sin(a)), (.26, .04, .1), 'gold', .02, rot=(0, -a, 0))
    b.cyl('prop_hub', (-.95, -2.37, .35), .07, .08, 'metal_dark', 8, (math.pi / 2, 0, 0))
    b.box('prop_stand', (-.95, -2.3, .12), (.3, .14, .24), 'wood_dark', .01)
    b.box('toolbox', (.85, -2.4, .1), (.4, .24, .2), 'red', .02)
    b.box('toolbox_lid', (.85, -2.4, .22), (.42, .26, .04), 'red', .01)
    b.box('toolbox_handle', (.85, -2.4, .27), (.18, .04, .04), 'metal_dark', .005)
    bpy.ops.mesh.primitive_torus_add(major_radius=.17, minor_radius=.04, major_segments=14, minor_segments=6, location=(.3, -2.55, .04))
    b.add(bpy.context.object, 'hose', 'yellow')
    return b.finish()


SHORE_FRAME, SHORE_ROOT = (448, 704), (224, 224)   # root: the middle of the back edge, at deck height
g['OUT'] = HERE.parent / 'kit'
g['HERE'] = HERE
g['PIECES'] = {
    'shore-dock': (build_shore_dock, SHORE_FRAME, SHORE_ROOT),
    'shore-workshop': (build_shore_workshop, SHORE_FRAME, SHORE_ROOT),
}


def build_and_render(only=None):
    report = g['build_and_render'](only)
    src = HERE / 'grid-kit.blend'
    if src.exists(): src.rename(HERE / 'shore-kit.blend')
    return report
