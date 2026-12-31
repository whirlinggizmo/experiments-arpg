"""Builds M5's hero in parts, its clips, the bow and the arrow, for assets/items/, from Quaternius's packs:

    blender -b --factory-startup --python tools/build_items.py -- <packs folder> <360run's hero.glb> assets/items

<packs folder> is as tools/build_universal_characters.py's, with lowpoly-medieval-weapons beside the others. It writes:

<Set>_<Part>.gltf   a head, a body or feet of a set (Bare, Ranger, Knight), skinned to the female body's whole skeleton, so that any three
                    make a hero. The textures are 1024, beside them, each once. Every head goes with every body
<Garment>.gltf      a hood, a helm or a body's clothes without anyone in them, not skinned, for the floor and the inventory's picture
Animations.glb      the hero's clips of assets/models/universal/female/Animations.glb, and those of the bow, the spells and the throw
<Weapon>.glb        the LowPoly Medieval Weapons in WEAPONS, each at its length, its grip at the origin; a shield's back is there
Arrow.glb           to the bows' scale, its nock at the origin, pointing up

Each part's file has three nodes under the hands' bones, which aren't joints of its skin, where a held model is put as it is: grip_r, grip_l
and shield_l. Under a grip,
+y runs up the hand, from the little finger to the first, and -x points ahead of the knuckles, as an axe's edge and a bow's belly. Under
shield_l, +z does. A contributor's tool, run in Blender.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_packs()
parser.parse()

import bpy  # noqa: E402
from mathutils import Matrix, Vector

import universal as u  # noqa: E402

PARTS = os.path.join(u.PACKS, "modular-character-outfits-fantasy-source/Exports/glTF (Godot-Unreal)/Modular Parts")
HAIR = os.path.join(u.PACKS, "universal-base-characters-source/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/Female/Hair_Ponytail_2.gltf")
WEAPONS = os.path.join(u.PACKS, "lowpoly-medieval-weapons/Blends")
# Each part's pieces. A head also has the base character's: all of it with hair, or trimmed to go under a hood or a helm.
SETS = {
    "Bare": {"Head": [], "Body": ["Peasant_Body", "Peasant_Arms", "Peasant_Legs"], "Feet": ["Peasant_Feet"]},
    "Ranger": {"Head": ["Ranger_Head_Hood"], "Feet": ["Ranger_Feet_Boots", "Ranger_Feet_Kneepads"],
               "Body": ["Ranger_Body", "Ranger_Body_Belts", "Ranger_Arms", "Ranger_Arms_Bracer", "Ranger_Legs", "Ranger_Acc_Pauldrons"]},
    "Knight": {"Head": ["Knight_Head_Armet"], "Feet": ["Knight_Feet_Armor"],
               "Body": ["Knight_Body_Armor", "Knight_Arms", "Knight_Legs_Armor", "Knight_Acc_Pauldrons_Round"]},
}
# What lies on the floor and is the inventory's picture: the garment without the head, the arms and the legs in it.
ALONE = {
    "Ranger_Hood": ["Ranger_Head_Hood"], "Ranger_Leathers": ["Ranger_Body", "Ranger_Body_Belts", "Ranger_Acc_Pauldrons"],
    "Knight_Helm": ["Knight_Head_Armet"], "Knight_Plate": ["Knight_Body_Armor", "Knight_Acc_Pauldrons_Round"],
}
CLIPS = u.CLIPS["female"] + [
    (u.UAL1, {"Hit_Chest": "Hit_Chest"}),
    (u.UAL2, {n: n for n in ("Bow_Aim_Neutral", "Bow_Notch", "Bow_Shoot", "OverhandThrow")}),
    (u.UAL1, {n: n for n in ("Spell_Simple_Enter", "Spell_Simple_Shoot", "Spell_Simple_Exit")}),
]
BOW = 1.6  # meters
# Each weapon's height in meters, and where its grip is in the pack's units, across and up. An edge that points to +x there is turned to -x.
WEAPONS_MADE = {
    "Sword": (1.05, 0, 0), "Sword_2": (1.05, 0, 0), "Sword_Golden": (1.1, 0, 0), "Claymore": (1.3, 0, 0.6), "Sword_Big": (1.25, 0, 0.6),
    "Dagger": (0.62, 0, 0), "Axe": (1.0, 0, -0.4), "Axe_Double": (1.2, 0.62, -1.2), "Hammer_Double": (1.0, 0, -0.4),
    "Hammer_Small": (0.85, 0, 0), "Scythe": (1.4, 0, 0),
}
SHIELDS = {"Shield_Heater": 0.8, "Shield_Heater_2": 0.8, "Shield_Celtic_Golden": 0.95}
BOWS = ("Bow_Wooden", "Bow_Golden", "Bow_Evil")
UNTURNED = Matrix.Rotation(-math.pi / 2, 4, "X")


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = u.FPS


def skeleton():
    own, objects, _ = u.load(os.path.join(PARTS, "Female_Ranger_Body.gltf"))
    u.drop([o for o in objects if o is not own])
    return own


def grips(own, actions):
    """Returns each socket's bone and its place in that bone, from the first frame of the clip that holds something there."""
    out = {}
    for side, clip in (("r", "Sword_A"), ("l", "Bow_Aim_Neutral")):
        u.use(own, actions[clip])
        bpy.context.scene.frame_set(u.frames(actions[clip])[0])
        hand = own.pose.bones["hand_" + side].matrix.inverted()
        at = {b: (hand @ own.pose.bones[f"{b}_{side}"].matrix).translation for b in ("index_02", "middle_02", "ring_02", "pinky_02", "middle_01")}
        place = sum((at[b] for b in ("index_02", "middle_02", "ring_02", "pinky_02")), Vector()) / 4
        up = (at["index_02"] - at["pinky_02"]).normalized()
        ahead = (at["middle_01"] - up * at["middle_01"].dot(up)).normalized()
        out["grip_" + side] = ("hand_" + side, place, up, -ahead)
        if side == "l":
            out["shield_l"] = ("hand_l", place, up, up.cross(ahead))
    return out


