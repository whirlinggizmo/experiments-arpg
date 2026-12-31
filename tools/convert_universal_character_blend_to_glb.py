"""Converts a folder of Universal characters' clips to .glb, from the .blend files they are changed in by hand:

    blender -b --factory-startup --python tools/convert_universal_character_blend_to_glb.py -- <body folder> [--check] [--to <file>]

It writes <body folder>/Animations.glb from animations.blend, as tools/convert_universal_character_glb_to_blend.py lays the folder out: every action
on the skeleton, without a mesh, as tools/build_universal_characters.py writes it. The outfits' .glb files aren't written.

--to names another file to write. --check writes a temporary file instead and compares it with the folder's Animations.glb:
the nodes, the clips' names, and every key, and exits with 1 where they differ by more than TOLERANCE. A contributor's
tool, run in Blender.
"""
import json
import os
import struct
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_argument("folder", metavar="FOLDER", help="the body's folder")
parser.add_argument("--check", action="store_true", help="compare with Animations.glb instead of writing it")
parser.add_argument("--to", metavar="FILE", help="another file to write")
args = parser.parse()

import bpy  # noqa: E402
import numpy as np  # noqa: E402

TOLERANCE = 1e-4
folder = os.path.abspath(args.folder)
BLEND = os.path.join(folder, "animations.blend")
CLIPS = os.path.join(folder, "Animations.glb")


def export(path):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    own = next(o for o in bpy.data.objects if o.type == "ARMATURE" and o.override_library)
    # At rest, so no clip's pose is taken for the skeleton's.
    own.animation_data.action = None
    for p in own.pose.bones:
        p.matrix_basis.identity()
    for o in bpy.context.view_layer.objects:
        o.select_set(o is own)
    bpy.context.view_layer.objects.active = own
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_force_sampling=True, export_optimize_animation_size=True)
    print("WROTE", path, os.path.getsize(path) // 1024, "KB,", len(bpy.data.actions), "actions")


def read(path):
    """Returns a .glb's nodes' names and rest transforms, and each clip's channels: (node, path) -> (times, values)."""
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc, binary = json.loads(data[20:20 + size]), data[28 + size:]
    counts = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}

    def values(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(binary, dtype="<f4", count=a["count"] * counts[a["type"]], offset=start).reshape(a["count"], counts[a["type"]])

    nodes = {n["name"]: [n.get(k) for k in ("translation", "rotation", "scale")] for n in doc["nodes"]}
    clips = {}
    for animation in doc.get("animations", []):
        channels = {}
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            channels[(doc["nodes"][channel["target"]["node"]]["name"], channel["target"]["path"])] = (values(sampler["input"]), values(sampler["output"]))
        clips[animation["name"]] = channels
    return [n["name"] for n in doc["nodes"]], nodes, clips


def compare(ours, theirs):
    """Prints how a written file differs from another; returns whether it does by more than TOLERANCE."""
    names, nodes, clips = read(ours)
    names2, nodes2, clips2 = read(theirs)
    wrong = False
    if names != names2:
        wrong = True
        print("DIFFERS the nodes:", sorted(set(names) ^ set(names2))[:8] or "their order")
    worst = 0.0
    for name in set(names) & set(names2):
        for a, b in zip(nodes[name], nodes2[name]):
            if a is not None and b is not None:
                worst = max(worst, float(np.abs(np.array(a) - np.array(b)).max()))
    print("REST differs by", round(worst, 7), "at most")
    wrong = wrong or worst > TOLERANCE
    if set(clips) != set(clips2):
        wrong = True
        print("DIFFERS the clips:", sorted(set(clips) ^ set(clips2)))
    for clip in sorted(set(clips) & set(clips2)):
        a, b = clips[clip], clips2[clip]
        if set(a) != set(b):
            wrong = True
            print("DIFFERS", clip, "its channels:", sorted(set(a) ^ set(b))[:6])
        worst, where = 0.0, None
        for key in set(a) & set(b):
            (ta, va), (tb, vb) = a[key], b[key]
            if ta.shape != tb.shape:
                wrong = True
                print("DIFFERS", clip, key, "has", len(ta), "keys for", len(tb))
                continue
            # A rotation and its negative are the same turn.
            gap = np.minimum(np.abs(va - vb).max(), np.abs(va + vb).max()) if key[1] == "rotation" else np.abs(va - vb).max()
            gap = max(float(gap), float(np.abs(ta - tb).max()))
            if gap > worst:
                worst, where = gap, key
        if worst > TOLERANCE:
            wrong = True
            print("DIFFERS", clip, "by", round(worst, 6), "at", where)
    print("COMPARED", len(clips), "clips with", os.path.basename(theirs) + ":", "they differ" if wrong else "the same")
    return wrong


if args.check:
    with tempfile.TemporaryDirectory() as temporary:
        written = os.path.join(temporary, "Animations.glb")
        export(written)
        if compare(written, CLIPS):
            sys.exit(1)
else:
    export(args.to or CLIPS)
