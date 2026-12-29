"""Builds the characters on Quaternius's Universal skeleton, for assets/models/universal/, from his source packs:

    blender -b --factory-startup --python tools/build_universal.py -- <packs folder> <360run's hero.glb> <out folder>

<packs folder> holds universal-animation-library-source, universal-animation-library-2-source,
modular-character-outfits-fantasy-source, and universal-base-characters-source, as they come. It writes, for each body (female, male):

<body>/<Outfit>.glb    an outfit with a base character's head, one mesh on the body's skeleton, its textures made smaller. A monster's
                       is reduced to about MONSTER triangles, and has one material, its textures side by side in one.
                       Its skin is light gray, and the base color's alpha is 1 on it and 0 elsewhere, so that a tint may color it alone
<body>/Animations.glb  the clips, fitted to the body, on its skeleton, without a mesh

It prints how far each swing's root steps ahead, meters so far at 30 frames a second, at the body's legs' scale, for assets/m2.json.

Every body has the libraries' 65 bones by name, in its own proportions, so a clip is fitted to it: each bone is turned from its rest as the
library's is, once its rest is swung onto the library's (rotation = library's * library's rest^-1 * swing * own rest), and the hips' travel is
scaled by the legs' length. The runs are 360run's, whose gait is reworked. A contributor's tool, run in Blender.
"""
import json
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

PACKS, RUNS, OUT = sys.argv[sys.argv.index("--") + 1:]
OUTFITS = os.path.join(PACKS, "modular-character-outfits-fantasy-source/Exports/glTF (Godot-Unreal)/Outfits")
HEADS = os.path.join(PACKS, "universal-base-characters-source/Base Characters/Exports/Godot - UE")
UAL1 = os.path.join(PACKS, "universal-animation-library-source/Unreal-Godot/UAL1.glb")
UAL2 = os.path.join(PACKS, "universal-animation-library-2-source/Unreal-Godot/UAL2.glb")
SWORD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/models/female/Sword.glb")
FPS, MONSTER = 30, 6000

# Each body's outfits: the file, and whether it is the hero's (its head trimmed under the hood, a sword in its hand) or a monster's.
# BARE outfits leave the forearms and hands to the base character.
BARE = {("male", "Peasant")}
ARMS = ("lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky")
BODIES = {
    "female": {"head": "Regular_Female_OnlyHead", "outfits": [("Ranger", True), ("Peasant", False), ("Wizard", False)]},
    "male": {"head": "Regular_Male_OnlyHead", "outfits": [("Peasant", False), ("Wizard", False)]},
}
# The clips: the library's name and the suite's.
SWINGS = {"Sword_Regular_A": "Sword_A", "Sword_Regular_A_Rec": "Sword_A_Rec", "Sword_Regular_B": "Sword_B", "Sword_Regular_B_Rec": "Sword_B_Rec",
          "Sword_Regular_C": "Sword_C"}
CLIPS = {
    "female": [(RUNS, {n: n for n in ("Jog_F", "Jog_B")}), (UAL2, SWINGS), (UAL1, {"Sword_Idle": "Sword_Idle"})],
    "male": [],
}
ZOMBIE = [(UAL2, {"Zombie_Idle_Loop": "Zombie_Idle", "Zombie_Walk_Fwd_Loop": "Zombie_Walk", "Zombie_Run_Fwd_Loop": "Zombie_Run",
                  "Zombie_Scratch": "Zombie_Scratch", "Zombie_Bite": "Zombie_Bite", "Zombie_Spawn": "Zombie_Spawn"}),
          (UAL1, {"Hit_Chest": "Hit_Chest", "Death01": "Death01", "Death02": "Death02"})]


def load(path):
    """Imports a file, and returns its armature, its objects, and its actions."""
    objects, actions = set(bpy.data.objects), set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in objects]
    return next((o for o in new if o.type == "ARMATURE"), None), new, [a for a in bpy.data.actions if a not in actions]


def drop(objects, actions=()):
    for o in objects:
        bpy.data.objects.remove(o)
    for a in actions:
        bpy.data.actions.remove(a)


def use(arm, action):
    arm.animation_data_create()
    arm.animation_data.action = action
    if action and action.slots:
        arm.animation_data.action_slot = action.slots[0]


def at(arm, bone):
    return arm.matrix_world @ arm.data.bones[bone].matrix_local


def rest(arm, bone):
    b = arm.data.bones[bone]
    ahead = (arm.matrix_world @ b.tail_local) - (arm.matrix_world @ b.head_local)
    return at(arm, bone).to_quaternion(), ahead.normalized()


