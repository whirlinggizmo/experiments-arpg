"""Builds M3's zombies in parts, for assets/models/horde/, from Quaternius's source packs:

    blender -b --factory-startup --python tools/build_horde.py -- <packs folder> <360run's hero.glb> <out folder>

The arguments are tools/build_universal_characters.py's, whose functions it uses. It writes, for each detail (low, high) and body (female, male):

<detail>/<body>/<Part>.glb   a part on the body's whole skeleton (Head, Knight_Arms, Wizard_Body...), reduced to its share of a dressed
                             zombie, about 2,000 triangles at low and 6,000 at high. Its material has no textures: white, metallic 1, roughness 1, one-sided
BaseColor.png, Normal.jpg, ORM.jpg   one atlas for every part of both bodies, so a zombie is one material however it is dressed. The skin
                             is light gray, and the base color's alpha is 1 on it and 0 elsewhere, so that a tint may color it alone

A zombie is a Head, and one each of Arms, Body, Legs and Feet, with accessories or none. The clips are assets/models/universal/'s. The
Ranger's parts aren't built, so that nobody is dressed as the hero is. A contributor's tool, run in Blender.
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_packs()
parser.parse()

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402

import universal as u  # noqa: E402

PARTS = os.path.join(u.PACKS, "modular-character-outfits-fantasy-source/Exports/glTF (Godot-Unreal)/Modular Parts")
OUTFITS = ("Knight", "Noble", "Peasant", "Wizard")
# The atlas's cells: a material's name's start, and its column and row.
CELL, COLUMNS, ROWS = 512, 4, 2
CELLS = {"MI_Knight": (0, 0), "MI_Noble": (1, 0), "MI_Peasant": (2, 0), "MI_Wizard": (3, 0),
         "MI_Regular_Female": (0, 1), "MI_Regular_Male": (1, 1), "MI_Eyes": (2, 1)}
EYES_WIDE = 1.25  # the eyes' UVs run past their texture's edge
# Each kind of part's triangles at low detail; high's are HIGH times as many.
SHARES = {"Head": 380, "Arms": 500, "Body": 480, "Legs": 260, "Feet": 280, "Body_Belt": 100, "Arms_Guards": 60, "Acc_Gorget": 70,
          "Acc_Scarf": 80, "Acc_Pauldron": 80, "Acc_Pauldron_Lion": 100, "Acc_Pauldrons_Round": 130, "Acc_Pauldrons_Spike": 100,
          "Head_Armet": 240, "Head_Horns": 260, "Head_Crown": 200,
          "Legs_Armor": 480, "Feet_Armor": 560}  # plates, which tear apart at the cloth ones' counts
KINDS = {"Body_Armor": "Body", "Body_Cloth": "Body"}
HIGH = 3
HANDS = u.ARMS

size = (ROWS * CELL, COLUMNS * CELL)
color = np.zeros(size + (3,), dtype=np.float32)
normal = np.full(size + (3,), (.5, .5, 1), dtype=np.float32)
surface = np.full(size + (3,), (1, .6, 0), dtype=np.float32)
mask = np.zeros(size, dtype=np.float32)
painted = set()


def cell_of(material):
    return next(c for name, c in CELLS.items() if material.name.startswith(name))


def paint(material):
    """Puts a material's textures in its cell of the atlas."""
    column, row = cell_of(material)
    if (column, row) in painted:
        return
    painted.add((column, row))
    eyes, skin = material.name.startswith("MI_Eyes"), material.name.startswith("MI_Regular")
    wide = EYES_WIDE if eyes else 1.0
    part = (slice(row * CELL, (row + 1) * CELL), slice(column * CELL, (column + 1) * CELL))
    color[part] = u.pixels_of(material, "T_Eye_Brown" if eyes else "BaseColor", CELL, wide)
    found = u.pixels_of(material, "Normal", CELL, wide)
    if found is not None:
        normal[part] = found
    found = u.pixels_of(material, "ORM", CELL, wide)
    if found is not None:
        surface[part] = found
    else:
        surface[part][:, :, 1] = .35 if eyes else .85  # dead skin, drier than the base character's
    if skin:
        mask[part] = 1


