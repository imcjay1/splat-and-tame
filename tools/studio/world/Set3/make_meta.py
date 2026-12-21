#!/usr/bin/env python3
"""Writes meta.json (read by BuildSet3) from the artists' set3.json files. Run from anywhere:
    python3 -I tools/studio/world/Set3/make_meta.py [art_m1/set3.json art_m2/set3.json ...]
With no files it writes the placeholder colours. Rarity and world come from the table below, never from art."""
import json, os, re, sys

# id: (rarity, world, aura, trail, recolour parent)
PETS = {
    "Acornip": ("Common", "Meadow", "B9783F", "FFE0A0", None),
    "Daisycalf": ("Common", "Meadow", "FFF0D2", "FFC42E", None),
    "Ladyblot": ("Uncommon", "Meadow", "F0433A", "2BB8F0", None),
    "Honeybumble": ("Uncommon", "Meadow", "FFC42E", "FF9A2E", None),
    "Lilyhop": ("Rare", "Meadow", "5FD06A", "FF7AD0", None),
    "Windmillow": ("Rare", "Meadow", "8FD8FF", "FF7A45", None),
    "Kitewing": ("Epic", "Meadow", "FF4F9A", "2FD6A0", None),
    "Rootusk": ("Epic", "Meadow", "6FBF4A", "E8473F", None),
    "Crownbloom": ("Legendary", "Meadow", "FF8A2E", "FF4F9A", None),
    "Cloudmane": ("Mythic", "Meadow", "BFE8FF", "FFE07A", None),
    "Skyroot": ("Secret", "Meadow", "5FBF5A", "FFE469", None),
    "Macarousel": ("Mythic", "Candy", "FF7FC0", "8FF0CC", None),
    "Glasswyrm": ("Secret", "Crystal", "2BB8F0", "FF4F9A", None),
    "Zenithorn": ("Secret", "Storm", "3A4AA8", "FFE469", None),
    "Cherrynip": ("Uncommon", "Meadow", "FF9CC4", "FFF0F6", "Acornip"),
    "Cocoacalf": ("Uncommon", "Meadow", "8A5A34", "FFF0D2", "Daisycalf"),
    "Nightblot": ("Rare", "Meadow", "2A3A8C", "7DF6FF", "Ladyblot"),
    "Rosebumble": ("Rare", "Meadow", "FF6F9A", "FFFFFF", "Honeybumble"),
    "Sunsethop": ("Epic", "Meadow", "FF7A45", "8A5CF5", "Lilyhop"),
    "Duskmill": ("Epic", "Meadow", "7A5CC8", "FFB0E0", "Windmillow"),
}


def hex6(v, where):
    if not isinstance(v, str) or not re.fullmatch(r"#?[0-9A-Fa-f]{6}", v):
        sys.exit(f"STOP: {where}: not a #RRGGBB colour: {v!r}")
    return v.lstrip("#").upper()


def main(paths):
    art = {}
    for p in paths:
        with open(p, encoding="utf-8") as f:
            art.update(json.load(f))
    unknown = sorted(set(art) - set(PETS))
    if unknown:
        sys.exit(f"STOP: unknown ids in set3.json: {unknown}")
    out = {}
    for pid, (rarity, world, aura, trail, parent) in PETS.items():
        a = art.get(pid, {})
        if a.get("recolour_of", parent) != parent:
            sys.exit(f"STOP: {pid}: recolour_of {a.get('recolour_of')!r}, expected {parent!r}")
        row = {"rarity": rarity, "world": world,
               "aura": hex6(a.get("main", aura), pid), "trail": hex6(a.get("accent", trail), pid)}
        if parent:
            row["recolour_of"] = parent
            row["glow"] = "#" + row["trail"]
        out[pid] = row
    dest = os.path.join(os.path.dirname(os.path.abspath(__file__)), "meta.json")
    with open(dest, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    print(f"meta.json: {len(out)} pets, {len(art)} from art")


if __name__ == "__main__":
    main(sys.argv[1:])
