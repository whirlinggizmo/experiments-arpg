"""Writes assets/m4.json, what both engines' M4 share: a torchlit hall, its lights, and the monsters' places:

    python3 tools/gen_keep_data.py [--plan <plan.png>]

Everything is in meters. The hall is laid out below: its runs of wall, its props and its lights. The walls face +z or +x alone, as the
camera looks from there. The monsters are assets/m3.json's first ones, in places of this hall, the nearest to the hero first.

Refuses a hall whose lights in view, from any place within WANDER of the hero's start, are fewer than IN_VIEW, or a place with no way
to the hero. --plan also draws the hall from above, which requires Pillow. A contributor's tool.
"""
import json
import math
import os
import random
import sys

import arguments

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED, COUNT, IN_VIEW, WANDER, CASTING = 4, 50, 64, 4.0, 3
WEST, EAST, NORTH, SOUTH = -20, 20, -16, 16
START = [0, 0, 1]
RADIUS, APART, CLEAR = 0.35, 1.8, 6.0
TALL, THICK, DOOR = 3.12, 0.4, 0.62  # a wall's height and depth, and half a doorway's width
STRAIGHT, ARCH = "Wall_UnevenBrick_Straight", "Wall_UnevenBrick_Door_Round"
# Each run of wall: where it starts, how many 2 m pieces, the way it faces, and which pieces are doorways.
RUNS = [(-20, -16, 20, "z", ()), (-20, -16, 16, "x", ()), (-15, -7, 5, "z", (2,)), (5, -7, 5, "z", (2,)),
        (-9, 1, 4, "x", ()), (9, -1, 4, "x", (1,)), (-3, 9, 3, "z", ()), (-15, 11, 3, "z", ()), (9, 12, 3, "z", ())]
OUTER = 2  # the first runs are the hall's outer walls; the others are inside it, and open where they hide the hero
# The blood and the soot on the floor (tools/gen_floor_decals.py), in meters and seconds. A blow's blood lies `ahead` of the monster, away from the hero.
DECALS = {"most": 48, "reach": 0.5, "color": "#7a0c08", "roughness": 0.65, "stays_seconds": 20, "fade_seconds": 6,
          "hit": {"pictures": ["Blood_Splat_0", "Blood_Splat_1", "Blood_Splat_2", "Blood_Splat_3"], "size": [1.1, 1.7], "ahead": 0.7},
          "death": {"pictures": ["Blood_Pool_0", "Blood_Pool_1"], "size": [1.3, 1.9], "from": 0.35, "grow_seconds": 2.5},
          "bodies": {"picture": "Blood_Noise", "least": 1, "most": 7, "height": 1.25, "depth": 0.2, "reach": 0.65, "spots": 0.5},
          "scorches": [{"picture": "Scorch", "at": [x, 0, z], "size": size, "yaw_degrees": yaw, "roughness": 0.95}
                       for x, z, size, yaw in ((-2.2, 3.9, 2.0, 0), (3.9, -2.6, 2.6, 70), (-6.4, -2.4, 1.7, 160), (7.0, 3.2, 2.2, 230), (11.5, 3.5, 2.4, 20))]}
# The smoke over a torch, a steady `rate` a second from `above` its flame, and the dust of a body, `count` at once from the floor `around` it,
# for the part `chance` of the times one lands or breaks out of the floor. `falls` has when each of m2.json's death clips lands, and how far ahead of the feet.
SMOKE = {"rate": 7, "above": 0.15, "life": [2, 3.2], "size": [0.2, 0.9], "speed": 0.6, "spread": 0.2, "wander": 0.15, "color": "#8c8680", "alpha": 0.4, "thickest": 0.2}
DUST = {"chance": 0.4, "falls": [{"seconds": 1.0, "ahead": -0.75}, {"seconds": 1.15, "ahead": 1.1}], "rises": {"seconds": 0.15, "ahead": 0.25},
        "count": 16, "around": 0.35, "life": [0.8, 1.5], "size": [0.35, 1.1], "speed": 1.4, "spread": 1.3, "drag": 2.5, "color": "#fff0d8", "alpha": 0.6, "thickest": 0.1}
