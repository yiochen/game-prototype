"""#109 belt layers: a belt tile as static body, moving deck, and static lips and notches.

Run with `blender -b --python render_belt_layers.py`. It opens each approved belt
source blend read-only (never saves it), swaps the legs, beams and brass for a
solid plinth that rises from the floor, and writes per shape and direction:

  body   one static frame: plinth (and toe kick), deck and rails hidden
  deck   the moving deck alone, 24 frames, cropped to the deck (6x4 atlas)
  lip    one static frame per lip part: a rounded honey-wood lip, one height
         all round, with a steel trim on its inner edge (body and deck held out)
  notch  what a lip leaves when a seat reaches it: a short stub of lip at each
         tile end and a low, lighter wood ledge between; start and end chutes
         have a "cap" lip across their outer end that never opens

The source rails are replaced. Parts are named by the room edges they close:
"N" for a straight edge, "N+E" for a turn's inner lip or its whole outer arc;
the arc also comes as two halves (one per edge) so one half can notch alone.

Sprites that come out the same are written once. A corner that turns the other
way is the same body and rails with the deck played backwards; a straight
turned half round is the same, too. kit/belt.json maps every shape and
direction to its files, and a deck to {image, reverse, shift}: frame i shows
atlas frame (shift + (reverse ? -i : i)) mod 24.
"""
import bpy, bmesh, json, math, os
import numpy as np
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

SRC = '/Users/yiouchen/dev/game-prototype/prototypes/sushi-loop/assets/production/source/blender/refinement/'
HERE = '/Users/yiouchen/dev/game-prototype/prototypes/sushi-loop/design/seats-109-preview'
OUT = os.path.join(HERE, 'kit', 'belt')
TMP = os.path.join(OUT, '_frames')
SHAPES = ['belt-straight-e', 'belt-corner-n-e', 'belt-corner-e-n', 'belt-start-e', 'belt-end-e']
ROT = {'N': 180, 'E': 90, 'S': 0, 'W': -90}   # publisherRootRotationsDegrees
FRAMES, COLS = 24, 6
EDGE_VEC = {'N': (0, 1), 'E': (1, 0), 'S': (0, -1), 'W': (-1, 0)}
HALF = 0.46            # the plinth's half width, just inside the rails' outer face
TOP, KICK, INSET = 0.6, 0.1, 0.02


def nearest_edge(x, y):
    return min(EDGE_VEC, key=lambda e: 0.5 - (x * EDGE_VEC[e][0] + y * EDGE_VEC[e][1]))


LIP = (0.58, 0.73)          # the lip's bottom and top; it is one height all round
SLOPE = 0.668               # the lip's inner face slopes from here (just above the deck) to its top
SHELF = (0.604, 0.656)      # a notch's shelf, just above the deck
REACH = 0.16                # how far the shelf juts out past the counter face
EXT = 0.012                 # joined rail ends run this far past the tile edge, so tiles overlap without a seam
OPEN = 0.5                  # a notch's opening, in tile lengths; lip stands either side
INNER_S, OUTER_S = 0.35, 0.46


def strip(point, t0, t1, s0, s1, steps):
    ts = [t0 + (t1 - t0) * i / steps for i in range(steps + 1)]
    return [point(t, s1) for t in ts] + [point(t, s0) for t in reversed(ts)]


