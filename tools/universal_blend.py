"""Keeps a folder of Universal characters' clips in .blend files to change by hand, and writes its Animations.glb from them:

    blender -b --factory-startup --python tools/universal_blend.py -- <body folder> build
    blender -b --factory-startup --python tools/universal_blend.py -- <body folder> export [--check] [--to <file>]

<body folder> is assets/models/universal/female or male, as tools/build_universal.py writes it, or assets/items, M5's hero in
parts, as tools/build_items.py writes it. The files are laid out as tools/build_character.py lays out assets/models/female/:

<body>.blend      the shared armature (Armature) at rest, alone, named for the folder (female/female.blend, items/items.blend)
<Outfit>.blend    each skinned .glb or .gltf file's mesh (Ranger.blend, Peasant.blend; Ranger_Body.blend, Knight_Head.blend...),
                  parented to the armature linked from the shared armature's file, its Armature modifier on it. The
                  universal Ranger's sword is a part of its mesh, as in its .glb. A file without a skin, a weapon or a
                  garment for the floor, has no .blend
animations.blend  the clips as actions (each kept with a fake user), on the armature linked from the shared armature's
                  file (an override, so an action can be set on it), and the meshes whose names begin with Ranger linked
                  from their files to see the motion on a body, or else the first there

build    writes them from the folder's Animations.glb and its outfits' .glb files.
export   writes <body folder>/Animations.glb from animations.blend: every action on the skeleton, without a mesh, as
         tools/build_universal.py writes it. --to names another file to write. --check writes a temporary file instead
         and compares it with the folder's Animations.glb: the nodes, the clips' names, and every key, and exits with 1
         where they differ by more than TOLERANCE.

Every link is relative, so the folder may move as a whole. Once a clip has been changed in animations.blend, that file is
the clips' source: tools/build_universal.py fits them anew from the packs and would write over the change, and `build` here
would write animations.blend anew from the .glb. A clip has a key on every frame, 30 a second, and a looping one's last key
is its first pose. The outfits' .glb files aren't written from their .blend files. A contributor's tool, run in Blender.
"""
import json
import os
import struct
import sys
import tempfile

import bpy
import numpy as np

ARMATURE = "Armature"
TOLERANCE = 1e-4
args = sys.argv[sys.argv.index("--") + 1:]
folder, step, rest = os.path.abspath(args[0]), args[1], args[2:]
SHARED = os.path.join(folder, os.path.basename(folder) + ".blend")
BLEND = os.path.join(folder, "animations.blend")
CLIPS = os.path.join(folder, "Animations.glb")


def empty():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30


def load(path):
    """Imports a .glb; returns its new objects."""
    objects = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in objects]


def remove(objects):
    for o in objects:
        bpy.data.objects.remove(o, do_unlink=True)
    for data in list(bpy.data.armatures) + list(bpy.data.meshes):
        if data.users == 0:
            (bpy.data.armatures if isinstance(data, bpy.types.Armature) else bpy.data.meshes).remove(data)


def link(path, name):
    """Links an object from another file into the scene; returns it."""
    with bpy.data.libraries.load(path, link=True, relative=True) as (source, target):
        target.objects = [name]
    bpy.context.scene.collection.objects.link(target.objects[0])
    return target.objects[0]