# The blood that flies from one who dies, for the part `chance` of the deaths, `count` drops at once, away from the hero and `rise_degrees` up (tools/gen_blood_spray_sprites.py).
SPRAY = {"chance": 0.35, "count": 40, "height": 1.25, "around": 0.12, "life": [0.6, 1.0], "size": 0.13, "size_varies": 0.5, "speed": [1, 5], "rise_degrees": 35, "spread": 0.7,
         "gravity": 9.8, "stretch_seconds": 0.035, "color": "#b0140c"}
HOLE = {"inner": 1.4, "outer": 2.2}  # the hole's radius where it is whole, and where it ends
FIRE, CANDLE = "#ff9a45", "#ffb866"
SPELL_LIGHTS = 12
SPELLS = ("#5a8cff", "#b45aff", "#4dff7a", "#ff4d6a")
# A prop's half sizes across the floor, and its height, where it is solid.
SOLID = {"Barrel": (0.35, 0.35, 0.9), "Crate_Wooden": (0.55, 0.58, 1.13), "Chest_Wood": (0.64, 0.38, 0.69), "Cauldron": (0.49, 0.47, 0.81),
         "CandleStick_Stand": (0.15, 0.15, 1.3), "Table_Large": None, "Bookcase_2": None}
PROPS = [("Barrel", -19.3, -15.3, 0), ("Barrel", -18.4, -15.4, 40), ("Crate_Wooden", -19.2, -13.9, 12), ("Barrel", -8.4, 1.6, 0),
         ("Crate_Wooden", -8.1, 3.0, 8), ("Chest_Wood", 0, -6.2, 0), ("Cauldron", 11.5, 3.5, 0), ("Skull", 1.8, -5.9, 30), ("Skull", -5.2, 6.4, 200),
         ("Vase_Rubble_Medium", 4.2, 4.6, 0), ("Vase_Rubble_Medium", -3.6, -3.4, 90), ("Coin_Pile", 0.9, -5.6, 0), ("Barrel", 14.3, -6.2, 0),
         ("Crate_Wooden", 13.1, -6.1, 80), ("Barrel", -2.6, 9.7, 0), ("Skull", 6.5, 9.0, 120), ("Coin_Pile", -14.6, -6.0, 0)]
STANDS = [(-5.5, -4.5), (5.5, -4.5), (-5.5, 4.2), (5.8, 5.6), (-11.8, -3), (12.2, -3.5), (0, 6.6), (-1.5, -10), (6, -11), (-8, -11), (13.5, 7), (-12.5, 6.5),
          (-14, 1.5), (-6.5, 12.5), (0.5, 13), (6.5, 12.3), (16, 2), (2.8, 3.2), (-2.6, -1.4), (6.2, -1.6), (-16, 9)]
FLOOR_CANDLES = [(-1.2, -6.3), (1.3, -6.4), (-8.3, 5.4), (-8.4, 7.6), (9.7, 2.4), (9.6, 5.2), (-2.2, 9.7), (2.3, 9.6), (4.3, -6.4), (-4.4, -6.4),
                 (3.4, 0.2), (-3.2, 1.4), (7.3, 1.2), (-6.6, -1.2), (2.6, -3.8), (-7.6, 0.6), (7.9, 4.4), (-4.6, 3.2), (0.2, -8.6), (-6.2, -9), (4.2, -9.2),
                 (5.2, 8.2), (-4.9, 8.8), (1.4, 4.9), (-10.6, -1.2), (10.8, -0.6), (-10.4, 3.4), (11.2, 5.8), (-7.4, -4.6), (7.6, -4.4),
                 (-0.8, 2.9), (4.6, 2.2), (-1.9, -4.9), (8.2, 7.1), (-7.2, 9.6)]
