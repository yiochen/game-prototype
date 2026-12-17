"""#109 seat kit: the stool with a chair back, the booth and the Glass room.

Run inside Blender. It opens the approved stool (stool-wood round-06) for its
camera, lights and honey-wood materials, builds the new pieces beside it, saves
the result as seats-kit.blend next to this script (the source is never saved)
and renders kit/seats/.

Directions follow the catalog: S is the authored pose, E/N/W turn the root
+90/180/-90 degrees. In S:
  stool        faces south (the belt); the back is on the north.
  glass-room   2x1, both chairs face south; glass back on the north; the west
               and east ends are doorways.
  booth        3x1 booth for two: a bench on each end tile facing the other
               across a table on the middle tile; backs on the west and east;
               north/south sides are open. (It was 2x1 with half-tile benches
               until the user asked for room for larger seats, 2026-12-15.)

The 2x2 booth was dropped (user, 2026-12-14): beside the 7x7 room's fixed loop
the floor is only two rows deep, so an end-on booth's entrance always meets a wall.

Each piece is rendered in layers (objects tagged with a "layer" property, each
rendered with the piece's other layers as holdouts) so the preview can sort seated guests between
them: a guest draws right after their chair's seat layer, and layers draw in
order of how far north they sit after turning (a layer is also split by footprint
row when the piece is turned two rows deep). kit/seats.json records frames,
root pixels, layer depths and every chair's seat socket.
"""
import bpy, bmesh, json, math, os
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

HERE = '/Users/yiouchen/dev/game-prototype/prototypes/sushi-loop/design/seats-109-preview/blender'
STOOL = '/Users/yiouchen/dev/game-prototype/prototypes/sushi-loop/assets/production/source/blender/refinement/stool-wood/source/round-06.blend'
OUT = os.path.normpath(os.path.join(HERE, '..', 'kit', 'seats'))
ROT = {'N': 180, 'E': 90, 'S': 0, 'W': -90}
PX = 256                      # pixels per tile at 2x catalog scale (ortho 1.5 over 384)
SEAT_TOP = 0.65               # the stool's seat height: every chair sits guests here


def mat(name):
    return bpy.data.materials[name]


def new_mat(name, color, rough=0.6, alpha=1.0, emit=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Roughness'].default_value = rough
    if alpha < 1:
        # Glass: a see-through mix, so the floor and guests show behind it.
        nt = m.node_tree; out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
        clear = nt.nodes.new('ShaderNodeBsdfTransparent'); mix = nt.nodes.new('ShaderNodeMixShader')
        mix.inputs[0].default_value = alpha
        nt.links.new(clear.outputs[0], mix.inputs[1]); nt.links.new(b.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs['Surface'])
    return m


def box(name, root, layer, material, lo, hi, bevel=0.02):
    """An axis-aligned bevelled box from corner lo to hi, in the root's S frame."""
    lo, hi = Vector(lo), Vector(hi)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    o = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(o)
    o.parent = root; o.location = (lo + hi) / 2; o.scale = hi - lo
    o.data.materials.append(material); o['layer'] = layer
    if bevel:
        mod = o.modifiers.new('bevel', 'BEVEL'); mod.width = bevel; mod.segments = 3
        mod.affect = 'EDGES'; mod.harden_normals = False
        bpy.context.view_layer.objects.active = o
        o.select_set(True); bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); o.select_set(False)
    for p in o.data.polygons: p.use_smooth = True
    return o


def finish(name, root, layer, material, bm, bevel):
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    o = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(o)
    o.parent = root; o.data.materials.append(material); o['layer'] = layer
    if bevel:
        mod = o.modifiers.new('bevel', 'BEVEL'); mod.width = bevel; mod.segments = 3
        mod.limit_method = 'ANGLE'; mod.angle_limit = math.radians(50)
    for p in o.data.polygons: p.use_smooth = True
    return o


def cyl(name, root, layer, material, x, y, r, z0, z1, bevel=0.01, segs=24):
    """An upright cylinder (r may be a pair for a taper)."""
    r0, r1 = r if isinstance(r, tuple) else (r, r)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r0, radius2=r1, depth=z1 - z0)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, (z0 + z1) / 2))
    return finish(name, root, layer, material, bm, bevel)


