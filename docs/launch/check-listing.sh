#!/bin/sh
# Counts each App Store text in app-store.md that has a limit, and fails if one is too long.
cd "$(dirname "$0")" || exit 2
python3 - <<'PY'
import re, sys
page = open("app-store.md", encoding="utf-8").read()
fields = re.findall(r"### ([^\n]+)\n(?:(?!### ).)*?<!-- limit (\d+) (characters|bytes) -->\n```text\n(.*?)\n```", page.replace("## Notes", "### Notes"), re.S)
if len(fields) != page.count("<!-- limit "): sys.exit("A text with a limit could not be read.")
bad = False
for name, limit, unit, text in fields:
    size = len(text) if unit == "characters" else len(text.encode())
    bad |= size > int(limit)
    print(f"{'TOO LONG' if size > int(limit) else 'ok':8} {size:5} of {limit} {unit}  {name}")
sys.exit(bad)
PY
