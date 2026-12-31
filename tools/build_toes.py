"""Gives a character toes, in its folder of .blend files (female/, male/):

    blender -b --factory-startup --python tools/build_toes.py -- <folder> rig|weights <Outfit>|keys

rig      adds Toe.L and Toe.R to the shared armature (female/female.blend), children of the feet: from the ball of the foot (BALL of the shoe's
         length from the heel, LIFT above the sole) to the shoe's tip, their roll with the up, so a turn about a toe's X
         bends it up or down
weights  splits an outfit's shoes in <Outfit>/<Outfit>_Feet.blend: a vertex past the ball moves from the foot's group to
         the toe's, eased over BLEND either way of it
keys     keys the toes in every action of animations.blend: where the ball is near the ground and the toe would point down
         into it, the toe bends up to lie level (as a foot rolls off its ball); off the ground it eases straight.
         Only the eight runs roll: the pack's other clips keep their feet as they are, the toes straight

Run in that order, weights once for each outfit. A contributor's tool, run in Blender.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("folder", metavar="FOLDER", help="the character's folder of .blend files")
parser.add_argument("step", choices=("rig", "weights", "keys"))
parser.add_argument("outfit", metavar="OUTFIT", nargs="?", help="the outfit whose shoes are split, for weights alone")
args = parser.parse()

import bpy  # noqa: E402
from mathutils import Quaternion, Vector

folder, what = args.folder, args.step
if (what == "weights") != bool(args.outfit):
    parser.error("weights requires an outfit, and the other steps don't accept one")
BALL, LIFT, BLEND = 0.7, 0.015, 0.02
# The ball's height above the ground where the toe still bends fully, and over which it eases straight.
NEAR, EASE = 0.01, 0.04
# The clips whose feet roll off their balls: the runs tools/gen_run_clips.py makes.
ROLLED = tuple("Run_" + d for d in ("Forward", "ForwardRight", "Right", "BackwardRight", "Backward", "BackwardLeft",
                                   "Left", "ForwardLeft"))


def shoe(feet_path):
    """Returns, for each side, the shoe's heel and tip along y (the character faces -y), its sole's height, and its x."""
    bpy.ops.wm.open_mainfile(filepath=feet_path)
    out = {}
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        for side in "LR":
            group = o.vertex_groups.get(f"Foot.{side}")
            if group is None:
                continue
            points = [o.matrix_world @ v.co for v in o.data.vertices
                      if any(e.group == group.index and e.weight > 0.5 for e in v.groups)]
            if points:
                out[side] = (max(p.y for p in points), min(p.y for p in points), min(p.z for p in points),
                             sum(p.x for p in points) / len(points))
    return out


def save():
    bpy.ops.wm.save_mainfile(relative_remap=True, compress=True)
    print("SAVED", bpy.data.filepath)


if what == "rig":
    import glob
    measures = shoe(sorted(glob.glob(os.path.join(folder, "Casual*", "Casual_Feet.blend")))[0])
    bpy.ops.wm.open_mainfile(filepath=os.path.join(folder, os.path.basename(os.path.normpath(folder)) + ".blend"))
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    bones = armature.data.edit_bones
    for side in "LR":
        heel, tip, sole, x = measures[side]
        ball = heel + (tip - heel) * BALL
        name = f"Toe.{side}"
        toe = bones.get(name) or bones.new(name)
        inverse = armature.matrix_world.inverted()
        toe.head = inverse @ Vector((bones[f"Foot.{side}"].head.x, ball, sole + LIFT))
        toe.tail = inverse @ Vector((bones[f"Foot.{side}"].head.x, tip, sole + LIFT))
        toe.parent = bones[f"Foot.{side}"]
        toe.use_connect = False
        toe.use_deform = True
        toe.align_roll(armature.matrix_world.inverted().to_3x3() @ Vector((0.0, 0.0, 1.0)))
        print("TOE", name, "head", tuple(round(c, 3) for c in toe.head), "tail", tuple(round(c, 3) for c in toe.tail))
    bpy.ops.object.mode_set(mode="OBJECT")
    save()

elif what == "weights":
    # Every piece of the outfit with vertices on a foot: a vertex ahead of its toe bone's head (the ball, where the toe
    # bends) moves from the foot's group to the toe's, eased over BLEND either way. A piece already split isn't again.
    import glob
    outfit = args.outfit
    for path in sorted(glob.glob(os.path.join(folder, outfit, "*.blend"))):
        bpy.ops.wm.open_mainfile(filepath=path)
        armature = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
        if armature is None or "Toe.L" not in armature.data.bones:
            print("NO TOES in the armature", path)
            continue
        changed = False
        for o in bpy.data.objects:
            if o.type != "MESH":
                continue
            moved = 0
            for side in "LR":
                foot = o.vertex_groups.get(f"Foot.{side}")
                if foot is None:
                    continue
                if o.vertex_groups.get(f"Toe.{side}") is not None:
                    print("ALREADY", o.name, side)
                    continue
                ball = (armature.matrix_world @ armature.data.bones[f"Toe.{side}"].head_local).y
                toe = o.vertex_groups.new(name=f"Toe.{side}")
                for v in o.data.vertices:
                    weight = next((e.weight for e in v.groups if e.group == foot.index), 0.0)
                    if weight <= 0:
                        continue
                    world = o.matrix_world @ v.co
                    # 0 behind the ball's blend, 1 ahead of it (ahead is -y), smooth between.
                    t = min(1.0, max(0.0, (ball + BLEND - world.y) / (2 * BLEND)))
                    share = t * t * (3 - 2 * t)
                    if share > 0:
                        foot.add([v.index], weight * (1 - share), "REPLACE")
                        toe.add([v.index], weight * share, "REPLACE")
                        moved += 1
                changed = True
            if moved:
                print("WEIGHTS", outfit, o.name, moved, "vertices share a toe")
        if changed:
            save()

elif what == "keys":
    bpy.ops.wm.open_mainfile(filepath=os.path.join(folder, "animations.blend"))
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.override_library)
    scene = bpy.context.scene
    sides = [(armature.pose.bones[f"Foot.{s}"], armature.pose.bones[f"Toe.{s}"]) for s in "LR"]
    for foot, toe in sides:
        foot.rotation_mode = toe.rotation_mode = "QUATERNION"
    # The toes' line lies LIFT above the sole at rest: the height a toe's head and tip have on the ground.
    on_ground = min((armature.matrix_world @ armature.data.bones[t.name].head_local).z for _, t in sides)
    world = armature.matrix_world

    def ball_after(foot, toe, angle, axis):
        """Returns the ball's height once the foot is turned by angle about axis (world) through the ankle."""
        ankle = world @ foot.head
        return (ankle + Quaternion(axis, angle) @ (world @ toe.head - ankle)).z

    for action in bpy.data.actions:
        armature.animation_data.action = action
        if hasattr(armature.animation_data, "action_slot") and action.slots:
            armature.animation_data.action_slot = action.slots[0]
        # Any toe keys from before are dropped: the foot's own keys are the source.
        for curve in [c for c in action.fcurves if "Toe." in c.data_path] if hasattr(action, "fcurves") else []:
            action.fcurves.remove(curve)
        start, end = (int(round(f)) for f in action.frame_range)
        frames = list(range(start, end + 1))
        rolled = action.name.split("|")[-1] in ROLLED
        # First pass: each frame's contact (how much the tip is on the ground, the foot rolling off it) and the foot's
        # tip angle that brings the ball down by as much; then both smoothed over the cycle (1:2:1, twice), its ends one.
        plan = {foot.name: {"contact": [], "angle": []} for foot, _ in sides}
        for frame in frames:
            scene.frame_set(frame)
            for foot, toe in sides:
                toe.rotation_quaternion = Quaternion()
            bpy.context.view_layer.update()
            for foot, toe in sides:
                head, tip = world @ toe.head, world @ toe.tail
                contact = min(1.0, max(0.0, 1 - (tip.z - on_ground - NEAR) / EASE))
                # Only a foot rolling off its toes, the tip below the ball: not a heel strike's or a toe landing's.
                contact *= min(1.0, max(0.0, (head.z - tip.z) / 0.01))
                if not rolled:
                    contact = 0.0
                angle = 0.0
                if head.z - on_ground > 1e-4 and contact > 0:
                    axis = (world.to_3x3() @ foot.matrix.to_3x3() @ Vector((1.0, 0.0, 0.0))).normalized()
                    sign = 1.0 if ball_after(foot, toe, 0.01, axis) < head.z else -1.0
                    lo, hi = 0.0, math.radians(30)
                    for _ in range(30):
                        mid = (lo + hi) / 2
                        if ball_after(foot, toe, sign * mid, axis) > on_ground:
                            lo = mid
                        else:
                            hi = mid
                    angle = sign * lo
                plan[foot.name]["contact"].append(contact)
                plan[foot.name]["angle"].append(angle)
        period = len(frames) - 1
        for values in [v for p in plan.values() for v in p.values()]:
            cycle = values[:period]
            for _ in range(2):
                cycle = [(cycle[k - 1] + 2 * cycle[k] + cycle[(k + 1) % period]) / 4 for k in range(period)]
            values[:] = cycle + cycle[:1]
        # Second pass: the foot tipped by its smoothed share, then the toe bent up to lie level by its smoothed contact.
        tipped = bent = 0.0
        for i, frame in enumerate(frames):
            scene.frame_set(frame)
            for foot, toe in sides:
                toe.rotation_quaternion = Quaternion()
            bpy.context.view_layer.update()
            for foot, toe in sides:
                contact, angle = plan[foot.name]["contact"][i], plan[foot.name]["angle"][i]
                if abs(angle) > 1e-5:
                    axis = (world.to_3x3() @ foot.matrix.to_3x3() @ Vector((1.0, 0.0, 0.0))).normalized()
                    matrix = foot.matrix.copy()
                    rotation = (world.to_3x3().inverted() @ Quaternion(axis, angle).to_matrix() @ world.to_3x3()
                                @ matrix.to_3x3()).to_4x4()
                    rotation.translation = matrix.translation
                    foot.matrix = rotation
                    bpy.context.view_layer.update()
                    foot.keyframe_insert("rotation_quaternion", frame=frame)
                    tipped = max(tipped, math.degrees(abs(angle)))
                head, tip = world @ toe.head, world @ toe.tail
                down = max(0.0, head.z - tip.z)
                bend = math.asin(min(1.0, down / (tip - head).length)) * min(1.0, contact)
                # About the toe's X (its roll is with the up), a positive turn lifts its tip.
                toe.rotation_quaternion = Quaternion((1.0, 0.0, 0.0), bend)
                toe.keyframe_insert("rotation_quaternion", frame=frame)
                bent = max(bent, math.degrees(bend))
        print("KEYS", action.name, start, end, f"foot tipped up to {tipped:.0f}, toe bent up to {bent:.0f}")
    armature.animation_data.action = next(a for a in bpy.data.actions if a.name.endswith("Run_Forward"))
    if hasattr(armature.animation_data, "action_slot") and armature.animation_data.action.slots:
        armature.animation_data.action_slot = armature.animation_data.action.slots[0]
    save()
