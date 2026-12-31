"""Converts a Quaternius pack's separate FBX pieces and its Animations.fbx to .glb, through one import and export setting,
so every file's skeleton rests alike: blender -b --factory-startup --python tools/convert_fbx_to_glb.py -- <fbx dir> <out dir>
Pieces keep their skinned meshes and armature, without clips; Animations.glb keeps the armature and every clip. The FBX
importer's leaf bones (*_end) aren't made. A contributor's tool, run in Blender."""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("source", metavar="SOURCE", help="the pack's folder of FBX files")
parser.add_argument("out", metavar="OUT", help="the folder to write")
args = parser.parse()

import bpy  # noqa: E402

src, out = args.source, args.out


def convert(path, target, animations):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30
    bpy.ops.import_scene.fbx(filepath=path, ignore_leaf_bones=True, automatic_bone_orientation=False)
    for o in list(bpy.data.objects):
        if o.type not in ("ARMATURE", "MESH"):
            bpy.data.objects.remove(o, do_unlink=True)
    # The FBX importer reads the pack's materials as fully transparent (alpha 0, so glTF's MASK hides them): opaque, as
    # the women's .glb are.
    for material in bpy.data.materials:
        if material.use_nodes:
            for node in material.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    node.inputs["Alpha"].default_value = 1.0
        if hasattr(material, "surface_render_method"):
            material.surface_render_method = "DITHERED"
    if not animations:
        for o in bpy.data.objects:
            if o.animation_data:
                o.animation_data_clear()
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
    else:
        # The FBX importer names each action "<armature>|<take>", the take itself "CharacterArmature|<clip>".
        for a in bpy.data.actions:
            a.name = "CharacterArmature|" + a.name.split("|")[-1]
            a.use_fake_user = True
    os.makedirs(os.path.dirname(target), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=target, export_format="GLB", export_animations=animations,
                              export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1,
                              export_skins=True, export_def_bones=False, export_optimize_animation_size=False)
    print("WROTE", target, "actions", len(bpy.data.actions) if animations else 0,
          "meshes", sum(o.type == "MESH" for o in bpy.data.objects))


convert(os.path.join(src, "Animations.fbx"), os.path.join(out, "Animations.glb"), True)
for path in sorted(glob.glob(os.path.join(src, "*", "*.fbx"))):
    convert(path, os.path.join(out, os.path.basename(os.path.dirname(path)), os.path.splitext(os.path.basename(path))[0] + ".glb"), False)
