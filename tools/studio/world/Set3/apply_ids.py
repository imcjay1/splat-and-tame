#!/usr/bin/env python3
"""Fills Config.Icons and Pets/VariantSpec with set 3 asset ids. Run from the repo root after upload:
    python3 -I tools/studio/world/Set3/apply_ids.py ids.json
ids.json: { "Acornip": { "base": 1, "icon": 2, "shiny": 3, "gold": 4 }, ... }  (any subset of set 3; base goes to
BuildSet3, not to config). Safe to run again: a later id replaces the earlier line. Writes nothing on any error."""
import json, re, sys

IDS = ("Acornip Daisycalf Ladyblot Honeybumble Lilyhop Windmillow Kitewing Rootusk Crownbloom Cloudmane Skyroot "
       "Macarousel Glasswyrm Zenithorn Cherrynip Cocoacalf Nightblot Rosebumble Sunsethop Duskmill").split()
ICONS = "src/Shared/Config/Icons.luau"
SPEC = "src/Client/Pets/VariantSpec.luau"


def asset(v, where):
    s = str(v)
    s = s[len("rbxassetid://"):] if s.startswith("rbxassetid://") else s
    if not re.fullmatch(r"[1-9][0-9]*", s):
        sys.exit(f"STOP: {where}: not an asset id: {v!r}")
    return "rbxassetid://" + s


def put(text, pid, line, anchor, after):
    """Replaces the pet's own line, else inserts it next to the anchor."""
    own = re.compile(rf"^\t{pid} = .*\n", re.M)
    if own.search(text):
        return own.sub(lambda _: line, text, count=1)
    if text.count(anchor) != 1:
        sys.exit(f"STOP: expected one {anchor!r}, found {text.count(anchor)}")
    return text.replace(anchor, anchor + line if after else line + anchor)


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        ids = json.load(f)
    unknown = sorted(set(ids) - set(IDS))
    if unknown:
        sys.exit(f"STOP: not set 3 ids: {unknown}")
    with open(ICONS, encoding="utf-8") as f:
        icons = f.read()
    with open(SPEC, encoding="utf-8") as f:
        spec = f.read()
    for pid in sorted(ids):
        row = ids[pid]
        missing = [k for k in ("icon", "shiny", "gold") if k not in row]
        if missing:
            sys.exit(f"STOP: {pid}: missing {missing}")
        icons = put(icons, pid, f'\t{pid} = "{asset(row["icon"], pid)}",\n', "}\n\nreturn Icons", False)
        spec = put(spec, pid, f'\t{pid} = {{ Shiny = "{asset(row["shiny"], pid)}", Gold = "{asset(row["gold"], pid)}" }},\n',
                   "VariantSpec.atlasIds = {\n", True)
    for path, text in ((ICONS, icons), (SPEC, spec)):
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    print(f"OK: {len(ids)} pets")


if __name__ == "__main__":
    main()