def leg(arm):
    return sum((at(arm, a).translation - at(arm, b).translation).length for a, b in (("thigh_l", "calf_l"), ("calf_l", "foot_l")))


def frames(action):
    return range(round(action.frame_range[0]), round(action.frame_range[1]) + 1)


def fit(own, source, action, name):
    """Writes the library's clip as an action on the body, and returns the grip of the right hand in its first frame."""
    use(source, action)
    order = [b.name for b in own.data.bones]
    swing = {}
    for b in order:
        (theirs, theirs_ahead), (ours, ours_ahead) = rest(source, b), rest(own, b)
        swing[b] = theirs.inverted() @ ours_ahead.rotation_difference(theirs_ahead) @ ours
    local = {b: (own.data.bones[b].parent.matrix_local.inverted() @ own.data.bones[b].matrix_local if own.data.bones[b].parent
                 else own.data.bones[b].matrix_local) for b in order}
    scale, back = leg(own) / leg(source), own.matrix_world.inverted()
    turn, theirs, ours = back.to_quaternion(), at(source, "pelvis").translation, at(own, "pelvis").translation
    rows, grip = [], None
    for f in frames(action):
        bpy.context.scene.frame_set(f)
        pose, row = {}, {}
        for b in order:
            parent = own.data.bones[b].parent
            base = (pose[parent.name] if parent else Matrix.Identity(4)) @ local[b]
            now = source.matrix_world @ source.pose.bones[b].matrix
            place = back @ (ours + (now.translation - theirs) * scale) if b == "pelvis" else base.translation
            pose[b] = Matrix.LocRotScale(place, turn @ now.to_quaternion() @ swing[b], None)
            change = base.inverted() @ pose[b]
            row[b] = (change.to_quaternion(), change.translation.copy())
        rows.append(row)
        if grip is None:
            hand = pose["hand_r"].inverted()
            fingers = {b: (hand @ pose[b]).translation for b in ("index_02_r", "middle_02_r", "ring_02_r", "pinky_02_r", "middle_01_r")}
            grip = (sum((fingers[b] for b in ("index_02_r", "middle_02_r", "ring_02_r", "pinky_02_r")), Vector()) / 4,
                    fingers["index_02_r"] - fingers["pinky_02_r"], fingers["middle_01_r"])
    made = bpy.data.actions.new("fitted " + name)
    use(own, made)
    for b in order:
        last = None
        paths = [("rotation_quaternion", 4)] + ([("location", 3)] if b == "pelvis" else [])
        curves = {p: [made.fcurve_ensure_for_datablock(own, f'pose.bones["{b}"].{p}', index=i, group_name=b) for i in range(n)] for p, n in paths}
        for i, row in enumerate(rows):
            q, place = row[b]
            if last and last.dot(q) < 0:
                q = -q
            last = q
            for k, curve in enumerate(curves["rotation_quaternion"]):
                curve.keyframe_points.insert(i, q[k]).interpolation = "LINEAR"
            for k, curve in enumerate(curves.get("location", ())):
                curve.keyframe_points.insert(i, place[k]).interpolation = "LINEAR"
    made.use_fake_user = True
    return grip


def fit_all(own, banks):
    grips = {}
    for path, names in banks:
        source, objects, actions = load(path)
        for a in actions:
            name = names.get(a.name.split("|")[-1].split(".")[0])
            if name:
                grips[name] = fit(own, source, a, name)
        drop(objects, actions)
    return grips


def steps(own):
    """Returns how far each swing's root travels ahead, from the library's root-motion file."""
    source, objects, actions = load(UAL2.replace("UAL2.glb", "UAL2_RM.glb"))
    scale, travel = leg(own) / leg(source), {}
    for a in actions:
        name = SWINGS.get(a.name.split("|")[-1].split(".")[0])
        if name:
            use(source, a)
            ahead = []
            for f in frames(a):
                bpy.context.scene.frame_set(f)
                ahead.append(-(source.matrix_world @ source.pose.bones["root"].head).y * scale)
            travel[name] = [round(x - ahead[0], 3) for x in ahead]
    drop(objects, actions)
    return travel


