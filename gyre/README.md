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
node tools/run_web.cjs gyre/m1/web --out results.jsonl   # from the repository's root
```

- [m1](m1/): one room, one hero.
- [m2](m2/): a pack fight, 50 monsters around the hero.
- [m3](m3/): the horde, 300 to 600 zombies dressed in parts that change as they fight.
- [shared](shared/): what the milestones share: the fight of M2 and M3 with its hero, monsters and room, the measurement, the assets
  copied, the warped turn.
