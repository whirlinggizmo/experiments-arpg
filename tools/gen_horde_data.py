"""Writes assets/m3.json, what both engines' M3 share: the room, the monsters' places, and what each one wears:

    python3 tools/gen_horde_data.py [--plan <plan.png>]

The room is laid out below in the kit's units, and written whole: its floors, blocks, ramps, pieces and
boxes, and the ways between its floors. The places are in
meters, on both floors, the nearest to the hero's start first, so a run with fewer monsters has the nearest ones. A monster's
parts are assets/models/horde/'s, drawn by chance from SEED: most wear cloth, one in six some armor, and one in forty all of it. Its
swap is the part it changes for its own of the same kind, and back, as the fight goes on.

Refuses a room with a gap between solids that is under GAP and that the agent fits through, a part without a file, or a place with
no way to the hero. --plan also draws the room from above, which requires Pillow. A contributor's tool.
"""
import json
import math
import os
import random
import sys

import arguments

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCALE, RADIUS, GAP = 0.75, 0.35, 1.5
COUNT, APART, CLEAR = 600, 1.6, 7.0  # places; meters between two; meters kept free around the hero's start
START = [0, 0, -0.3]
SEED, SOME, ALL = 3, 1 / 6, 1 / 40  # the shares of monsters in any armor, and in all of it
SWAP_EVERY = 0.25  # seconds between two monsters' swaps
CLOTH = {"Peasant": 5, "Wizard": 3, "Noble": 2}  # how often each outfit is drawn
KINDS = ("Arms", "Body", "Legs", "Feet")
PLATES = ("Knight_Arms", "Knight_Body_Armor", "Knight_Legs_Armor", "Knight_Feet_Armor")
HELMETS = ("Knight_Head_Armet", "Knight_Head_Horns")
SHOULDERS = ("Knight_Acc_Pauldrons_Round", "Knight_Acc_Pauldrons_Spike", "Noble_Acc_Pauldron", "Noble_Acc_Pauldron_Lion")
WEST, EAST, BACK, EDGE, FRONT, RAISED = -36, 36, -32, -8, 28, 4  # the raised floor is from BACK to EDGE
# Half the width, and the depth, of each piece that stands on the floor.
STAIRS = {"stairs": (2.5, 4), "stairs_wide": (3.5, 4), "stairs_wood_decorated": (1.65, 6)}

stairs = [("stairs_wide", -28), ("stairs", -14), ("stairs_wide", 0), ("stairs_wood_decorated", 12), ("stairs", 22)]
ramps = [{"x": 31, "width": 4, "degrees": 25}]
# x, floor's height, z, and yaw in degrees; M2's five first.
walls = [(-9, 0, 5, 90), (-9, 0, 9, 90), (9, 0, 5, 90), (9, 0, 9, 90), (0, 0, 6, 0),
         (-22, 0, 6, 90), (-22, 0, 10, 90), (22, 0, 6, 90), (22, 0, 10, 90),
         (-16, 0, 18, 0), (-12, 0, 18, 0), (12, 0, 18, 0), (16, 0, 18, 0), (0, 0, 20, 90),
         (-20, 4, -20, 0), (-16, 4, -20, 0), (16, 4, -20, 0), (20, 4, -20, 0), (0, 4, -22, 90), (0, 4, -18, 90)]


def footprints(raised):
    """Returns the solids that stand on a floor, each (x0, z0, x1, z1) in meters."""
    out = [(x - (0.5 if yaw else 2), z - (2 if yaw else 0.5), x + (0.5 if yaw else 2), z + (2 if yaw else 0.5))
           for x, y, z, yaw in walls if (y > 0) == raised]
    if not raised:
        out += [(x - STAIRS[n][0], EDGE, x + STAIRS[n][0], EDGE + STAIRS[n][1]) for n, x in stairs]
        out += [(r["x"] - r["width"] / 2, EDGE, r["x"] + r["width"] / 2,
                 EDGE + RAISED / math.tan(math.radians(r["degrees"]))) for r in ramps]
    near, far = (BACK, EDGE) if raised else (EDGE, FRONT)
    # The outer walls stand on the floors' edge lines, half their thickness inside; the raised floor's edge is a solid below.
    out += [(WEST - 1, near, WEST + 0.5, far), (EAST - 0.5, near, EAST + 1, far)]
    out.append((WEST, BACK - 1, EAST, BACK + 0.5) if raised else (WEST, FRONT - 0.5, EAST, FRONT + 1))
    if not raised:
        out.append((WEST, EDGE - 1, EAST, EDGE))
    return [tuple(v * SCALE for v in f) for f in out]


def between(a, b):
    """Returns the gap between two footprints, 0 where they touch."""
    return math.hypot(max(a[0] - b[2], b[0] - a[2], 0), max(a[1] - b[3], b[1] - a[3], 0))


def outside(x, z, f):
    """Returns how far a point is from a footprint, 0 inside it."""
    return math.hypot(max(f[0] - x, x - f[2], 0), max(f[1] - z, z - f[3], 0))


