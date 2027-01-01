# Gyre's milestones

Gyre's entries in the suite, one directory a milestone, each built against helix-gyre's libraries. The engine's features are
helix-gyre's (engines/gyre); a milestone holds only the game's own code.

## Building

The libraries are read from helix-gyre's haxelib, beside this repository:

```sh
export HAXELIB_PATH=../../../helix-gyre/build/haxelib   # from a milestone's directory
haxe build-web.hxml       # web/app.js beside web/index.html; serve web/
haxe build-native.hxml    # native/Main
```

Each build copies the suite's assets it loads into its directory (`SuiteAssets`). `?measure=1` in a page, or `--measure=1` natively, runs
the suite's scripted input, times it and prints the measurement line (docs/MEASUREMENTS.md). The line's `engine_version` is helix-gyre's
commit.

A page to look at, reloaded in the browser after each build (`--address 0.0.0.0` serves the local network too):

```sh
python3 tools/serve_web.py gyre/m1/web --port 51677   # from the repository's root
```

A page's run, with its sizes added (Chromium from Playwright, ARPG_PLAYWRIGHT naming its package when Node doesn't resolve it):

```sh
node tools/run_web.cjs gyre/m1/web --out gyre/results.jsonl   # from the repository's root
```

- [m1](m1/): one room, one hero.
- [m2](m2/): a pack fight, 50 monsters around the hero.
- [m3](m3/): the horde, 300 to 600 zombies dressed in parts that change as they fight.
- [m4](m4/): the lit hall, 50 zombies among 100 lights. `?quality=low`, `medium`, `high` or `ultra` picks a level of assets/graphics.json, and a
  setting's name as an option changes that one (`?quality=medium&shadowmap=1024`).
- [m5](m5/): loot and UI in M4's hall: labels, an inventory, skills and a menu. `?loot=30` lays 30 items around the hero, and `?monsters=0`
  leaves the zombies out. `?measure=1&bag=1` is the second timed run, with the inventory open.
  M4's and M5's pages are drawn at the screen's pixel ratio, at most 2 (docs/SPEC.md, section 1).
- [shared](shared/): what the milestones share: the fight with its hero, monsters and room, the zombies from M3 on with what they wear,
  the hall of M4 and M5 with its lights, effects and graphics levels, the measurement, the assets copied, the warped turn.
  Its text is in JetBrains Mono, the suite's assets/JetBrainsMono.ttf.

