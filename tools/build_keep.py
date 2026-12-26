"""Writes assets/keep/, M4's walls, floor and props, from the packs as they are downloaded:

    python3 tools/build_keep.py --village <Medieval Village MegaKit> --props <Fantasy Props MegaKit> [--floor <Retro Textures Fantasy>]

- A piece is a .gltf and its .bin, its textures beside it as 1024 JPEGs that the pieces share by name. Front faces alone are drawn.
  A wall's top is a node of its own, named for it and _Top. The walls' plaster side is left out, as the camera never sees it, and so is a color of the vertices that its material doesn't use.
- The floor (--floor) is 8 by 8 m that tiles, in 2 m parts, as an engine may light each part by its nearest lights. Its slabs are laid
  out where Kenney's flagstone textures (64 by 64) have their seams, and the rest is drawn here at 2048: each slab's shade and slight tilt,
  its wear, dirt, and shallow seams that are worn away in places.

Requires NumPy and Pillow. A contributor's tool: the files it writes are the suite's.
"""
import argparse
import json
import os
import shutil
import struct

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "keep")
WALLS = ("Wall_UnevenBrick_Straight", "Wall_UnevenBrick_Door_Round")
PROPS = ("Torch_Metal", "Chandelier", "CandleStick_Stand", "Candle_1", "Barrel", "Crate_Wooden", "Chest_Wood", "Cauldron", "Skull",
         "Vase_Rubble_Medium", "Coin_Pile", "Table_Large", "Bookcase_2", "Banner_1", "Cage_Small",
         # M5's items: what is held has its origin at the grip.
         "Sword_Steel", "Sword_Bronze", "Axe_Steel", "Axe_Double_Bronze", "Dagger_Bronze", "Shield_Wooden", "Shield_Metal",
         "Potion_1", "Potion_2", "Potion_4", "Coin", "Coin_Pile_2", "Vase_2")
SEED = 11
DOOR, LINTEL = 0.62, 2.3  # half a doorway's width, and how high its back is open
TALL, THICK, LOW = 3.12, 0.4, 1.0  # a wall's height and depth in meters, as tools/make_keep_data.py has them, and the low one's height
T, N, METERS = 512, 2048, 8  # a Kenney tile's side, the floor's, in pixels, and the floor's in meters
WIDTH = 5  # a seam's width in pixels, 4 mm each
CRACKS, DARKNESS, SOFTNESS = 2.2, 0.22, 2.5  # the seams' depth in the normals, their darkness, and their blur in pixels
# How round the slabs' edges are, how far each lies askew, and how uneven its face is: what shows under lights from above.
ROUND, ASKEW, UNEVEN = 1.5, 0.03, 3.5


