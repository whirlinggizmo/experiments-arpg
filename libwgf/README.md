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

Each build copies the suite's assets it loads into its bin/ folder (`SuiteAssets`). `--script=1` natively, or `?script=1` in a
page, replaces the input with the suite's scripted run.

A milestone is checked headless by its autopilot, its probes expected on:

```sh
haxe build.native.hxml -debug -D wgf_headless -D wgf_autopilot
LIBWGF_AUTOPILOT=autopilot/smoke.autopilot bin/native/Main-debug --script=1
```

M1's `autopilot/climb.autopilot`, flown with `--start_x=<a stair's x>` (the file lists them), expects the hero up that stair.
`autopilot/route.autopilot`, flown with `--start_x=-2 --goto_x=-2 --goto_y=3 --goto_z=-7.5`, expects the hero at a place on
the raised floor beyond its face, reached along the navmesh's path up a stair.

`haxelib run libwgf watch` (the binding's) sums up a run's values over its frames:
`haxelib run libwgf watch --base autopilot/smoke.autopilot hero transform.position.y -- --script=1`.

- [m1](m1/): one room, one hero.