def reached(raised, seeds, step=0.25):
    """Returns the cells of a floor that an agent gets to from the seeds, walking on that floor alone."""
    solids = footprints(raised)
    near, far = (BACK, EDGE) if raised else (EDGE, FRONT)
    todo = [(round(x / step), round(z / step)) for x, z in seeds]
    seen = set(todo)
    while todo:
        i, k = todo.pop()
        for c in ((i + 1, k), (i - 1, k), (i, k + 1), (i, k - 1)):
            x, z = c[0] * step, c[1] * step
            if c in seen or not (WEST * SCALE < x < EAST * SCALE and near * SCALE < z < far * SCALE):
                continue
            if all(outside(x, z, f) >= RADIUS for f in solids):
                seen.add(c)
                todo.append(c)
    return seen


def dressed(chance, tints):
    """Returns a monster's body, tint, parts, and the part it swaps to."""
    def cloth():
        return chance.choices(list(CLOTH), list(CLOTH.values()))[0]
    main, worn = cloth(), chance.random()
    parts = {k: f"{main if chance.random() < 0.6 else cloth()}_{k}" for k in KINDS}
    parts["Body"] = f"{main}_Body"
    extra = []
    if worn < ALL:
        parts = dict(zip(KINDS, PLATES))
        extra = [chance.choice(HELMETS), chance.choice(SHOULDERS[:2])]
    elif worn < SOME:
        for piece in chance.sample(PLATES + ("helmet", "shoulders"), chance.choice((1, 1, 2))):
            if piece in PLATES:
                parts[piece.split("_")[1]] = piece
            else:
                extra.append(chance.choice(HELMETS if piece == "helmet" else SHOULDERS))
    elif chance.random() < 0.12:
        extra.append("Knight_Acc_Scarf")
    if parts["Body"] == "Wizard_Body" and chance.random() < 0.6:
        extra.append("Wizard_Body_Belt")
    kind = chance.choice(("Arms", "Legs", "Feet"))
    swap = chance.choice([f"{o}_{kind}" for o in CLOTH if f"{o}_{kind}" != parts[kind]])
    return {"body": chance.choice(("female", "male")), "tint": chance.choice(tints),
            "parts": ["Head"] + [parts[k] for k in KINDS] + extra, "swap": swap}


def armored(monster):
    return any(p in PLATES + HELMETS + SHOULDERS for p in monster["parts"])


