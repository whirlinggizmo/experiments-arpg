"""A tool's arguments, a module the tools import: --help answers with the tool's docstring and nothing else is done, before Blender or a
library is required, and an argument it doesn't accept is refused."""
import argparse
import importlib.util
import os
import sys

NAMES = {"PIL": "Pillow", "numpy": "NumPy"}
given = None  # what the tool that runs was given, for the modules it imports


class Parser(argparse.ArgumentParser):
    """Parses the arguments of the tool in `file`, whose docstring is `doc`. One that runs in Blender has its own after --."""

    def __init__(self, doc, file, blender=False, requires=()):
        name = "tools/" + os.path.basename(file)
        super().__init__(prog=f"blender -b --factory-startup --python {name} --" if blender else name, description=doc,
                         formatter_class=argparse.RawDescriptionHelpFormatter, allow_abbrev=False)
        self.blender, self.requires = blender, requires

    def add_packs(self):
        """Adds what the tools that build from the Universal packs accept."""
        self.add_argument("packs", metavar="PACKS", help="the packs' folder")
        self.add_argument("runs", metavar="HERO", help="360run's hero.glb")
        self.add_argument("out", metavar="OUT", help="the folder to write")

    def parse(self):
        global given
        inside = "bpy" in sys.modules  # Blender has loaded it already
        own = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
        given = self.parse_args(own if inside else sys.argv[1:])
        if self.blender and not inside:
            self.error("it runs in Blender")
        self.require(*self.requires)
        return given

    def require(self, *modules):
        """Refuses to go on without these libraries."""
        missing = [NAMES[m] for m in modules if not importlib.util.find_spec(m)]
        if missing:
            self.error(f"it requires {' and '.join(missing)}: python3 -m pip install {' '.join(missing).lower()}")