def move_uvs(mesh):
    layer = mesh.uv_layers[0].data
    for polygon in mesh.polygons:
        material = mesh.materials[polygon.material_index]
        column, row = cell_of(material)
        wide = EYES_WIDE if material.name.startswith("MI_Eyes") else 1.0
        for loop in polygon.loop_indices:
            x, y = layer[loop].uv
            layer[loop].uv = ((x / wide + column) / COLUMNS, (y + row) / ROWS)
        polygon.material_index = 0


def keep(o, starts):
    """Keeps the vertices that follow the bones whose names start so."""
    kept = {g.index for g in o.vertex_groups if g.name.startswith(starts)}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    weights = bm.verts.layers.deform.active
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if sum(w for g, w in v[weights].items() if g in kept) < .5], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def copy(o):
    twin = o.copy()
    twin.data = o.data.copy()
    bpy.context.scene.collection.objects.link(twin)
    return twin


def part_of(own, path):
    """Imports a part, and puts it on the body's own armature."""
    _, objects, actions = u.load(path)
    meshes = [o for o in objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    for o in meshes:
        o.parent = own
        for m in o.modifiers:
            if m.type == "ARMATURE":
                m.object = own
        o.shape_key_clear()
        u.clean(o.data)
    u.drop([o for o in objects if o not in meshes], actions)
    return meshes


def save(name, pixels, alpha=None):
    image = bpy.data.images.new(name, size[1], size[0], alpha=alpha is not None)
    image.alpha_mode = "CHANNEL_PACKED"  # the color under a 0 is kept
    image.colorspace_settings.name = "Non-Color"  # the pixels are written as they are
    image.pixels.foreach_set(np.dstack([pixels, np.ones(size, dtype=np.float32) if alpha is None else alpha]).ravel())
    image.file_format = "PNG" if alpha is not None else "JPEG"
    path = os.path.join(u.OUT, name)
    image.save(filepath=path, quality=90)
    print("WROTE", name, os.path.getsize(path) // 1024, "KB")


for body in ("female", "male"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    own, meshes = u.dress(body, "Peasant", u.BODIES[body]["head"])
    u.rested(own)
    skin = next(o for o in meshes if any("Regular" in s.material.name for s in o.material_slots))
    eyes = next(o for o in meshes if any("Eyes" in s.material.name for s in o.material_slots))
    u.drop([o for o in meshes if o not in (skin, eyes)])
    u.pale([skin])
    parts = {"Head": [skin, eyes]}
    if (body, "Peasant") in u.BARE:  # its sleeves leave the forearms to the base character
        bare = copy(skin)
        keep(bare, HANDS)
        keep(skin, ("Head", "neck"))
        parts["Peasant_Arms"] = [bare]
    start = body.capitalize() + "_"
    for path in sorted(glob.glob(os.path.join(PARTS, start + "*.gltf"))):
        name = os.path.basename(path)[len(start):-5]
        if name.split("_")[0] in OUTFITS:
            parts.setdefault(name, []).extend(part_of(own, path))
    plain = bpy.data.materials.new("M_Horde")
    plain.use_nodes = True
    plain.use_backface_culling = True  # the file's doubleSided is false
    shader = next(n for n in plain.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for name, value in (("Base Color", (1, 1, 1, 1)), ("Metallic", 1), ("Roughness", 1)):  # an atlas's values are multiplied by these
        shader.inputs[name].default_value = value
    for name, pieces in parts.items():
        for o in pieces:
            for slot in o.material_slots:
                paint(slot.material)
            move_uvs(o.data)
            o.data.materials.clear()
            o.data.materials.append(plain)
        kind = name.split("_", 1)[1] if "_" in name else name
        share = SHARES[KINDS.get(kind, kind)]
        whole = u.triangles(pieces)
        for detail, count in (("low", share), ("high", share * HIGH)):
            twins = [copy(o) for o in pieces]
            u.reduce(twins, count)
            made = u.join(twins, name)
            print("PART", detail, body, name, whole, "->", u.triangles([made]))
            u.write(os.path.join(u.OUT, detail, body, name + ".glb"), [own, made], export_animations=False)
            bpy.data.objects.remove(made)
save("BaseColor.png", color, mask)
save("Normal.jpg", normal)
save("ORM.jpg", surface)
