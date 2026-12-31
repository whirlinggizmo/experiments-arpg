"""A glTF binary (.glb) read, changed and written as its bytes, and its nodes' poses worked out: a module the clips' tools share. Python's
standard library alone."""
import json
import math
import struct
import sys

COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
SIZES = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
PREFIX = "CharacterArmature|"


# Quaternions are (x, y, z, w), as glTF stores them.
def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def qinv(q):
    return (-q[0], -q[1], -q[2], q[3])


def qrot(q, v):
    return qmul(qmul(q, (v[0], v[1], v[2], 0.0)), qinv(q))[:3]


def qnorm(q):
    length = math.sqrt(sum(c * c for c in q))
    return tuple(c / length for c in q)


def slerp(a, b, u):
    dot = sum(x * y for x, y in zip(a, b))
    if dot < 0:
        b, dot = tuple(-c for c in b), -dot
    if dot > 0.9995:
        return qnorm(tuple(x + (y - x) * u for x, y in zip(a, b)))
    angle = math.acos(dot)
    s = math.sin(angle)
    wa, wb = math.sin((1 - u) * angle) / s, math.sin(u * angle) / s
    return tuple(wa * x + wb * y for x, y in zip(a, b))


def compose(parent, child):
    """Returns parent * child for (translation, rotation, scale) transforms of uniform scale, as glTF's nodes compose."""
    pt, pr, ps = parent
    ct, cr, cs = child
    t = qrot(pr, tuple(c * s for c, s in zip(ct, ps)))
    return (tuple(a + b for a, b in zip(pt, t)), qmul(pr, cr), tuple(a * b for a, b in zip(ps, cs)))


def relative(parent, child):
    """Returns the transform that composed under `parent` is `child`: inverse(parent) * child."""
    pt, pr, ps = parent
    ct, cr, cs = child
    if max(ps) - min(ps) > 1e-3:
        sys.exit(f"a shin's scale {ps} isn't uniform")
    t = qrot(qinv(pr), tuple(a - b for a, b in zip(ct, pt)))
    return (tuple(c / s for c, s in zip(t, ps)), qnorm(qmul(qinv(pr), cr)), tuple(c / s for c, s in zip(cs, ps)))


class Glb:
    """A .glb's JSON and binary chunk, read and written whole."""

    def __init__(self, path):
        data = open(path, "rb").read()
        if data[:4] != b"glTF":
            sys.exit(f"{path} isn't a glTF binary")
        length = struct.unpack_from("<I", data, 12)[0]
        self.json = json.loads(data[20:20 + length])
        rest = data[20 + length:]
        self.bin = bytearray(rest[8:8 + struct.unpack_from("<I", rest, 0)[0]]) if rest else bytearray()
        if len(self.json.get("buffers", [])) != 1 or "uri" in self.json["buffers"][0]:
            sys.exit(f"{path} doesn't have one embedded buffer")

    def read(self, index):
        accessor = self.json["accessors"][index]
        if accessor.get("componentType") != 5126 or "sparse" in accessor:
            sys.exit(f"accessor {index} isn't dense floats")
        view = self.json["bufferViews"][accessor["bufferView"]]
        components = COMPONENTS[accessor["type"]]
        stride = view.get("byteStride", 4 * components)
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from(f"<{components}f", self.bin, offset + i * stride) for i in range(accessor["count"])]

    def add(self, values, kind, bounds=False):
        """Appends float values as a new accessor of `kind` (SCALAR, VEC3, VEC4), and returns its index."""
        while len(self.bin) % 4:
            self.bin.append(0)
        offset = len(self.bin)
        for value in values:
            self.bin += struct.pack(f"<{len(value)}f", *value)
        self.json["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(self.bin) - offset})
        accessor = {"bufferView": len(self.json["bufferViews"]) - 1, "componentType": 5126, "count": len(values), "type": kind}
        if bounds:
            accessor["min"] = [min(v[i] for v in values) for i in range(len(values[0]))]
            accessor["max"] = [max(v[i] for v in values) for i in range(len(values[0]))]
        self.json["accessors"].append(accessor)
        return len(self.json["accessors"]) - 1

    def repack(self):
        """Drops accessors and buffer views nothing refers to, and repacks the binary chunk with the rest."""
        document = self.json
        used = set()

        def walk(value):
            if isinstance(value, dict):
                for key, item in value.items():
                    if key in ("indices", "inverseBindMatrices", "input", "output") and isinstance(item, int):
                        used.add(item)
                    elif key == "attributes" or key == "targets":
                        for attribute in (item if isinstance(item, list) else [item]):
                            used.update(attribute.values())
                    else:
                        walk(item)
            elif isinstance(value, list):
                for item in value:
                    walk(item)

        for key in ("meshes", "skins", "animations"):
            walk(document.get(key, []))
        accessors = sorted(used)
        accessor_map = {old: new for new, old in enumerate(accessors)}
        views = sorted({document["accessors"][a]["bufferView"] for a in accessors if "bufferView" in document["accessors"][a]}
                       | {image["bufferView"] for image in document.get("images", []) if "bufferView" in image})
        view_map = {old: new for new, old in enumerate(views)}
        packed = bytearray()
        new_views = []
        for old in views:
            view = dict(document["bufferViews"][old])
            while len(packed) % 4:
                packed.append(0)
            start = view.get("byteOffset", 0)
            packed += self.bin[start:start + view["byteLength"]]
            view["byteOffset"] = len(packed) - view["byteLength"]
            new_views.append(view)
        new_accessors = []
        for old in accessors:
            accessor = dict(document["accessors"][old])
            if "bufferView" in accessor:
                accessor["bufferView"] = view_map[accessor["bufferView"]]
            new_accessors.append(accessor)
        for image in document.get("images", []):
            if "bufferView" in image:
                image["bufferView"] = view_map[image["bufferView"]]

        def remap(value):
            if isinstance(value, dict):
                for key, item in value.items():
                    if key in ("indices", "inverseBindMatrices", "input", "output") and isinstance(item, int):
                        value[key] = accessor_map[item]
                    elif key == "attributes":
                        value[key] = {name: accessor_map[a] for name, a in item.items()}
                    elif key == "targets":
                        value[key] = [{name: accessor_map[a] for name, a in target.items()} for target in item]
                    else:
                        remap(item)
            elif isinstance(value, list):
                for item in value:
                    remap(item)

        for key in ("meshes", "skins", "animations"):
            remap(document.get(key, []))
        document["accessors"] = new_accessors
        document["bufferViews"] = new_views
        self.bin = packed

    def write(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.json["buffers"][0]["byteLength"] = len(self.bin)
        text = json.dumps(self.json, separators=(",", ":")).encode()
        while len(text) % 4:
            text += b" "
        total = 12 + 8 + len(text) + 8 + len(self.bin)
        out = struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(text), 0x4E4F534A) + text
        out += struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin)
        open(path, "wb").write(out)


