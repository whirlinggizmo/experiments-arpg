# The lich

A boss for M5, original to this suite: by Whirling Gizmo, AI-assisted, CC0 1.0. [libwgf/lich](../../../libwgf/lich/) shows him in M4's hall.

**build_lich.py is his source.** It makes him from nothing: his body, 60 joints, 9 clips, and their events. The .blend files are what it
last made, to look at him in Blender: **each run overwrites them**, so a change made by hand there is lost unless it is made in the script.

| Files | What they are |
| --- | --- |
| lich.glb, lich.blend | 25k triangles, for a close camera |
| lich_low.glb, lich_low.blend | 9k triangles, for the game's camera, on the same joints and clips |
| lich_shadow.glb, lich_shadow_low.glb | the simple mesh that casts his shadow, on the same joints |

To build both, with Blender 5.1 (`WGF_HOME` as in libwgf's README; its exporter writes the .glb files, and isn't installed in your Blender). `python3 build_lich.py --help` lists
its options:

```sh
export WGF_HOME=<libwgf>/dist
blender -b --factory-startup -P build_lich.py
blender -b --factory-startup -P build_lich.py -- --low
```

## Events

Markers on his clips, which the .glb files have as `extras` (`"event.hit": 1.166667`). Their times are `EVENTS` in the script, and a build
stops if one is missing from the file.

| Event | On | What it means |
| --- | --- | --- |
| `hit`, `smash` | slam, combo | the staff strikes the floor |
| `swing`, `swing.end` | combo, thrust | the staff's head trails fire between them |
| `raise`, `release` | summon | the horde rises, and he lets go |
| `swell`, `burst`, `dark` | death | the fire gathers, breaks out of him, and his eyes go out |
| `done` | all but idle, move and death | he may go back to what he was doing |
| `fx.NAME@JOINT`, `fx.NAME@JOINT:floor` | slam, combo, death | spawn the prefab NAME of assets/effects/lich.scene at that joint, or on the floor below it |

The `fx.` names are this suite's convention: the game reads them (`spawn` in libwgf/lich/main.js). The rings of his slam, his combo's smash
and his death are the scene file's. The fire on his shard, his staff's trail and the fire that gathers in him are made by that page's code,
since they follow him.
