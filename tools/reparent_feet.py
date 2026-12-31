#!/usr/bin/env python3
"""Moves a rig's feet from its root to its shins in glTF binaries (.glb), so a blend of clips keeps each foot on its leg.

    python3 tools/reparent_feet.py <pack>/Animations.glb <pack>/*/*.glb <pack>/*.glb
    python3 tools/reparent_feet.py --check FILE...

Quaternius's characters are rigged for IK in Blender: Foot.L and Foot.R are children of Root, beside the legs, and the feet's
vertices are skinned to them. A clip places each foot at its shin's end, but a blend mixes the legs' rotations and the feet's
places apart, so in a blend of two runs a foot drifts off its leg (39 cm in an even blend of Run_Back and Run_Right). Here each
foot becomes a child of its LowerLeg, its rest transform and every clip's keys of it made relative to the shin, so the
foot's place in the world is the same at every key and at rest. Skins don't change: their inverse bind matrices are in the
model's space, and their joints keep their order.

In each clip the foot's translation, rotation and scale are written at every time any of the clip's channels has a key
(linear), the shin's pose there worked out from the channels from Root down. Data no longer referenced is dropped and the
binary chunk repacked.

--check reports, for each file, whether its feet are already children of the shins, and exits with 1 for one that isn't.
A contributor's tool: the suite's engines read the files it writes, not the tool. Python's standard library alone, as it
edits a .glb's chunks directly.
"""
import argparse
import sys

from glb import chain, Glb, parents, posed, relative, rest, under

FEET = {"Foot.L": "LowerLeg.L", "Foot.R": "LowerLeg.R"}
ROOT = "Root"


def reparent(path):
    glb = Glb(path)
    document = glb.json
    names = [node.get("name") for node in document["nodes"]]
    if ROOT not in names:
        sys.exit(f"{path} doesn't have a {ROOT}")
    root = names.index(ROOT)
    up = parents(document)
    moved = 0
    for foot_name, shin_name in FEET.items():
        foot, shin = names.index(foot_name), names.index(shin_name)
        if up.get(foot) == shin:
            continue
        if up.get(foot) != root:
            sys.exit(f"{path}: {foot_name} is under neither {ROOT} nor {shin_name}")
        shin_chain = chain(document, root, shin)
        # The clips first, while the foot is still under the root: its keys relative to the shin.
        for animation in document.get("animations", []):
            times = sorted({t[0] for s in animation["samplers"] for t in glb.read(s["input"])})
            keys = []
            for time in times:
                keys.append(relative(under(glb, animation, shin_chain, time), posed(glb, animation, foot, time)))
            animation["channels"] = [c for c in animation["channels"] if c["target"].get("node") != foot]
            time_accessor = glb.add([(t,) for t in times], "SCALAR", bounds=True)
            for slot, (target, kind) in enumerate((("translation", "VEC3"), ("rotation", "VEC4"), ("scale", "VEC3"))):
                output = glb.add([key[slot] for key in keys], kind)
                animation["samplers"].append({"input": time_accessor, "output": output, "interpolation": "LINEAR"})
                animation["channels"].append({"sampler": len(animation["samplers"]) - 1, "target": {"node": foot, "path": target}})
            # Samplers nothing refers to any longer are dropped.
            used = sorted({c["sampler"] for c in animation["channels"]})
            renumber = {old: new for new, old in enumerate(used)}
            animation["samplers"] = [animation["samplers"][i] for i in used]
            for channel in animation["channels"]:
                channel["sampler"] = renumber[channel["sampler"]]
        # The rest transform, relative to the shin's at rest.
        t, r, s = relative(under(glb, None, shin_chain, 0), rest(document["nodes"][foot]))
        node = document["nodes"][foot]
        node["translation"], node["rotation"], node["scale"] = list(t), list(r), list(s)
        document["nodes"][root]["children"].remove(foot)
        document["nodes"][shin].setdefault("children", []).append(foot)
        moved += 1
    if moved:
        glb.repack()
        glb.write(path)
    return moved


def main():
    parser = argparse.ArgumentParser(description="Moves a rig's feet from its root to its shins in .glb files.")
    parser.add_argument("files", nargs="+")
    parser.add_argument("--check", action="store_true", help="reports whether each file's feet are under the shins")
    options = parser.parse_args()
    unmoved = 0
    for path in options.files:
        if options.check:
            glb = Glb(path)
            names = [node.get("name") for node in glb.json["nodes"]]
            up = parents(glb.json)
            done = all(up.get(names.index(f)) == names.index(s) for f, s in FEET.items())
            unmoved += not done
            print(f"{path}: {'feet under the shins' if done else 'feet under ' + ROOT}")
        else:
            print(f"{path}: {reparent(path)} foot moved")
    if unmoved:
        sys.exit(1)


if __name__ == "__main__":
    main()
