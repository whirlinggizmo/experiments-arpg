#!/usr/bin/env python3
"""Aligns looping clips' footfalls in a glTF binary (.glb), so a blend of two plays their strides together.

    python3 tools/align_clips.py assets/characters/Animations.glb --to Run Run_Back Run_Left Run_Right Walk
    python3 tools/align_clips.py assets/characters/Animations.glb --to Run Run_Back Run_Left Run_Right Walk --check

A clip's phase is read from its feet's heights above Root (the Foot.L and Foot.R bones, from Root down), compared over its cycle as fractions of
its length. Each clip named after the reference (--to's first) is turned by the whole number of keys whose fraction best matches
the reference's feet: each of its animated channels' values is rotated, its key times kept, so the file's size and layout don't
change. A clip is taken to loop over its keys: the key after the last is the first. A closed loop's last key (each animated
channel ending on its first value, as tools/loop_clips.py leaves a clip) is its first again: its other keys are rotated, and
the last set to the new first.

--check reports each clip's turn without writing anything, and exits with 1 unless it is 0 for every clip, as once aligned. A contributor's tool: the suite's
engines read the file it writes, not the tool. Python's standard library alone, as it edits the file's bytes in place.
"""
import argparse
import json
import struct
import sys

FEET = ("Foot.L", "Foot.R")
SAMPLES = 120
COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_glb(path):
    """Returns the file's bytes, its JSON, and the BIN chunk's offset in the bytes."""
    data = bytearray(open(path, "rb").read())
    if data[:4] != b"glTF":
        sys.exit(f"{path} isn't a glTF binary")
    length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + length])
    return data, document, 20 + length + 8


def accessor_layout(document, index):
    """Returns an accessor's byte offset in the BIN chunk, its element count, components, and stride."""
    accessor = document["accessors"][index]
    if accessor.get("componentType") != 5126:
        sys.exit(f"accessor {index} isn't floats")
    view = document["bufferViews"][accessor["bufferView"]]
    components = COMPONENTS[accessor["type"]]
    stride = view.get("byteStride", 4 * components)
    return view.get("byteOffset", 0) + accessor.get("byteOffset", 0), accessor["count"], components, stride


def read_accessor(data, bin_offset, document, index):
    offset, count, components, stride = accessor_layout(document, index)
    return [struct.unpack_from(f"<{components}f", data, bin_offset + offset + i * stride) for i in range(count)]


def write_accessor(data, bin_offset, document, index, values):
    offset, count, components, stride = accessor_layout(document, index)
    for i, value in enumerate(values):
        struct.pack_into(f"<{components}f", data, bin_offset + offset + i * stride, *value)


def clip(document, name):
    """Returns the animation named `name` or ending in `|name`."""
    for animation in document["animations"]:
        if animation["name"] == name or animation["name"].endswith("|" + name):
            return animation
    sys.exit(f"there isn't a clip {name}")


def cycle_keys(document, animation):
    """Returns the key count of the clip's animated channels (those with more than two keys), which must agree."""
    counts = {document["accessors"][s["input"]]["count"] for s in animation["samplers"]}
    animated = {count for count in counts if count > 2}
    if len(animated) != 1:
        sys.exit(f"{animation['name']}: its animated channels' key counts {sorted(animated)} differ")
    return animated.pop()


def closed(data, bin_offset, document, animation, count):
    """Returns whether each of the clip's animated channels ends on its first value (a rotation's up to its sign)."""
    for sampler in animation["samplers"]:
        if document["accessors"][sampler["input"]]["count"] != count:
            continue
        values = read_accessor(data, bin_offset, document, sampler["output"])
        first, last = values[0], values[-1]
        if max(abs(a - b) for a, b in zip(first, last)) >= 1e-4 and (len(first) != 4 or max(abs(a + b) for a, b in zip(first, last)) >= 1e-4):
            return False
    return True


def cycle(data, bin_offset, document, animation):
    """Returns the clip's key count and its cycle's: one fewer for a closed loop."""
    count = cycle_keys(document, animation)
    return count, count - 1 if closed(data, bin_offset, document, animation, count) else count


def height(values, fraction):
    """Returns a foot's height at a fraction of its cycle, between its looping keys."""
    at = fraction % 1 * len(values)
    i = int(at)
    u = at - i
    return values[i % len(values)] * (1 - u) + values[(i + 1) % len(values)] * u


def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def qrot(q, v):
    return qmul(qmul(q, (v[0], v[1], v[2], 0.0)), (-q[0], -q[1], -q[2], q[3]))[:3]


