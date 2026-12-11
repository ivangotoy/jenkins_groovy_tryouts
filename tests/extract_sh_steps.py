#!/usr/bin/env python3
"""Pull the `sh` steps out of Jenkins pipeline files without Jenkins.

Usage:
  extract_sh_steps.py dump <outdir> <file.groovy>...
      write each step to <outdir>/<file>_L<line>.sh and print the paths
  extract_sh_steps.py block <file.groovy> [<stage>]
      print the first step of stage('<stage>'), or the first step in the file
  extract_sh_steps.py env <file.groovy> <NAME>
      print the value of a NAME = '...' line (environment block)

Each step is printed the way Groovy hands it to the shell: a backslash before
a newline joins the lines, and the escapes for newline, tab, backslash, quotes
and dollar are applied. In double-quoted (GString) steps every Groovy
interpolation is replaced by GSTRING_VALUE, so such a step is only fit for
syntax checks.
"""
import os
import re
import sys

STEP = re.compile(
    r"\bsh\s+(?:'''(?P<t1>.*?)'''|\"\"\"(?P<t2>.*?)\"\"\""
    r"|'(?P<s1>(?:[^'\\\n]|\\.)*)'|\"(?P<s2>(?:[^\"\\\n]|\\.)*)\")",
    re.S)
GSTRING_EXPR = re.compile(r"(?<!\\)\$(?:\{[^}]*\}|[A-Za-z_][\w.]*)")
ESCAPE = re.compile(r"\\(\n|n|t|\\|'|\"|\$)")
ESCAPES = {"\n": "", "n": "\n", "t": "\t", "\\": "\\", "'": "'", '"': '"', "$": "$"}
STAGE = re.compile(r"\bstage\s*\(\s*'([^']*)'\s*\)")


def steps(src):
    """Yield (offset, line, shell text) for every sh step in src."""
    for m in STEP.finditer(src):
        kind = next(k for k in ("t1", "t2", "s1", "s2") if m.group(k) is not None)
        raw = m.group(kind)
        if kind in ("t2", "s2"):
            raw = GSTRING_EXPR.sub("GSTRING_VALUE", raw)
        body = ESCAPE.sub(lambda e: ESCAPES[e.group(1)], raw)
        yield m.start(), src.count("\n", 0, m.start()) + 1, body


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def dump(outdir, paths):
    for path in paths:
        name = os.path.splitext(os.path.basename(path))[0]
        for _, line, body in steps(read(path)):
            dest = os.path.join(outdir, "%s_L%d.sh" % (name, line))
            with open(dest, "w", encoding="utf-8") as f:
                f.write(body + "\n")
            print(dest)
    return 0


def block(path, stage=None):
    src = read(path)
    start, end = 0, len(src)
    if stage is not None:
        stages = list(STAGE.finditer(src))
        hits = [i for i, m in enumerate(stages) if m.group(1) == stage]
        if not hits:
            print("no stage '%s' in %s" % (stage, path), file=sys.stderr)
            return 1
        start = stages[hits[0]].end()
        if hits[0] + 1 < len(stages):
            end = stages[hits[0] + 1].start()
    for pos, _, body in steps(src):
        if start <= pos < end:
            sys.stdout.write(body + "\n")
            return 0
    where = "stage '%s' of %s" % (stage, path) if stage else path
    print("no sh step in %s" % where, file=sys.stderr)
    return 1


def env(path, name):
    m = re.search(r"^\s*%s\s*=\s*'([^'\\]*)'\s*$" % re.escape(name), read(path), re.M)
    if not m:
        print("no %s = '...' in %s" % (name, path), file=sys.stderr)
        return 1
    print(m.group(1))
    return 0


def main(argv):
    if len(argv) >= 3 and argv[0] == "dump":
        return dump(argv[1], argv[2:])
    if len(argv) in (2, 3) and argv[0] == "block":
        return block(*argv[1:])
    if len(argv) == 3 and argv[0] == "env":
        return env(argv[1], argv[2])
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
