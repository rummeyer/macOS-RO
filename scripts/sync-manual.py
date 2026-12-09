#!/usr/bin/env python3
"""Copies the manual (RO/Resources/Manual.md, shown by Help › RO Help) into
README.md between the <!-- manual --> markers, one heading level down.

    python3 scripts/sync-manual.py
"""
import pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent
manual = (root / "RO/Resources/Manual.md").read_text().splitlines()
# Drop the title and the copyright line; the README has its own.
body = [l for l in manual[1:] if not l.startswith("©")]
text = "\n".join(body).strip("\n")
# One level down, outside code blocks.
out, code = [], False
for line in text.splitlines():
    if line.startswith("```"):
        code = not code
    out.append("#" + line if not code and line.startswith("#") else line)
text = "\n".join(out).replace("](../../docs/", "](docs/")
section = "<!-- manual -->\n## Manual\n\n" + text + "\n<!-- /manual -->"

readme = root / "README.md"
r = readme.read_text()
r = re.sub(r"<!-- manual -->.*?<!-- /manual -->", lambda _: section, r, flags=re.S)
readme.write_text(r)
