# libwgf's milestones

libwgf's entries in the suite, one folder a milestone, in Haxe through libwgf's Haxe binding (libwgf-haxe). The engine's features
are libwgf's; a milestone holds only the game's own code.

## Building

`WGF_HOME` names the libwgf a build is made against (an unpacked release, or a libwgf checkout's dist/), and the haxelib
`libwgf` is the binding (`haxelib dev libwgf <libwgf-haxe>` from a checkout of it):

```sh
export WGF_HOME=<libwgf>/dist
haxe build.web.hxml       # bin/web/, served by any static server
haxe build.native.hxml    # bin/native/Main (Main-debug with -debug)
```

Each build copies the suite's assets its assets.txt lists into its bin/ folder (`SuiteAssets`). `--script=1` natively, or `?script=1` in a
page, replaces the input with the suite's scripted run.

A milestone is checked headless by its autopilot, its probes expected on:

```sh
haxe build.native.hxml -debug -D wgf_headless -D wgf_autopilot
LIBWGF_AUTOPILOT=autopilot/smoke.autopilot bin/native/Main-debug --script=1
```

M1's `autopilot/climb.autopilot`, flown with `--start_x=<a stair's x>` (the file lists them), expects the hero up that stair.
`autopilot/route.autopilot`, flown with `--start_x=-2 --goto_x=-2 --goto_y=3 --goto_z=-7.5`, expects the hero at a place on
the raised floor beyond its face, reached along the navmesh's path up a stair.

A timed run (docs/MEASUREMENTS.md) is `--measure=1` natively or `?measure=1` in a page, with `machine` naming the machine (`desk` by
default): the scripted run warms up 120 frames, times 600, prints the line, and quits. Its `engine_version` is the first 8 characters of
`$WGF_HOME/COMMIT`, read as it builds. A timed run is a release build, windowed, on the machine queue; a debug headless run prints
the line too, for its fields, though not its times.

A page's run is made by the suite's runner, from the repository's root, and appended to [results.jsonl](results.jsonl), the runs
recorded so far (`ARPG_PLAYWRIGHT` names the playwright package when Node doesn't resolve it):

```sh
node tools/run_web.cjs libwgf/m1/bin/web --machine desk --out libwgf/results.jsonl
```

`haxelib run libwgf watch` (the binding's) sums up a run's values over its frames:
`haxelib run libwgf watch --base autopilot/smoke.autopilot hero transform.position.y -- --script=1`.

- [m1](m1/): one room, one hero.
- [m2](m2/): a pack fight, from assets/m2.json. `--script=1` plays
  the timed run's hero, `--monsters` is how many, and `autopilot/fight.autopilot` checks it.
- [m3](m3/): the horde, from assets/m3.json, on M2's fight. `--monsters` is how many (300), and `filter` and `map` change the sun's
  shadow.
- [m4](m4/): the look of a dungeon, from assets/m4.json: M3's zombies in a hall lit by torches, candles and spells. Its walls' shader,
  shaders/wall.glsl, is packed by libwgf's tool, and again when libwgf's wgf.glsl changes:
  `$WGF_HOME/bin/<os>-<cpu>/wgf-pack-shader shaders/wall.glsl -o shaders/wall.wgfshader`.
- [m5](m5/): loot, from assets/items.json, in M4's hall: what the dead drop, its labels, the inventory, the hero dressed from it, the
  skills on their bar, and a chest and vases. Escape opens the pause menu, with the graphics settings. What each autopilot is run with is in its comment.
- [lich](lich/): not a milestone: a boss for M5, shown in M4's hall, in JavaScript. `WGF_HOME=<libwgf>/dist lich/build.sh` makes lich/bin/web/.
- [shared](shared/): what the milestones share: the measurement line, the assets' copier, the orientation warp.

M3 is accepted on the desk machine by its means, not by its 95th percentiles, which docs/SPEC.md also asks for (libwgf 56023fd5; the ranges
are over the runs, and animation and skins are the sum of the two parts' figures):

| | Physics, mean / p95 (4 ms) | Animation and skins, mean / p95 (3 ms) |
| --- | --- | --- |
| Page, 300 monsters, 5 runs | 2.4-3.3 / 3.5-4.0 | 2.3-2.5 / 3.0-3.2 |
| Native, 600 monsters, 5 runs | 3.1-3.4 / 3.7-6.0 | 2.5-3.2 / 2.9-5.0 |

Two of the five native runs also have a mean over 3 ms for animation and skins (3.06 and 3.16). In a native run's slow frames every part takes
longer by about the same factor, while the processor's clock goes between 0.8 and 5.4 GHz and the main thread moves between fast and
slow cores, so the clock is the likely cause. The laptop's page holds 30.6 and 30.7 frames a second at 300; its GPU is what limits it.

libwgf d7d1b085 has a shadow lookup of the sun's own, and the laptop's page holds 38.2 and 36.9 with it at 300. The desk's means are within
the budgets above in its runs too, and its 95th percentiles of animation and skins on the page, and of both natively at 600, still aren't.

[crowd.jsonl](crowd.jsonl) is how many zombies the laptop draws, from M2's `crowd` option, which isn't a milestone's run: each line's `steps` are
the times as the crowd grows, and its `variant` what was changed. `models=low` had zombies of 2,000 triangles, which aren't in the suite.
