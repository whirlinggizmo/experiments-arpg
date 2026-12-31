"""Checks the suite's tools against the conventions the projects share (AGENTS.md):

    python3 tools/check_tools.py

- A tool is named <verb>_<noun>, and a module they import, one word. A file doesn't import a tool.
- A tool answers --help with its usage and changes nothing, and refuses an argument it doesn't accept. One that runs in Blender is
  asked outside it, as it answers before it requires Blender.

It exits with 1 where one doesn't. Python's standard library alone."""
import ast
import subprocess
import sys
from pathlib import Path

import arguments

TOOLS = Path(__file__).resolve().parent


def state():
    """Returns the working tree's changes, as git has them."""
    return subprocess.run(["git", "status", "--porcelain"], cwd=TOOLS.parent, capture_output=True, text=True, check=True).stdout


def ask(path, argument):
    return subprocess.run([sys.executable, "-B", str(path), argument], cwd=TOOLS.parent, capture_output=True, text=True, timeout=30)


def main():
    arguments.Parser(__doc__, __file__).parse()
    files = sorted(TOOLS.glob("*.py"))
    tools = [p for p in files if "_" in p.stem]
    names, faults, before = {p.stem for p in tools}, [], state()
    for path in files:
        for node in ast.walk(ast.parse(path.read_text(encoding="utf-8"))):
            imported = [a.name for a in node.names] if isinstance(node, ast.Import) else [node.module] if isinstance(node, ast.ImportFrom) else []
            faults += [f"{path.name} imports the tool {name}: what they share goes in a module" for name in imported if name in names]
    for path in tools:
        answer = ask(path, "--help")
        if answer.returncode or not answer.stdout.startswith("usage:"):
            faults.append(f"{path.name} doesn't answer --help")
        elif not ask(path, "--no-such-argument").returncode:
            faults.append(f"{path.name} accepts an argument it doesn't have")
    if state() != before:
        faults.append("a tool changed a file as it was asked for --help")
    print("\n".join(faults) or f"{len(tools)} tools, {len(files) - len(tools)} modules: no faults")
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
