"""Writes a character folder's .glb files from its .blend files (the .blend files are the source):

    blender -b --factory-startup --python tools/export_character.py -- <folder> <out folder>

<Outfit>/<Piece>.glb  each piece's mesh on the shared skeleton (its deform bones: the IK controls IK_Foot.* stay in Blender)
<Weapon>.glb          each weapon beside the outfits, parented to its bone as the .blend has it
Animations.glb        every action of animations.blend on the skeleton, each named CharacterArmature|<action>, without meshes

The leg IK (the armature's leg_ik) is off in every export, so the clips are as keyed. A contributor's tool, run
in Blender.
"""
import glob
import os
import sys

import bpy

folder, out = sys.argv[sys.argv.index("--") + 1:]
COMMON = dict(export_format="GLB", use_selection=True, export_def_bones=True, export_skins=True, export_yup=True,
              export_apply=False, export_extras=False)


def select(objects):
    for o in bpy.context.view_layer.objects:
        o.select_set(o in objects)


def write(path, **options):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, **COMMON, **options)
    print("WROTE", os.path.relpath(path, out))


def piece(path, target):
    bpy.ops.wm.open_mainfile(filepath=path)
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.name in bpy.context.view_layer.objects]
    if not meshes:
        print("NO MESH", path)
        return
    select(meshes + [armature])
    write(target, export_animations=False)


# The pieces and the weapons.
for path in sorted(glob.glob(os.path.join(folder, "*", "*.blend"))):
    piece(path, os.path.join(out, os.path.relpath(path, folder)[: -len(".blend")] + ".glb"))
name = os.path.basename(os.path.normpath(folder))
for path in sorted(glob.glob(os.path.join(folder, "*.blend"))):
    stem = os.path.splitext(os.path.basename(path))[0]
    if stem not in ("animations", name):
        piece(path, os.path.join(out, stem + ".glb"))

# The clips.
bpy.ops.wm.open_mainfile(filepath=os.path.join(folder, "animations.blend"))
armature = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.override_library)
if "leg_ik" in armature.keys():
    armature["leg_ik"] = False
for action in bpy.data.actions:
    if not action.name.startswith("CharacterArmature|"):
        action.name = "CharacterArmature|" + action.name
select([armature])
write(os.path.join(out, "Animations.glb"), export_animations=True, export_animation_mode="ACTIONS",
      export_force_sampling=True, export_frame_step=1, export_optimize_animation_size=False, export_reset_pose_bones=True,
      export_current_frame=False)
print("ACTIONS", len(bpy.data.actions))
