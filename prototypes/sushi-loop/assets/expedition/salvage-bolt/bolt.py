"""Golden salvage bolt as real geometry (user, 2026-12-05: the first ImageGen bolt looked distorted).

A regular hex head with chamfers and a threaded shank, so every view keeps its shape.
Renders, into render/:
  ref.png         a 3/4 view at 1024 px, the geometry reference for the ImageGen icon
  spin-NN.png     12 tumble frames on the dive pickup canvas (84 x 67) at 4x; make_frames.py reduces them

Run from the repository root:
    blender -b --factory-startup --python prototypes/sushi-loop/assets/expedition/salvage-bolt/bolt.py
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "render")
os.makedirs(OUT, exist_ok=True)

FRAME_W, FRAME_H, SCALE = 84, 67, 4
BOLT_PX = 54          # the bolt's full length in a pickup frame: upright frames must fit the 67 px height
ELEVATION = 58        # the dive's rounded-prop camera (assets/expedition/v1 README)


def hexcol(value):
    value = value.lstrip("#")
    srgb = [int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb) + (1.0,)


def scene_setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 64
    # thin warm-brown ink edge, like the dive kit's outlined pieces
    scene.render.use_freestyle = True
    scene.render.line_thickness_mode = "ABSOLUTE"
    scene.render.line_thickness = 1.0
    fs = bpy.context.view_layer.freestyle_settings
    fs.crease_angle = math.radians(120)
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new("Ink")
    ls.select_by_visibility = True
    ls.select_silhouette = ls.select_border = ls.select_contour = True
    ls.select_crease = False
    if ls.linestyle is None:
        ls.linestyle = bpy.data.linestyles.new("Ink")
    ls.linestyle.color = hexcol("#8a4a06")[:3]
    ls.linestyle.thickness = 4.0
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = hexcol("#fff1d0")
    bg.inputs[1].default_value = 0.9
    for name, energy, color, direction in (("Key", 4.0, "#fff4dc", (0.45, 0.55, -0.75)),
                                           ("Rim", 1.6, "#ffe2a0", (-0.6, -0.5, -0.2))):
        light = bpy.data.lights.new(name, "SUN")
        light.energy = energy
        light.color = hexcol(color)[:3]
        light.angle = math.radians(20)
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
    return scene


def gold():
    mat = bpy.data.materials.new("Gold")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = hexcol("#ffb21a")
    bsdf.inputs["Metallic"].default_value = 0.75
    bsdf.inputs["Roughness"].default_value = 0.28
    bsdf.inputs["Emission Color"].default_value = hexcol("#ff9a00")
    bsdf.inputs["Emission Strength"].default_value = 0.22
    return mat


def bolt(mat):
    """Bolt along +Z, centred on its length (total 1.0): head 0.36 tall, shank 0.64."""
    bm = bmesh.new()
    # hex head: radius 0.30 across corners, chamfered with a bevel modifier
    head = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.30, radius2=0.30, depth=0.30)
    bmesh.ops.translate(bm, verts=head["verts"], vec=(0, 0, 0.5 - 0.15))
    # washer face under the head
    washer = bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=0.25, radius2=0.25, depth=0.05)
    bmesh.ops.translate(bm, verts=washer["verts"], vec=(0, 0, 0.5 - 0.30 - 0.025))
    # threaded shank: a lathe of ridges
    seg, ridges, top, bottom = 40, 7, 0.5 - 0.325, -0.5
    profile = [(0.14, top)]
    pitch = (top - bottom) / ridges
    for i in range(ridges):
        z = top - i * pitch
        profile += [(0.14, z - pitch * 0.15), (0.175, z - pitch * 0.45), (0.175, z - pitch * 0.6), (0.14, z - pitch * 0.95)]
    profile += [(0.12, bottom + 0.01), (0.0, bottom)]
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z))
                      for a in (i * math.tau / seg for i in range(seg))])
    for a, b in zip(rings, rings[1:]):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.remove_doubles(bm, verts=rings[-1], dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Bolt")
    bm.to_mesh(me)
    obj = bpy.data.objects.new("Bolt", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    bev = obj.modifiers.new("Chamfer", "BEVEL")
    bev.width = 0.025
    bev.segments = 2
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(50)
    for p in me.polygons:
        p.use_smooth = True
    # flat facets on the hex head, smooth on the round parts
    for p in me.polygons:
        if p.center.z > 0.5 - 0.31:
            p.use_smooth = False
    return obj


def camera(scene, elevation, size):
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    e = math.radians(elevation)
    cam.location = Vector((0, -math.cos(e), math.sin(e))) * 20
    cam.rotation_euler = (math.pi / 2 - e, 0, 0)
    return cam


def main():
    scene = scene_setup()
    obj = bolt(gold())

    # reference: head up-left, shank down-right, a clear 3/4 view of the hex
    cam = camera(scene, 30, 1.5)
    e = math.radians(30)
    right, up, toward = Vector((1, 0, 0)), Vector((0, math.sin(e), math.cos(e))), Vector((0, -math.cos(e), math.sin(e)))
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = (right * -0.6 + up * 0.55 + toward * 0.35).normalized().to_track_quat("Z", "Y")
    scene.render.resolution_x = scene.render.resolution_y = 1024
    scene.render.filepath = os.path.join(OUT, "ref.png")
    bpy.ops.render.render(write_still=True)

    # pickup tumble: the bolt lies across the view, tilted, turning about the vertical
    cam.data.ortho_scale = FRAME_W / BOLT_PX * 1.0
    cam.rotation_euler = (math.pi / 2 - math.radians(ELEVATION), 0, 0)
    e = math.radians(ELEVATION)
    cam.location = Vector((0, -math.cos(e), math.sin(e))) * 20 + Vector((0, 0, 0))
    scene.render.resolution_x, scene.render.resolution_y = FRAME_W * SCALE, FRAME_H * SCALE
    obj.rotation_mode = "XYZ"
    for f in range(12):
        obj.rotation_euler = (math.radians(75), 0, (f + 7) / 12 * math.tau)  # frame 0: head upper left, as the icon
        scene.render.filepath = os.path.join(OUT, f"spin-{f:02d}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