M3 is accepted on the desk machine by its means, not by its 95th percentiles, which docs/SPEC.md also asks for (helix-gyre 7fc50252, four runs
of each in [results.jsonl](results.jsonl), the laptop's at e5f2f0ba). The ranges are over the runs, in milliseconds, and animation and skins are the sum of the two parts'
figures:

| Mean / p95 | Budget | Page, 300 monsters | Native, 600 monsters | Page, 600 monsters |
| --- | --- | --- | --- | --- |
| Frame | 16.7 | 8.4-8.6 / 9.9-11.9 | 12.5-12.7 / 15.2-16.8 | 13.8-14.2 / 15.6-15.7 |
| Physics | 4 | 3.4-3.7 / 4.4-5.2 | 4.1-4.2 / 5.2-5.7 | 6.0-6.2 / 7.2-7.7 |
| Animation and skins | 3 | 1.8-2.0 / 2.2-2.8 | 2.8-2.9 / 3.2-3.4 | 3.2-3.4 / 3.8-4.2 |
| Drawing | 4 | 2.1 / 2.5-2.9 | 2.7-2.9 / 3.2-3.3 | 3.3-3.4 / 3.6-3.7 |
| The game's own code | 2 | 0.6-0.7 / 1.0 | 2.3-2.4 / 2.7-3.2 | 0.9-1.0 / 1.2-1.3 |

Natively at 600 the means of physics and of the game's own code are over their budgets, and the frame's isn't. One of the four frames' 95th
percentiles is over too, 16.8. The page at 600 is recorded and has no bar.

The laptop's page at 300 holds 33.5 to 34.5 frames a second over five runs at helix-gyre e5f2f0ba, 29.0 to 29.9 ms between frames, where
docs/SPEC.md asks for 30. The main thread's work is 20.0 to 21.2 ms of that, with 95th percentiles of 25.8 to 26.6, and physics the most
of it, 8.7 to 10.2 ms, as each frame has 1.7 to 1.8 fixed steps on average. A sixth run stopped once for about eight seconds, and is left out.
At 7fc50252 it held 25.7 to 26.4: by its GPU's own timer the zombies' pass into the shadow map then took 10 ms of a frame's 32, and takes
3.8 of 24.

The desk's runs had the machine to themselves. Earlier ones of the same build, beside other work, were slower: native frames at 600 of 13.4-13.9 with
95th percentiles of 18.2-19.5, and the page's at 300 from 8.8 to 12.9.

M4 holds its bar on both machines at 1920x1080, with 50 zombies and 79 to 85 lights in view on average: 60 frames a second at Ultra on the
desk, as a page and natively, and over 30 at Medium on the laptop. The ranges are over three runs of each in [results.jsonl](results.jsonl), at
helix-gyre 4c5c2851:

| Machine, level | Frames a second | Main thread, ms |
| --- | --- | --- |
| Desk, page, Ultra | 60.0 | 8.0 |
| Desk, page, Medium | 60.0 | 7.1-7.3 |
| Desk, page, Low | 60.0 | 6.5-7.5 |
| Desk, native, Ultra | 59.9 | 7.1-7.8 |
| Desk, native, Medium | 59.9 | 6.6-6.9 |
| Desk, native, Low | 59.9 | 6.6-6.8 |
| Laptop, page, Medium | 33.3-33.4 | 6.5-6.8 |
| Laptop, page, Low, at 0.75 of the size | 59.7-60.0 | 5.5-5.9 |

The desk's frames wait for the display, so 60 is a limit and not what it could draw. The laptop is held back by its GPU. The blood and the soot,
the smoke, the dust and the spray are drawn. High and Ultra lay the stains on in the surfaces' shader, and Low and Medium cut the floor under them. Bloom
is off at every level of assets/graphics.json, and the grading changes nothing at the values of assets/m4.json, so these times are without them.
`?bloom=on` draws it, which took about 2 ms more a frame at Medium on the laptop. A measured run leaves out the blade's trail, the health bar and the
figures. High isn't timed yet, nor is Ultra on the laptop. A native run is full screen, and
was timed on a desktop without anything else drawing: with a browser and another application beside it, it held 58.3 to 59.0.

M5 holds its bar on both machines at 1920x1080, with 200 labels whole in every timed frame. The bar is on the time between frames, its mean and
95th percentile. Each figure is the median of three runs in [results.jsonl](results.jsonl), at helix-gyre 667a6228, in milliseconds:

| Machine, level, run | Between frames, mean / p95 | Bar | Main thread, mean |
| --- | --- | --- | --- |
| Desk, page, Ultra | 16.67 / 17.78 | 16.7 / 20 | 8.0 |
| Desk, page, Ultra, inventory open | 16.67 / 17.64 | | 8.1 |
| Desk, page, Ultra, at 0.25 of the size without MSAA | 16.67 / 17.84 | | 8.0 |
| Laptop, page, Medium | 26.10 / 28.79 | 33.3 / 40 | 6.9 |
| Laptop, page, Medium, inventory open | 27.50 / 30.61 | | 7.4 |
| Laptop, page, Medium, at 0.25 of the size without MSAA | 16.67 / 17.31 | | 6.7 |

The desk's page runs are headless, as M4's were. In full screen on the desk's own display, drawn through OpenGL, Ultra just misses the mean, 16.83, and meets
the 95th percentile, 18.48: the median of three runs that aren't in results.jsonl. That display's refresh is 59.93 Hz, so its best mean is 16.69.
Through Vulkan, which tools/run_web.cjs selected then, it was 21.49 and 25.77. Chromium then puts a window's page together on the CPU and reads each frame
back for it, 11.9 ms in Gyre, so a run in a window has Chromium's own choice, which is GL there, unless `--angle` is given.

libwgf was timed the same night, the engines alternating. It is level with Gyre headless on the desk, on the laptop, and in full screen through OpenGL,
16.85 and 19.75. Its GPU work at Ultra is less: headless, the GPU was about 40% busy with either, at 2400 MHz and about 85 W with Gyre, and at about 1000
to 1100 MHz and 31 to 35 W with libwgf. The two don't draw the same at Ultra:

- Gyre filters the shadows of all 16 casting lights with 9 lookups over 5 by 5 texels. libwgf does that filter's full work for the hero's light alone, a
  spot light. The others are point lights, whose shadows always have 4 samples.
- Gyre lights each pixel by every light that reaches it, and libwgf each model by 8. At Medium the limits are 8 and 3.
- When these were timed, Gyre drew the zombies' full models into the shadow maps, where libwgf's cast one low mesh a body. Gyre's now cast one
  low mesh a body too (`Model3d.shadowModelHandle`). At Ultra it halved the triangles and took 5% off a frame without a limit. At High,
  headless on the desk, a frame's triangles go from 1.99 to 1.26 million and its draws from 499 to 348, and the main thread's time doesn't
  fall: 6.96 ms before and 7.03 after, the medians of four runs each, as the shadow's model is posed beside the zombie's own.

The first run on the laptop stopped twice, for 2.0 s in all, so its mean is 29.20, and the other eight didn't stop. The first of an earlier set stopped 8
times, for 7.4 s. One of libwgf's runs there stopped 8 times too, for 8.1 s, so it isn't Gyre's page alone. The cause isn't known.

A game starts behind a cover, which names a file that fails to load. Behind it Gyre compiles what the fight is drawn with, hidden things too
(`Scene.compileShaders`), so no shader is compiled during it, and the cover's bar shows how far that is. On the laptop, at Medium with nothing
cached, the longest stop while it loads went from 2.9 s to 0.2 s with it. The lights that cast shadows are chosen before the call, as the shaders are
compiled for as many as cast then. A measured run does the same, without the cover.