# The hero's own light, which goes with it: a spot straight down from over the hero, a little toward the camera, that casts shadows. Its cone
# is in radians from its direction: whole inside the first, none past the second.
HERO = {"offset": [0.4, 4.5, 0.4], "color": "#ffd09a", "intensity": 54, "range": 12, "cone": [0.35, 0.85], "casts": True}
# Where a piece burns, on it: the torch's bowl, and each wick.
FLAMES = {"Torch_Metal": [[0, 0.3, 0.29]], "Candle_1": [[0, 0.15, 0]],
          "CandleStick_Stand": [[-0.29, 1.32, 0.01], [-0.22, 1.32, 0.2], [0.32, 1.32, -0.02], [0.21, 1.32, -0.2],
                                [0, 1.3, 0.31], [0, 1.3, -0.31], [-0.22, 1.28, -0.22], [0.22, 1.28, 0.22]]}


def rounded(values):
    return [round(v, 3) for v in values]


def hall():
    """Returns the wall pieces, the solid boxes, and the places of the torches on the walls."""
    walls, solids, torches = [], [], []
    for run, (x, z, count, faces, doors) in enumerate(RUNS):
        for i in range(count):
            along = i * 2 + 1
            at = (x + along, z) if faces == "z" else (x, z + along)
            yaw = 0 if faces == "z" else 90
            walls.append({"piece": ARCH if i in doors else STRAIGHT, "at": rounded((at[0], 0, at[1])), "yaw_degrees": yaw,
                          "opens": run >= OUTER})
            # The part of the wall that stands on each side of a doorway, or the whole.
            for a, b in ((-1, -DOOR), (DOOR, 1)) if i in doors else ((-1, 1),):
                mid, half = (a + b) / 2, (b - a) / 2
                center = (at[0] + mid, TALL / 2, at[1] - THICK / 2) if faces == "z" else (at[0] - THICK / 2, TALL / 2, at[1] + mid)
                size = (half * 2, TALL, THICK) if faces == "z" else (THICK, TALL, half * 2)
                solids.append({"center": rounded(center), "size": rounded(size)})
            if i % 2 == (1 if count > 5 else 0) and i not in doors:
                torches.append((at, yaw, run >= OUTER))
    # The near edges have a low wall, which the camera sees over; its solid is the box that isn't drawn.
    walls += [{"piece": "Wall_Low", "at": [x, 0, SOUTH], "yaw_degrees": 180, "opens": False} for x in range(WEST + 1, EAST + 1, 2)]
    walls += [{"piece": "Wall_Low", "at": [EAST, 0, z], "yaw_degrees": -90, "opens": False} for z in range(NORTH + 1, SOUTH + 1, 2)]
    return walls, solids, torches


def light(kind, at, color, intensity, reach, chance, flicker):
    return {"kind": kind, "at": rounded(at), "color": color, "intensity": intensity, "range": reach,
            "flicker": {"depth": flicker, "rate": round(chance.uniform(2.2, 3.4), 2), "phase": round(chance.random(), 3)} if flicker else None}


def lights(torches, chance):
    out, props = [], []
    for (x, z), yaw, opens in torches:
        props.append({"piece": "Torch_Metal", "at": rounded((x, 1.7, z)), "yaw_degrees": yaw, "opens": opens})
        out.append(light("torch", (x, 2.3, z + 0.42) if yaw == 0 else (x + 0.42, 2.3, z), FIRE, 14, 7, chance, 0.35))
    for x, z in STANDS:
        props.append({"piece": "CandleStick_Stand", "at": rounded((x, 0, z)), "yaw_degrees": 0})
        out.append(light("stand", (x, 1.6, z), CANDLE, 6, 5, chance, 0.2))
    for x, z in FLOOR_CANDLES:
        props.append({"piece": "Candle_1", "at": rounded((x, 0, z)), "yaw_degrees": 0})
        out.append(light("candle", (x, 0.32, z), CANDLE, 1.6, 3, chance, 0.2))
    for i in range(SPELL_LIGHTS):
        # Spell lights go around: the first ones near the hero's start, the others farther out.
        away, turn = 2.5 + 6 * math.sqrt(i / SPELL_LIGHTS), i * 2.39996
        x, z = START[0] + away * math.cos(turn), START[2] + away * math.sin(turn) * 0.8
        one = light("spell", (x, 0.9, z), SPELLS[i % len(SPELLS)], 4, 4.5, chance, 0)
        one["path"] = {"radius": round(chance.uniform(0.8, 2.4), 2), "seconds": round(chance.uniform(3, 7), 2) * chance.choice((-1, 1)),
                       "phase": round(chance.random(), 3)}
        out.append(one)
    # The torches nearest the hero cast, and stay the ones that do.
    near = sorted((o for o in out if o["kind"] == "torch"), key=lambda o: math.dist((o["at"][0], o["at"][2]), (START[0], START[2])))
    out.sort(key=lambda o: math.dist((o["at"][0], o["at"][2]), (START[0], START[2])))
    for o in out:
        o["casts"] = any(o is n for n in near[:CASTING])
    return out, props