def dress(body, outfit, head):
    """Imports an outfit and puts a base character's head on it, and returns its armature and meshes."""
    own, objects, _ = load(os.path.join(OUTFITS, f"{body.capitalize()}_{outfit}.gltf"))
    bare = (body, outfit) in BARE
    theirs, others, _ = load(os.path.join(HEADS, (head.replace("OnlyHead", "UpperBody") if bare else head) + ".gltf"))
    if bare:
        uncover(next(o for o in others if o.type == "MESH" and "Regular" in o.name))
    shift = at(own, "Head").translation - at(theirs, "Head").translation
    meshes = [o for o in objects + others if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    for o in meshes:
        if o in others:
            if bare and "Regular" in o.name:
                rebind(o, theirs, own, shift)
            else:
                o.data.transform(Matrix.Translation(o.matrix_world.to_3x3().inverted() @ shift))
            o.parent = own
            for m in o.modifiers:
                if m.type == "ARMATURE":
                    m.object = own
    drop([o for o in objects + others if o not in meshes and o is not own])
    for o in meshes:
        o.shape_key_clear()  # the faces' expressions, which nothing plays
        clean(o.data)
        for slot in o.material_slots:  # a file's material imported twice is one
            same = bpy.data.materials.get(slot.material.name.split(".")[0])
            slot.material = same or slot.material
    return own, meshes


def rebind(skin, theirs, own, shift):
    """
    Moves a base character's bare forearms and hands from its rest pose to the outfit's, whose bones are elsewhere: each vertex by its
    bones' weights, (the outfit's bone at rest) x (the base character's)^-1. A hand left where its own skeleton has it would turn about
    points beside its fingers' joints, and stretch as they bend. The head and neck are moved by `shift`, as a head alone is.
    """
    names = {g.index: g.name for g in skin.vertex_groups}
    moves = {i: at(own, n) @ at(theirs, n).inverted() for i, n in names.items() if n in own.data.bones and n in theirs.data.bones}
    world, far = skin.matrix_world, 0.0
    back, arms = world.inverted(), {}
    for v in skin.data.vertices:
        weights = [(g.group, g.weight) for g in v.groups if g.group in moves and g.weight > 0]
        total = sum(w for _, w in weights)
        if total > 0 and sum(w for g, w in weights if names[g].startswith(ARMS)) >= total / 2:
            place = world @ v.co
            arms[v.index] = moved = sum(((moves[g] @ place) * (w / total) for g, w in weights), Vector())
            far = max(far, (moved - place - shift).length)
    skin.data.transform(Matrix.Translation(world.to_3x3().inverted() @ shift))
    for index, moved in arms.items():
        skin.data.vertices[index].co = back @ moved
    skin.data.update()
    print("REBOUND", skin.name, "its forearms and hands, up to", round(far, 4), "m from where the head's shift put them")


def clean(mesh):
    """Removes the vertex colors, some of them black, which an engine multiplies the material's color by, and every UV set but the first."""
    while mesh.color_attributes:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    while len(mesh.uv_layers) > 1:
        mesh.uv_layers.remove(mesh.uv_layers[-1])
    if mesh.uv_layers:
        mesh.uv_layers[0].name = "UVMap"  # the pieces are joined by this name


def uncover(skin):
    """Keeps the upper body's head, forearms and hands, and removes what the outfit covers."""
    kept = {g.index for g in skin.vertex_groups if g.name.startswith(("Head", "neck") + ARMS)}
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    weights = bm.verts.layers.deform.active
    hidden = [v for v in bm.verts if sum(w for g, w in v[weights].items() if g in kept) < .5]
    bmesh.ops.delete(bm, geom=hidden, context="VERTS")
    bm.to_mesh(skin.data)
    bm.free()


def pale(meshes):
    """Makes the skin a light gray, its shading kept, for a tint to color."""
    for material in {slot.material for o in meshes for slot in o.material_slots if "Regular" in slot.material.name}:
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image and "BaseColor" in node.image.name:
                pixels = np.empty(len(node.image.pixels), dtype=np.float32)
                node.image.pixels.foreach_get(pixels)
                pixels = pixels.reshape(-1, node.image.channels)
                gray = pixels[:, :3].mean(1, keepdims=True)
                pixels[:, :3] = (pixels[:, :3] * .15 + gray * .85) * (.72 / np.median(gray))
                node.image.pixels.foreach_set(np.clip(pixels, 0, 1).ravel())
                node.image.update()


def pixels_of(material, kind, size, wide=1.0):
    """Returns a material's texture of a kind (a part of its file's name) at size x size, `wide` of its widths across, or None."""
    for node in material.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image and kind in node.image.name:
            w, h = node.image.size
            pixels = np.empty(len(node.image.pixels), dtype=np.float32)
            node.image.pixels.foreach_get(pixels)
            pixels = pixels.reshape(h, w, node.image.channels)[:, :, :3]
            rows = (np.arange(size) + .5) * h / size
            columns = (np.arange(size) + .5) * w * wide / size % w
            return pixels[rows.astype(int)][:, columns.astype(int)]
    return None


def unite(mesh, name, cell):
    """Makes the mesh's materials one: each one's textures in a quarter of one, `cell` pixels wide, and its UVs moved there."""
    places = {"MI_Eyes": (0, 1), "MI_Regular": (1, 0)}
    size = 2 * cell
    color = np.zeros((size, size, 3), dtype=np.float32)
    normal = np.full((size, size, 3), (.5, .5, 1), dtype=np.float32)
    mask = np.zeros((size, size), dtype=np.float32)
    surface = np.full((size, size, 3), (1, .6, 0), dtype=np.float32)
    layer, at_index = mesh.uv_layers[0].data, {}
    for index, material in enumerate(mesh.materials):
        x, y = next((p for n, p in places.items() if material.name.startswith(n)), (0, 0))
        wide = 1.25 if material.name.startswith("MI_Eyes") else 1.0  # the eyes' UVs run past their texture's edge
        at_index[index] = (x, y, wide)
        part = (slice(y * cell, (y + 1) * cell), slice(x * cell, (x + 1) * cell))
        found = pixels_of(material, "BaseColor", cell, wide)
        color[part] = found if found is not None else pixels_of(material, "T_Eye_Brown", cell, wide)
        if material.name.startswith("MI_Regular"):
            mask[part] = 1
        found = pixels_of(material, "Normal", cell, wide)
        if found is not None:
            normal[part] = found
        found, rough = pixels_of(material, "ORM", cell, wide), pixels_of(material, "Roughness", cell, wide)
        if found is not None:
            surface[part] = found
        elif rough is not None:
            surface[part][:, :, 1] = .85  # dead skin, drier than the base character's 0.67
        elif x == 0 and y == 1:
            surface[part][:, :, 1] = .35
    for polygon in mesh.polygons:
        x, y, wide = at_index[polygon.material_index]
        for loop in polygon.loop_indices:
            u, v = layer[loop].uv
            layer[loop].uv = ((u / wide + x) / 2, (v + y) / 2)
        polygon.material_index = 0
    one = bpy.data.materials.new(name)
    one.use_nodes = True
    nodes, links = one.node_tree.nodes, one.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def texture(kind, pixels, alpha=None):
        image = bpy.data.images.new(f"{name}_{kind}", size, size, alpha=alpha is not None)
        image.alpha_mode = "CHANNEL_PACKED"  # the color under a 0 is kept
        image.colorspace_settings.name = "sRGB" if kind == "BaseColor" else "Non-Color"
        image.pixels.foreach_set(np.dstack([pixels, np.ones((size, size), dtype=np.float32) if alpha is None else alpha]).ravel())
        if alpha is None:  # a JPEG, as the file keeps an image's own format
            path = os.path.join(bpy.app.tempdir, f"{name}_{kind}.jpg")
            image.file_format = "JPEG"
            image.save(filepath=path, quality=90)
            space = image.colorspace_settings.name
            bpy.data.images.remove(image)
            image = bpy.data.images.load(path)
            image.name = f"{name}_{kind}"
            image.colorspace_settings.name = space
        else:
            image.pack()
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        return node
    links.new(texture("BaseColor", color, mask).outputs["Color"], shader.inputs["Base Color"])
    bump = nodes.new("ShaderNodeNormalMap")
    links.new(texture("Normal", normal).outputs["Color"], bump.inputs["Color"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(texture("ORM", surface).outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], shader.inputs["Roughness"])
    links.new(split.outputs["Blue"], shader.inputs["Metallic"])
    mesh.materials.clear()
    mesh.materials.append(one)


def trim(own, meshes):
    """Removes the head's crown and back, which would show through a hood."""
    def world(o, v):
        return own.matrix_world @ o.matrix_local @ v.co
    brow = max(world(o, v).z for o in meshes if o.name.startswith("Eyebrows") for v in o.data.vertices)
    neck = at(own, "Head").translation
    face = next(o for o in meshes if "Regular" in o.name)
    bm = bmesh.new()
    bm.from_mesh(face.data)
    hidden = [v for v in bm.verts if world(face, v).z > brow + .012 or (world(face, v).y > neck.y + .01 and world(face, v).z > neck.z)]
    bmesh.ops.delete(bm, geom=hidden, context="VERTS")
    bm.to_mesh(face.data)
    bm.free()


def arm_with_sword(own, grip):
    """Puts the suite's sword in the right hand: its length along the grip, its edge toward the knuckles."""
    _, objects, actions = load(SWORD)
    sword = next(o for o in objects if o.type == "MESH" and o.name.startswith("Sword"))
    points, hand = np.array([sword.matrix_world @ v.co for v in sword.data.vertices]), sword.matrix_world.translation.copy()
    middle = points.mean(0)
    axes = np.linalg.svd(points - middle)[2]
    along, edge = Vector(axes[0]), Vector(axes[1])
    reach = points @ np.array(along)
    if reach.max() - hand.dot(along) < hand.dot(along) - reach.min():
        along = -along
    origin = Vector(middle) + along * (hand - Vector(middle)).dot(along)
    theirs = Matrix((along, edge, along.cross(edge))).transposed()
    place, blade, knuckles = grip
    blade = blade.normalized()
    knuckles = (knuckles - blade * knuckles.dot(blade)).normalized()
    ours = Matrix((blade, knuckles, blade.cross(knuckles))).transposed()
    mesh = sword.data.copy()
    clean(mesh)
    mesh.transform(sword.matrix_world)
    mesh.transform((ours @ theirs.inverted()).to_4x4() @ Matrix.Translation(-origin))
    mesh.transform(own.data.bones["hand_r"].matrix_local @ Matrix.Translation(place))
    drop(objects, actions)
    o = bpy.data.objects.new("Sword", mesh)
    bpy.context.scene.collection.objects.link(o)
    o.parent = own
    o.vertex_groups.new(name="hand_r").add(range(len(mesh.vertices)), 1, "REPLACE")
    o.modifiers.new("Armature", "ARMATURE").object = own
    return o


def select(objects):
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)


def triangles(meshes):
    return sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons)


