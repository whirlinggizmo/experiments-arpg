"""Builds the items' light models, for the floor where the graphics' detail is low, from the ones assets/items.json names:

    blender -b --factory-startup --python tools/build_floor_items.py -- assets

It writes assets/items/low/<Model>.gltf and its .bin: the same shape in the same place, of about TRIANGLES triangles (MORE for some), without a skin. Its materials
are the full model's, and its images are the full model's files, so no picture is loaded or kept twice. It sets each model's `low` in
assets/items.json. A contributor's tool, run in Blender.
"""
import json
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("assets", metavar="ASSETS", help="the suite's assets folder")
args = parser.parse()

import bmesh  # noqa: E402
import bpy  # noqa: E402

TRIANGLES = 200
# Those that lose their shape with so few: of many loose pieces, or of flat ones whose edges are their colors'.
MORE = {"ranger_boots": 900, "ranger_body": 600, "shield_heater": 500, "shield_cross": 700, "hammer_great": 450, "hammer_war": 450, "axe_great": 350}
ASSETS = args.assets


def read(path):
    """Returns a glTF file's JSON."""
    with open(path, "rb") as file:
        data = file.read()
    if data[:4] == b"glTF":
        return json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    return json.loads(data)


def count(objects):
    return sum(len(p.vertices) - 2 for o in objects for p in o.data.polygons)


def build(source, target, triangles):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=source)
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.data.materials]
    before = count(meshes)
    for o in meshes:
        world = o.matrix_world.copy()
        o.modifiers.clear()
        o.vertex_groups.clear()
        o.parent = None
        o.data.transform(world)
        o.matrix_world.identity()
        mesh = bmesh.new()
        mesh.from_mesh(o.data)
        bmesh.ops.remove_doubles(mesh, verts=mesh.verts, dist=1e-5)
        mesh.to_mesh(o.data)
        mesh.free()
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        if before > triangles:
            o.modifiers.new("light", "DECIMATE").ratio = triangles / before
            bpy.ops.object.modifier_apply(modifier="light")
        bpy.ops.object.shade_smooth_by_angle(angle=0.7)
    for o in list(bpy.data.objects):
        if o not in meshes:
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=target, export_format="GLTF_SEPARATE", export_animations=False, export_skins=False, export_yup=True,
                              export_image_format="NONE", export_materials="PLACEHOLDER")
    own, made = read(source), read(target)
    # Blender's materials stand for the source's, by name.
    names = [m["name"] for m in own["materials"]]
    order = [names.index(re.sub(r"\.\d{3}$", "", m.name)) for o in meshes for m in o.data.materials]
    primitives = [p for m in made["meshes"] for p in m["primitives"]]
    placed = [names.index(made["materials"][p["material"]]["name"]) if "material" in p else order[i] for i, p in enumerate(primitives)]
    for primitive, material in zip(primitives, placed):
        primitive["material"] = material
    folder = os.path.dirname(target)
    for key in ("materials", "textures", "samplers", "images"):
        made.pop(key, None)
        if key in own:
            made[key] = own[key]
    for image in made.get("images", []):
        image["uri"] = os.path.relpath(os.path.join(os.path.dirname(source), image["uri"]), folder).replace(os.sep, "/")
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in own:
            made[key] = own[key]
    with open(target, "w") as file:
        json.dump(made, file, separators=(",", ":"))
    return before, count(meshes)


def main():
    path = os.path.join(ASSETS, "items.json")
    with open(path) as file:
        text = file.read()
    table = json.loads(text)
    os.makedirs(os.path.join(ASSETS, "items/low"), exist_ok=True)
    for name in sorted({item["model"] for item in table["items"].values()} | {"coins_few", "coins_many"}):
        look = table["models"][name]
        source = look.get("alone") or look["file"]
        low = "items/low/" + os.path.splitext(os.path.basename(source))[0] + ".gltf"
        print("LOW", name, *build(os.path.join(ASSETS, source), os.path.join(ASSETS, low), MORE.get(name, TRIANGLES)))
        if "low" not in look:
            # The file is written by hand, a row a line, and stays so.
            row = re.compile(r'(\t\t"%s": \{[^\n]*)\}(,?)\n' % re.escape(name))
            text, changed = row.subn(lambda m: '%s, "low": "%s"}%s\n' % (m[1], low, m[2]), text, count=1)
            assert changed == 1, name
    json.loads(text)
    with open(path, "w") as file:
        file.write(text)


main()
