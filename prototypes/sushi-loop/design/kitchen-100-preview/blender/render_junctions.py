"""#100 junction belt tiles: a tile with three or four links, in the #109 belt family.

Run with `blender -b --python render_junctions.py`. It reuses the #109 belt layer
builders (seats-109-preview/blender/render_belt_layers.py: plinth layers, rail lip
profile, flat toon colours), opens the approved straight belt source read-only for
its camera, light and materials, and writes one static sprite per junction shape:

  junction-<open edges>.png   plinth with the rail closing every edge without a link,
                              short rail stubs on corners between two links, and a
                              deck split on its diagonals: four slatted trapezoids round a centre square

The quadrant deck is the junction's deck. It does not move in the sprite: the game draws
its pointer (which way out the junction sends next) flat on the deck's top face,
so it can swing round as the junction takes turns. ../kit/junctions.json maps each
shape to its file with the deck's centre and top height.
"""
import bpy, bmesh, json, math, os

HERE = os.path.dirname(os.path.abspath(__file__))
BELT = os.path.join(HERE, '..', '..', 'seats-109-preview', 'blender', 'render_belt_layers.py')
src = open(BELT).read()
src = src[:src.rindex('\nmain()')]          # the builders only
NS = {'__file__': BELT, '__name__': 'belt109'}
exec(compile(src, BELT, 'exec'), NS)
OUT = os.path.join(HERE, '..', 'kit', 'belt')
loft, prism = NS['loft'], NS['prism']
HALF, TOP, KICK, INSET = NS['HALF'], NS['TOP'], NS['KICK'], NS['INSET']
LIP, SLOPE, INNER_S, OUTER_S = NS['LIP'], NS['SLOPE'], NS['INNER_S'], NS['OUTER_S']
DISC_R, DISC_Z = 0.31, 0.648
QUAD, CENTRE, SLATS = 0.35, 0.11, 4           # deck half side (to the rails), centre square half side, slats per arm

SHAPES = {'junction-ESW': 'ESW', 'junction-NSW': 'NSW', 'junction-NEW': 'NEW', 'junction-NES': 'NES', 'junction-NESW': 'NESW'}


def flat(name, colour):
    m = bpy.data.materials['WarmSoft_WoodFoot'].copy(); m.name = name
    for n in m.node_tree.nodes:
        for socket in n.inputs:
            if socket.type == 'RGBA' and not socket.is_linked: socket.default_value = colour + (1,)
    return m


def disc(name, root, r, z0, z1, material, segments=48):
    outline = [(r * math.cos(2 * math.pi * i / segments), r * math.sin(2 * math.pi * i / segments)) for i in range(segments)]
    ob = prism(name, root, outline, z0, z1, material)
    ob.modifiers['Bevel'].width = 0.008
    return ob


