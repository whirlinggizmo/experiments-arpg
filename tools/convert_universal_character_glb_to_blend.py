"""Converts a folder of Universal characters' .glb files to .blend files, to change the clips by hand:

    blender -b --factory-startup --python tools/convert_universal_character_glb_to_blend.py -- <body folder>

<body folder> is assets/models/universal/female or male, as tools/build_universal_characters.py writes it, or assets/items, M5's hero in
parts, as tools/build_items.py writes it. From its Animations.glb and its outfits' .glb files it writes, laid out as
tools/convert_character_glb_to_blend.py lays out assets/models/female/:

<body>.blend      the shared armature (Armature) at rest, alone, named for the folder (female/female.blend, items/items.blend)
<Outfit>.blend    each skinned .glb or .gltf file's mesh (Ranger.blend, Peasant.blend; Ranger_Body.blend, Knight_Head.blend...),
                  parented to the armature linked from the shared armature's file, its Armature modifier on it. The
                  universal Ranger's sword is a part of its mesh, as in its .glb. A file without a skin, a weapon or a
                  garment for the floor, has no .blend
animations.blend  the clips as actions (each kept with a fake user), on the armature linked from the shared armature's
                  file (an override, so an action can be set on it), and the meshes whose names begin with Ranger linked
                  from their files to see the motion on a body, or else the first there

Every link is relative, so the folder may move as a whole. Once a clip has been changed in animations.blend, that file is
the clips' source, and tools/convert_universal_character_blend_to_glb.py writes Animations.glb from it: tools/build_universal_characters.py fits them
anew from the packs and would write over the change, and this would write animations.blend anew from the .glb. A clip has a
key on every frame, 30 a second, and a looping one's last key is its first pose. A contributor's tool, run in Blender.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("folder", metavar="FOLDER", help="the body's folder")
args = parser.parse()

import bpy  # noqa: E402

ARMATURE = "Armature"
folder = os.path.abspath(args.folder)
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


build()
