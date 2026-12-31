"""Makes the dungeon kit's pieces matte, in place: stone, not satin.

    python3 tools/matte_dungeon.py [--check]

KayKit's pieces have a roughness of 0.45, which puts a sheen on every edge under a strong sun. This sets each file's material to ROUGHNESS,
changing nothing else. --check changes nothing, and exits with 1 unless every piece has it.
"""
import glob
import json
import os
import struct
import sys

import arguments

parser = arguments.Parser(__doc__, __file__)
parser.add_argument("--check", action="store_true", help="change nothing, and exit with 1 unless every piece has it")
args = parser.parse()

ROUGHNESS = 0.9
folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/dungeon")
files = sorted(glob.glob(os.path.join(folder, "*.glb")))
other = 0
for path in files:
    with open(path, "rb") as f:
        data = f.read()
    length = struct.unpack("<I", data[12:16])[0]
    model = json.loads(data[20:20 + length])
    surfaces = [m["pbrMetallicRoughness"] for m in model["materials"]]
    if all(s.get("roughnessFactor") == ROUGHNESS for s in surfaces):
        continue
    other += 1
    if args.check:
        continue
    for s in surfaces:
        s["roughnessFactor"] = ROUGHNESS
    text = json.dumps(model, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    rest = data[20 + length:]
    with open(path, "wb") as f:
        f.write(data[:8] + struct.pack("<II", 20 + len(text) + len(rest), len(text)) + b"JSON" + text + rest)
print(f"{len(files)} pieces, {other} " + ("not at" if args.check else "set to"), ROUGHNESS)
sys.exit(1 if args.check and other else 0)