def rest(node):
    return (tuple(node.get("translation", [0, 0, 0])), tuple(node.get("rotation", [0, 0, 0, 1])),
            tuple(node.get("scale", [1, 1, 1])))


def parents(document):
    return {child: i for i, node in enumerate(document["nodes"]) for child in node.get("children", [])}


def chain(document, top, bottom):
    """Returns the nodes from `top` (excluded) down to `bottom` (included)."""
    up = parents(document)
    nodes = []
    i = bottom
    while i != top:
        nodes.append(i)
        if i not in up:
            sys.exit(f"{document['nodes'][bottom].get('name')} isn't under {document['nodes'][top].get('name')}")
        i = up[i]
    return nodes[::-1]


def sample(glb, sampler, time):
    """Returns a channel's value at `time`, as glTF interpolates it (STEP, LINEAR)."""
    times = [t[0] for t in glb.read(sampler["input"])]
    values = glb.read(sampler["output"])
    mode = sampler.get("interpolation", "LINEAR")
    if mode == "CUBICSPLINE":
        sys.exit("cubic spline channels aren't read")
    if time <= times[0]:
        return values[0]
    if time >= times[-1]:
        return values[-1]
    k = max(i for i, t in enumerate(times) if t <= time)
    if mode == "STEP" or times[k] == time:
        return values[k]
    u = (time - times[k]) / (times[k + 1] - times[k])
    if len(values[k]) == 4:
        return slerp(values[k], values[k + 1], u)
    return tuple(a + (b - a) * u for a, b in zip(values[k], values[k + 1]))


def posed(glb, animation, node, time):
    """Returns a node's local transform at `time` in a clip: its rest transform, with the clip's channels of it."""
    t, r, s = rest(glb.json["nodes"][node])
    for channel in animation["channels"]:
        if channel["target"].get("node") == node:
            value = sample(glb, animation["samplers"][channel["sampler"]], time)
            path = channel["target"]["path"]
            t, r, s = (value, r, s) if path == "translation" else (t, value, s) if path == "rotation" else (t, r, value)
    return (tuple(t), tuple(r), tuple(s))


def under(glb, animation, nodes, time):
    """Returns the transform of the last of `nodes` relative to the first's parent, posed at `time` (rest without a clip)."""
    transform = ((0, 0, 0), (0, 0, 0, 1), (1, 1, 1))
    for node in nodes:
        local = posed(glb, animation, node, time) if animation else rest(glb.json["nodes"][node])
        transform = compose(transform, local)
    return transform


def find(document, name):
    """Returns the clip of that name (with or without the armature's prefix), or None."""
    for animation in document.get("animations", []):
        if animation["name"] in (name, PREFIX + name):
            return animation
    return None