def loft(name, root, point, t0, t1, steps, profile, material, bevel=0.021, joined=(False, False), warp=None, weighted=False):
    """A profile (s, z) swept along t. Edges on a tile boundary stay sharp, so tiles meet flush.
    A joined end continues into another piece: it has no cap face (a cap would bend the smooth
    normals and shade each piece's ends differently) and stays square. warp(t, s) bends t per profile point."""
    bm = bmesh.new()
    ts = [t0 + (t1 - t0) * i / steps for i in range(steps + 1)]
    rings = [[bm.verts.new((*point(warp(t, sv) if warp else t, sv), z)) for sv, z in profile] for t in ts]
    n = len(profile)
    for r0, r1 in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n; bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    caps = [bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    weight = bm.edges.layers.float.new('bevel_weight_edge')
    on = lambda v, axis: abs(abs(v.co[axis]) - 0.5) < 1e-4
    ring_of = {v: i for i, r in enumerate(rings) for v in r}
    for e in bm.edges:
        a, b = e.verts
        along = ring_of[a] != ring_of[b]                                  # runs along the rail
        open_end = not along and ((ring_of[a] == 0 and not joined[0]) or (ring_of[a] == len(rings) - 1 and not joined[1]))
        flush = any(on(a, k) and on(b, k) and abs(a.co[k] - b.co[k]) < 1e-4 for k in (0, 1))
        e[weight] = 1.0 if (along or open_end) and not flush else 0.0
    bmesh.ops.delete(bm, geom=[f for f, j in zip(caps, joined) if j], context='FACES_ONLY')
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    mesh.materials.append(material)
    ob = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(ob)
    ob.parent = root
    bev = ob.modifiers.new('Bevel', 'BEVEL'); bev.width = bevel; bev.segments = 4; bev.limit_method = 'WEIGHT'
    if weighted: ob.modifiers.new('WeightedNormal', 'WEIGHTED_NORMAL')   # shade like a prism (the body's skins)
    for p in mesh.polygons: p.use_smooth = True       # plain smooth normals: weighted ones creased the rail along a slant
    return ob


def build_lips(scene, root, rails):
    """New rail geometry. Returns (lips, notches, pivot): part key -> objects.
    A lip closes an edge: one height all round, its inner face sloping down to the
    deck, a steel bead on top. Its notch keeps a short stub of lip at each tile end;
    between them a pale shelf runs across the counter and juts out to the guest on
    two small brackets."""
    to_root = root.matrix_world.inverted()
    def centre(o):
        m = to_root @ o.matrix_world
        return sum((m @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
    def flat(name, colour):
        m = bpy.data.materials['WarmSoft_WoodFoot'].copy(); m.name = name
        for n in m.node_tree.nodes:
            for socket in n.inputs:          # every flat colour in the toon setup
                if socket.type == 'RGBA' and not socket.is_linked: socket.default_value = colour + (1,)
        return m
    steel = flat('Rail steel', (0.6, 0.62, 0.66))
    shelf_wood = flat('Notch tray', (0.82, 0.52, 0.24))
    bracket_wood = flat('Notch tray rim', (0.46, 0.24, 0.1))
    lips, notches, pivot = {}, {}, None
    caps = [o for o in rails if 'cap' in o.name]
    curved = [o for o in rails if 'inside' in o.name or 'outside' in o.name]

    def lip(key, point, t0, t1, sd, so, steps, into, joins=(True, True), per_unit=1.0, cut=None):
        """A lip from the deck side sd to the outer side so (either way round in s). A joined end
        runs EXT past its edge (per_unit converts a length to t); cut = (end, f) makes that end
        follow t = f(s), so an opening on a curve has straight sides."""
        g = 1 if so > sd else -1
        a, b = (t0 - EXT * per_unit if joins[0] else t0), (t1 + EXT * per_unit if joins[1] else t1)
        warp = None
        if cut:
            end, f = cut
            warp = (lambda t, s: a + (t - a) * (f(s) - a) / (b - a)) if end == 1 else (lambda t, s: b - (b - t) * (b - f(s)) / (b - a))
        bumper = [(sd, LIP[0]), (so, LIP[0]), (so, LIP[1]), (sd + g * 0.03, LIP[1]), (sd, SLOPE)]
        into.setdefault(key, []).append(loft(f'lip-{key}', root, point, a, b, steps, bumper, steel, 0.038, joins, warp))

    def notch(key, point, ta, tb, sd, so, steps, per_unit, joins=(True, True)):
        """A notch centred on the part from ta to tb: lip stands either side of an
        opening OPEN tile-lengths wide (per_unit converts a length to t)."""
        g = 1 if so > sd else -1
        out = notches.setdefault(key, [])
        lo, hi = sorted((ta, tb)); c = (lo + hi) / 2; half = OPEN / 2 * per_unit
        o0, o1 = c - half, c + half
        lip(key, point, lo, o0, sd, so, max(1, steps // 2), notches, (joins[0], False), per_unit)
        lip(key, point, o1, hi, sd, so, max(1, steps // 2), notches, (False, joins[1]), per_unit)
        top = [(sd, SHELF[0] - 0.05), (so, SHELF[0] - 0.05), (so, SHELF[0]), (so + g * REACH, SHELF[0]), (so + g * REACH, SHELF[1]), (sd, SHELF[1])]
        out.append(loft(f'shelf-{key}', root, point, o0, o1, steps, top, shelf_wood, 0.016))
        rim = [(so + g * (REACH - 0.035), SHELF[1] - 0.01), (so + g * (REACH + 0.004), SHELF[1] - 0.01), (so + g * (REACH + 0.004), SHELF[1] + 0.02), (so + g * (REACH - 0.035), SHELF[1] + 0.02)]
        out.append(loft(f'shelf-rim-{key}', root, point, o0, o1, steps, rim, bracket_wood, 0.012))   # a raised rim: front,
        side = [(so - g * 0.005, SHELF[1] - 0.01), (so + g * (REACH + 0.004), SHELF[1] - 0.01), (so + g * (REACH + 0.004), SHELF[1] + 0.02), (so - g * 0.005, SHELF[1] + 0.02)]
        w = 0.03 * per_unit
        for a, b in ((o0, o0 + w), (o1 - w, o1)):                                                      # and both ends: a tray
            out.append(loft(f'shelf-side-{key}', root, point, a, b, 1, side, bracket_wood, 0.012))
        for f in (0.25, 0.75):
            m = o0 + (o1 - o0) * f; w = 0.025 * per_unit
            brace = [(so - g * 0.01, SHELF[0] - 0.13), (so + g * 0.02, SHELF[0] - 0.13), (so + g * (REACH - 0.03), SHELF[0]), (so - g * 0.01, SHELF[0])]
            out.append(loft(f'bracket-{key}', root, point, m - w, m + w, 1, brace, bracket_wood, 0.008))

    def corner_notch(key, point, te, mid, r0, r1):
        """On a curve the tray is still a rectangle: square to the middle of its half-arc, with
        the rail either side cut along the tray's straight sides."""
        out = notches.setdefault(key, [])
        lo, hi = sorted((te, mid)); c = (lo + hi) / 2; w = OPEN / 2; per = 2 / (r0 + r1)
        n, u = (math.cos(c), math.sin(c)), (-math.sin(c), math.cos(c))
        local = lambda t, s: (ox + t * u[0] + s * n[0], oy + t * u[1] + s * n[1])   # t across the tray, s outward
        side = lambda s: math.asin(w / s)
        lip(key, point, lo, c - side(r1), r0, r1, 3, notches, (True, False), per, (1, lambda s: c - side(s)))
        lip(key, point, c + side(r1), hi, r0, r1, 3, notches, (False, True), per, (0, lambda s: c + side(s)))
        front = r1 + REACH
        back = [(r0 * math.sin(a), r0 * math.cos(a)) for a in (side(r0) * (1 - 2 * i / 10) for i in range(11))]
        out.append(prism(f'shelf-{key}', root, [local(-w, front), local(w, front)] + [local(t, s) for t, s in back], SHELF[0], SHELF[1], shelf_wood))
        rim = [(front - 0.035, SHELF[1] - 0.01), (front + 0.004, SHELF[1] - 0.01), (front + 0.004, SHELF[1] + 0.02), (front - 0.035, SHELF[1] + 0.02)]
        out.append(loft(f'shelf-rim-{key}', root, local, -w, w, 1, rim, bracket_wood, 0.012))
        f0 = math.sqrt(r1 * r1 - w * w)
        sides = [(f0 - 0.005, SHELF[1] - 0.01), (front + 0.004, SHELF[1] - 0.01), (front + 0.004, SHELF[1] + 0.02), (f0 - 0.005, SHELF[1] + 0.02)]
        for a, b in ((-w, -w + 0.03), (w - 0.03, w)):
            out.append(loft(f'shelf-side-{key}', root, local, a, b, 1, sides, bracket_wood, 0.012))
        for m in (-w / 2, w / 2):
            f = math.sqrt(r1 * r1 - m * m)
            brace = [(f - 0.01, SHELF[0] - 0.13), (f + 0.02, SHELF[0] - 0.13), (front - 0.03, SHELF[0]), (f - 0.01, SHELF[0])]
            out.append(loft(f'bracket-{key}', root, local, m - 0.025, m + 0.025, 1, brace, bracket_wood, 0.008))

    joins = (True, True)
    if curved:
        inside = next(o for o in curved if 'inside' in o.name)
        p = centre(inside); ox, oy = math.copysign(0.5, p.x), math.copysign(0.5, p.y); pivot = (ox, oy)
        inner = sorted(e for e in EDGE_VEC if EDGE_VEC[e][0] * ox + EDGE_VEC[e][1] * oy > 0)
        outer = sorted(e for e in EDGE_VEC if e not in inner)
        point = lambda t, s: (ox + s * math.cos(t), oy + s * math.sin(t))
        mid = math.atan2(-oy, -ox); a0, a1 = mid - math.pi / 4, mid + math.pi / 4
        lip('+'.join(inner), point, a0, a1, 0.5 - INNER_S, 0.5 - OUTER_S, 16, lips, per_unit=2 / (1 - INNER_S - OUTER_S))
        r0, r1 = 0.5 + INNER_S, 0.5 + OUTER_S
        lip('+'.join(outer), point, a0, a1, r0, r1, 32, lips, per_unit=2 / (r0 + r1))
        for te in (a0, a1):
            edge = next(e for e in outer if round(math.cos(te)) == EDGE_VEC[e][0] and round(math.sin(te)) == EDGE_VEC[e][1])
            lip(edge, point, min(te, mid), max(te, mid), r0, r1, 16, lips, per_unit=2 / (r0 + r1))
            corner_notch(edge, point, te, mid, r0, r1)
    else:
        capped = {1 if centre(cap).x > 0 else -1 for cap in caps}
        joins = (-1 not in capped, 1 not in capped)          # a capped end stops square at the cap
        for edge, sign in (('N', 1), ('S', -1)):
            point = (lambda sg: lambda t, s: (t, sg * s))(sign)
            lip(edge, point, -0.5, 0.5, INNER_S, OUTER_S, 4, lips, joins)
            notch(edge, point, -0.5, 0.5, INNER_S, OUTER_S, 4, 1, joins)
        for cap in caps:
            sign = 1 if centre(cap).x > 0 else -1
            point = (lambda sg: lambda t, s: (sg * s, t))(sign)
            lip('cap', point, -OUTER_S, OUTER_S, 0.5 - 0.11, 0.5, 1, lips, (False, False))
    for o in rails: o.hide_render = True; o.visible_camera = False
    return lips, notches, pivot, joins


PLATES = 4                  # crescent plates per tile
def crescent_deck(deck):
    """Recolour the approved running deck to charcoal and bend its slats into
    crescent plates: phase = along * PLATES + time * PLATES / 7 + bow * across^2.
    The time value still runs 0 to -7 over the loop, so 24 frames still loop."""
    m = deck.active_material.copy(); deck.active_material = m
    nt = m.node_tree; nodes = {n.name: n for n in nt.nodes}
    uv = deck.data.uv_layers.active.data
    ys = [d.uv.y for d in uv]; mid, half = (min(ys) + max(ys)) / 2, (max(ys) - min(ys)) / 2
    nodes['Math'].inputs[1].default_value = PLATES
    def math(op, a, b):
        n = nt.nodes.new('ShaderNodeMath'); n.operation = op
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: nt.links.new(v, n.inputs[i])
        return n.outputs[0]
    speed = math('MULTIPLY', nodes['Value'].outputs[0], PLATES / 7)
    nt.links.new(speed, nodes['Math.001'].inputs[1])
    across = math('DIVIDE', math('SUBTRACT', nodes['Separate XYZ'].outputs['Y'], mid), half)
    bow = math('MULTIPLY', math('POWER', across, 2), 0.42)
    nt.links.new(math('ADD', nodes['Math.001'].outputs[0], bow), nodes['Math.002'].inputs[0])
    ramp = nodes['Soft_slat_shoulders'].color_ramp
    for el, colour in zip(ramp.elements, [(0.012, 0.013, 0.016), (0.012, 0.013, 0.016), (0.2, 0.21, 0.235), (0.115, 0.12, 0.135),
                                          (0.095, 0.1, 0.112), (0.105, 0.11, 0.123), (0.04, 0.042, 0.048), (0.012, 0.013, 0.016)]):
        el.color = colour + (1,)


def panel_grooves(root, pivot, material):
    """Thin vertical grooves every quarter tile on the counter's face, lined up across tiles."""
    face = HALF - 0.03
    prof = [(face - 0.004, KICK + 0.005), (face + 0.006, KICK + 0.005), (face + 0.006, TOP - 0.095), (face - 0.004, TOP - 0.095)]
    out = []
    if pivot is None:
        for sg in (1, -1):
            point = (lambda g: lambda t, s: (t, g * s))(sg)
            for t in (-0.375, -0.125, 0.125, 0.375):
                out.append(loft('groove', root, point, t - 0.007, t + 0.007, 1, prof, material, 0.004))
    else:
        ox, oy = pivot; mid = math.atan2(-oy, -ox); r = 0.5 + face
        point = lambda t, s: (ox + (0.5 + s) * math.cos(t), oy + (0.5 + s) * math.sin(t))
        for i in range(6):
            t = mid - math.pi / 4 + (i + 0.5) * math.pi / 12
            out.append(loft('groove', root, point, t - 0.007 / r, t + 0.007 / r, 1, prof, material, 0.004))
    return out


def footprint(pivot, half):
    """The plinth's outline in root space: a straight run, or a quarter ring about the turn's pivot."""
    if pivot is None:
        return [(-0.5, -half), (0.5, -half), (0.5, half), (-0.5, half)]
    ox, oy = pivot
    mid = math.atan2(-oy, -ox)
    r0, r1, n = 0.5 - half, 0.5 + half, 24
    arc = [mid - math.pi / 4 + math.pi / 2 * i / n for i in range(n + 1)]
    return [(ox + r1 * math.cos(a), oy + r1 * math.sin(a)) for a in arc] + [(ox + r0 * math.cos(a), oy + r0 * math.sin(a)) for a in reversed(arc)]


def body_skins(root, pivot, joins, layers):
    """Each body layer's outer and inner faces carried EXT / 2 past every joined end, with the
    outward normal of each, so only the faces the camera sees can be shown (the rest would
    cover the neighbour's deck)."""
    out = []
    def skin(point, half, sign, z0, z1, m, normal):
        prof = [(half - sign * 0.05, z0), (half, z0), (half, z1), (half - sign * 0.05, z1)]
        out.append((loft('skin', root, point, 0.0, EXT / 2, 1, prof, m, 0.021, (True, True), weighted=True), normal))   # shorter than the rail's overlap, which covers its end
    if pivot is None:
        for j, x in zip(joins, (-0.5, 0.5)):
            if not j: continue
            for side in (1, -1):
                point = (lambda x0, sd: lambda t, s: (x0 + math.copysign(t, x0), sd * s))(x, side)
                for half, z0, z1, m in layers: skin(point, half, 1, z0, z1, m, (0, side))
    else:
        ox, oy = pivot; mid = math.atan2(-oy, -ox)
        for a, back in ((mid - math.pi / 4, True), (mid + math.pi / 4, False)):
            d = (math.sin(a), -math.cos(a)) if back else (-math.sin(a), math.cos(a)); n = (math.cos(a), math.sin(a))
            point = (lambda n, d: lambda t, s: (ox + s * n[0] + t * d[0], oy + s * n[1] + t * d[1]))(n, d)
            for half, z0, z1, m in layers:
                skin(point, 0.5 + half, 1, z0, z1, m, n)
                skin(point, 0.5 - half, -1, z0, z1, m, (-n[0], -n[1]))
    return out


def joint_strips(root, pivot, joins, material, grow=2 * EXT):
    """Hold-outs standing in for the neighbouring tile just past each joined end: its body up to
    the counter top, and its deck between the rails. The rail's own outer face stays visible."""
    out = []
    boxes = ((HALF, 0.0, TOP), (INNER_S, TOP, 0.64))          # (half width, z0, z1); the deck is at 0.64
    if pivot is None:
        for j, x in zip(joins, (-0.5, 0.5)):
            if not j: continue
            x1 = x + math.copysign(grow, x)
            out += [([(x, -h), (x1, -h), (x1, h), (x, h)], z0, z1) for h, z0, z1 in boxes]
    else:
        ox, oy = pivot; mid = math.atan2(-oy, -ox)
        for a, back in ((mid - math.pi / 4, True), (mid + math.pi / 4, False)):
            d = (math.sin(a), -math.cos(a)) if back else (-math.sin(a), math.cos(a))
            for h, z0, z1 in boxes:
                p = [(ox + r * math.cos(a), oy + r * math.sin(a)) for r in (0.5 - h, 0.5 + h)]
                out.append((p + [(x + grow * d[0], y + grow * d[1]) for x, y in reversed(p)], z0, z1))
    obs = [prism('joint-holdout', root, o, z0, z1, material) for o, z0, z1 in out]
    for ob in obs: ob.modifiers.clear()
    return obs


def prism(name, root, outline, z0, z1, material):
    """A vertical prism; edges that lie on a tile edge stay sharp so neighbours join without a notch."""
    bm = bmesh.new()
    if sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(outline, outline[1:] + outline[:1])) < 0: outline = outline[::-1]
    bottom = [bm.verts.new((x, y, z0)) for x, y in outline]
    top = [bm.verts.new((x, y, z1)) for x, y in outline]
    bm.faces.new(bottom[::-1]); bm.faces.new(top)
    for i in range(len(outline)):
        j = (i + 1) % len(outline); bm.faces.new((bottom[i], bottom[j], top[j], top[i]))
    bm.normal_update()
    weight = bm.edges.layers.float.new('bevel_weight_edge')
    on_edge = lambda v: abs(abs(v.co.x) - 0.5) < 1e-4 or abs(abs(v.co.y) - 0.5) < 1e-4
    def turn(i):
        (x0, y0), (x1, y1), (x2, y2) = outline[i - 1], outline[i], outline[(i + 1) % len(outline)]
        a = math.atan2(y1 - y0, x1 - x0) - math.atan2(y2 - y1, x2 - x1)
        return abs((a + math.pi) % (2 * math.pi) - math.pi)
    corner = {(round(x, 5), round(y, 5)): turn(i) > math.radians(25) for i, (x, y) in enumerate(outline)}
    for e in bm.edges:
        a, b = e.verts
        flat = abs(a.co.x - b.co.x) < 1e-4 and abs(abs(a.co.x) - 0.5) < 1e-4 or abs(a.co.y - b.co.y) < 1e-4 and abs(abs(a.co.y) - 0.5) < 1e-4
        upright = abs(a.co.z - b.co.z) > 1e-4
        smooth = upright and not corner[(round(a.co.x, 5), round(a.co.y, 5))]
        e[weight] = 0.0 if flat or smooth or (on_edge(a) and on_edge(b) and upright) else 1.0
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    mesh.materials.append(material)
    ob = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(ob)
    ob.parent = root
    bev = ob.modifiers.new('Bevel', 'BEVEL'); bev.width = 0.021; bev.segments = 4; bev.limit_method = 'WEIGHT'
    ob.modifiers.new('WeightedNormal', 'WEIGHTED_NORMAL')
    for p in mesh.polygons: p.use_smooth = True
    return ob


def render(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def load(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size; px = np.empty(w * h * 4, dtype=np.float32); img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1]


def save(arr, path):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set(arr[::-1].ravel()); img.filepath_raw = path; img.file_format = 'PNG'; img.save()
    bpy.data.images.remove(img)


def same(a, b):
    return a.shape == b.shape and float(np.abs(a - b).mean()) < 0.004


class Store:
    """Writes each distinct image once and hands back its file name."""
    def __init__(self): self.statics, self.decks = [], []

    def static(self, arr, name):
        for prev, file in self.statics:
            if same(prev, arr): return file
        save(arr, os.path.join(OUT, name + '.png')); self.statics.append((arr, name + '.png')); return name + '.png'

    def deck(self, frames, name):
        for prev, file in self.decks:
            if prev[0].shape != frames[0].shape: continue
            for reverse in (False, True):
                for shift in range(FRAMES):
                    if all(same(frames[i], prev[(shift + (-i if reverse else i)) % FRAMES]) for i in (0, 5, 11, 17)):
                        if all(same(frames[i], prev[(shift + (-i if reverse else i)) % FRAMES]) for i in range(FRAMES)):
                            return {'image': file, 'reverse': reverse, 'shift': shift}
        h, w = frames[0].shape[:2]
        sheet = np.zeros((math.ceil(FRAMES / COLS) * h, COLS * w, 4), dtype=np.float32)
        for i, f in enumerate(frames):
            r, c = divmod(i, COLS); sheet[r * h:(r + 1) * h, c * w:(c + 1) * w] = f
        save(sheet, os.path.join(OUT, name + '.png')); self.decks.append((frames, name + '.png'))
        return {'image': name + '.png', 'reverse': False, 'shift': 0}


def main():
    os.makedirs(TMP, exist_ok=True)
    for name in os.listdir(OUT):
        if name.endswith('.png'): os.remove(os.path.join(OUT, name))
    store = Store()
    info = {'frames': FRAMES, 'fps': 12, 'columns': COLS, 'frameSize': None, 'root': [192, 496], 'shapes': {}}
    for shape in SHAPES:
        bpy.ops.wm.open_mainfile(filepath=SRC + shape + '/source/round-01.blend')
        scene = bpy.context.scene
        scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
        scene.render.film_transparent = True
        info['frameSize'] = [scene.render.resolution_x, scene.render.resolution_y]
        root = next(o for o in scene.objects if o.name.startswith(shape + '__root'))
        meshes = [o for o in scene.objects if o.type == 'MESH']
        deck = next(o for o in meshes if 'deck' in o.name)
        rails = [o for o in meshes if 'rail' in o.name or 'cap' in o.name]
        # Flat toon colours, no wood grain: the plinth a touch deeper than the lip.
        def flat(name, colour):
            m = bpy.data.materials['WarmSoft_WoodFoot'].copy(); m.name = name
            for n in m.node_tree.nodes:
                for socket in n.inputs:
                    if socket.type == 'RGBA' and not socket.is_linked: socket.default_value = colour + (1,)
            return m
        band = flat('Fascia', (0.9, 0.62, 0.32)); wood = flat('Plinth', (0.74, 0.45, 0.21)); groove = flat('Panel groove', (0.52, 0.29, 0.12))
        foot = flat('Base', (0.24, 0.25, 0.28)); bed = flat('Deck bed', (0.05, 0.055, 0.065))
        for o in meshes:                                  # legs, beams, bearing and brass go
            if o is not deck and o not in rails: bpy.data.objects.remove(o)
        crescent_deck(deck)
        lips, notches, pivot, joins = build_lips(scene, root, rails)
        body = [prism('plinth-band', root, footprint(pivot, HALF), TOP - 0.09, TOP, band),   # a pale fascia under the rail,
                prism('plinth', root, footprint(pivot, HALF - 0.03), KICK, TOP - 0.085, wood),   # the body a little inset,
                prism('deck-bed', root, footprint(pivot, HALF - 0.004), TOP - 0.01, 0.632, bed),  # dark under the deck so seams vanish

                prism('toe-kick', root, footprint(pivot, HALF - INSET), 0.0, KICK + 0.01, foot)]
        body += panel_grooves(root, pivot, groove)
        strips = joint_strips(root, pivot, joins, bed)
        skins = body_skins(root, pivot, joins, [(HALF, TOP - 0.09, TOP, band), (HALF - 0.004, TOP - 0.01, 0.632, bed), (HALF - 0.03, KICK, TOP - 0.085, wood), (HALF - INSET, 0.0, KICK + 0.01, foot)])
        pieces = [p for ps in list(lips.values()) + list(notches.values()) for p in ps]
        lip_set = {id(p) for ps in lips.values() for p in ps}
        entry = info['shapes'][shape] = {}
        for d, deg in ROT.items():
            root.rotation_euler = (0, 0, math.radians(deg))
            bpy.context.view_layer.update()
            scene.frame_set(1)
            # Body: the deck and rails cast their shade but are not seen.
            for o in [deck] + pieces: o.visible_camera = False; o.is_holdout = False
            for o in pieces: o.hide_render = id(o) not in lip_set
            for o in body: o.visible_camera = True; o.is_holdout = False
            for o in strips: o.hide_render = True
            a = math.radians(deg)
            for o, (nx, ny) in skins:                         # only faces turned toward the camera (-y)
                o.hide_render = nx * math.sin(a) + ny * math.cos(a) > -0.1; o.visible_camera = True; o.is_holdout = False
            render(scene, os.path.join(TMP, 'body.png'))
            for o, _ in skins: o.hide_render = True
            body_file = store.static(load(os.path.join(TMP, 'body.png')), f'{shape}-body-{d}')
            # Deck: alone, cropped to its own bounds.
            for o in body: o.visible_camera = False
            deck.visible_camera = True
            cam, rs = scene.camera, scene.render
            pts = [world_to_camera_view(scene, cam, deck.matrix_world @ v.co) for v in deck.data.vertices]
            x0, x1 = max(0, min(p.x for p in pts) * rs.resolution_x - 4), min(rs.resolution_x, max(p.x for p in pts) * rs.resolution_x + 4)
            y0, y1 = max(0, min(p.y for p in pts) * rs.resolution_y - 4), min(rs.resolution_y, max(p.y for p in pts) * rs.resolution_y + 4)
            x0, x1, y0, y1 = math.floor(x0), math.ceil(x1), math.floor(y0), math.ceil(y1)
            frames = []
            for i in range(FRAMES):
                scene.frame_set(i + 1); render(scene, os.path.join(TMP, 'deck.png'))
                full = load(os.path.join(TMP, 'deck.png'))
                frames.append(full[rs.resolution_y - y1:rs.resolution_y - y0, x0:x1].copy())
            deck_ref = store.deck(frames, f'{shape}-deck-{d}')
            deck_ref.update({'at': [x0, rs.resolution_y - y1], 'size': [x1 - x0, y1 - y0]})
            # Lips and notches: one part at a time, body and deck held out.
            scene.frame_set(1)
            for o in body + [deck] + strips: o.visible_camera = True; o.is_holdout = True; o.hide_render = False
            files = {'lips': {}, 'notches': {}}
            for kind, group in (('lips', lips), ('notches', notches)):
                for local, ps in group.items():
                    for p in pieces: p.hide_render = False; p.visible_camera = p in ps
                    edge = local if local == 'cap' else '+'.join(sorted(world_edge(e, deg) for e in local.split('+')))
                    render(scene, os.path.join(TMP, 'part.png'))
                    files[kind][edge] = store.static(load(os.path.join(TMP, 'part.png')), f'{shape}-{kind[:-1] if kind == "lips" else "notch"}-{edge}-{d}')
            entry[d] = {'body': body_file, 'deck': deck_ref, **files}
        print(shape, {d: (v['body'], v['deck']['image'], v['deck']['reverse']) for d, v in entry.items()})
    with open(os.path.join(HERE, 'kit', 'belt.json'), 'w') as f: json.dump(info, f, indent=1)
    for name in os.listdir(TMP): os.remove(os.path.join(TMP, name))
    os.rmdir(TMP)
    print('FILES', len([n for n in os.listdir(OUT) if n.endswith('.png')]))


def world_edge(local_edge, degrees):
    x, y = EDGE_VEC[local_edge]
    a = math.radians(degrees)
    wx, wy = x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)
    return min(EDGE_VEC, key=lambda e: -(wx * EDGE_VEC[e][0] + wy * EDGE_VEC[e][1]))


main()