def arc_band(name, root, layer, material, half, y_mid, sag, thick, z0, z1, bevel=0.015, n=16):
    """A bent-wood band across x in [-half, half] whose middle sits at y_mid and whose
    ends come sag toward the south: a chair back that hugs the sitter."""
    rad = (half * half + sag * sag) / (2 * sag); cy = y_mid - rad; t = math.asin(half / rad)
    bm = bmesh.new(); rings = []
    for i in range(n + 1):
        a = -t + 2 * t * i / n; d = (math.sin(a), math.cos(a))
        ring = []
        for rr, z in ((rad - thick / 2, z0), (rad + thick / 2, z0), (rad + thick / 2, z1), (rad - thick / 2, z1)):
            ring.append(bm.verts.new((rr * d[0], cy + rr * d[1], z)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4): bm.faces.new((r0[k], r0[(k + 1) % 4], r1[(k + 1) % 4], r1[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return finish(name, root, layer, material, bm, bevel)


def tube(name, root, layer, material, pts, r, segs=8, split=False):
    """A round bar along a polyline of (x, y, z) points, capped at both ends.
    `split` puts it in `layer`-front or `layer`-back per direction, by which
    side of the seat it stands on once turned."""
    pts = [Vector(q) for q in pts]
    bm = bmesh.new(); rings = []
    up = Vector((0, 0, 1))
    for i, q in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = up if abs(t.dot(up)) < 0.9 else Vector((1, 0, 0))
        u = t.cross(a).normalized(); v = t.cross(u).normalized()
        rings.append([bm.verts.new(q + (u * math.cos(k * 2 * math.pi / segs) + v * math.sin(k * 2 * math.pi / segs)) * r) for k in range(segs)])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(segs): bm.faces.new((r0[k], r0[(k + 1) % segs], r1[(k + 1) % segs], r1[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    o = finish(name, root, layer, material, bm, 0)
    if split: o['split'] = layer
    return o


def new_root(name):
    r = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(r); return r


def build():
    honey, legs, stretch = mat('Warm soft honey seat'), mat('Warm soft brown legs'), mat('Warm soft stretcher')
    cushion = new_mat('Indigo noren cushion', (0.05, 0.08, 0.24), 0.85)
    piping = new_mat('Cream cushion piping', (0.75, 0.6, 0.38), 0.7)
    walnut = new_mat('Booth walnut', (0.34, 0.14, 0.05), 0.55)
    walnut_dark = new_mat('Booth walnut shadow', (0.14, 0.055, 0.022), 0.7)
    lacquer = new_mat('Table lacquer', (0.2, 0.06, 0.025), 0.3)
    apron = new_mat('Table apron honey', (0.75, 0.42, 0.13), 0.55)
    mat_tan = new_mat('Bamboo placemat', (0.78, 0.6, 0.3), 0.8)
    porcelain = new_mat('Porcelain', (0.86, 0.85, 0.8), 0.3)
    soy = new_mat('Soy bottle glass', (0.05, 0.02, 0.01), 0.15)
    cap_red = new_mat('Soy cap red', (0.55, 0.04, 0.03), 0.4)
    stick = new_mat('Chopstick', (0.55, 0.3, 0.1), 0.6)
    back_pad = new_mat('Light indigo back cushion', (0.12, 0.2, 0.5), 0.85)
    cushion_hi = new_mat('Indigo cushion piping', (0.42, 0.25, 0.12), 0.6)
    glass = new_mat('Pale harbour glass', (0.62, 0.82, 0.9), 0.08, alpha=0.32)
    pieces = {}

    # Stool: the approved stool keeps its parts; the back rises from its back legs.
    stool = bpy.data.objects['stool_wood__root.001']
    for o in stool.children: o['layer'] = 'seat'
    # A bent-wood back: two round posts, a deep curved rail that hugs the sitter, a
    # slimmer rail below it, and a cushion pad on the seat to match the booth.
    for x in (-0.24, 0.24):
        cyl(f'stool_back_post_{x}', stool, 'back', legs, x, 0.2, (0.042, 0.034), 0.6, 1.24, 0.008, 16)
    arc_band('stool_back_rail', stool, 'back', honey, 0.31, 0.25, 0.09, 0.07, 1.12, 1.3, 0.02)
    arc_band('stool_back_trim', stool, 'back', walnut, 0.3, 0.255, 0.087, 0.075, 1.285, 1.31, 0.008)
    arc_band('stool_back_slat', stool, 'back', stretch, 0.27, 0.235, 0.075, 0.045, 0.9, 0.97, 0.012)
    box('stool_cushion', stool, 'seat', cushion, (-0.26, -0.27, 0.62), (0.26, 0.2, 0.69), 0.03)
    box('stool_cushion_piping', stool, 'seat', piping, (-0.27, -0.28, 0.635), (0.27, 0.21, 0.655), 0.008)
    pieces['stool'] = {'root': stool, 'size': [1, 1], 'chairs': [{'tile': [0, 0], 'layer': 'seat', 'faces': 'S'}]}

    def bench(root, prefix, x0, x1, y0, y1, back_side, layer):
        # A walnut box with a dark toe kick, two puffy seat cushions with cream piping,
        # and a tall walnut back lined with three channel-tufted rolls.
        box(f'{prefix}_kick', root, layer, walnut_dark, (x0 + 0.04, y0 + 0.03, 0.0), (x1 - 0.03, y1 - 0.03, 0.08), 0.01)
        box(f'{prefix}_base', root, layer, walnut, (x0, y0, 0.07), (x1, y1, 0.5), 0.025)
        box(f'{prefix}_lip', root, layer, walnut, (x0 - 0.01, y0 - 0.01, 0.46), (x1 + 0.01, y1 + 0.01, 0.52), 0.02)
        box(f'{prefix}_piping', root, layer, piping, (x0 + 0.02, y0 + 0.022, 0.52), (x1 - 0.01, y1 - 0.022, 0.56), 0.01)
        box(f'{prefix}_cushion', root, layer, cushion, (x0 + 0.03, y0 + 0.03, 0.53), (x1 - 0.02, y1 - 0.03, SEAT_TOP), 0.06)
        cyl(f'{prefix}_button', root, layer, piping, (x0 + x1) / 2, 0, 0.022, SEAT_TOP - 0.012, SEAT_TOP + 0.004, 0.006, 12)
        bx0, bx1 = (x0 - 0.02, x0 + 0.1) if back_side < 0 else (x1 - 0.1, x1 + 0.02)
        box(f'{prefix}_back', root, layer + '-back', walnut, (bx0, y0 + 0.006, 0.07), (bx1, y1 - 0.006, 1.2), 0.025)   # set in off the base's faces
        # The back is padded where the camera sees it: a thick channel-tufted cushion
        # that leans back with the backrest, and a rolled bolster over the top.
        box(f'{prefix}_back_cap', root, layer + '-back', apron, (bx0 - 0.015, y0 - 0.01, 1.17), (bx1 + 0.015, y1 + 0.01, 1.21), 0.015)
        box(f'{prefix}_bolster_piping', root, layer + '-back', piping, (bx0 - 0.03, y0 + 0.005, 1.195), (bx1 + 0.03, y1 - 0.005, 1.22), 0.01)
        box(f'{prefix}_bolster', root, layer + '-back', cushion, (bx0 - 0.04, y0 + 0.015, 1.2), (bx1 + 0.04, y1 - 0.015, 1.3), 0.045)
        lean = -0.3 if back_side < 0 else 0.3
        pad = 0.17
        cx0, cx1 = (bx1 - 0.03, bx1 - 0.03 + pad) if back_side < 0 else (bx0 + 0.03 - pad, bx0 + 0.03)
        w = (y1 - y0 - 0.06) / 3
        for i in range(3):
            c0 = y0 + 0.03 + i * w
            o = box(f'{prefix}_back_roll_{i}', root, layer + '-back', back_pad, (cx0, c0 + 0.008, SEAT_TOP - 0.02), (cx1, c0 + w - 0.008, 1.19), 0.06)
            o.rotation_euler = (0, lean, 0)
            o.location.x += 0.05 * (-1 if back_side < 0 else 1)

    def table(root, prefix, y0, y1, layer):
        # A dark lacquer top on a honey apron and one pedestal, laid for two: a
        # bamboo placemat and chopsticks before each bench, soy and a dish at the end.
        box(f'{prefix}_apron', root, layer, walnut, (-0.36, y0 + 0.04, 0.68), (0.36, y1 - 0.04, 0.77), 0.015)
        box(f'{prefix}_frame', root, layer, apron, (-0.42, y0, 0.755), (0.42, y1, 0.8), 0.028)      # honey frame,
        box(f'{prefix}_top', root, layer, lacquer, (-0.37, y0 + 0.05, 0.78), (0.37, y1 - 0.05, 0.81), 0.012)   # dark inlaid top
        cyl(f'{prefix}_pedestal', root, layer, walnut, 0, 0, (0.08, 0.06), 0.05, 0.71, 0.008)
        cyl(f'{prefix}_foot', root, layer, walnut, 0, 0, (0.19, 0.17), 0.0, 0.05, 0.02)
        for sx in (-1, 1):
            m0, m1 = sorted((sx * 0.06, sx * 0.3))
            box(f'{prefix}_mat_{sx}', root, layer, mat_tan, (m0, -0.24, 0.81), (m1, 0.14, 0.818), 0.004)
            for dx in (0.325, 0.345):
                box(f'{prefix}_stick_{sx}_{dx}', root, layer, stick, (sx * dx - 0.006, -0.16, 0.818), (sx * dx + 0.006, 0.1, 0.83), 0.004)
            cyl(f'{prefix}_cup_{sx}', root, layer, porcelain, sx * 0.25, 0.27, (0.04, 0.046), 0.81, 0.87, 0.008, 18)
            cyl(f'{prefix}_tea_{sx}', root, layer, mat_tan, sx * 0.25, 0.27, 0.034, 0.86, 0.872, 0.004, 18)
        cyl(f'{prefix}_soy', root, layer, soy, 0.0, 0.33, (0.035, 0.03), 0.81, 0.93, 0.008, 16)
        cyl(f'{prefix}_soy_cap', root, layer, cap_red, 0.0, 0.33, (0.022, 0.018), 0.93, 0.98, 0.006, 12)
        cyl(f'{prefix}_dish', root, layer, porcelain, 0.0, -0.34, (0.05, 0.06), 0.81, 0.835, 0.008, 20)

    # Booth: 3x1, a bench on each end tile and the table on the middle one.
    bo = new_root('booth__root')
    bench(bo, 'bo_w', -1.47, -0.58, -0.47, 0.47, -1, 'bench-w')
    bench(bo, 'bo_e', 0.58, 1.47, -0.47, 0.47, 1, 'bench-e')
    table(bo, 'bo_table', -0.45, 0.45, 'table')
    pieces['booth'] = {'root': bo, 'size': [3, 1], 'chairs': [
        {'tile': [0, 0], 'layer': 'bench-w', 'faces': 'E'}, {'tile': [2, 0], 'layer': 'bench-e', 'faces': 'W'}]}

    # Glass room: 2x1, a low deck, two backed stools facing south, a glass back
    # wall and doorway frames at both ends.
    g = new_root('glass__root')
    box('g_deck', g, 'deck', new_mat('Glass room deck', (0.5, 0.29, 0.13), 0.7), (-0.98, -0.48, 0.0), (0.98, 0.48, 0.06), 0.02)
    for i, x in enumerate((-0.5, 0.5)):
        lyr = f'chair-{"w" if i == 0 else "e"}'
        box(f'g_seat_{i}', g, lyr, honey, (x - 0.3, -0.3, 0.52), (x + 0.3, 0.26, SEAT_TOP), 0.03)
        for lx in (-0.22, 0.22):
            for ly in (-0.22, 0.18):
                box(f'g_leg_{i}_{lx}_{ly}', g, lyr, legs, (x + lx - 0.04, ly - 0.04, 0.06), (x + lx + 0.04, ly + 0.04, 0.54), 0.012)
        box(f'g_back_{i}', g, lyr + '-back', honey, (x - 0.28, 0.2, 0.62), (x + 0.28, 0.28, 1.0), 0.025)
    for x in (-0.95, 0.95):
        for y in (-0.44, 0.42):
            box(f'g_post_{x}_{y}', g, 'frame-n' if y > 0 else 'frame-s', honey, (x - 0.04, y - 0.04, 0.06), (x + 0.04, y + 0.04, 1.47), 0.015)
        box(f'g_lintel_{x}', g, 'frame-s', honey, (x - 0.05, -0.45, 1.45), (x + 0.05, 0.43, 1.53), 0.015)   # tucked under the beams: no shared faces
    box('g_wall', g, 'wall', glass, (-0.93, 0.4, 0.06), (0.93, 0.44, 1.46), 0.005)
    box('g_wall_beam', g, 'wall', honey, (-0.99, 0.38, 1.44), (0.99, 0.48, 1.54), 0.02)
    box('g_front_beam', g, 'frame-s', honey, (-0.99, -0.5, 1.44), (0.99, -0.4, 1.54), 0.02)
    pieces['glass-room'] = {'root': g, 'size': [2, 1], 'chairs': [
        {'tile': [0, 0], 'layer': 'chair-w', 'faces': 'S'}, {'tile': [1, 0], 'layer': 'chair-e', 'faces': 'S'}]}

    # Bird cage (#108): a brass cage for one hanging from a walnut shepherd's
    # hook. It is open on its front (toward the belt) so the guest can reach the
    # plates; the dome closes over the opening. Bars split into front and back
    # layers per direction so a seated guest draws between them.
    brass = new_mat('Bird cage brass', (0.7, 0.38, 0.07), 0.3)
    cg = new_root('cage__root')
    R, FLOOR, WALL, CROWN, OPEN = 0.44, 0.5, 1.95, 2.42, 64   # tall enough to close over a seated guest's head
    cyl('cg_floor', cg, 'seat', walnut, 0, 0, R + 0.02, FLOOR - 0.07, FLOOR, 0.015, 32)
    cyl('cg_cushion', cg, 'seat', cushion, 0, 0.02, (0.34, 0.32), FLOOR, SEAT_TOP, 0.05, 28)
    cyl('cg_button', cg, 'seat', piping, 0, 0.02, 0.022, SEAT_TOP - 0.01, SEAT_TOP + 0.006, 0.006, 12)
    angles = [i * 22.5 for i in range(16)]
    is_open = lambda a: abs((a + 90 + 180) % 360 - 180) <= OPEN      # within OPEN degrees of south
    at = lambda a, rr, z: (rr * math.cos(math.radians(a)), rr * math.sin(math.radians(a)), z)
    for i, a in enumerate(angles):
        dome = [at(a, R * math.cos(math.radians(t)), WALL + (CROWN - WALL) * math.sin(math.radians(t))) for t in range(0, 91, 9)]
        wall = [] if is_open(a) else [at(a, R, FLOOR - 0.02), at(a, R, WALL - 0.05)]
        tube(f'cg_bar_{i}', cg, 'cage', brass, wall + dome, 0.011, 8, True)
        b = a + 22.5
        arc = lambda z, a0=a, a1=b: [at(a0 + (a1 - a0) * k / 4, R, z) for k in range(5)]
        tube(f'cg_rim_{i}', cg, 'cage', brass, arc(FLOOR - 0.035), 0.022, 8, True)
        tube(f'cg_top_{i}', cg, 'cage', brass, arc(WALL), 0.02, 8, True)
        if not is_open(a) and not is_open(b): tube(f'cg_mid_{i}', cg, 'cage', brass, arc(1.25), 0.012, 8, True)
    cyl('cg_finial', cg, 'cage-front', brass, 0, 0, (0.05, 0.03), CROWN - 0.02, CROWN + 0.06, 0.01, 16)
    tube('cg_ring', cg, 'cage-front', brass, [(0.035 * math.cos(math.radians(t)), 0, CROWN + 0.1 + 0.035 * math.sin(math.radians(t))) for t in range(-90, 271, 30)], 0.01, 6)
    # The hook: a walnut post at the back-left corner, an arm over the cage and a chain.
    HOOK = 2.86
    cyl('cg_foot', cg, 'stand', walnut_dark, -0.42, 0.42, (0.1, 0.11), 0.0, 0.05, 0.012, 20)['split'] = 'stand'
    tube('cg_post', cg, 'stand', walnut_dark, [(-0.42, 0.42, 0.0), (-0.42, 0.42, HOOK - 0.12)], 0.035, 12, True)
    arm = [(-0.42 + 0.42 * math.sin(math.radians(t)), 0.42 - 0.42 * math.sin(math.radians(t)), HOOK - 0.14 + 0.16 * math.sin(math.radians(t))) for t in range(0, 91, 10)]
    tube('cg_arm', cg, 'stand', walnut_dark, arm + [(0.0, 0.0, HOOK - 0.04)], 0.026, 10, True)
    tube('cg_chain', cg, 'cage-front', brass, [(0, 0, CROWN + 0.13), (0, 0, HOOK)], 0.008, 6)
    pieces['bird-cage'] = {'root': cg, 'size': [1, 1], 'extra': 340, 'chairs': [{'tile': [0, 0], 'layer': 'seat', 'faces': 'S'}]}
    return pieces


def frame_for(size, extra=0):
    # Wide enough for the piece turned either way, tall enough for a 1.5 m frame
    # (plus `extra` px of headroom for a taller piece).
    w = max(size) + 0.6
    return int(w * PX), int(704 + (max(size) - 1) * PX + extra)


def place_camera(scene, cam, w, h, extra=0):
    # Keep 256 px a tile and put the root at the frame's centre column, 208 px
    # above the bottom plus one tile per extra tile of depth (as the stool's).
    scene.render.resolution_x, scene.render.resolution_y = w, h
    cam.data.ortho_scale = w / PX
    cam.data.shift_x = 0
    target_y = (h - 208 - (h - extra - 704) / 2) / h
    for _ in range(6):
        p = world_to_camera_view(scene, cam, Vector((0, 0, 0)))
        cam.data.shift_y += (p.y - (1 - target_y)) * (h / w)
    p = world_to_camera_view(scene, cam, Vector((0, 0, 0)))
    return [round(p.x * w, 2), round((1 - p.y) * h, 2)]


def main():
    bpy.ops.wm.open_mainfile(filepath=STOOL)
    scene = bpy.context.scene
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
    pieces = build()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, 'seats-kit.blend'), copy=True)
    os.makedirs(OUT, exist_ok=True)
    cam = scene.camera
    info = {'pxPerTile': PX, 'pieces': {}}
    roots = [p['root'] for p in pieces.values()]
    for name, piece in pieces.items():
        root = piece['root']
        objs = [o for o in scene.objects if o.type == 'MESH' and 'layer' in o and o.parent == root]
        for r in roots:
            for o in r.children: o.hide_render = True
            r.location = (0, 0, 0)
        w, h = frame_for(piece['size'], piece.get('extra', 0))
        rootpx = place_camera(scene, cam, w, h, piece.get('extra', 0))
        layers = sorted({o['layer'] for o in objs})
        entry = info['pieces'][name] = {'size': piece['size'], 'frame': [w, h], 'root': rootpx, 'chairs': piece['chairs'], 'directions': {}}
        for d, deg in ROT.items():
            root.rotation_euler = (0, 0, math.radians(deg))
            bpy.context.view_layer.update()
            out = []
            # Turned so the piece is more than one row deep, each layer is split by
            # the footprint row its objects stand in, so a guest in the north row
            # can draw between that row's parts and the south row's. The deck
            # lies on the floor and stays whole.
            rows = piece['size'][1] if d in 'NS' else piece['size'][0]
            def row_of(o):
                if rows == 1 or o['layer'] == 'deck': return 0
                cy = sum((o.matrix_world @ Vector(c)).y for c in o.bound_box) / 8
                return 0 if cy > 0 else 1
            # A split part joins its layer's front or back by where it stands
            # once turned: south of the seat's middle is in front of the guest.
            for o in objs:
                if 'split' in o:
                    cy = sum((o.matrix_world @ Vector(c)).y for c in o.bound_box) / 8
                    o['layer'] = o['split'] + ('-front' if cy < -0.06 else '-back')
            groups = {}
            for o in objs: groups.setdefault((o['layer'], row_of(o)), []).append(o)
            # Each layer renders with the rest of the piece as a holdout: what the
            # other parts cover is cut out of it, so the layers stack back into the
            # piece's single render in any order, and only the guest goes between.
            for (layer, row), group in sorted(groups.items()):
                for o in objs: o.hide_render = False; o.is_holdout = o not in group
                ys = [(o.matrix_world @ Vector(c)).y for o in group for c in o.bound_box]
                path = f'{name}-{layer}-{row}-{d}.png'
                scene.render.filepath = os.path.join(OUT, path); bpy.ops.render.render(write_still=True)
                out.append({'layer': layer, 'row': row, 'image': path, 'south': round(min(ys), 3), 'north': round(max(ys), 3)})
            # Seat sockets: each chair's seat top, in pixels from the root.
            seats = []
            for c in piece['chairs']:
                tx = c['tile'][0] - (piece['size'][0] - 1) / 2; ty = (piece['size'][1] - 1) / 2 - c['tile'][1]
                local = Vector((tx, ty, SEAT_TOP))
                world = root.matrix_world @ local
                p = world_to_camera_view(scene, cam, world)
                seats.append([round(p.x * w - rootpx[0], 2), round((1 - p.y) * h - rootpx[1], 2)])
            entry['directions'][d] = {'layers': out, 'seats': seats}
        for o in objs: o.hide_render = True; o.is_holdout = False
        root.rotation_euler = (0, 0, 0)
        print(name, w, h, rootpx, layers)
    with open(os.path.join(OUT, '..', 'seats.json'), 'w') as f: json.dump(info, f, indent=1)


main()