def save(path):
    bpy.ops.wm.save_as_mainfile(filepath=path, relative_remap=True, compress=True)
    print("SAVED", os.path.relpath(path, folder), os.path.getsize(path) // 1024, "KB")


def build():
    files = {os.path.splitext(f)[0]: f for f in sorted(os.listdir(folder)) if f.endswith((".glb", ".gltf")) and f != "Animations.glb"}
    outfits = []

    empty()
    new = load(CLIPS)
    armature = next(o for o in new if o.type == "ARMATURE")
    remove([o for o in new if o is not armature])
    armature.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    armature.name = armature.data.name = ARMATURE
    for p in armature.pose.bones:
        p.matrix_basis.identity()
    bones = {b.name: b.matrix_local.copy() for b in armature.data.bones}
    print("BONES", len(bones))
    save(SHARED)

    for outfit, file in files.items():
        empty()
        new = load(os.path.join(folder, file))
        theirs = next((o for o in new if o.type == "ARMATURE"), None)
        # The skinned meshes; the importer's bone display shape (a small sphere, without a skin) isn't one.
        meshes = [o for o in new if o.type == "MESH" and o.vertex_groups]
        if theirs is None or not meshes:
            print("SKIPPED", file, "(no skin)")
            continue
        # A part may have bones the clips don't move. The nodes of M5's hero where a held model is put aren't bones, and aren't kept.
        if not set(bones) <= set(b.name for b in theirs.data.bones):
            sys.exit(f"{file} isn't on Animations.glb's skeleton")
        apart = max((bones[b.name].translation - b.matrix_local.translation).length for b in theirs.data.bones if b.name in bones)
        remove([o for o in new if o not in meshes])
        outfits.append(outfit)
        armature = link(SHARED, ARMATURE)
        for mesh in meshes:
            mesh.name = mesh.data.name = outfit
            mesh.parent = armature
            mesh.matrix_parent_inverse.identity()
            for modifier in [m for m in mesh.modifiers if m.type == "ARMATURE"] or [mesh.modifiers.new("Armature", "ARMATURE")]:
                modifier.object = armature
        bpy.ops.file.pack_all()
        print("OUTFIT", outfit, len(meshes), "mesh(es), its rest", round(apart, 6), "m from the clips' at most")
        save(os.path.join(folder, outfit + ".blend"))

    empty()
    new = load(CLIPS)
    for action in bpy.data.actions:
        action.use_fake_user = True
    remove(new)
    # An override of the linked armature, put in its place in the scene, so an action can be set on it.
    armature = link(SHARED, ARMATURE).override_create(remap_local_usages=True)
    shown = [o for o in outfits if o.startswith("Ranger")] or outfits[:1]
    for outfit in shown:
        body = link(os.path.join(folder, outfit + ".blend"), outfit).override_create(remap_local_usages=True)
        body.parent = armature
        for modifier in body.modifiers:
            if modifier.type == "ARMATURE":
                modifier.object = armature
    armature.animation_data_create()
    first = bpy.data.actions.get("Jog_F") or min(bpy.data.actions, key=lambda a: a.name)
    armature.animation_data.action = first
    if first.slots:
        armature.animation_data.action_slot = first.slots[0]
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = (round(x) for x in first.frame_range)
    print("ACTIONS", len(bpy.data.actions), "shown:", first.name, "on", ", ".join(shown))
    save(BLEND)


def export(path):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    own = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.override_library)
    # At rest, so no clip's pose is taken for the skeleton's.
    own.animation_data.action = None
    for p in own.pose.bones:
        p.matrix_basis.identity()
    for o in bpy.context.view_layer.objects:
        o.select_set(o is own)
    bpy.context.view_layer.objects.active = own
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=True)
    print("WROTE", path, os.path.getsize(path) // 1024, "KB,", len(bpy.data.actions), "actions")


def read(path):
    """Returns a .glb's nodes' names and rest transforms, and each clip's channels: (node, path) -> (times, values)."""
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc, binary = json.loads(data[20:20 + size]), data[28 + size:]
    counts = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}

    def values(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(binary, dtype="<f4", count=a["count"] * counts[a["type"]], offset=start).reshape(a["count"], counts[a["type"]])

    nodes = {n["name"]: [n.get(k) for k in ("translation", "rotation", "scale")] for n in doc["nodes"]}
    clips = {}
    for animation in doc.get("animations", []):
        channels = {}
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            channels[(doc["nodes"][channel["target"]["node"]]["name"], channel["target"]["path"])] = (values(sampler["input"]), values(sampler["output"]))
        clips[animation["name"]] = channels
    return [n["name"] for n in doc["nodes"]], nodes, clips


def compare(ours, theirs):
    """Prints how a written file differs from another; returns whether it does by more than TOLERANCE."""
    names, nodes, clips = read(ours)
    names2, nodes2, clips2 = read(theirs)
    wrong = False
    if names != names2:
        wrong = True
        print("DIFFERS the nodes:", sorted(set(names) ^ set(names2))[:8] or "their order")
    worst = 0.0
    for name in set(names) & set(names2):
        for a, b in zip(nodes[name], nodes2[name]):
            if a is not None and b is not None:
                worst = max(worst, float(np.abs(np.array(a) - np.array(b)).max()))
    print("REST differs by", round(worst, 7), "at most")
    wrong = wrong or worst > TOLERANCE
    if set(clips) != set(clips2):
        wrong = True
        print("DIFFERS the clips:", sorted(set(clips) ^ set(clips2)))
    for clip in sorted(set(clips) & set(clips2)):
        a, b = clips[clip], clips2[clip]
        if set(a) != set(b):
            wrong = True
            print("DIFFERS", clip, "its channels:", sorted(set(a) ^ set(b))[:6])
        worst, where = 0.0, None
        for key in set(a) & set(b):
            (ta, va), (tb, vb) = a[key], b[key]
            if ta.shape != tb.shape:
                wrong = True
                print("DIFFERS", clip, key, "has", len(ta), "keys for", len(tb))
                continue
            # A rotation and its negative are the same turn.
            gap = np.minimum(np.abs(va - vb).max(), np.abs(va + vb).max()) if key[1] == "rotation" else np.abs(va - vb).max()
            gap = max(float(gap), float(np.abs(ta - tb).max()))
            if gap > worst:
                worst, where = gap, key
        if worst > TOLERANCE:
            wrong = True
            print("DIFFERS", clip, "by", round(worst, 6), "at", where)
    print("COMPARED", len(clips), "clips with", os.path.basename(theirs) + ":", "they differ" if wrong else "the same")
    return wrong


if step == "build":
    build()
elif step == "export":
    if "--check" in rest:
        with tempfile.TemporaryDirectory() as temporary:
            written = os.path.join(temporary, "Animations.glb")
            export(written)
            if compare(written, CLIPS):
                sys.exit(1)
    else:
        export(rest[rest.index("--to") + 1] if "--to" in rest else CLIPS)
else:
    sys.exit("the step is build or export")