def feet(data, bin_offset, document, animation):
    """Returns each foot's heights above Root at the clip's keys, which loop: worked out from Root down, so a foot under
    Root (as Quaternius rigs it) and one under its shin (tools/reparent_feet.py) are measured alike."""
    names = [node.get("name") for node in document["nodes"]]
    up = {child: i for i, node in enumerate(document["nodes"]) for child in node.get("children", [])}
    count = cycle_keys(document, animation)
    channels = {}
    for channel in animation["channels"]:
        target = channel["target"]
        values = read_accessor(data, bin_offset, document, animation["samplers"][channel["sampler"]]["output"])
        channels[(target["node"], target["path"])] = values
    heights = {}
    for foot in FEET:
        nodes = [names.index(foot)]
        while names[nodes[-1]] != "Root":
            if nodes[-1] not in up:
                sys.exit(f"{foot} isn't under Root")
            nodes.append(up[nodes[-1]])
        nodes = nodes[-2::-1]
        row = []
        for key in range(count):
            place, turn_, size = (0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0), (1.0, 1.0, 1.0)
            for node in nodes:
                rest = document["nodes"][node]
                local = []
                for path, default in (("translation", [0, 0, 0]), ("rotation", [0, 0, 0, 1]), ("scale", [1, 1, 1])):
                    values = channels.get((node, path))
                    # A channel of the cycle's keys is read at the key; a shorter one is a constant.
                    local.append(tuple(values[key] if len(values) == count else values[0]) if values else tuple(rest.get(path, default)))
                moved = qrot(turn_, tuple(c * s for c, s in zip(local[0], size)))
                place = tuple(a + b for a, b in zip(place, moved))
                turn_ = qmul(turn_, local[1])
                size = tuple(a * b for a, b in zip(size, local[2]))
            row.append(place[1])
        heights[foot] = row
    return heights


def turn(reference, heights, count):
    """Returns the whole keys to rotate a clip of `count` keys by, so its feet best match the reference's."""
    best, best_error = 0, None
    for keys in range(count):
        error = sum((height(heights[foot], s / SAMPLES + keys / count) - height(reference[foot], s / SAMPLES)) ** 2
            for foot in FEET for s in range(SAMPLES))
        if best_error is None or error < best_error - 1e-9:
            best, best_error = keys, error
    return best


def main():
    parser = argparse.ArgumentParser(description="Aligns looping clips' footfalls in a .glb.")
    parser.add_argument("file")
    parser.add_argument("--to", nargs="+", required=True, help="the reference clip, then the clips aligned to it")
    parser.add_argument("--check", action="store_true", help="reports each clip's turn without writing")
    options = parser.parse_args()
    data, document, bin_offset = read_glb(options.file)
    first = clip(document, options.to[0])
    reference = {foot: row[:cycle(data, bin_offset, document, first)[1]] for foot, row in feet(data, bin_offset, document, first).items()}
    changed = False
    unaligned = False
    # The exporter stores identical channels once: a rotated output mustn't be another sampler's too.
    uses = {}
    for a in document["animations"]:
        for s in a["samplers"]:
            uses[s["output"]] = uses.get(s["output"], 0) + 1
    for name in options.to[1:]:
        animation = clip(document, name)
        count, keys_in_cycle = cycle(data, bin_offset, document, animation)
        heights = {foot: row[:keys_in_cycle] for foot, row in feet(data, bin_offset, document, animation).items()}
        keys = turn(reference, heights, keys_in_cycle)
        print(f"{name}: {keys_in_cycle} keys in its cycle, turned by {keys} ({keys / keys_in_cycle:.2f} of it)")
        unaligned = unaligned or keys != 0
        if keys == 0 or options.check:
            continue
        changed = True
        done = set()
        for sampler in animation["samplers"]:
            output = sampler["output"]
            if document["accessors"][sampler["input"]]["count"] != count or output in done:
                continue
            done.add(output)
            if uses[output] > 1:
                sys.exit(f"{name}: an animated channel's values are shared with another clip's")
            values = read_accessor(data, bin_offset, document, output)
            if sampler.get("interpolation", "LINEAR") == "CUBICSPLINE":
                sys.exit(f"{name}: cubic spline channels aren't rotated")
            ring = values[:keys_in_cycle]
            turned = ring[keys:] + ring[:keys]
            write_accessor(data, bin_offset, document, output, turned + turned[:1] * (count - keys_in_cycle))
    if changed:
        open(options.file, "wb").write(data)
        print(f"wrote {options.file}")
    if options.check and unaligned:
        sys.exit(1)


if __name__ == "__main__":
    main()
