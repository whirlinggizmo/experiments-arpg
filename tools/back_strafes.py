#!/usr/bin/env python3
"""Adds backward strafes to a glTF binary (.glb) of Quaternius's clips: Run_Left_Back and Run_Right_Back.

    python3 tools/back_strafes.py assets/characters/Animations.glb
    python3 tools/back_strafes.py assets/characters/Animations.glb --check

The pack's strafes are forward runs with the hips turned: Run_Left's hips face the character's left, and its legs run ahead
of them. Blended with Run, the turns and the strides agree, but blended with Run_Back the legs' forward and backward swings
cancel (a stride of 0.46 m in an even blend, where each clip's is 1 m), so a backward diagonal shuffles.

A backward strafe runs backward with the hips turned the other way: Run_Left_Back travels to the character's left with its
hips facing its right. Each is made of channels already in the file: Run_Back's for the legs (UpperLeg, LowerLeg, Foot,
and the IK targets PT) and for Body's translation (the stride's bob), and the opposite strafe's for every other channel:
Body's rotation (the 90 degree turn), and the hips and upper body over it. The two clips' keys are at the same times, so the
new clip's samplers share their data, and the file grows by its JSON alone. A clip already there is replaced.

Run after tools/loop_clips.py and tools/align_clips.py, as they leave Run_Back and the strafes in step, and after
tools/reparent_feet.py: a foot under Root, as the pack rigs it, wouldn't turn with the hips, so the feet are required under
the shins. --check reports whether both clips are there and match their sources, and exits with 1
unless they do. A contributor's tool: the suite's engines read the file it writes, not the tool. Python's standard library
alone, as it edits a .glb's chunks directly.
"""
import argparse
import sys

from reparent_feet import Glb

PREFIX = "CharacterArmature|"
LEGS = ("UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R", "Foot.L", "Foot.R", "PT.L", "PT.R")
# Body's translation is the stride's bob, Run_Back's; its rotation is the strafe's turn.
BOB = ("Body", "translation")
# Each backward strafe: its name, and the clip whose turned hips and upper body it carries.
STRAFES = (("Run_Left_Back", "Run_Right"), ("Run_Right_Back", "Run_Left"))
BACK = "Run_Back"


def find(document, name):
    for animation in document.get("animations", []):
        if animation["name"] in (name, PREFIX + name):
            return animation
    return None


def times(glb, animation):
    """Returns the clip's distinct key time lists."""
    return {tuple(t[0] for t in glb.read(s["input"])) for s in animation["samplers"]}


def channels(glb, animation):
    """Returns the clip's channels by target, as their key times, values, and interpolation, so a clip whose data was
    rewritten since (as tools/reparent_feet.py rewrites the feet's) still matches its sources."""
    out = {}
    for channel in animation["channels"]:
        sampler = animation["samplers"][channel["sampler"]]
        target = (channel["target"].get("node"), channel["target"]["path"])
        out[target] = ([round(t[0], 5) for t in glb.read(sampler["input"])],
                       [tuple(round(c, 5) for c in v) for v in glb.read(sampler["output"])], sampler.get("interpolation", "LINEAR"))
    return out


def compose(glb, name, upper_name):
    """Returns the backward strafe `name`, Run_Back's legs under `upper_name`'s hips, as an animation's JSON."""
    document = glb.json
    names = [node.get("name") for node in document["nodes"]]
    up = {child: i for i, node in enumerate(document["nodes"]) for child in node.get("children", [])}
    for foot, shin in (("Foot.L", "LowerLeg.L"), ("Foot.R", "LowerLeg.R")):
        if foot in names and up.get(names.index(foot)) != names.index(shin):
            sys.exit(f"{foot} isn't under {shin}: run tools/reparent_feet.py first")
    legs = {names.index(n) for n in LEGS if n in names}
    bob = (names.index(BOB[0]), BOB[1]) if BOB[0] in names else None
    back, upper = find(document, BACK), find(document, upper_name)
    if back is None or upper is None:
        sys.exit(f"{BACK} and {upper_name} are both required")
    longest = lambda a: max(times(glb, a), key=len)
    if longest(back) != longest(upper):
        sys.exit(f"{BACK}'s and {upper_name}'s keys aren't at the same times")
    animation = {"name": PREFIX + name, "channels": [], "samplers": []}
    from_back = lambda node, path: node in legs or (node, path) == bob
    for source, take in ((back, from_back), (upper, lambda node, path: not from_back(node, path))):
        for channel in source["channels"]:
            if not take(channel["target"].get("node"), channel["target"]["path"]):
                continue
            animation["samplers"].append(dict(source["samplers"][channel["sampler"]]))
            animation["channels"].append({"sampler": len(animation["samplers"]) - 1, "target": dict(channel["target"])})
    return animation


def main():
    parser = argparse.ArgumentParser(description="Adds Run_Left_Back and Run_Right_Back to a .glb of Quaternius's clips.")
    parser.add_argument("file")
    parser.add_argument("--check", action="store_true", help="reports whether the clips are there and match their sources")
    options = parser.parse_args()
    glb = Glb(options.file)
    document = glb.json
    missing = False
    for name, upper in STRAFES:
        made = compose(glb, name, upper)
        there = find(document, name)
        if options.check:
            same = there is not None and channels(glb, there) == channels(glb, made)
            missing = missing or not same
            print(f"{name}: {'there, as composed' if same else 'missing or different'}")
            continue
        if there is not None:
            document["animations"][document["animations"].index(there)] = made
        else:
            document["animations"].append(made)
        print(f"{name}: {BACK}'s legs under {upper}'s hips, {len(made['channels'])} channels")
    if not options.check:
        glb.repack()
        glb.write(options.file)
        print(f"wrote {options.file}")
    if missing:
        sys.exit(1)


if __name__ == "__main__":
    main()