def build(root, links, m):
    """Geometry for one junction in root space: X east, Y north."""
    def rect(h):
        x0 = -0.5 if 'W' in links else -h; x1 = 0.5 if 'E' in links else h
        y0 = -0.5 if 'S' in links else -h; y1 = 0.5 if 'N' in links else h
        return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    obs = [prism('plinth-band', root, rect(HALF), TOP - 0.09, TOP, m['band']),
           prism('plinth', root, rect(HALF - 0.03), KICK, TOP - 0.085, m['wood']),
           prism('deck-bed', root, rect(HALF - 0.004), TOP - 0.01, 0.632, m['bed']),
           prism('toe-kick', root, rect(HALF - INSET), 0.0, KICK + 0.01, m['foot'])]
    bumper = lambda sd, so: [(sd, LIP[0]), (so, LIP[0]), (so, LIP[1]), (sd + (1 if so > sd else -1) * 0.03, LIP[1]), (sd, SLOPE)]
    edge_point = {'N': lambda t, s: (t, s), 'S': lambda t, s: (t, -s), 'E': lambda t, s: (s, t), 'W': lambda t, s: (-s, t)}
    for e in 'NESW':
        if e not in links:                     # a closed edge: the rail runs right across it
            a = -0.5 - NS['EXT']; b = 0.5 + NS['EXT']
            obs.append(loft('lip-' + e, root, edge_point[e], a, b, 4, bumper(INNER_S, OUTER_S), m['steel'], 0.038, (True, True)))
    # A corner between two links keeps the neighbours' rails meeting: a short L of rail.
    for v, h in (('N', 'E'), ('N', 'W'), ('S', 'E'), ('S', 'W')):
        if v in links and h in links:
            sx = 1 if h == 'E' else -1; sy = 1 if v == 'N' else -1
            # along the horizontal link's rail (parallel to x, at y = sy * s)
            t0, t1 = sorted((sx * INNER_S, sx * (0.5 + NS['EXT'])))
            obs.append(loft('stub-' + v + h + '-x', root, edge_point[v], t0, t1, 1, bumper(INNER_S, OUTER_S), m['steel'], 0.038, (sx < 0, sx > 0)))
            t0, t1 = sorted((sy * INNER_S, sy * (0.5 + NS['EXT'])))
            obs.append(loft('stub-' + v + h + '-y', root, edge_point[h], t0, t1, 1, bumper(INNER_S, OUTER_S), m['steel'], 0.038, (sy < 0, sy > 0)))
    # The junction's deck (user's sketch, 2026-12-19): split along its diagonals into four
    # trapezoids round a small centre square. A linked side's trapezoid carries slats across
    # its arm, so each arm's belt runs on into the middle; a closed side's is one plain plate.
    q, c, gap = QUAD, CENTRE, 0.012
    obs.append(prism('deck-seams', root, [(-q, -q), (q, -q), (q, q), (-q, q)], 0.62, DISC_Z - 0.004, m['bed']))
    obs.append(prism('deck-centre', root, [(-c + gap, -c + gap), (c - gap, -c + gap), (c - gap, c - gap), (-c + gap, c - gap)], 0.62, DISC_Z + 0.002, m['hub']))
    # one strip of the north trapezoid between distances d0 < d1 from the centre, turned to side e
    turn = {'N': lambda x, y: (x, y), 'S': lambda x, y: (-x, -y), 'E': lambda x, y: (y, -x), 'W': lambda x, y: (-y, x)}
    for e in 'NESW':
        cuts = [c + (q - c) * i / SLATS for i in range(SLATS + 1)] if e in links else [c, q]
        for i in range(len(cuts) - 1):
            d0, d1 = cuts[i] + gap, cuts[i + 1] - (gap if i < len(cuts) - 2 else 0)
            pts = [(-d0 + gap * 1.4, d0), (d0 - gap * 1.4, d0), (d1 - gap * 1.4, d1), (-d1 + gap * 1.4, d1)]
            ob = prism('deck-%s-%d' % (e, i), root, [turn[e](x, y) for x, y in pts], 0.62, DISC_Z, m['plate'])
            ob.modifiers['Bevel'].width = 0.004
        if e in links:                          # the arm's belt runs on to the tile edge
            for d0, d1 in ((q + gap, 0.425 - gap), (0.425 + gap, 0.5)):
                pts = [(-q + gap, d0), (q - gap, d0), (q - gap, d1), (-q + gap, d1)]
                ob = prism('deck-%s-arm-%.2f' % (e, d0), root, [turn[e](x, y) for x, y in pts], 0.62, DISC_Z, m['plate'])
                ob.modifiers['Bevel'].width = 0.004
    return obs


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {'frameSize': None, 'root': [192, 496], 'disc': {'centre': [0, 0], 'radius': DISC_R, 'height': DISC_Z, 'quad': QUAD}, 'shapes': {}}
    for shape, links in SHAPES.items():
        bpy.ops.wm.open_mainfile(filepath=NS['SRC'] + 'belt-straight-e/source/round-01.blend')
        scene = bpy.context.scene
        scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
        scene.render.film_transparent = True
        info['frameSize'] = [scene.render.resolution_x, scene.render.resolution_y]
        root = next(o for o in scene.objects if o.name.startswith('belt-straight-e__root'))
        root.rotation_euler = (0, 0, 0)
        m = {'band': flat('Fascia', (0.9, 0.62, 0.32)), 'wood': flat('Plinth', (0.74, 0.45, 0.21)),
             'foot': flat('Base', (0.24, 0.25, 0.28)), 'bed': flat('Deck bed', (0.05, 0.055, 0.065)),
             'steel': flat('Rail steel', (0.6, 0.62, 0.66)), 'plate': flat('Deck slats', (0.15, 0.16, 0.19)), 'hub': flat('Deck centre', (0.22, 0.23, 0.27))}
        for o in [o for o in scene.objects if o.type == 'MESH']: bpy.data.objects.remove(o)
        build(root, links, m)
        bpy.context.view_layer.update()
        scene.frame_set(1)
        scene.render.filepath = os.path.join(OUT, shape + '.png')
        bpy.ops.render.render(write_still=True)
        info['shapes'][shape] = {'links': links, 'image': shape + '.png'}
        print('rendered', shape)
    with open(os.path.join(HERE, '..', 'kit', 'junctions.json'), 'w') as f: json.dump(info, f, indent=1)


main()
