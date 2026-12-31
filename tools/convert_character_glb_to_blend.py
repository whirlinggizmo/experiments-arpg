"""Builds a character's .blend files from the pack's .glb files, into a folder named for it (female/, male/):

    blender -b --factory-startup --python tools/convert_character_glb_to_blend.py -- <pack dir> <pack dir>/Animations.glb <out dir> STEP

STEP is armature, animations, parts or weapons, run in that order (each later one links the first's file):

<name>.blend      the shared armature (CharacterArmature) at the pieces' bind pose, alone, named for the folder
                  (female/female.blend)
animations.blend  the clips as actions (each kept with a fake user), and the armature linked from the shared armature's file (an override,
                  so an action can be set on it to see it)
<Outfit>/<Outfit>_<Part>.blend
                  each piece's mesh, parented to the armature linked from the shared armature's file, its Armature modifier on it

<Weapon>.blend    each weapon beside the outfits (not Animations.glb): a skinned one as a piece is, one parented to a bone
                  (under Middle1.R) parented to that bone of the linked armature, where it was

Every link is relative, so the folder may move as a whole. A contributor's tool, run in Blender: the suite's engines read
the .glb files tools/convert_character_blend_to_glb.py writes from these, not the .blend files.
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("pack", metavar="PACK", help="the pack's folder of .glb files")
parser.add_argument("clips", metavar="CLIPS", help="its Animations.glb")
parser.add_argument("out", metavar="OUT", help="the character's folder")
parser.add_argument("step", choices=("armature", "animations", "parts", "weapons"))
args = parser.parse()

import bpy  # noqa: E402

ARMATURE = "CharacterArmature"
characters, clips, out, what = args.pack, args.clips, args.out, args.step
# The shared armature's file is named for the folder: female/female.blend, male/male.blend.
shared = os.path.join(out, os.path.basename(os.path.normpath(out)) + ".blend")


def empty():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30


def import_glb(path):
    """Imports a .glb, its armature's rest at its skin's bind pose; returns the new objects."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path, guess_original_bind_pose=True)
    return [o for o in bpy.data.objects if o not in before]


def remove(objects):
    for o in objects:
        bpy.data.objects.remove(o, do_unlink=True)


def link_armature():
    """Links the armature object from the shared armature's file into the scene; returns it."""
    with bpy.data.libraries.load(shared, link=True, relative=True) as (source, target):
        target.objects = [ARMATURE]
    armature = target.objects[0]
    bpy.context.scene.collection.objects.link(armature)
    return armature


def save(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path, relative_remap=True, compress=True)
    print("SAVED", path)


if what == "armature":
    empty()
    new = import_glb(sorted(glob.glob(os.path.join(characters, "Casual*", "Casual_Body.glb")))[0])
    remove([o for o in new if o.type != "ARMATURE"])
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    armature.name = ARMATURE
    armature.data.name = ARMATURE
    print("BONES", len(armature.data.bones))
    save(shared)

elif what == "animations":
    empty()
    new = import_glb(clips)
    for action in bpy.data.actions:
        action.use_fake_user = True
    remove(new)
    for data in list(bpy.data.armatures) + list(bpy.data.meshes):
        if data.users == 0:
            if isinstance(data, bpy.types.Armature):
                bpy.data.armatures.remove(data)
            else:
                bpy.data.meshes.remove(data)
    linked = link_armature()
    # An override of the linked armature, put in its place in the scene, so an action can be set on it.
    armature = linked.override_create(remap_local_usages=True)
    armature.animation_data_create()
    shown = next((a for a in bpy.data.actions if a.name.split("|")[-1] == "Run_Forward"), bpy.data.actions[0])
    armature.animation_data.action = shown
    if hasattr(armature.animation_data, "action_slot") and shown.slots:
        armature.animation_data.action_slot = shown.slots[0]
    start, end = (int(round(f)) for f in shown.frame_range)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = start, end
    print("ACTIONS", len(bpy.data.actions), "SHOWN", shown.name)
    save(os.path.join(out, "animations.blend"))

elif what == "parts":
    for path in sorted(glob.glob(os.path.join(characters, "*", "*.glb"))):
        outfit, name = os.path.basename(os.path.dirname(path)), os.path.splitext(os.path.basename(path))[0]
        empty()
        new = import_glb(path)
        # The skinned meshes; the importer's bone display shape (a small sphere, without a skin) isn't one.
        meshes = [o for o in new if o.type == "MESH" and o.vertex_groups]
        if not meshes:
            print("SKIPPED", path, "(no skinned mesh)")
            continue
        remove([o for o in new if o not in meshes])
        armature = link_armature()
        for mesh in meshes:
            mesh.name = name
            mesh.parent = armature
            mesh.matrix_parent_inverse.identity()
            modifiers = [m for m in mesh.modifiers if m.type == "ARMATURE"] or [mesh.modifiers.new("Armature", "ARMATURE")]
            for modifier in modifiers:
                modifier.object = armature
        for data in list(bpy.data.armatures) + list(bpy.data.meshes):
            if data.users == 0:
                (bpy.data.armatures if isinstance(data, bpy.types.Armature) else bpy.data.meshes).remove(data)
        print("PART", outfit, name, len(meshes), "mesh(es)")
        save(os.path.join(out, outfit, name + ".blend"))

elif what == "weapons":
    for path in sorted(glob.glob(os.path.join(characters, "*.glb"))):
        name = os.path.splitext(os.path.basename(path))[0]
        if name == "Animations":
            continue
        empty()
        new = import_glb(path)
        meshes = [o for o in new if o.type == "MESH" and (o.vertex_groups or o.parent_type == "BONE")]
        places = {o: o.matrix_world.copy() for o in meshes}
        bones = {o: o.parent_bone if o.parent_type == "BONE" else None for o in meshes}
        remove([o for o in new if o not in meshes])
        armature = link_armature()
        for mesh in meshes:
            if bones[mesh]:
                # Parented to the bone, at the place it had in the hand.
                mesh.parent = armature
                mesh.parent_type = "BONE"
                mesh.parent_bone = bones[mesh]
                mesh.matrix_world = places[mesh]
            else:
                mesh.parent = armature
                mesh.matrix_parent_inverse.identity()
                modifiers = [m for m in mesh.modifiers if m.type == "ARMATURE"] or [mesh.modifiers.new("Armature", "ARMATURE")]
                for modifier in modifiers:
                    modifier.object = armature
        for data in list(bpy.data.armatures) + list(bpy.data.meshes):
            if data.users == 0:
                (bpy.data.armatures if isinstance(data, bpy.types.Armature) else bpy.data.meshes).remove(data)
        print("WEAPON", name, [(m.name, bones[m] or "skinned") for m in meshes])
        save(os.path.join(out, name + ".blend"))
