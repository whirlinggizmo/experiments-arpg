#!/usr/bin/env python3
"""Replaces a Quaternius pack's four runs with eight, made from its Run and Run_Back by tools/steer_clip.py.

    python3 tools/make_runs.py <pack>/Animations.glb --pack female
    python3 tools/make_runs.py <pack>/Animations.glb --pack male

The runs are Run_Forward, Run_ForwardRight, Run_Right, Run_BackwardRight, Run_Backward, Run_BackwardLeft, Run_Left and
Run_ForwardLeft. Each is its source run with the hips turned toward its direction (into the travel ahead and to the sides,
against it on the backward diagonals), the chest following part of the turn, the head kept ahead; leaned into the travel,
its stride lengthened to the hero's run speed (4.2 m/s), and played 1.3889 times as fast, so every run's cycle is 0.6 s.
A lifted foot's ankle is held between 95 and 115 degrees. The pack's Run_Left and Run_Right are replaced, and its Run and
Run_Back dropped once the eight are made.

The file is expected as tools/loop_clips.py, tools/reparent_feet.py and tools/align_clips.py leave it: each pack's stride
figures were measured on its clips so edited. A contributor's tool: the suite's engines read the file it writes, not the
tool. Python's standard library alone.
"""
import argparse
import os
import subprocess
import sys

from reparent_feet import Glb
from steer_clip import find

# Each run: its source, the hips' turn (degrees, anticlockwise from above), the chest's share of it, and the lean (degrees
# ahead and to the right of the facing).
RUNS = [
    ("Forward", "Run", 0, 0.0, 13.0, 0.0),
    ("ForwardRight", "Run", -45, 0.5, 8.0, 8.3),
    ("Right", "Run", -90, 0.5, -2.0, 5.8),
    ("BackwardRight", "Run_Back", 45, 0.3, -30.4, 6.1),
    ("Backward", "Run_Back", 0, 0.0, -30.9, 0.0),
    ("BackwardLeft", "Run_Back", -45, 0.3, -30.4, -6.5),
    ("Left", "Run", 90, 0.5, -2.0, -6.2),
    ("ForwardLeft", "Run", 45, 0.5, 8.0, -8.7),
]
# Each pack's stride, kept of Run's and of Run_Back's, so the runs come to the hero's run speed.
STRIDES = {"female": {"Run": 1.045, "Run_Back": 1.032}, "male": {"Run": 1.064, "Run_Back": 1.034}}
SPEED = 1.3889


def main():
    parser = argparse.ArgumentParser(description="Replaces a Quaternius pack's four runs with eight.")
    parser.add_argument("file")
    parser.add_argument("--pack", choices=sorted(STRIDES), required=True)
    options = parser.parse_args()
    steer = os.path.join(os.path.dirname(os.path.abspath(__file__)), "steer_clip.py")
    for name, source, turn, chest, ahead, right in RUNS:
        subprocess.run([sys.executable, steer, options.file, source, "Run_" + name, "--steer", "0", "--turn", str(turn),
                        "--chest", str(chest), "--stride", str(STRIDES[options.pack][source]), "--speed", str(SPEED),
                        "--lean", str(ahead), str(right), "--ankle", "115", "--ankle-min", "95"], check=True)
    glb = Glb(options.file)
    for source in ("Run", "Run_Back"):
        glb.json["animations"].remove(find(glb.json, source))
    glb.repack()
    glb.write(options.file)
    print(f"{options.file}: eight runs made, Run and Run_Back dropped")


if __name__ == "__main__":
    main()
