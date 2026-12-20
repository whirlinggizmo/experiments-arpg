#!/usr/bin/env python3
"""Adds a run made from another to a glTF binary (.glb) of Quaternius's clips, turned toward another direction.

    python3 tools/steer_clip.py <pack>/Animations.glb Run Run_Right --steer 0 --turn -90 --chest 0.5 --stride 1.045 \\
        --speed 1.3889 --lean -2 5.8 --ankle 115 --ankle-min 95

The hips are turned about the vertical by --turn degrees (anticlockwise from above), the legs with them, the waist halfway
back and the chest by --chest of the turn; the neck takes the chest's turn back out, so the head keeps its facing. Each
ankle's reach about its mean place under the hips can also be turned by --steer degrees, kept by --stride, and its mean
place turned with it (--stance). Each leg's thigh and shin are turned to put the ankle there (two bones' inverse
kinematics, the knee in its plane, a soft limit near full reach), the foot keeping its turn in the world. --lean leans the
body above the waist, --ankle and --ankle-min hold a lifted foot's ankle within those angles, --spread keeps the ankles
apart, and --speed retimes the clip. Every other channel is the clip's own. A clip of the new name is replaced.

The bind pose is read from a piece beside the clips (the Casual outfit's Casual_Body.glb). A contributor's tool: the suite's
engines read the file it writes, not the tool. Python's standard library alone. tools/make_runs.py runs it for each of the
eight runs.
"""
import argparse
import glob
import math
import os

from reparent_feet import Glb, compose, parents, posed, qinv, qmul, qnorm, qrot

PREFIX = "CharacterArmature|"


def find(document, name):
    """Returns the clip of that name (with or without the armature's prefix), or None."""
    for animation in document.get("animations", []):
        if animation["name"] in (name, PREFIX + name):
            return animation
    return None


