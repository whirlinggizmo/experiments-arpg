#!/usr/bin/env python3
"""Makes looping clips in glTF binaries (.glb) loop without a hitch: each starts at 0 and ends on its first pose.

    python3 tools/loop_clips.py assets/characters/Animations.glb --clips Idle Run Run_Back Run_Left Run_Right Walk
    python3 tools/loop_clips.py assets/characters/Animations.glb --clips Idle Run Run_Back Run_Left Run_Right Walk --check

An engine plays a clip from 0 to its last key's time, and wraps there. Quaternius's clips are exported from Blender's frame 1,
so their first key is at 1/30 s: each loop holds the first pose for a frame. And a clip whose last key isn't its first pose
(an open loop, as Run is) jumps from its last pose to its first at the wrap, a frame's motion in no time.

Each named clip's key times are moved back so its first key is at 0. An open loop is closed: a key one key's interval after
its last, a copy of its first, is appended to each of its animated channels (those with more than two keys). A clip whose
animated channels already end on their first values (a closed loop, as Run_Back is) keeps its keys. Rotations are compared
up to sign. Data no longer referenced is dropped and the binary chunk repacked.

--check reports each clip without writing anything, and exits with 1 unless every one starts at 0 and is closed.
A contributor's tool: the suite's engines read the files it writes, not the tool. Python's standard library alone, as it
edits a .glb's chunks directly.
"""
import argparse
import sys

from reparent_feet import Glb

TOLERANCE = 1e-4


def same(a, b):
    """Returns whether two key values match, a rotation's up to its sign."""
    if max(abs(x - y) for x, y in zip(a, b)) < TOLERANCE:
        return True
    return len(a) == 4 and max(abs(x + y) for x, y in zip(a, b)) < TOLERANCE


def find(document, name):
    """Returns the animation named `name` or ending in `|name`."""
    for animation in document.get("animations", []):
        if animation["name"] == name or animation["name"].endswith("|" + name):
            return animation
    sys.exit(f"there isn't a clip {name}")


def state(glb, animation):
    """Returns the clip's first key time, its animated key count, whether it is closed, and its key interval."""
    samplers = animation["samplers"]
    inputs = {s["input"]: glb.read(s["input"]) for s in samplers}
    start = min(times[0][0] for times in inputs.values())
    counts = {len(times) for times in inputs.values() if len(times) > 2}
    if len(counts) != 1:
        sys.exit(f"{animation['name']}: its animated channels' key counts {sorted(counts)} differ")
    count = counts.pop()
    times = next(t for t in inputs.values() if len(t) == count)
    interval = times[1][0] - times[0][0]
    closed = all(same(values[0], values[-1]) for values in (glb.read(s["output"]) for s in samplers if len(inputs[s["input"]]) == count))
    return start, count, closed, interval


def loop(glb, animation):
    """Moves the clip's keys to start at 0 and closes it, and returns what was done ("" for nothing)."""
    start, count, closed, interval = state(glb, animation)
    if abs(start) < 1e-6 and closed:
        return ""
    inputs = {}
    for sampler in animation["samplers"]:
        if sampler.get("interpolation", "LINEAR") == "CUBICSPLINE":
            sys.exit(f"{animation['name']}: cubic spline channels aren't moved")
        old = sampler["input"]
        times = [t[0] - start for t in glb.read(old)]
        animated = len(times) == count
        if animated and not closed:
            times.append(times[-1] + interval)
            values = glb.read(sampler["output"])
            kind = glb.json["accessors"][sampler["output"]]["type"]
            sampler["output"] = glb.add(values + [values[0]], kind)
        if old not in inputs:
            inputs[old] = glb.add([(t,) for t in times], "SCALAR", bounds=True)
        sampler["input"] = inputs[old]
    done = [f"moved back {start:.4f} s"] if abs(start) >= 1e-6 else []
    if not closed:
        done.append(f"closed with key {count + 1}")
    return ", ".join(done)


def main():
    parser = argparse.ArgumentParser(description="Makes looping clips in a .glb loop without a hitch.")
    parser.add_argument("file")
    parser.add_argument("--clips", nargs="+", required=True, help="the looping clips")
    parser.add_argument("--check", action="store_true", help="reports each clip without writing")
    options = parser.parse_args()
    glb = Glb(options.file)
    unlooped = False
    changed = False
    for name in options.clips:
        animation = find(glb.json, name)
        if options.check:
            start, count, closed, _ = state(glb, animation)
            ready = abs(start) < 1e-6 and closed
            unlooped = unlooped or not ready
            print(f"{name}: {count} keys from {start:.4f} s, {'closed' if closed else 'open'}")
            continue
        done = loop(glb, animation)
        changed = changed or done != ""
        print(f"{name}: {done or 'already loops'}")
    if changed:
        glb.repack()
        glb.write(options.file)
        print(f"wrote {options.file}")
    if options.check and unlooped:
        sys.exit(1)


if __name__ == "__main__":
    main()
