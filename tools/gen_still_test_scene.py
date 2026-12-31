#!/usr/bin/env python3
"""Writes assets/m4_still.json, M4's still test (docs/SPEC.md, "The still test"): the hero's places, the zombies' and the stains', which both
engines draw alike. The places are drawn from one seed, so the file is the same each time.

    python3 tools/gen_still_test_scene.py

A view's hero stands clear of the hall's solids, with every wall out of the way of the straight lines from the camera to it, so none opens.
The zombies stand near the views, clear of the solids, of each other and of each view's hero."""
import json
import math
import random
from pathlib import Path

import arguments

ASSETS = Path(__file__).resolve().parents[1] / 'assets'
VIEWS, ZOMBIES, STAINS = 10, 50, 24
# The camera's place from the hero's middle (docs/SPEC.md, M1): 10 m up and 7 m back, turned 45 degrees.
UP, BACK = 10, 7
BODY, HEIGHT = .4, 1.8
# How far from the hall's middle a view's hero stands at most, and how widely the zombies are spread about it.
REACH, SPREAD = 5, 4.5
CLIPS = [('Zombie_Idle', 12), ('Zombie_Walk', 14), ('Zombie_Run', 24)]


def hits(a, b, box, wider):
    """Whether the straight line from a to b meets a box, wider by so much to each side."""
    least, most = 0., 1.
    for axis in range(3):
        half = box['size'][axis] / 2 + wider
        low, high = box['center'][axis] - half, box['center'][axis] + half
        way = b[axis] - a[axis]
        if abs(way) < 1e-9:
            if not low <= a[axis] <= high:
                return False
            continue
        t, u = sorted(((low - a[axis]) / way, (high - a[axis]) / way))
        least, most = max(least, t), min(most, u)
        if least > most:
            return False
    return True


def main():
    arguments.Parser(__doc__, __file__).parse()
    keep = json.loads((ASSETS / 'm4.json').read_text())
    chance = random.Random(4)
    solids = keep['solids']

    def clear(x, z, room):
        foot, head = (x, .2, z), (x, HEIGHT, z)
        return not any(hits(foot, head, box, room) for box in solids)

    def seen(x, z):
        turn = math.pi / 4
        eye = (x + BACK * math.sin(turn), HEIGHT / 2 + UP, z + BACK * math.cos(turn))
        return not any(hits(eye, (x + dx, y, z + dz), box, .1) for box in solids for y in (.1, 1.7) for dx in (-.4, .4) for dz in (-.4, .4))

    # The first view is the fight's start, and each one after it the place farthest from those before.
    start = keep['hero_start']
    views = [(start[0], start[2])]
    places = [(x / 2, z / 2) for x in range(-2 * REACH, 2 * REACH + 1) for z in range(-2 * REACH, 2 * REACH + 1)]
    places = [p for p in places if clear(*p, BODY + .2) and seen(*p)]
    while len(views) < VIEWS:
        views.append(max(places, key=lambda p: min(math.dist(p, v) for v in views)))

    zombies = []
    while len(zombies) < ZOMBIES:
        p = (round(chance.gauss(0, SPREAD), 2), round(chance.gauss(0, SPREAD), 2))
        if clear(*p, BODY) and all(math.dist(p, q) >= .95 for q in zombies) and all(math.dist(p, v) >= 1.3 for v in views):
            zombies.append(p)
    clips = [clip for clip, count in CLIPS for _ in range(count)]
    chance.shuffle(clips)

    decals, stains = keep['decals'], []
    scorches = [(one['at'][0], one['at'][2]) for one in decals['scorches']]
    while len(stains) < STAINS:
        p = (round(chance.gauss(0, SPREAD), 2), round(chance.gauss(0, SPREAD), 2))
        if not clear(*p, .5) or any(math.dist(p, (s['at'][0], s['at'][2])) < 1.2 for s in stains) or any(math.dist(p, s) < 1.8 for s in scorches):
            continue
        kind = decals['hit' if len(stains) % 3 else 'death']
        stains.append({'picture': chance.choice(kind['pictures']), 'at': [p[0], 0, p[1]], 'size': round(chance.uniform(*kind['size']), 2),
                       'yaw_degrees': chance.randrange(360)})

    def row(value):
        return '\t\t' + json.dumps(value)

    monsters = [{'feet': [x, 0, z], 'yaw_degrees': chance.randrange(360), 'clip': clip, 'seconds': round(chance.uniform(0, 2), 2),
                 'blood': chance.choice([0, 0, 1, 3, 5, 7]), 'side': chance.randrange(8)} for (x, z), clip in zip(zombies, clips)]
    text = ('{\n\t"note": "M4\'s still test, written by tools/gen_still_test_scene.py; docs/SPEC.md says how it is read.",\n'
            '\t"settle_frames": 60,\n\t"timed_frames": 240,\n\t"hero": {"clip": "Sword_Idle", "seconds": 0},\n'
            '\t"views": [\n' + ',\n'.join(row({'hero': [x, 0, z], 'yaw_degrees': chance.randrange(360)}) for x, z in views)
            + '\n\t],\n\t"monsters": [\n' + ',\n'.join(map(row, monsters)) + '\n\t],\n\t"stains": [\n' + ',\n'.join(map(row, stains)) + '\n\t]\n}\n')
    (ASSETS / 'm4_still.json').write_text(text)
    print(f'{len(places)} places for a view; views {views}')


if __name__ == '__main__':
    main()