def in_view(all_lights, x, z):
    """Returns how many lights' ranges reach the camera's view with the hero at a place: 16:9, the camera M1's."""
    eye = (x + 7 * math.sin(math.pi / 4), START[1] + 0.9 + 10, z + 7 * math.cos(math.pi / 4))
    ahead = (x - eye[0], 0.9 - eye[1], z - eye[2])
    size = math.hypot(*ahead)
    f = [v / size for v in ahead]
    r = (-f[2] / math.hypot(f[0], f[2]), 0, f[0] / math.hypot(f[0], f[2]))
    u = (r[1] * f[2] - r[2] * f[1], r[2] * f[0] - r[0] * f[2], r[0] * f[1] - r[1] * f[0])
    half = 0.87 / 2
    wide = math.atan(math.tan(half) * 16 / 9)
    count = 0
    for o in all_lights:
        reach = o["range"] + (o["path"]["radius"] if "path" in o else 0) * -1  # wherever it is on its way around
        d = [a - b for a, b in zip(o["at"], eye)]
        a, b, c = (sum(p * q for p, q in zip(d, v)) for v in (f, r, u))
        if all(s * math.cos(t) - a * math.sin(t) <= reach for s, t in ((b, wide), (-b, wide), (c, half), (-c, half))):
            count += 1
    return count


def outside(x, z, box):
    c, s = box["center"], box["size"]
    return math.hypot(max(abs(x - c[0]) - s[0] / 2, 0), max(abs(z - c[2]) - s[2] / 2, 0))


