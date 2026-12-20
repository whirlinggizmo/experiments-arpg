"""Makes a skinned weapon .glb rigid: its mesh parented to the bone it's weighted most to, where it rests, the skin dropped,
as the women's pack's weapons come (a contributor's tool, run in Blender): blender -b --factory-startup --python tools/rigid_weapon.py -- weapon.glb"""
import bpy, sys
path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.vertex_groups]:
    bpy.data.objects.remove(o, do_unlink=True)
for mesh in [o for o in bpy.data.objects if o.type == "MESH"]:
    totals = {}
    for v in mesh.data.vertices:
        for e in v.groups:
            name = mesh.vertex_groups[e.group].name
            totals[name] = totals.get(name, 0.0) + e.weight
    bone = max(totals, key=totals.get)
    place = mesh.matrix_world.copy()
    for m in [m for m in mesh.modifiers if m.type == "ARMATURE"]:
        mesh.modifiers.remove(m)
    mesh.vertex_groups.clear()
    mesh.parent = armature
    mesh.parent_type = "BONE"
    mesh.parent_bone = bone
    mesh.matrix_world = place
    print("RIGID", mesh.name, "under", bone, "weights were", {k: round(v, 1) for k, v in totals.items()})
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, export_skins=True)
print("WROTE", path)
