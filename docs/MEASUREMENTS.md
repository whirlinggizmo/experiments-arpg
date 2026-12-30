# Measurements

Every timed run of a milestone prints one line of JSON, the last line its program writes, which a runner appends to a `.jsonl` file
of results. On the web, [tools/run_web.cjs](../tools/run_web.cjs) is that runner: it serves a milestone's built page cross-origin
isolated, so the page's timer is precise to microseconds, opens it in Chromium, adds the page's sizes to the line and appends it.
On another machine, such as the laptop,
[tools/run_remote.cjs](../tools/run_remote.cjs) serves the pages through an ssh tunnel to a browser a person opens there, runs them in full screen, and
completes the lines the same way.
Both engines print the same fields, so one tool compares them, and that tool decides from docs/SPEC.md's bars whether each run
passed.

## A run

The example warms up for 120 frames, then times 600, its input scripted and its places and camera path read from the suite's files
(docs/SPEC.md, section 2). The times are milliseconds on the CPU:

- **A frame's time** is the main thread's work on it: from the frame's start to the end of its submit, before it waits for the next
  frame. The time between frames is reported apart (`interval_ms`), as on the desk machine it's the display's refresh.
- **A part's time** is the main thread's time in it during the frame, 0 in a frame without it (a frame without a fixed step has a
  physics time of 0). The main thread's wait for other threads counts in the part that waits.
- **Other threads' work** is the busiest other thread's time in the frame (`workers_ms`).
- **The GPU's time** is reported where the target can measure it (`gpu_ms`): GL timer queries natively, and on the web
  `EXT_disjoint_timer_query_webgl2`, which Chrome often lacks, so it may be absent there.

## The line

```json
{
  "suite": 1,
  "engine": "gyre",
  "engine_version": "244e46b0",
  "milestone": "M3",
  "target": "web",
  "browser": "Chromium 140",
  "machine": "desk",
  "isolated": true,
  "threads": 8,
  "resolution": [1920, 1080, 1],
  "scale_3d": 1,
  "msaa": 4,
  "counts": {"monsters": 600},
  "frames": 600,
  "frame_ms": {"mean": 14.2, "p95": 16.1},
  "interval_ms": {"mean": 16.7, "p95": 16.9},
  "stalls": {"count": 0, "ms": 0},
  "parts_ms": {
    "physics": {"mean": 4.1, "p95": 4.9},
    "animation": {"mean": 1.2, "p95": 1.4},
    "skinning": {"mean": 0.9, "p95": 1.0},
    "draw": {"mean": 3.8, "p95": 4.3},
    "game": {"mean": 0.6, "p95": 0.8}
  },
  "workers_ms": {"mean": 2.1, "p95": 2.6},
  "gpu_ms": {"mean": 6.3, "p95": 7.0},
  "steps": {"mean": 1.0, "max": 2},
  "draws": 140,
  "triangles": 2400000,
  "code_gzip": 212345,
  "assets_gzip": 3412345
}
```

| Field | What it is |
| --- | --- |
| `suite` | This format's version, 1. |
| `engine`, `engine_version` | The engine's name, and its commit. |
| `milestone` | M1 to M7, as docs/SPEC.md names them. |
| `target` | `web` or `native`. |
| `browser` | The browser's name and version on the web, absent natively. |
| `machine` | `desk` or `laptop`, the machines docs/SPEC.md names. |
| `isolated` | On the web, whether the page was cross-origin isolated. |
| `threads` | The threads the engine's work ran on, the main one included. |
| `resolution` | The canvas's or window's backing size and its device pixel ratio: `[width, height, dpr]`. |
| `gpu` | On the web, the GPU's name as the page reads it (WebGL's unmasked renderer), its driver's version included where the browser adds it. |
| `scale_3d` | The scale the 3D scene is drawn at, relative to `resolution`: 1 when it isn't scaled. |
| `msaa` | The MSAA samples a pixel the screen was granted: 4 asked for (docs/SPEC.md), 1 without. |
| `counts` | What the milestone's example contained: the counts its bar names (`monsters`, `lights`, `labels`, `players`). |
| `settings` | From M4, the graphics settings of the run: `quality`, its level's name in assets/graphics.json, or `custom`, and every setting by its name there. Runs are compared at the same level. A line of before 2026-12-29 that says `high` was run at the level named `ultra` since: `high` is a lighter level from that day. |
| `lights`, `casting` | From M4, how many of the hall's lights' ranges reach the camera's view, and how many lights cast shadows: the means over the timed frames. |
| `decals` | From M4, the mean number of the fight's blood stains on the floor over the timed frames. |
| `shadow_mb` | From M4, the most MiB the shadow maps of the lights casting at once took over the timed frames. |
| `labels`, `labels_least` | In M5, how many items' labels were whole on the screen: the mean over the timed frames, and the least in one. |
| `bag` | In M5, true for the second timed run, with the inventory open, and absent in the first. |
| `alive` | From M2, the monsters alive, the mean over the timed frames. `counts.monsters` is how many the milestone places. |
| `frame_ms`, `interval_ms` | The frame's time and the time between frames: their means and 95th percentiles over the timed frames. |
| `stalls` | How many of the times between frames were over 250 ms, and their sum in milliseconds, 0 and 0 without any. They stay in `interval_ms`. A run with one is run again, as a browser may stop drawing a page for seconds, whatever the page does. Stalls that repeat are the engine's or the example's, and their run is kept. The still test's `views` have it for each view. |
| `parts_ms` | Each part's mean and 95th percentile: `physics` (the fixed steps' collision and movement), `animation` (clips sampled and blended, bones placed, and the joints an example turns over the pose, as M1's warp, wherever they are turned), `skinning` (the skin matrices on the CPU), `draw` (culling, sorting and recording the draws on the CPU), `game` (the rest of the example's own code). |
| `workers_ms` | The busiest other thread's time a frame, when `threads` is above 1. |
| `gpu_ms` | The GPU's time a frame, where the target can measure it. |
| `steps` | Fixed steps a frame: mean and most. |
| `draws`, `triangles` | Means a frame, shadows included. |
| `code_gzip` | On the web, the page, its scripts and its WebAssembly, each gzipped at level 9 by tools/run_web.cjs, summed. The figure that compares the engines. Another gzip's level 9 differs by a few tenths of a percent, so every engine's figure is the runner's. |
| `assets_gzip` | On the web, everything else the run fetched, each file gzipped at level 9 by tools/run_web.cjs, summed. |

An engine that can't measure a part separately reports it inside another and names which in `notes` (a string), rather than leaving a
figure out. A field a run doesn't use is left out, not 0: `counts` names only what the milestone's bar counts, `browser` and the
sizes are absent natively, and `workers_ms` is absent on one thread.