def reduce(meshes, count):
    share = count / triangles(meshes)
    for o in meshes:
        if share < 1:
            m = o.modifiers.new("Reduce", "DECIMATE")
            m.ratio = share
            m.use_collapse_triangulate = True
            with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
                bpy.ops.object.modifier_move_to_index(modifier=m.name, index=0)
                bpy.ops.object.modifier_apply(modifier=m.name)


def join(meshes, name):
    select(meshes)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    meshes[0].name = name
    return meshes[0]


def write(path, objects, **options):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    select(objects)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, **options)
    print("WROTE", os.path.relpath(path, OUT), os.path.getsize(path) // 1024, "KB")


def rested(own):
    use(own, None)
    for p in own.pose.bones:
        p.rotation_mode = "QUATERNION"
        p.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


if __name__ == "__main__":  # tools/build_horde.py uses the functions above
    for body, parts in BODIES.items():
        grip = None
        for index, (outfit, hero) in enumerate(parts["outfits"]):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            bpy.context.scene.render.fps = FPS
            own, meshes = dress(body, outfit, parts["head"])
            rested(own)
            if index == 0:
                grips = fit_all(own, CLIPS[body] + ZOMBIE)
                grip = grips.get("Sword_A")
                travel = steps(own)
                source, objects, actions = load(UAL2)
                print("LEGS", body, round(leg(own) / leg(source), 4), "of the library's")
                drop(objects, actions)
                for a in bpy.data.actions:
                    a.name = a.name.replace("fitted ", "")
                write(os.path.join(OUT, body, "Animations.glb"), [own], export_animations=True, export_animation_mode="ACTIONS",
                      export_force_sampling=True, export_optimize_animation_size=True)
                if CLIPS[body]:
                    print("STEPS", json.dumps(travel))
                rested(own)
                for a in list(bpy.data.actions):
                    bpy.data.actions.remove(a)
            if hero:
                trim(own, meshes)
                meshes.append(arm_with_sword(own, grip))
            else:
                kept = [o for o in meshes if not o.name.startswith("Eyebrows")]
                drop([o for o in meshes if o not in kept])
                meshes = kept
                reduce(meshes, MONSTER)
                pale(meshes)
            size = 1024 if hero else 512
            for image in bpy.data.images:
                if max(image.size) > size:
                    image.scale(size, size)
            count = triangles(meshes)
            mesh = join(meshes, f"{body.capitalize()}_{outfit}")
            if not hero:
                unite(mesh.data, f"M_{body.capitalize()}_{outfit}", 512)
            print("OUTFIT", body, outfit, count, "triangles,", [m.name for m in mesh.data.materials])
            write(os.path.join(OUT, body, outfit + ".glb"), [own, mesh], export_animations=False, export_image_format="JPEG" if hero else "AUTO", export_jpeg_quality=90)