def between(a, b):
    """Returns the shortest rotation turning direction a onto direction b."""
    la, lb = math.sqrt(sum(c * c for c in a)), math.sqrt(sum(c * c for c in b))
    a, b = tuple(c / la for c in a), tuple(c / lb for c in b)
    cross = (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
    dot = sum(x * y for x, y in zip(a, b))
    if dot < -0.999999:
        axis = (1.0, 0.0, 0.0) if abs(a[0]) < 0.9 else (0.0, 1.0, 0.0)
        cross = (a[1] * axis[2] - a[2] * axis[1], a[2] * axis[0] - a[0] * axis[2], a[0] * axis[1] - a[1] * axis[0])
        return qnorm(cross + (0.0,))
    return qnorm(cross + (1.0 + dot,))


def matrix_rotation(m):
    """Returns the rotation of a column-major 4x4 matrix (its scale taken out) as a quaternion."""
    columns = [m[0:3], m[4:7], m[8:11]]
    columns = [tuple(c / math.sqrt(sum(x * x for x in col)) for c in col) for col in columns]
    r = [[columns[j][i] for j in range(3)] for i in range(3)]
    trace = r[0][0] + r[1][1] + r[2][2]
    if trace > 0:
        s = math.sqrt(trace + 1) * 2
        q = ((r[2][1] - r[1][2]) / s, (r[0][2] - r[2][0]) / s, (r[1][0] - r[0][1]) / s, s / 4)
    elif r[0][0] > r[1][1] and r[0][0] > r[2][2]:
        s = math.sqrt(1 + r[0][0] - r[1][1] - r[2][2]) * 2
        q = (s / 4, (r[0][1] + r[1][0]) / s, (r[0][2] + r[2][0]) / s, (r[2][1] - r[1][2]) / s)
    elif r[1][1] > r[2][2]:
        s = math.sqrt(1 + r[1][1] - r[0][0] - r[2][2]) * 2
        q = ((r[0][1] + r[1][0]) / s, s / 4, (r[1][2] + r[2][1]) / s, (r[0][2] - r[2][0]) / s)
    else:
        s = math.sqrt(1 + r[2][2] - r[0][0] - r[1][1]) * 2
        q = ((r[0][2] + r[2][0]) / s, (r[1][2] + r[2][1]) / s, s / 4, (r[1][0] - r[0][1]) / s)
    return qnorm(q)


def bind_rotations(glb):
    """Returns each skinned bone's rotation in the world at bind, by name, from the skin's inverse bind matrices."""
    skin = glb.json["skins"][0]
    names = [node.get("name") for node in glb.json["nodes"]]
    return {names[joint]: qinv(matrix_rotation(ibm)) for joint, ibm in zip(skin["joints"], glb.read(skin["inverseBindMatrices"]))}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("file")
    parser.add_argument("clip")
    parser.add_argument("name")
    parser.add_argument("--steer", type=float, required=True)
    parser.add_argument("--turn", type=float, default=0.0, help="degrees the hips are turned about the vertical (as --steer, "
                        "anticlockwise from above), the legs with them; the waist turns half back and the chest the rest, so the "
                        "chest keeps its facing")
    parser.add_argument("--chest", type=float, default=0.0, help="the fraction of the hips' turn the chest follows (the "
                        "waist halfway between; the head keeps its own facing)")
    parser.add_argument("--stance", action="store_true", help="turns each ankle's mean place about the hips with the "
                        "stride, so the feet run on lines a stance apart across the travel, not across the hips")
    parser.add_argument("--stride", type=float, default=1.0, help="the fraction kept of each ankle's reach about its mean place")
    parser.add_argument("--speed", type=float, default=1.0, help="plays the clip this many times as fast")
    parser.add_argument("--lean", type=float, nargs=2, default=(0.0, 0.0), metavar=("AHEAD", "RIGHT"), help="degrees the "
                        "body above the waist leans ahead and to the right (the facing's, not the hips')")
    parser.add_argument("--ankle", type=float, help="degrees the ankle may point at most (the toes from the shin's line, 90 "
                        "square) while its foot is off the ground, eased in over the first 6 cm of lift")
    parser.add_argument("--ankle-min", type=float, help="degrees the ankle is at least (toes from the shin's line, 90 square) "
                        "while its foot is off the ground, eased in over the first 6 cm of lift: a raised foot isn't hooked up")
    parser.add_argument("--spread", type=float, default=0.0, help="the least distance kept between the ankles across the "
                        "hips, a fraction of the leg's length (the raised foot moved, so a planted one doesn't slide)")
    options = parser.parse_args()
    glb = Glb(options.file)
    document = glb.json
    names = [n.get("name") for n in document["nodes"]]
    index = {n: i for i, n in enumerate(names)}
    up = parents(document)
    source = find(document, options.clip)
    times_input = max((len(glb.read(s["input"])), s["input"]) for s in source["samplers"])[1]
    times = [t[0] for t in glb.read(times_input)]
    period = len(times) - 1

    def world(node, time):
        chain = []
        while node is not None:
            chain.append(node)
            node = up.get(node)
        transform = ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0, 1.0), (1.0, 1.0, 1.0))
        for n in reversed(chain):
            transform = compose(transform, posed(glb, source, n, time))
        return transform

    body = index["Body"]
    legs = [tuple(index[f"{b}.{side}"] for b in ("UpperLeg", "LowerLeg", "Foot")) for side in ("L", "R")]
    angle = math.radians(options.steer)
    cos, sin = math.cos(angle), math.sin(angle)
    hips_bone, abdomen, torso, root = index["Hips"], index["Abdomen"], index["Torso"], up[body]
    chest, neck = index["Chest"], index["Neck"]
    poses = [{n: world(n, t) for n in (root, body, hips_bone, abdomen, torso, chest, neck) + legs[0] + legs[1]} for t in times]
    # The hips turned about the vertical through them, the legs with them; the waist half back, the chest as it was.
    yaw = (0.0, math.sin(math.radians(options.turn) / 2), 0.0, math.cos(math.radians(options.turn) / 2))
    # The waist turns halfway between the hips and the chest, the chest a fraction of the hips' turn.
    waist_by = math.radians(options.turn) * (1 + options.chest) / 2
    chest_by = math.radians(options.turn) * options.chest
    half = (0.0, math.sin(waist_by / 2), 0.0, math.cos(waist_by / 2))
    chest_turn = (0.0, math.sin(chest_by / 2), 0.0, math.cos(chest_by / 2))
    upper_body = {body: [], abdomen: [], torso: [], neck: []}
    # The lean: about the facing's left (+x), a positive turn takes the up ahead (+z); about its ahead, to the right (-x).
    ahead_by, right_by = (math.radians(v) for v in options.lean)
    tilt = qmul((0.0, 0.0, math.sin(right_by / 2), math.cos(right_by / 2)), (math.sin(ahead_by / 2), 0.0, 0.0, math.cos(ahead_by / 2)))
    for p in poses:
        centre = p[body][0]
        for n in (body, hips_bone) + legs[0] + legs[1]:
            place = qrot(yaw, [c - o for c, o in zip(p[n][0], centre)])
            p[n] = (tuple(o + c for o, c in zip(centre, place)), qmul(yaw, p[n][1]), p[n][2])
        abdomen_world = qmul(tilt, qmul(half, p[abdomen][1]))
        upper_body[body].append(qnorm(qmul(qinv(p[root][1]), p[body][1])))
        upper_body[abdomen].append(qnorm(qmul(qinv(p[hips_bone][1]), abdomen_world)))
        torso_world = qmul(tilt, qmul(chest_turn, p[torso][1]))
        upper_body[torso].append(qnorm(qmul(qinv(abdomen_world), torso_world)))
        # The neck takes the lean and the chest's turn back out, so the head keeps its own turn in the world.
        chest_world = qmul(tilt, qmul(chest_turn, p[chest][1]))
        upper_body[neck].append(qnorm(qmul(qinv(chest_world), p[neck][1])))
    upper = math.dist(poses[0][legs[0][0]][0], poses[0][legs[0][1]][0])
    lower = math.dist(poses[0][legs[0][1]][0], poses[0][legs[0][2]][0])
    # Each ankle's mean level place under the hips over the cycle (y is up), and its lowest.
    means = [[sum(p[a][0][i] - p[body][0][i] for p in poses[:period]) / period for i in (0, 2)] for _, _, a in legs]
    lowest = [min(p[a][0][1] for p in poses[:period]) for _, _, a in legs]
    want = options.spread * (upper + lower)
    targets = []
    for p in poses:
        pair = []
        for (hip, knee, ankle), mean in zip(legs, means):
            a = p[ankle][0]
            x = (a[0] - p[body][0][0] - mean[0]) * options.stride
            z = (a[2] - p[body][0][2] - mean[1]) * options.stride
            # About +y, a positive turn takes +z (ahead) toward +x (the left).
            mx, mz = (mean[0] * cos + mean[1] * sin, -mean[0] * sin + mean[1] * cos) if options.stance else mean
            pair.append([p[body][0][0] + mx + x * cos + z * sin, a[1], p[body][0][2] + mz - x * sin + z * cos])
        if want:
            # The hips' left, level; the gap the left ankle is left of the right; eased toward the least wanted.
            left = [l - r for l, r in zip(p[legs[0][0]][0], p[legs[1][0]][0])]
            size = math.hypot(left[0], left[2])
            left = (left[0] / size, 0.0, left[2] / size)
            gap = sum((l - r) * c for l, r, c in zip(pair[0], pair[1], left))
            wanted = (gap + want + math.sqrt((gap - want) ** 2 + (want / 2) ** 2)) / 2
            heights = [max(t[1] - g, 0.0) for t, g in zip(pair, lowest)]
            total = sum(heights)
            shares = [h / total for h in heights] if total > 1e-9 else [0.5, 0.5]
            for t, share, sign in zip(pair, shares, (1.0, -1.0)):
                for i in (0, 2):
                    t[i] += sign * (wanted - gap) * share * left[i]
        targets.append(pair)
    out = {}
    short = [0]
    flattened = [0.0]
    # The bind pose: a piece's beside the clips' file (each pack's pieces share one).
    bound = bind_rotations(Glb(sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(options.file)), "Casual*", "Casual_Body.glb")))[0]))
    foot_bind = {index["Foot.L"]: bound["Foot.L"], index["Foot.R"]: bound["Foot.R"]}
    for side, (hip, knee, ankle) in enumerate(legs):
        rotations = {hip: [], knee: [], ankle: []}
        for p, pair in zip(poses, targets):
            h, k, a = (p[j][0] for j in (hip, knee, ankle))
            target = pair[side]
            to = [t - c for t, c in zip(target, h)]
            # Past nine tenths of the leg's reach the distance eases toward 0.98 of it (a soft limit), so a target out of
            # reach leaves the knee a little bent rather than locking it straight and snapping it back.
            wanted_distance = math.hypot(*to)
            knee_room = 0.98 * (upper + lower)
            ease_from = 0.9 * knee_room
            distance = wanted_distance if wanted_distance <= ease_from else ease_from + (knee_room - ease_from) * math.tanh(
                (wanted_distance - ease_from) / (knee_room - ease_from))
            distance = max(distance, abs(upper - lower) + 1e-6)
            if wanted_distance > knee_room:
                short[0] += 1
            ahead = [c / math.hypot(*to) for c in to]
            # The knee's side of the line from hip to ankle: its own, biased a little toward the hips' ahead (the left
            # hip less the right's, across the up), so a leg nearly straight doesn't flip its knee.
            across = [l - r for l, r in zip(p[legs[0][0]][0], p[legs[1][0]][0])]
            forward = (-across[2], 0.0, across[0])
            size = math.hypot(*forward)
            bend = [q - c + 0.05 * (upper + lower) * f / size for q, c, f in zip(k, h, forward)]
            along = sum(b * c for b, c in zip(bend, ahead))
            pole = [b - along * c for b, c in zip(bend, ahead)]
            pole = [c / math.hypot(*pole) for c in pole]
            cosine = (upper * upper + distance * distance - lower * lower) / (2 * upper * distance)
            sine = math.sqrt(max(0.0, 1 - cosine * cosine))
            new_knee = [c + upper * (cosine * d + sine * q) for c, d, q in zip(h, ahead, pole)]
            new_ankle = [c + distance * d for c, d in zip(h, ahead)]
            thigh = between([q - c for q, c in zip(k, h)], [q - c for q, c in zip(new_knee, h)])
            thigh_world = qmul(thigh, p[hip][1])
            shin = between(qrot(thigh, [q - c for q, c in zip(a, k)]), [q - c for q, c in zip(new_ankle, new_knee)])
            shin_world = qmul(shin, qmul(thigh, p[knee][1]))
            rotations[hip].append(qnorm(qmul(qinv(p[body][1]), thigh_world)))
            rotations[knee].append(qnorm(qmul(qinv(thigh_world), shin_world)))
            foot_world = p[ankle][1]
            if options.ankle is not None or options.ankle_min is not None:
                # The toes' direction (the foot's +z at bind) against the shin's; past the limit, the foot is turned back
                # about the ankle's hinge, by as much as the foot is up (all of it from 6 cm).
                toes = qrot(qmul(foot_world, qinv(foot_bind[ankle])), (0.0, 0.0, 1.0))
                shin_dir = [q - c for q, c in zip(new_ankle, new_knee)]
                size = math.hypot(*shin_dir)
                shin_dir = [c / size for c in shin_dir]
                angle = math.degrees(math.acos(max(-1.0, min(1.0, sum(a * b for a, b in zip(toes, shin_dir))))))
                up_by = min(1.0, max(0.0, (target[1] - lowest[side]) / 0.06))
                over = max(0.0, angle - options.ankle) * up_by if options.ankle is not None else 0.0
                if options.ankle_min is not None and angle < options.ankle_min:
                    # Turned the other way: a negative excess opens the ankle.
                    over = (angle - options.ankle_min) * up_by
                if abs(over) > 1e-6:
                    hinge = [shin_dir[1] * toes[2] - shin_dir[2] * toes[1], shin_dir[2] * toes[0] - shin_dir[0] * toes[2],
                             shin_dir[0] * toes[1] - shin_dir[1] * toes[0]]
                    size = math.hypot(*hinge)
                    if size > 1e-6:
                        half = math.radians(over) / 2
                        back = tuple(-c / size * math.sin(half) for c in hinge) + (math.cos(half),)
                        foot_world = qmul(back, foot_world)
                        flattened[0] = max(flattened[0], abs(over))
            rotations[ankle].append(qnorm(qmul(qinv(shin_world), foot_world)))
        out.update(rotations)
    if options.turn or any(options.lean):
        out.update(upper_body)
    for values in out.values():
        for i in range(1, len(values)):
            if sum(a * b for a, b in zip(values[i], values[i - 1])) < 0:
                values[i] = tuple(-c for c in values[i])
        values[-1] = values[0]
    animation = {"name": PREFIX + options.name, "channels": [], "samplers": []}
    written = set()
    timed = {}

    def retimed(input_):
        if options.speed == 1.0:
            return input_
        if input_ not in timed:
            timed[input_] = glb.add([(t[0] / options.speed,) for t in glb.read(input_)], "SCALAR", bounds=True)
        return timed[input_]
    for channel in source["channels"]:
        node, path = channel["target"]["node"], channel["target"]["path"]
        sampler = dict(source["samplers"][channel["sampler"]])
        if path == "rotation" and node in out:
            sampler = {"input": times_input, "output": glb.add(out[node], "VEC4"), "interpolation": "LINEAR"}
            written.add(node)
        sampler["input"] = retimed(sampler["input"])
        animation["samplers"].append(sampler)
        animation["channels"].append({"sampler": len(animation["samplers"]) - 1, "target": dict(channel["target"])})
    for node in out:
        if node not in written:
            animation["samplers"].append({"input": retimed(times_input), "output": glb.add(out[node], "VEC4"), "interpolation": "LINEAR"})
            animation["channels"].append({"sampler": len(animation["samplers"]) - 1, "target": {"node": node, "path": "rotation"}})
    there = find(document, options.name)
    if there is not None:
        document["animations"][document["animations"].index(there)] = animation
    else:
        document["animations"].append(animation)
    glb.repack()
    glb.write(options.file)
    print(f"{options.name}: {options.clip} steered {options.steer:+.0f} degrees, the hips turned {options.turn:+.0f}, the stride {options.stride:.2f}, {options.speed:.2f} times as fast, leaning {options.lean[0]:+.0f} ahead and {options.lean[1]:+.0f} right, the ankles at least {options.spread:.2f} of a leg "
          f"apart, {len(times)} keys; an ankle out of the leg's reach at {short[0]} of {2 * len(times)} leg poses, a foot's ankle eased up to {flattened[0]:.0f} degrees")


if __name__ == "__main__":
    main()
