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
- [m2](m2/): a pack fight, from assets/m2.json. In progress: the monsters don't go around one another yet. `--script=1` plays
  the timed run's hero, `--monsters` is how many, and `autopilot/fight.autopilot` checks it.
- [shared](shared/): what the milestones share: the measurement line, the assets' copier, the orientation warp.

[crowd.jsonl](crowd.jsonl) is how many zombies the laptop draws, from M2's `crowd` option, which isn't a milestone's run: each line's `steps` are
the times as the crowd grows, and its `variant` what was changed. `models=low` had zombies of 2,000 triangles, which aren't in the suite.
