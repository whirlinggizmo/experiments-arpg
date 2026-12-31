# Agent instructions

[docs/SPEC.md](docs/SPEC.md) is what each milestone is, and [docs/MODELS.md](docs/MODELS.md) how the models are made.

## Tools

They follow the "Tools" section of the [conventions the projects share](https://github.com/whirlinggizmo/.github/blob/main/CONVENTIONS.md). Read it before adding or
changing one. In short:

- Python 3, never a shell script, with commonly used libraries (Pillow, NumPy) where they are required. Anything else needs an exception, listed below.
- Named `<verb>_<noun>.py`, both specific: `convert_fbx_to_glb.py`, not `convert_fbx.py`. Code that tools share is a module, named in one word.
- `--help` answers with the usage and does nothing else, and an unknown argument is refused. In Blender, a tool's arguments come after `--`.

Many of the tools in tools/ predate these rules and don't follow them yet, so `--help` may run one: read a tool's docstring first.

Exceptions granted:

- `tools/run_web.cjs` and `tools/run_remote.cjs` are JavaScript, run by Node, since they drive a browser through Playwright.

## Assets

A file is added to [assets/CREDITS.md](assets/CREDITS.md) in the same commit as the file itself.