def piece(folder, name):
    with open(os.path.join(folder, name + ".gltf")) as f:
        data = json.load(f)
    with open(os.path.join(folder, data["buffers"][0]["uri"]), "rb") as f:
        binary = f.read()
    # The chest's lid is on a skeleton that opens it: its pieces are kept as they are at rest, closed.
    data.pop("animations", None)
    data.pop("skins", None)
    for node in data["nodes"]:
        node.pop("skin", None)
    names = [m["name"] for m in data["materials"]]
    for mesh in data["meshes"]:
        mesh["primitives"] = [p for p in mesh["primitives"] if names[p["material"]] != "MI_Plaster"]
        for p in mesh["primitives"]:
            if not names[p["material"]].endswith("_Vertex"):
                p["attributes"].pop("COLOR_0", None)
            for name_of in ("JOINTS_0", "WEIGHTS_0"):
                p["attributes"].pop(name_of, None)
    # What is still used is written again: the accessors, the materials, the textures and the images.
    out, views, accessors, moved = b"", [], [], {}

    def accessor(i):
        if i not in moved:
            nonlocal out
            a = dict(data["accessors"][i])
            v = data["bufferViews"][a["bufferView"]]
            begin = v.get("byteOffset", 0)
            moved[i] = len(accessors)
            a["bufferView"] = len(views)
            views.append({**v, "buffer": 0, "byteOffset": len(out)})
            out += binary[begin:begin + v["byteLength"]]
            out += b"\0" * (-len(out) % 4)
            accessors.append(a)
        return moved[i]
    used = sorted({p["material"] for m in data["meshes"] for p in m["primitives"]})
    for mesh in data["meshes"]:
        for p in mesh["primitives"]:
            p["attributes"] = {k: accessor(i) for k, i in p["attributes"].items()}
            p["indices"] = accessor(p["indices"])
            p["material"] = used.index(p["material"])
    if name in WALLS:
        cap = capped("Door" in name)
        stone = next(i for i, m in enumerate(used) if names[m] == "MI_UnevenBrick")
        at = {}
        for key, values, kind, form, component, target in cap:
            raw = struct.pack("<%d%s" % (len(values), form), *values)
            size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[kind]
            at[key] = len(accessors)
            accessors.append({"bufferView": len(views), "componentType": component, "count": len(values) // size, "type": kind})
            if key == "POSITION":
                accessors[-1].update(min=[min(values[i::3]) for i in range(3)], max=[max(values[i::3]) for i in range(3)])
            views.append({"buffer": 0, "byteOffset": len(out), "byteLength": len(raw), "target": target})
            out += raw + b"\0" * (-len(raw) % 4)
        top, rest = at.pop("TOP"), at.pop("INDEX")
        body = data["meshes"][0]["primitives"]
        body.append({"attributes": at, "indices": rest, "material": stone})
        # The top is a part of its own, the wood along it and the stone between, so that a light can leave it out.
        trim = [p for p in body if names[used[p["material"]]] == "MI_WoodTrim"]
        data["meshes"][0]["primitives"] = [p for p in body if p not in trim]
        data["nodes"][0].setdefault("children", []).append(len(data["nodes"]))
        data["nodes"].append({"name": name + "_Top", "mesh": len(data["meshes"])})
        data["meshes"].append({"name": name + "_Top", "primitives": trim + [{"attributes": at, "indices": top, "material": stone}]})
    data["accessors"], data["bufferViews"] = accessors, views
    data["materials"] = [data["materials"][i] for i in used]
    images, textures = [], []

    def texture(at):
        if at is None:
            return
        source = data["images"][data["textures"][at["index"]]["source"]]["uri"]
        target = os.path.splitext(source)[0] + ".jpg"
        path = os.path.join(OUT, target)
        if not os.path.exists(path):
            Image.open(os.path.join(folder, source)).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(path, quality=90)
        if target not in images:
            images.append(target)
            textures.append({"source": len(textures), "sampler": 0})
        at["index"] = images.index(target)
    for m in data["materials"]:
        m["doubleSided"] = False
        pbr = m["pbrMetallicRoughness"]
        for at in (pbr.get("baseColorTexture"), pbr.get("metallicRoughnessTexture"), m.get("normalTexture")):
            texture(at)
    data["images"] = [{"uri": u, "mimeType": "image/jpeg"} for u in images]
    data["textures"], data["samplers"] = textures, [{"magFilter": 9729, "minFilter": 9987}]
    write(name, data, out)


def capped(doorway):
    """Returns what closes a wall, whose pieces are hollow behind their stone: its top, its ends and its back, in the stone's own texture."""
    low, high, back, front = 0, TALL - 0.01, -THICK, 0.02
    faces = [((0, 1, 0), [(-1, high, back), (-1, high, front), (1, high, front), (1, high, back)]),
             ((1, 0, 0), [(1, low, front), (1, low, back), (1, high, back), (1, high, front)]),
             ((-1, 0, 0), [(-1, low, back), (-1, low, front), (-1, high, front), (-1, high, back)])]
    for left, right, bottom in ((-1, -DOOR, 0), (DOOR, 1, 0), (-DOOR, DOOR, LINTEL)) if doorway else ((-1, 1, 0),):
        faces.append(((0, 0, -1), [(right, bottom, back), (left, bottom, back), (left, high, back), (right, high, back)]))
    places, normals, uvs, index = [], [], [], []
    for n, (normal, corners) in enumerate(faces):
        for x, y, z in corners:
            places += (x, y, z)
            normals += normal
            uvs += (x / 2, z / 2) if normal[1] else (z / 2, -y / 2) if normal[0] else (-x / 2, -y / 2)
        index += [n * 4 + i for i in (0, 1, 2, 0, 2, 3)]
    return (("POSITION", places, "VEC3", "f", 5126, 34962), ("NORMAL", normals, "VEC3", "f", 5126, 34962),
            ("TEXCOORD_0", uvs, "VEC2", "f", 5126, 34962), ("TOP", index[:6], "SCALAR", "H", 5123, 34963),
            ("INDEX", index[6:], "SCALAR", "H", 5123, 34963))


def low_wall():
    """Writes Wall_Low: 2 m of a waist-high wall for the hall's near edges, stone on every side, its inner face at z = 0."""
    faces = []
    for normal, corners in (((0, 0, 1), [(-1, 0, 0), (1, 0, 0), (1, LOW, 0), (-1, LOW, 0)]),
                            ((0, 0, -1), [(1, 0, -THICK), (-1, 0, -THICK), (-1, LOW, -THICK), (1, LOW, -THICK)]),
                            ((0, 1, 0), [(-1, LOW, 0), (1, LOW, 0), (1, LOW, -THICK), (-1, LOW, -THICK)]),
                            ((1, 0, 0), [(1, 0, 0), (1, 0, -THICK), (1, LOW, -THICK), (1, LOW, 0)]),
                            ((-1, 0, 0), [(-1, 0, -THICK), (-1, 0, 0), (-1, LOW, 0), (-1, LOW, -THICK)])):
        faces.append((normal, corners))
    places, normals, uvs, index = [], [], [], []
    for n, (normal, corners) in enumerate(faces):
        for x, y, z in corners:
            places += (x, y, z)
            normals += normal
            uvs += (x / 2, z / 2) if normal[1] else (z / 2, -y / 2) if normal[0] else (x / 2 * normal[2], -y / 2)
        index += [n * 4 + i for i in (0, 1, 2, 0, 2, 3)]
    binary, views, accessors = b"", [], []
    for values, form, kind, size, component, target in ((places, "f", "VEC3", 3, 5126, 34962), (normals, "f", "VEC3", 3, 5126, 34962),
                                                        (uvs, "f", "VEC2", 2, 5126, 34962), (index, "H", "SCALAR", 1, 5123, 34963)):
        raw = struct.pack("<%d%s" % (len(values), form), *values)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(raw), "target": target})
        binary += raw + b"\0" * (-len(raw) % 4)
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(values) // size, "type": kind})
    accessors[0].update(min=[-1, 0, -THICK], max=[1, LOW, 0])
    write("Wall_Low", {
        "asset": {"version": "2.0", "generator": "tools/build_keep.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "Wall_Low", "mesh": 0}], "accessors": accessors, "bufferViews": views,
        "meshes": [{"name": "Wall_Low", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "MI_UnevenBrick", "normalTexture": {"index": 1}, "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0}, "metallicFactor": 0, "metallicRoughnessTexture": {"index": 2}}}],
        "textures": [{"source": i, "sampler": 0} for i in range(3)], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "images": [{"uri": f"T_UnevenBrick_{k}.jpg", "mimeType": "image/jpeg"} for k in ("BaseColor", "Normal", "Roughness")]}, binary)


def write(name, data, binary):
    data["buffers"] = [{"uri": name + ".bin", "byteLength": len(binary)}]
    with open(os.path.join(OUT, name + ".bin"), "wb") as f:
        f.write(binary)
    with open(os.path.join(OUT, name + ".gltf"), "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print(name, len(binary), "bytes")


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


FREQUENCY = np.fft.fftfreq(N)


def blur(a, radius):
    """Returns the image blurred, its edges wrapped."""
    if a.ndim == 3:
        return np.dstack([blur(a[..., i], radius) for i in range(a.shape[2])])
    kernel = np.exp(-2 * (np.pi * radius) ** 2 * (FREQUENCY[:, None] ** 2 + FREQUENCY[None] ** 2))
    return np.fft.ifft2(np.fft.fft2(a) * kernel).real


def noise(rng, meters, octaves):
    """Returns noise that tiles, spread evenly over 0 to 1, its largest shapes about `meters` wide."""
    r = np.hypot(*np.meshgrid(FREQUENCY * N, FREQUENCY * N))
    total = np.zeros((N, N))
    for o in range(octaves):
        layer = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.exp(-(r / (METERS / meters * 2 ** o)) ** 2) * (r > 0)).real
        total += layer / layer.std() * 0.55 ** o
    some = np.sort(total.ravel()[::64])
    return np.interp(total, some, np.linspace(0, 1, len(some)))


def slabs(seam):
    """Returns each pixel's slab's number: what the seams go around, filled at half the size, then spread over the seams."""
    k = N // 2
    label = np.where(seam[::2, ::2] > 0.35, -1, 0)
    count = 0
    for y, x in np.argwhere(label == 0):
        if label[y, x]:
            continue
        count += 1
        label[y, x] = count
        todo = [(y, x)]
        while todo:
            i, j = todo.pop()
            for u, v in (((i + 1) % k, j), ((i - 1) % k, j), (i, (j + 1) % k), (i, (j - 1) % k)):
                if label[u, v] == 0:
                    label[u, v] = count
                    todo.append((u, v))
    size = np.bincount(label[label > 0], minlength=count + 1)
    for _ in range(40):
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            beside = np.roll(label, shift, axis)
            label = np.where(((label == -1) | (size[np.maximum(label, 0)] <= 400)) & (beside > 0), beside, label)
    label = np.maximum(label, 0)
    return np.repeat(np.repeat(label, 2, 0), 2, 1), count


def flagstones(folder):
    rng, pick, slab = np.random.default_rng(SEED), np.random.default_rng(3), np.random.default_rng(8)
    tiles = []
    for name in ("floor_stone_pattern", "floor_stone_pattern_depth"):
        found = next(os.path.join(d, name + ".png") for d, _, files in os.walk(folder) if name + ".png" in files)
        nine = np.tile(np.asarray(Image.open(found).convert("RGB")), (3, 3, 1))
        nine = np.asarray(Image.fromarray(nine).resize((3 * T, 3 * T), Image.LANCZOS), float) / 255
        tiles.append(nine[T:2 * T, T:2 * T])
    laid = np.concatenate([np.concatenate([tiles[pick.choice(2, p=[0.88, 0.12])] for _ in range(4)], 1) for _ in range(4)], 0)
    big, mid, blot, grain = noise(rng, 2.2, 4), noise(rng, 0.5, 4), noise(rng, 0.3, 3) - 0.5, noise(rng, 0.025, 3) - 0.5
    dirt = step(0.55, 0.95, noise(rng, 1.8, 2)) * 0.4
    # A seam is what is darker than around it, its edge a little ragged.
    light = laid.mean(2)
    seam = step(0.016, 0.034, blur(light, 14) - blur(light, 2.2) + (noise(rng, 0.12, 3) - 0.5) * 0.012)
    label, count = slabs(seam)

    # The seams are drawn again as fine lines where two slabs meet: their middles wander a little, and their width varies.
    y, x = np.mgrid[0:N, 0:N]
    label = label[(y + (3 * (noise(rng, 0.25, 3) - 0.5)).round().astype(int)) % N, (x + (3 * (noise(rng, 0.25, 3) - 0.5)).round().astype(int)) % N]
    edge = ((label != np.roll(label, 1, 0)) | (label != np.roll(label, 1, 1))).astype(float)
    line = blur(edge, WIDTH / 2) * WIDTH * 1.25  # about 1 along a seam
    seam = step(0.35, 0.8, line * (0.75 + 0.5 * mid))

    def each(mean, spread, radius):
        return blur(slab.normal(mean, spread, count + 1)[label], radius)
    shade, warm, tilt_x, tilt_y = each(1, 0.04, 1), each(0, 0.02, 1), each(0, ASKEW, 2), each(0, ASKEW, 2)
    own = blur(slab.uniform(0, 1, count + 1)[label], 2)
    worn = step(0.4, 0.8, 0.6 * big + 0.25 * mid + 0.15 * own) * 0.9
    rim = np.clip(blur(seam, 7) * 2 - seam * 2, 0, 1)
    value = shade * (1 + 0.16 * blot + 0.1 * grain + 0.1 * rim * (1 - worn)) * (1 - DARKNESS * blur(seam, SOFTNESS / 2) * (1 - 0.65 * worn))
    color = laid.mean((0, 1)) * 1.05 * value[..., None] * np.dstack([1 + warm, np.ones((N, N)), 1 - warm])
    color *= 1 - dirt[..., None] * (1 - np.array([0.62, 0.55, 0.45]))
    height = -blur(seam, 1.5) * (1 - 0.85 * worn) * CRACKS - blur(seam, 6) * (1 - 0.6 * worn) * ROUND + blur(blot, 2) * UNEVEN + blur(grain, 1) * 0.25
    normal = np.dstack([(np.roll(height, 1, 1) - np.roll(height, -1, 1)) / 2 + tilt_x,
                        (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2 + tilt_y, np.ones((N, N))])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    rough = np.dstack([np.ones((N, N)), 0.9 - 0.14 * worn, np.zeros((N, N))])
    for name, image, side in (("Flagstones_BaseColor", color, N), ("Flagstones_Normal", normal / 2 + 0.5, N), ("Flagstones_Roughness", rough, N // 2)):
        image = Image.fromarray((np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8))
        image.resize((side, side), Image.LANCZOS).save(os.path.join(OUT, name + ".jpg"), quality=90)
    floor()


def floor():
    """Writes Flagstones.gltf: 8 by 8 m around the origin in 16 parts of 2 m, a node each, their texture's part of the whole's."""
    binary, views, accessors, meshes, nodes = b"", [], [], [], []

    def add(values, form, kind, component, target, **more):
        nonlocal binary
        raw = struct.pack("<%d%s" % (len(values), form), *values)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(raw), "target": target})
        binary += raw + b"\0" * (-len(raw) % 4)
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(values) // {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[kind],
                          "type": kind, **more})
        return len(accessors) - 1
    corners = ((-1, -1), (-1, 1), (1, 1), (1, -1))
    position = add([v for x, z in corners for v in (x, 0, z)], "f", "VEC3", 5126, 34962, min=[-1, 0, -1], max=[1, 0, 1])
    normal = add([0, 1, 0] * 4, "f", "VEC3", 5126, 34962)
    index = add([0, 1, 2, 0, 2, 3], "H", "SCALAR", 5123, 34963)
    for i in range(4):
        for k in range(4):
            uv = add([v for x, z in corners for v in ((i + (x + 1) / 2) / 4, (k + (z + 1) / 2) / 4)], "f", "VEC2", 5126, 34962)
            meshes.append({"name": f"Flagstones_{i}{k}", "primitives": [
                {"attributes": {"POSITION": position, "NORMAL": normal, "TEXCOORD_0": uv}, "indices": index, "material": 0}]})
            nodes.append({"name": f"Flagstones_{i}{k}", "mesh": len(meshes) - 1, "translation": [i * 2 - 3, 0, k * 2 - 3]})
    write("Flagstones", {
        "asset": {"version": "2.0", "generator": "tools/build_keep.py"}, "scene": 0, "scenes": [{"nodes": list(range(16))}],
        "nodes": nodes, "meshes": meshes, "accessors": accessors, "bufferViews": views,
        "materials": [{"name": "Flagstones", "normalTexture": {"index": 1}, "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0}, "metallicFactor": 0, "metallicRoughnessTexture": {"index": 2}}}],
        "textures": [{"source": i, "sampler": 0} for i in range(3)], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "images": [{"uri": f"Flagstones_{k}.jpg", "mimeType": "image/jpeg"} for k in ("BaseColor", "Normal", "Roughness")]}, binary)


def main():
    parser = argparse.ArgumentParser(description="Writes assets/keep/ from the packs.")
    parser.add_argument("--village", required=True)
    parser.add_argument("--props", required=True)
    parser.add_argument("--floor")
    options = parser.parse_args()
    os.makedirs(OUT, exist_ok=True)
    for pack, names in ((options.village, WALLS), (options.props, PROPS)):
        folder = next(d for d, _, files in os.walk(pack) if d.endswith("glTF") and names[0] + ".gltf" in files)
        for name in names:
            piece(folder, name)
        kind = "Village" if pack == options.village else "Props"
        licence = next(os.path.join(d, f) for d, _, files in os.walk(pack) for f in files if f.startswith("License"))
        shutil.copyfile(licence, os.path.join(OUT, f"License_{kind}.txt"))
    low_wall()
    if options.floor:
        flagstones(options.floor)
        shutil.copyfile(os.path.join(options.floor, "License.txt"), os.path.join(OUT, "License_Floor.txt"))


if __name__ == "__main__":
    main()