def main():
    parser = arguments.Parser(__doc__, __file__)
    parser.add_argument("--plan", metavar="PNG", help="also draw it from above, there")
    args = parser.parse()
    if args.plan:
        parser.require("PIL")
    chance = random.Random(SEED)
    walls, solids, torches = hall()
    lit, holders = lights(torches, chance)
    props = [{"piece": n, "at": rounded((x, 0, z)), "yaw_degrees": yaw} for n, x, z, yaw in PROPS] + holders
    for p in props:
        half = SOLID.get(p["piece"])
        if half:
            wide = max(half[0], half[1]) if p["yaw_degrees"] % 180 else half[0]
            deep = max(half[0], half[1]) if p["yaw_degrees"] % 180 else half[1]
            tall = half[2]
            solids.append({"center": rounded((p["at"][0], tall / 2, p["at"][2])), "size": rounded((wide * 2, tall, deep * 2))})
    unseen = [{"center": [EAST + 0.25, 1.5, 0], "size": [0.5, 3, SOUTH - NORTH]}, {"center": [0, 1.5, SOUTH + 0.25], "size": [EAST - WEST, 3, 0.5]}]

    faults = []
    step, seen, todo = 0.25, set(), [(round(START[0] / 0.25), round(START[2] / 0.25))]
    while todo:
        c = todo.pop()
        x, z = c[0] * step, c[1] * step
        if c in seen or not (WEST + RADIUS < x < EAST - RADIUS and NORTH + RADIUS < z < SOUTH - RADIUS):
            continue
        if all(outside(x, z, b) >= RADIUS for b in solids):
            seen.add(c)
            todo += [(c[0] + 1, c[1]), (c[0] - 1, c[1]), (c[0], c[1] + 1), (c[0], c[1] - 1)]
    places, row = [], 0
    z = NORTH + 1.0
    while z < SOUTH - 0.8:
        x = WEST + 1.0 + (APART / 2 if row % 2 else 0)
        while x < EAST - 0.8:
            away = math.hypot(x - START[0], z - START[2])
            if away >= CLEAR and all(outside(x, z, b) >= 2 * RADIUS for b in solids):
                if (round(x / step), round(z / step)) in seen:
                    places.append((away, x, z))
                else:
                    faults.append(f"no way to the hero from {x:.1f}, {z:.1f}")
            x += APART
        z += APART * math.sqrt(3) / 2
        row += 1
    places = sorted(places)[:COUNT]
    if len(places) < COUNT:
        faults.append(f"room for {len(places)} monsters of {COUNT}")
    counts = [in_view(lit, START[0] + a * WANDER / 4, START[2] + b * WANDER / 4) for a in range(-4, 5) for b in range(-4, 5) if math.hypot(a, b) <= 4]
    print(f"{len(lit)} lights, {min(counts)} to {max(counts)} in view within {WANDER:g} m of the start")
    if min(counts) < IN_VIEW:
        faults.append(f"{min(counts)} lights in view of {IN_VIEW}")
    if faults:
        sys.exit("\n".join(faults))

    dressed = json.load(open(os.path.join(ROOT, "assets", "m3.json")))["monsters"]
    monsters = [{"feet": [round(x, 2), 0, round(z, 2)], **{k: v for k, v in m.items() if k != "feet"}} for (_, x, z), m in zip(places, dressed)]
    data = {
        "note": "M4's shared data, written by tools/gen_keep_data.py; docs/SPEC.md says how it is read.",
        "floor": {"piece": "Flagstones", "size": 8, "from": [WEST + 4, 0, NORTH + 4], "to": [EAST - 4, 0, SOUTH - 4]},
        "walls": walls, "props": props, "hole": HOLE, "flames": FLAMES, "solids": solids, "unseen": unseen,
        "ambient": {"color": "#294299", "intensity": 0.05}, "exposure": 0, "background": "#04060c",
        "bloom": {"strength": 0.5, "threshold": 1, "radius": 0.5}, "grading": {"contrast": 1, "saturation": 1, "filter": "#ffffff"},
        "decals": DECALS, "smoke": SMOKE, "dust": DUST, "spray": SPRAY,
        "hero_light": HERO, "lights": lit, "hero_start": START, "swap_every_seconds": 0.25, "monsters": monsters}
    with open(os.path.join(ROOT, "assets", "m4.json"), "w") as f:
        rows = [f'\t"{k}": ' + ("[\n" + ",\n".join("\t\t" + json.dumps(v) for v in value) + "\n\t]" if isinstance(value, list) and value and isinstance(value[0], dict)
                                else json.dumps(value)) for k, value in data.items()]
        f.write("{\n" + ",\n".join(rows) + "\n}\n")
    print(f"{len(walls)} walls, {len(props)} props, {len(solids)} solids, the farthest monster {places[-1][0]:.1f} m away")
    if args.plan:
        plan(args.plan, data)


def plan(path, data):
    from PIL import Image, ImageDraw
    k = 24
    image = Image.new("RGB", ((EAST - WEST) * k, (SOUTH - NORTH) * k), "#3a3d45")
    draw = ImageDraw.Draw(image)

    def dot(x, z, r, **more):
        x, z = (x - WEST) * k, (z - NORTH) * k
        draw.ellipse([x - r * k, z - r * k, x + r * k, z + r * k], **more)
    for o in data["lights"]:
        dot(o["at"][0], o["at"][2], o["range"], outline=o["color"])
    for b in data["solids"]:
        c, s = b["center"], b["size"]
        draw.rectangle([(c[0] - s[0] / 2 - WEST) * k, (c[2] - s[2] / 2 - NORTH) * k, (c[0] + s[0] / 2 - WEST) * k, (c[2] + s[2] / 2 - NORTH) * k], fill="#c9a36a")
    for o in data["lights"]:
        dot(o["at"][0], o["at"][2], 0.3 if o["casts"] else 0.15, fill=o["color"])
    for m in data["monsters"]:
        dot(m["feet"][0], m["feet"][2], RADIUS, fill="#e05a4a")
    dot(START[0], START[2], RADIUS, fill="#4aa8ff")
    image.save(path)


if __name__ == "__main__":
    main()