def main():
    parser = arguments.Parser(__doc__, __file__)
    parser.add_argument("--plan", metavar="PNG", help="also draw it from above, there")
    args = parser.parse()
    if args.plan:
        parser.require("PIL")
    faults = []
    for raised in (False, True):
        solids = footprints(raised)
        for i, a in enumerate(solids):
            for b in solids[:i]:
                gap = between(a, b)
                if 1e-6 < gap < GAP and gap > 2 * RADIUS:
                    faults.append(f"a gap of {gap:.2f} m on the {'raised' if raised else 'lower'} floor: {a} and {b}")

    lower = reached(False, [(START[0], START[2])])
    feet = [(x, EDGE + STAIRS[n][1] + 1) for n, x in stairs]
    feet += [(r["x"], EDGE + RAISED / math.tan(math.radians(r["degrees"])) + 1) for r in ramps]
    for x, z in feet:
        if (round(x * SCALE / 0.25), round(z * SCALE / 0.25)) not in lower:
            faults.append(f"no way from the hero to the foot at {x}, {z}")
    upper = reached(True, [(x * SCALE, (EDGE - 1) * SCALE) for x, _ in feet])

    places = []
    row_apart = APART * math.sqrt(3) / 2
    for raised, cells in ((False, lower), (True, upper)):
        solids = footprints(raised)
        near, far = (BACK, EDGE) if raised else (EDGE, FRONT)
        z, row = near * SCALE + 1, 0
        while z < far * SCALE - 0.75:
            x = WEST * SCALE + 1 + (APART / 2 if row % 2 else 0)
            while x < EAST * SCALE - 0.75:
                clear = all(outside(x, z, f) >= 2 * RADIUS for f in solids)
                away = math.hypot(x - START[0], z - START[2])
                if clear and (raised or away >= CLEAR):
                    if (round(x / 0.25), round(z / 0.25)) in cells:
                        places.append((away, x, RAISED * SCALE if raised else 0, z))
                    elif raised or away >= CLEAR:
                        faults.append(f"no way to the hero from {x:.2f}, {z:.2f}")
                x += APART
            z += row_apart
            row += 1
    places.sort()
    if len(places) < COUNT:
        faults.append(f"room for {len(places)} places of {COUNT}")
    if faults:
        sys.exit("\n".join(faults))
    spare, places = len(places) - COUNT, places[:COUNT]

    middle, width, run = (WEST + EAST) / 2, EAST - WEST, FRONT - EDGE
    pieces = [{"piece": n, "at": [x, 0, EDGE], "yaw_degrees": 0} for n, x in stairs]
    pieces += [{"piece": "wall", "at": [x, y, z], "yaw_degrees": yaw} for x, y, z, yaw in walls]
    pieces += [{"piece": "wall", "at": [x, RAISED, BACK], "yaw_degrees": 0} for x in range(WEST + 2, EAST, 4)]
    pieces += [{"piece": "wall", "at": [x, RAISED if z < EDGE else 0, z], "yaw_degrees": 90}
               for x in (WEST, EAST) for z in range(BACK + 2, FRONT, 4)]
    room = {
        "scale": SCALE,
        "floors": [
            {"piece": "floor_tile_large", "from": [WEST + 2, RAISED, BACK + 2], "to": [EAST - 2, RAISED, EDGE - 2], "step": 4},
            {"piece": "floor_tile_large", "from": [WEST + 2, 0, EDGE + 2], "to": [EAST - 2, 0, FRONT - 2], "step": 4}],
        "blocks": [{"center": [middle, RAISED / 2, (BACK + EDGE) / 2], "size": [width, RAISED, EDGE - BACK], "color": "#83868e"}],
        "ramps": [{**r, "top": [r["x"], RAISED, EDGE], "thickness": 0.4, "color": "#9397a0"} for r in ramps],
        "unseen": [{"center": [middle, 2, FRONT], "size": [width, 4, 1]}],
        "pieces": pieces,
        "ways": [{"top": [x, RAISED, EDGE - 1], "foot": [x, 0, round(z, 2)]} for x, z in feet],
    }
    for ramp in room["ramps"]:
        del ramp["x"]

    path = os.path.join(ROOT, "assets", "m3.json")
    data = {"note": "M3's shared data, written by tools/gen_horde_data.py; docs/SPEC.md says how it is read."}
    data["room"], data["hero_start"] = room, START
    chance = random.Random(SEED)
    tints = sorted({m["tint"] for m in json.load(open(os.path.join(ROOT, "assets", "m2.json")))["monsters"]})
    monsters = [{"feet": [round(x, 2), y, round(z, 2)], **dressed(chance, tints)} for _, x, y, z in places]
    for monster in monsters:
        for part in monster["parts"] + [monster["swap"]]:
            for detail in ("low", "high"):
                file = os.path.join(ROOT, "assets/models/horde", detail, monster["body"], part + ".glb")
                if not os.path.exists(file):
                    sys.exit(f"no {file}")
    data["swap_every_seconds"], data["monsters"] = SWAP_EVERY, monsters
    with open(path, "w") as f:
        f.write("{\n" + ",\n".join(f'\t"{k}": ' + written(v) for k, v in data.items()) + "\n}\n")
    for n in (50, 100, 300, 600):
        up = sum(p[2] > 0 for p in places[:n])
        print(f"{n}: {up} on the raised floor, the farthest {places[n - 1][0]:.1f} m from the hero; "
              f"{sum(map(armored, monsters[:n]))} in some armor, {sum(m['parts'][1:5] == list(PLATES) for m in monsters[:n])} in all of it")
    print(f"{len(pieces)} pieces, {spare} more places free; {width * SCALE:g} by {(FRONT - BACK) * SCALE:g} m")
    if args.plan:
        plan(args.plan, places)


def written(value, depth=1):
    """Returns the JSON, a list of dictionaries or of lists one to a line."""
    tab = "\t" * (depth + 1)
    if isinstance(value, dict) and len(json.dumps(value)) > 120:
        return "{\n" + ",\n".join(f'{tab}"{k}": ' + written(v, depth + 1) for k, v in value.items()) + "\n" + tab[1:] + "}"
    if isinstance(value, list) and len(json.dumps(value)) > 120:
        return "[\n" + ",\n".join(tab + json.dumps(v) for v in value) + "\n" + tab[1:] + "]"
    return json.dumps(value)


def plan(path, places):
    from PIL import Image, ImageDraw
    k = 20
    image = Image.new("RGB", (int((EAST - WEST) * SCALE * k), int((FRONT - BACK) * SCALE * k)), "#50545c")
    draw = ImageDraw.Draw(image)

    def at(x, z):
        return (x - WEST * SCALE) * k, (z - BACK * SCALE) * k
    draw.rectangle([at(WEST * SCALE, BACK * SCALE), at(EAST * SCALE, EDGE * SCALE)], fill="#7c808a")
    for raised in (False, True):
        for f in footprints(raised):
            if f[1] == (EDGE - 1) * SCALE:
                continue
            draw.rectangle([at(f[0], f[1]), at(f[2], f[3])], fill="#c9a36a" if f[1] == EDGE * SCALE and f[3] < 5 else "#20222a")
    for i, (_, x, _, z) in enumerate(places):
        px, pz = at(x, z)
        r = RADIUS * k
        draw.ellipse([px - r, pz - r, px + r, pz + r], fill="#e05a4a" if i < 50 else "#e8b04a" if i < 300 else "#8fc080")
    px, pz = at(START[0], START[2])
    draw.ellipse([px - 9, pz - 9, px + 9, pz + 9], fill="#4aa8ff")
    image.save(path)


if __name__ == "__main__":
    main()
