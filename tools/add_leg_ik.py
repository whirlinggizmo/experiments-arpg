"""Gives a character's shared armature leg IK for animating by hand:

    blender -b --factory-startup <folder>/<name>.blend --python tools/add_leg_ik.py

Per leg: a control bone IK_Foot.<side> under Root, at the ankle as the foot rests; a two-bone IK on LowerLeg.<side> reaching
for it, its pole PT.<side> (the pack's pole target), the pole angle the one that bends the knee toward it; and a Copy
Rotation on Foot.<side> from the control. The armature's custom property leg_ik (a boolean, overridable) switches every one
of them, off by default: the clips, keyed on the thighs and shins, play as they are; on, the controls lead the legs. A contributor's tool, run in Blender.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
args = parser.parse()

import bpy  # noqa: E402
from mathutils import Vector

armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
bpy.context.view_layer.objects.active = armature
bpy.ops.object.mode_set(mode="EDIT")
bones = armature.data.edit_bones
for side in "LR":
    foot = bones[f"Foot.{side}"]
    control = bones.get(f"IK_Foot.{side}") or bones.new(f"IK_Foot.{side}")
    control.head, control.tail, control.roll = foot.head.copy(), foot.tail.copy(), foot.roll
    control.parent = bones["Root"]
    control.use_connect = False
    control.use_deform = False
bpy.ops.object.mode_set(mode="POSE")

armature["leg_ik"] = False
armature.id_properties_ui("leg_ik").update(description="The IK controls (IK_Foot.L, IK_Foot.R) lead the legs")
armature.property_overridable_library_set('["leg_ik"]', True)


def drive(constraint):
    curve = constraint.driver_add("influence")
    driver = curve.driver
    driver.type = "AVERAGE"
    variable = driver.variables[0] if driver.variables else driver.variables.new()
    variable.name = "leg_ik"
    variable.targets[0].id = armature
    variable.targets[0].data_path = '["leg_ik"]'


pose = armature.pose.bones
for side in "LR":
    shin, foot = pose[f"LowerLeg.{side}"], pose[f"Foot.{side}"]
    for bone in (shin, foot):
        for constraint in [c for c in bone.constraints if c.name.startswith("Leg IK")]:
            bone.constraints.remove(constraint)
    ik = shin.constraints.new("IK")
    ik.name = "Leg IK"
    ik.target, ik.subtarget = armature, f"IK_Foot.{side}"
    ik.pole_target, ik.pole_subtarget = armature, f"PT.{side}"
    ik.chain_count = 2
    turn = foot.constraints.new("COPY_ROTATION")
    turn.name = "Leg IK foot"
    turn.target, turn.subtarget = armature, f"IK_Foot.{side}"
    # The pole angle: with the control raised (the leg bent), the one that points the knee most straight at the pole
    # target, searched coarse then fine. At rest the leg is nearly straight, and any angle would leave the knee in place.
    ik.influence = 1.0
    control = pose[f"IK_Foot.{side}"]
    control.location = (0.0, 0.0, 0.0)
    lifted = control.matrix.copy()
    lifted.translation = lifted.translation + (armature.matrix_world.inverted().to_3x3() @ Vector((0.0, 0.0, 0.25)))
    control.matrix = lifted
    bpy.context.view_layer.update()

    def aim(angle):
        ik.pole_angle = angle
        bpy.context.view_layer.update()
        hip = armature.matrix_world @ pose[f"UpperLeg.{side}"].head
        ankle = armature.matrix_world @ shin.tail
        knee = armature.matrix_world @ shin.head
        pole = armature.matrix_world @ pose[f"PT.{side}"].head
        middle = (hip + ankle) / 2
        return (knee - middle).normalized().dot((pole - middle).normalized())

    best = max((math.radians(a) for a in range(-180, 180, 5)), key=aim)
    best = max((best + math.radians(d / 10) for d in range(-50, 51)), key=aim)
    print("POLE", side, round(math.degrees(best), 1), "knee toward its pole target:", round(aim(best), 3))
    ik.pole_angle = best
    control.location = (0.0, 0.0, 0.0)
    control.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
    for constraint in (ik, turn):
        drive(constraint)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.wm.save_mainfile(relative_remap=True, compress=True)
print("SAVED", bpy.data.filepath)