def add_sockets(own, sockets):
    """Adds each socket as an empty under its bone: a node of the file, not a joint of the skin. Returns them. The body is at rest."""
    made = []
    for name, (hand, place, up, x) in sockets.items():
        socket = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(socket)
        socket.parent, socket.parent_type, socket.parent_bone = own, "BONE", hand
        bpy.context.view_layer.update()
        turn = Matrix((x, up, x.cross(up))).transposed().to_quaternion()
        # An object's axes are turned as the file is written, y up, and a bone's aren't: the turn back keeps a socket's as a bone's were.
        socket.matrix_world = own.matrix_world @ own.data.bones[hand].matrix_local @ Matrix.LocRotScale(place, turn, None) @ UNTURNED
        made.append(socket)
    bpy.context.view_layer.update()
    return made


def adopt(own, path, moved=False):
    """Imports a file's skinned meshes onto the skeleton; a base character's are moved to its head."""
    theirs, objects, _ = u.load(path)
    meshes = [o for o in objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    shift = u.at(own, "Head").translation - u.at(theirs, "Head").translation if moved else Vector()
    for o in meshes:
        o.data.transform(Matrix.Translation(o.matrix_world.to_3x3().inverted() @ shift))
        o.parent = own
        for m in o.modifiers:
            if m.type == "ARMATURE":
                m.object = own
        o.shape_key_clear()
        u.clean(o.data)
        for slot in o.material_slots:
            slot.material = bpy.data.materials.get(slot.material.name.split(".")[0]) or slot.material
    u.drop([o for o in objects if o not in meshes])
    return meshes


def shrink():
    for image in bpy.data.images:
        if max(image.size) > 1024:
            image.scale(1024, 1024)


def alone():
    for name, pieces in ALONE.items():
        fresh()
        own = skeleton()
        u.rested(own)
        meshes = [o for piece in pieces for o in adopt(own, os.path.join(PARTS, f"Female_{piece}.gltf"))]
        shrink()
        mesh = u.join(meshes, name)
        for m in list(mesh.modifiers):
            mesh.modifiers.remove(m)
        mesh.vertex_groups.clear()
        place = mesh.matrix_world.copy()
        mesh.parent = None
        mesh.data.transform(place)
        mesh.matrix_world = Matrix.Identity(4)
        print("ALONE", name, u.triangles([mesh]), "triangles,", [m.name for m in mesh.data.materials])
        u.select([mesh])
        bpy.ops.export_scene.gltf(filepath=os.path.join(u.OUT, name + ".gltf"), export_format="GLTF_SEPARATE", use_selection=True,
                                  export_yup=True, export_animations=False, export_image_format="JPEG", export_jpeg_quality=90)


def parts(sockets):
    for name, wears in SETS.items():
        for part, pieces in wears.items():
            fresh()
            own = skeleton()
            u.rested(own)
            held = add_sockets(own, sockets)
            meshes = [o for piece in pieces for o in adopt(own, os.path.join(PARTS, f"Female_{piece}.gltf"))]
            if part == "Head":
                head = adopt(own, os.path.join(u.HEADS, "Regular_Female_OnlyHead.gltf"), True)
                if pieces:
                    u.trim(own, head)
                else:
                    head += adopt(own, HAIR, True)
                meshes += head
            shrink()
            count, mesh = u.triangles(meshes), u.join(meshes, f"{name}_{part}")
            print("PART", mesh.name, count, "triangles,", [m.name for m in mesh.data.materials])
            u.select([own, mesh] + held)
            bpy.ops.export_scene.gltf(filepath=os.path.join(u.OUT, mesh.name + ".gltf"), export_format="GLTF_SEPARATE", use_selection=True,
                                      export_yup=True, export_animations=False, export_image_format="JPEG", export_jpeg_quality=90)


def weapon(name, height, turn=Matrix.Identity(4), grip=None):
    """Writes a weapon `height` meters tall once `turn` is applied, its origin at `grip`, or as it is without one."""
    fresh()
    with bpy.data.libraries.load(os.path.join(WEAPONS, name + ".blend")) as (there, here):
        here.objects = there.objects
    meshes = [o for o in here.objects if o and o.type == "MESH"]
    for o in meshes:
        bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    for o in meshes:
        o.data.transform(turn @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    mesh = u.join(meshes, name)
    at = [v.co.copy() for v in mesh.data.vertices]
    low, high, back = min(p.z for p in at), max(p.z for p in at), max(p.y for p in at)
    grip = {"nock": Vector((0, 0, low)), "back": Vector((0, back, 0)), None: Vector()}.get(grip, grip) if not isinstance(grip, Vector) else grip
    mesh.data.transform(Matrix.Scale(height / (high - low), 4) @ Matrix.Translation(-grip))
    u.write(os.path.join(u.OUT, name + ".glb"), [mesh], export_animations=False)


def weapons():
    around = Matrix.Rotation(math.pi, 4, "Z")
    for name, (height, x, z) in WEAPONS_MADE.items():
        weapon(name, height, around, Vector((-x, 0, z)))
    for name, height in SHIELDS.items():
        weapon(name, height, grip="back")
    for name in BOWS:
        weapon(name, BOW)
    weapon("Arrow", 0.8, Matrix.Rotation(-math.pi / 2, 4, "X"), "nock")


def main():
    fresh()
    own = skeleton()
    u.rested(own)
    u.fit_all(own, CLIPS)
    for a in bpy.data.actions:
        a.name = a.name.replace("fitted ", "")
    sockets = grips(own, bpy.data.actions)
    u.rested(own)
    u.write(os.path.join(u.OUT, "Animations.glb"), [own], export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
            export_optimize_animation_size=True)
    parts(sockets)
    alone()
    weapons()


if __name__ == "__main__":
    main()
