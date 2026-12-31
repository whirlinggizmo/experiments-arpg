"""Evens the trunk's lean in a character's eight runs, in its folder's animations.blend (female/, male/):

    blender -b --factory-startup --python tools/straighten_trunk.py -- <folder> [--check]

The runs lean the trunk (Abdomen to Neck) relative to the hips: the women's 16 to 18 degrees ahead on the forward runs and 26 back
on the backward ones. An orientation warp turns the hips up to 105 degrees from the chest, so the lean becomes a sideways
bend in the lower spine, and the upper spine bends back the other way to face the aim.

A run whose mean lean is over LEAN is tilted toward the vertical by one angle, so its mean lean is LEAN and its motion from key to
key is kept. The tilt is about Abdomen, so the hips and the legs don't move, and Neck keeps its rotation in the armature's
space, so the head doesn't nod. A run within LEAN is left as it is, so the tool may be run again.

--check reports each run's mean lean without saving, and exits with 1 unless every one is within LEAN. The pass is the 360run
testbed's straighten_trunk. A contributor's tool, run in Blender; tools/convert_character_blend_to_glb.py writes the .glb files after it.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("folder", metavar="FOLDER", help="the character's folder of .blend files")
parser.add_argument("--check", action="store_true", help="report each run's mean lean without saving")
args = parser.parse()

import bpy  # noqa: E402
from mathutils import Matrix, Quaternion, Vector

LEAN, TOLERANCE = 10.0, 0.05
RUNS = tuple("Run_" + d for d in ("Forward", "ForwardRight", "Right", "BackwardRight", "Backward", "BackwardLeft",
                                 "Left", "ForwardLeft"))
UP = Vector((0.0, 0.0, 1.0))

folder, check = args.folder, args.check

bpy.ops.wm.open_mainfile(filepath=os.path.join(folder, "animations.blend"))
scene = bpy.context.scene
armature = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.override_library)
base, neck = armature.pose.bones["Abdomen"], armature.pose.bones["Neck"]


def play(action):
    armature.animation_data.action = action
    if action.slots:
        armature.animation_data.action_slot = action.slots[0]


def trunk(frames):
    """Returns the trunk's mean direction over the frames."""
    total = Vector()
    for frame in frames:
        scene.frame_set(frame)
        total += (neck.head - base.head).normalized()
    return total.normalized()


kept = armature.animation_data.action
over = changed = 0
for name in RUNS:
    action = next(a for a in bpy.data.actions if a.name.split("|")[-1] == name)
    play(action)
    start, end = (round(f) for f in action.frame_range)
    frames = range(start, end + 1)
    mean = trunk(frames)
    lean = math.degrees(mean.angle(UP))
    if check or lean <= LEAN + TOLERANCE:
        over += lean > LEAN + TOLERANCE
        print(f"LEAN {name}: {lean:.1f} degrees")
        continue
    tilt = Quaternion(mean.cross(UP).normalized(), math.radians(lean - LEAN)).to_matrix().to_4x4()
    # Every frame's turns are worked out from the clip as it was, then keyed.
    keys = []
    for frame in frames:
        scene.frame_set(frame)
        head = neck.matrix.to_quaternion()
        place = Matrix.Translation(base.head)
        base.matrix = place @ tilt @ place.inverted() @ base.matrix
        bpy.context.view_layer.update()
        neck.matrix = Matrix.LocRotScale(neck.matrix.translation, head, neck.matrix.to_scale())
        bpy.context.view_layer.update()
        turns = [bone.matrix_basis.to_quaternion() for bone in (base, neck)]
        for i, turn in enumerate(turns):
            if keys and keys[-1][1][i].dot(turn) < 0:
                turn.negate()
        keys.append((frame, turns))
    for frame, turns in keys:
        for bone, turn in zip((base, neck), turns):
            bone.rotation_quaternion = turn
            bone.keyframe_insert("rotation_quaternion", frame=frame)
    changed += 1
    print(f"LEAN {name}: {lean:.1f} -> {math.degrees(trunk(frames).angle(UP)):.1f} degrees")

if check:
    sys.exit(1 if over else 0)
if changed:
    play(kept or next(a for a in bpy.data.actions if a.name.endswith("Run_Forward")))
    bpy.ops.wm.save_mainfile(relative_remap=True, compress=True)
    print("SAVED", bpy.data.filepath)
