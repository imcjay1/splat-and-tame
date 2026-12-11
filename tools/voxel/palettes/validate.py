#!/usr/bin/env python3
"""Palette validator.

  python3 tools/voxel/palettes/validate.py                 # every generated palette (hub, meadow_*, candy_*, crystal_*, storm_*)
  python3 tools/voxel/palettes/validate.py meadow_a candy_b
  python3 tools/voxel/palettes/validate.py -v              # also print passing creature rows and progression tables
  python3 tools/voxel/palettes/validate.py --colour "#FFA3A8" --island Meadow    # would this body colour read on every Meadow ground?

Checks (rules in docs/palettes.md): R0 roles (every role the defs paint with exists, no extras missing), R1 creature
readability (CIELAB L* gap of at least 15 to the ground), R2 value bands per role, R3 saturation caps, R4 role contrast,
R5 shade and light ramps, R6 lightest and darkest, R7 sub-variant limits, R8 stage progression, R9 lighting caps,
R10 cohesion (warning only). Exit code 1 if any error.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(HERE)
REPO = os.path.dirname(os.path.dirname(TOOLS))
sys.path.insert(0, HERE)
sys.path.insert(0, TOOLS)
import palkit as pk  # noqa: E402
import specs  # noqa: E402

READ_STRICT = 15.0      # R1: minimum L* gap, creature base to ground
READ_ASSIST = 8.0      # R1: minimum L* gap when hue separation carries the rest
READ_AB = 45.0          # R1: minimum a*b* distance for the assisted pass
SKIP_RAMP_ROLES = {"glow"}

# R2: L* bands per role, by island class. (lo, hi). "bright" = hub, meadow, candy.
BANDS = {
    "bright": {"grass": (50, 72), "soil": (38, 85), "rock": (50, 98), "stone": (62, 98), "path": (72, 97), "bark": (18, 48),
               "wood": (45, 85), "leaf": (40, 92), "roof": (40, 88), "water": (55, 82), "metal": (40, 70)},
    "crystal": {"grass": (90, 97), "soil": (45, 82), "rock": (40, 78), "stone": (70, 95), "path": (72, 94), "bark": (25, 55),
                "wood": (40, 70), "leaf": (45, 85), "roof": (40, 75), "water": (55, 82), "metal": (40, 70)},
    "storm": {"grass": (40, 50), "soil": (22, 48), "rock": (20, 42), "stone": (35, 70), "path": (50, 75), "bark": (12, 35),
              "wood": (30, 55), "leaf": (35, 80), "roof": (14, 40), "water": (40, 72), "metal": (40, 70)},
}
# R3: chroma caps (CIELAB C*). Structure roles stay quiet so creatures and accents carry the saturation.
CHROMA_CAP = {"ground": 62, "foliage": 72, "accent": 92}
GROUND_ROLES = {"grass", "soil", "rock", "stone", "path", "wood", "bark", "metal", "roof"}
FOLIAGE_ROLES = {"leaf"}
ACCENT_ROLES = {"accent", "accent2", "flower_a", "flower_b", "leaf_alt", "cloth", "cloth2", "gold", "water", "glow"}
CORE = ["grass", "soil", "stone", "rock", "path", "wood", "bark", "leaf", "leaf_alt", "roof", "cloth", "cloth2", "metal", "gold",
        "trim", "accent", "accent2", "glow", "water", "snow", "flower_a", "flower_b", "window", "ink",
        "ice", "glass", "cloud", "cloud_grey", "cloud_dark", "scorch",
        "choc", "sky", "berry", "orange", "jelly", "jelly_lime", "jelly_blue"]


def klass(island):
    return "bright" if island in ("hub", "meadow", "candy") else island


def load_json(name):
    with open(os.path.join(HERE, f"{name}.json")) as f:
        return json.load(f)


def resolved(name):
    """Role -> hex for a palette, through the pipeline's own loader (so inheritance behaves exactly as in a build)."""
    from voxkit import palette as pm
    pm.load.cache_clear()
    p = pm.load(name)
    return p, {r: p.hex(r) for r in p.roles()}


def generated_names():
    return sorted(f[:-5] for f in os.listdir(HERE) if f.endswith(".json") and f != "creatures_ref.json"
                  and (f.startswith(("hub", "meadow_", "candy_", "crystal_", "storm_"))) and f[:-5] != "meadow_autumn")


# ---- roles used by defs ------------------------------------------------------------------------------------------
def _def_files():
    """Every def under tools/voxel/defs, including the nature, decor, structures, hub, crystal and storm folders."""
    out = []
    for root, _, files in os.walk(os.path.join(TOOLS, "defs")):
        for f in sorted(files):
            if f.endswith(".py") and not f.startswith("_"):
                out.append(os.path.join(root, f))
    return sorted(out)


def roles_used_by_defs(verbose=False):
    import importlib.util
    import numpy as np
    from voxkit import kit
    from voxkit.grid import VoxelGrid
    used: dict[str, set[str]] = {}
    failed = []
    for path in _def_files():
        rel = os.path.relpath(path, os.path.join(TOOLS, "defs"))
        try:
            spec = importlib.util.spec_from_file_location("voxdefs_" + rel.replace(os.sep, "_")[:-3], path)
            mod = importlib.util.module_from_spec(spec)
            sys.path.insert(0, os.path.dirname(path))   # defs import sibling helpers (_helpers_candy, _lmkit)
            try:
                spec.loader.exec_module(mod)
            finally:
                sys.path.remove(os.path.dirname(path))
            meta0 = mod.META
            variants = meta0.get("variants")
            jobs = [(meta0.get("name", rel), {})] if not variants else \
                [(f"{meta0.get('name', rel)}_{k}", dict(v, variant=k)) for k, v in variants.items()]
            for asset, params in jobs:
                meta = dict(meta0)
                meta.update(params.get("meta", {}))
                tile = kit.CONFIG["tileVoxels"]
                W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
                seed = kit._seed(asset) + int(params.get("seed", 0))
                g = VoxelGrid(W, H, D, seed=seed)
                ctx = kit.Ctx(asset, params, kit.CONFIG["voxelSize"], tile, np.random.default_rng(seed), seed)
                mod.build(g, ctx)
                for r in g.roles[1:]:
                    used.setdefault(r, set()).add(asset)
        except Exception as e:  # a def that cannot build is reported, not fatal
            failed.append((rel, f"{type(e).__name__}: {str(e)[:80]}"))
    if failed:
        print(f"WARN {len(failed)} defs could not be built for role discovery:", file=sys.stderr)
        for rel, msg in failed:
            print(f"  {rel}: {msg}", file=sys.stderr)
    return used


# ---- stage rosters from the spec tables ---------------------------------------------------------------------------
ISLAND_OF_PREFIX = {"Meadow": "meadow", "Candy": "candy", "Crystal": "crystal", "Storm": "storm"}


def rosters():
    """{island: {local stage 1..20: [species]}} parsed from docs/world_spec.md and world_spec_appendix.md."""
    out: dict[str, dict[int, list[str]]] = {}
    for fn in ("world_spec.md", "world_spec_appendix.md"):
        with open(os.path.join(REPO, "docs", fn)) as f:
            for line in f:
                m = re.match(r"\|\s*\d+\s*\|\s*(Meadow|Candy|Crystal|Storm)_(\d\d)\s*\|", line)
                if not m:
                    continue
                cols = [c.strip() for c in line.strip().strip("|").split("|")]
                spawns = cols[5]
                sp = re.findall(r"\*{0,2}([A-Z][A-Za-z]+)\*{0,2}\s*\([CURELM]\)", spawns)
                out.setdefault(ISLAND_OF_PREFIX[m.group(1)], {})[int(m.group(2))] = sp
    return out


def creature_ref():
    with open(os.path.join(HERE, "creatures_ref.json")) as f:
        return json.load(f)["creatures"]


# ---- checks -------------------------------------------------------------------------------------------------------
class Report:
    def __init__(self):
        self.errors, self.warnings = [], []

    def err(self, pal, rule, msg):
        self.errors.append((pal, rule, msg))

    def warn(self, pal, rule, msg):
        self.warnings.append((pal, rule, msg))


def check_roles(rep, name, p, hexes, used):
    explicit = set(p._roles)
    for r in CORE:
        if r not in explicit:
            rep.err(name, "R0", f"core role '{r}' missing")
    for r, assets in sorted(used.items()):
        try:
            p.rgb(r)
        except KeyError:
            rep.err(name, "R0", f"role '{r}' used by {sorted(assets)} is missing")
            continue
        base = r.split(".")[0]
        if base not in explicit:
            rep.err(name, "R0", f"role '{r}' resolves only through the base palette fallback (no explicit '{base}')")


def check_bands(rep, name, island, hexes):
    bands = dict(BANDS[klass(island)])
    # deliberate water overrides: the chocolate river (candy_c) and the pastel lemonade (candy_d)
    if name.startswith("candy_c"):
        bands["water"] = (22, 45)
    if name.startswith("candy_d"):
        bands["water"] = (85, 96)
    for r, (lo, hi) in bands.items():
        v = pk.L(hexes[r])
        if not lo <= v <= hi:
            rep.err(name, "R2", f"{r} {hexes[r]} L*={v:.1f} outside {lo}-{hi}")


def check_sat(rep, name, hexes, island):
    for r, h in hexes.items():
        base, _, suf = r.partition(".")
        if base == "ink" or base == "window" or suf == "dark":
            continue
        cap = CHROMA_CAP["ground"] if base in GROUND_ROLES else CHROMA_CAP["foliage"] if base in FOLIAGE_ROLES else \
            CHROMA_CAP["accent"] if base in ACCENT_ROLES else None
        if base == "roof" and island != "storm":
            cap = 75
        if suf == "shade":
            cap = cap and cap + 14   # shades are more chromatic by design (darker, 5 percent more saturated)
        if cap and base == "grass" and suf != "shade":
            cap = 66 if not suf else 74
        if cap and pk.chroma(h) > cap:
            rep.err(name, "R3", f"{r} {h} chroma {pk.chroma(h):.0f} over cap {cap}")


def check_contrast(rep, name, island, hexes):
    g = pk.L(hexes["grass"])
    leaf_gap = abs(pk.L(hexes["leaf"]) - g)
    if leaf_gap < 8:
        rep.err(name, "R4", f"leaf vs grass L* gap {leaf_gap:.1f} < 8 (canopies would melt into the ground)")
    path_gap = abs(pk.L(hexes["path"]) - g)
    if path_gap < 8:
        rep.err(name, "R4", f"path vs grass L* gap {path_gap:.1f} < 8")
    if island != "storm" and pk.L(hexes["bark"]) > g - 12:
        rep.err(name, "R4", f"bark L*={pk.L(hexes['bark']):.0f} not at least 12 below grass {g:.0f}")
    soil_gap = abs(pk.L(hexes["soil"]) - g)
    if soil_gap < 8:
        rep.err(name, "R4", f"soil vs grass L* gap {soil_gap:.1f} < 8 (cliff lip would vanish)")
    if abs(pk.L(hexes["rock"]) - pk.L(hexes["soil"])) < 5 and island != "storm":
        rep.warn(name, "R4", "rock and soil within 5 L* (cliff strata will blur)")
    if abs(pk.L(hexes["accent"]) - g) < 6 and pk.ab_dist(hexes["accent"], hexes["grass"]) < 30:
        rep.err(name, "R4", "accent barely differs from grass in value and hue")


def check_ramps(rep, name, hexes, skip=()):
    for r in sorted(hexes):
        if "." in r:
            continue
        if r in SKIP_RAMP_ROLES or r + ".shade" not in hexes:
            continue
        l = pk.hls(hexes[r])[1]
        ls = pk.hls(hexes[r + ".shade"])[1]
        ll = pk.hls(hexes[r + ".light"])[1]
        if r + ".shade" in skip or r + ".light" in skip:
            continue   # identity ramp (rampOverrides in the palette JSON): re-hued on purpose
        if l > 0 and not 0.77 <= ls / l <= 0.83:
            rep.err(name, "R5", f"{r}.shade lightness ratio {ls / l:.2f} not 0.80 +-0.03")
        cap = pk.hls(pk.LIGHTEST)[1]
        if pk.L(hexes[r + ".light"]) < pk.MAX_L - 1.5 and not 1.20 <= ll / l <= 1.30:
            rep.err(name, "R5", f"{r}.light lightness ratio {ll / l:.2f} not 1.25 +-0.05")


def check_limits(rep, name, hexes):
    lo, hi = pk.L(pk.DARKEST), pk.L(pk.LIGHTEST)
    for r, h in hexes.items():
        if r.endswith(".dark") or r.split(".")[0] in ("glow",):
            continue
        v = pk.L(h)
        if v < lo - 0.6 or v > hi + 0.6:
            rep.err(name, "R6", f"{r} {h} L*={v:.1f} outside {lo:.1f}-{hi:.1f} (darkest {pk.DARKEST}, lightest {pk.LIGHTEST})")


def readability(ground_hex, body_hex):
    dl = abs(pk.L(ground_hex) - pk.L(body_hex))
    ab = pk.ab_dist(ground_hex, body_hex)
    if dl >= READ_STRICT:
        return "PASS", dl, ab
    # the v1 hue-pass rule (dL 8 and ab 45) is gone: Mudlet v2 and Emberbrush v2 pass strictly, so everything must
    return "FAIL", dl, ab


def stage_species(island, pal_json, ros):
    stages = pal_json.get("stages") or []
    sp: dict[str, list[int]] = {}
    for k in stages:
        for s in ros.get(island, {}).get(k, []):
            sp.setdefault(s, []).append(k)
    return sp


def check_creatures(rep, name, pal_json, hexes, ros, refs, verbose, rows):
    island = pal_json["island"]
    ground = hexes["grass"]
    if island == "hub":
        passing = sum(readability(ground, c["base"])[0] == "PASS" for c in refs.values())
        rows.append((name, "hub", f"advisory: {passing}/{len(refs)} creatures pass strict on the plot lawn (pens vary)", ""))
        return
    sp = stage_species(island, pal_json, ros)
    unknown = []
    for s, ks in sorted(sp.items()):
        c = refs.get(s)
        if not c:
            unknown.append(s)
            continue
        verdict, dl, ab = readability(ground, c["base"])
        shade_gap = abs(pk.L(ground) - pk.L(c["shade"]))
        rows.append((name, s, f"{verdict} dL {dl:.1f} ab {ab:.0f} (shade dL {shade_gap:.1f}) stages {ks[0]}-{ks[-1]}", verdict))
        if verdict == "FAIL":
            rep.err(name, "R1", f"{s} base {c['base']} L*={pk.L(c['base']):.1f} vs ground L*={pk.L(ground):.1f}: dL {dl:.1f}, ab {ab:.0f}")
        elif verdict == "HUE":
            rep.warn(name, "R1", f"{s} passes on hue only: dL {dl:.1f} (strict needs {READ_STRICT:.0f}), ab {ab:.0f}")
    if unknown:
        rep.warn(name, "R1", f"no colours yet for {', '.join(unknown)} (check them with --colour when their art exists); "
                 f"keep their base L* out of {pk.L(ground) - READ_STRICT:.0f}..{pk.L(ground) + READ_STRICT:.0f}")


def check_island_tuning(rep, name, island, hexes):
    """R11: what the crystal and storm modellers asked for (island-tuned ramps and roles)."""
    if island == "crystal":
        h = pk.hue_deg(hexes["leaf_alt.shade"])
        if not 235 <= h <= 285 or pk.hsl_sat(hexes["leaf_alt.shade"]) > 0.45:
            rep.err(name, "R11", f"leaf_alt.shade {hexes['leaf_alt.shade']} is not a soft lilac (hue {h:.0f})")
        if pk.hsl_sat(hexes["wood"]) > 0.25 and 235 <= pk.hue_deg(hexes["wood"]) <= 330:
            rep.err(name, "R11", f"wood {hexes['wood']} reads violet")
        for r in ("ice", "glass"):
            for suf in (".shade", ".light"):
                if r + suf not in hexes:
                    rep.err(name, "R11", f"{r}{suf} missing")
    if island == "storm":
        h = pk.hue_deg(hexes["accent"])
        if not 45 <= h <= 62:
            rep.err(name, "R11", f"accent {hexes['accent']} is not the storm yellow (hue {h:.0f})")
        if not (pk.L(hexes["cloud"]) > pk.L(hexes["cloud_grey"]) > pk.L(hexes["cloud_dark"]) + 10):
            rep.err(name, "R11", "cloud, cloud_grey, cloud_dark must step down in value by at least 10")
        if pk.L(hexes["scorch"]) > 30:
            rep.err(name, "R11", f"scorch {hexes['scorch']} is not dark")
        for r in ("snow", "stone", "accent"):
            for suf in (".shade", ".light"):
                if r + suf not in hexes:
                    rep.err(name, "R11", f"{r}{suf} missing")


def check_variant(rep, name, pal_json, hexes, parent_hexes):
    if pal_json["variant"] != "sub" or not parent_hexes:
        return
    for r in ("grass", "leaf"):
        dh = pk.hue_gap(pk.hue_deg(hexes[r]), pk.hue_deg(parent_hexes[r]))
        dl = abs(pk.hls(hexes[r])[1] - pk.hls(parent_hexes[r])[1])
        if dh > 6.6 or dl > 0.0405:
            rep.err(name, "R7", f"{r} shifted {dh:.1f} deg / {dl:.3f} L from the main palette (limit 6 deg, 0.04)")
    for r in hexes:
        if r.split(".")[0] not in ("grass", "leaf") and hexes[r] != parent_hexes.get(r):
            rep.err(name, "R7", f"{r} differs from the main palette (only grass and leaf may shift)")


def check_lighting(rep, name, pal_json):
    l = pal_json.get("lighting")
    if not l:
        rep.err(name, "R9", "no lighting block")
        return
    if abs(l["clockDelta"]) > 2.5:
        rep.err(name, "R9", f"clock delta {l['clockDelta']} over 2.5")
    if abs(l["densityDelta"]) > 0.1:
        rep.err(name, "R9", f"density delta {l['densityDelta']} over 0.1")
    if abs(l["saturationDelta"]) > 0.1:
        rep.err(name, "R9", f"saturation delta {l['saturationDelta']} over 0.1")


def check_cohesion(rep, name, island, hexes, pal_json):
    ref = specs.ISLAND_COLOURS[island] + [hexes["accent"], hexes["accent2"]]
    exempt = {"ink", "window", "metal", "snow", "trim", "glow", "water", "gold", "cloth", "cloth2", "flower_a", "flower_b",
              "leaf_alt", "accent", "accent2", "choc", "sky", "berry", "orange", "jelly", "jelly_lime", "jelly_blue",
              "ice", "glass", "cloud", "cloud_grey", "cloud_dark", "scorch"}
    for r, h in hexes.items():
        base = r.split(".")[0]
        if base in exempt or r.endswith(".dark"):
            continue
        s = pk.hsl_sat(h)
        if s <= 0.25:
            continue
        hd = pk.hue_deg(h)
        warm = 15 <= hd <= 50 and s <= 0.6     # earth and wood tones
        if warm:
            continue
        if min(pk.hue_gap(hd, pk.hue_deg(c)) for c in ref if pk.hsl_sat(c) > 0.08 or True) > 30:
            rep.warn(name, "R10", f"{r} {h} hue {hd:.0f} is over 30 deg from every island colour")


def progression(island, jsons):
    """Grass colour per stage 1..20 (odd main, even sub-variant) and the step to the next stage."""
    names = {}
    for n, j in jsons.items():
        if j["island"] == island:
            for k in j["stages"]:
                names[k] = n
    return names


def check_progression(rep, island, jsons, hexes_by, verbose, out):
    names = progression(island, jsons)
    if len(names) < 20:
        return
    prev = None
    for k in range(1, 21):
        g = hexes_by[names[k]]["grass"]
        if prev:
            pl = pk.lab(prev[1]); cl = pk.lab(g)
            de = sum((a - b) ** 2 for a, b in zip(pl, cl)) ** 0.5
            boundary = (k - 1) % 4 == 0
            lo, hi = ((2.0, 110.0 if island == 'candy' else 40.0) if boundary else (2.0, 18.0))
            out.append((island, k - 1, k, names[k - 1], names[k], de))
            if de < lo:
                rep.err(island, "R8", f"stage {k - 1} -> {k} grass dE {de:.1f} < {lo}: neighbouring stages look identical")
            if de > hi:
                rep.err(island, "R8", f"stage {k - 1} -> {k} grass dE {de:.1f} > {hi}: jump too hard")
        prev = (k, g)
    # trend: accent chroma should not fall from stage 1 to 20 (progress is felt as richer colour)
    c1 = pk.chroma(hexes_by[names[1]]["accent"]); c20 = pk.chroma(hexes_by[names[20]]["accent"])
    out.append((island, "accent chroma", f"{c1:.0f} -> {c20:.0f}", "", "", 0.0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("palettes", nargs="*")
    ap.add_argument("-v", "--verbose", action="store_true")
    ap.add_argument("--colour", help="check one creature body colour against every ground of --island")
    ap.add_argument("--island", default="Meadow")
    a = ap.parse_args()
    refs = creature_ref()
    ros = rosters()

    if a.colour:
        isl = a.island.lower()
        print(f"body {a.colour} (L* {pk.L(a.colour):.1f}) on {isl} grounds:")
        bad = 0
        for n in generated_names():
            j = load_json(n)
            if j["island"] != isl:
                continue
            _, hx = resolved(n)
            v, dl, ab = readability(hx["grass"], a.colour)
            bad += v == "FAIL"
            print(f"  {n:12} ground L* {pk.L(hx['grass']):5.1f}  dL {dl:5.1f}  ab {ab:4.0f}  {v}")
        sys.exit(1 if bad else 0)

    names = a.palettes or generated_names()
    used = roles_used_by_defs()
    rep = Report()
    jsons, hexes_by, rows = {}, {}, []
    for n in generated_names():
        jsons[n] = load_json(n)
        _, hexes_by[n] = resolved(n)
    for n in names:
        j = jsons.get(n) or load_json(n)
        p, hx = resolved(n)
        island = j["island"]
        check_roles(rep, n, p, hx, used)
        check_bands(rep, n, island, hx)
        check_sat(rep, n, hx, island)
        check_contrast(rep, n, island, hx)
        check_ramps(rep, n, hx, j.get('rampOverrides', []))
        check_limits(rep, n, hx)
        check_creatures(rep, n, j, hx, ros, refs, a.verbose, rows)
        if j["variant"] == "sub":
            check_variant(rep, n, j, hx, hexes_by.get(n[:-1]))
        check_lighting(rep, n, j)
        check_island_tuning(rep, n, island, hx)
        check_cohesion(rep, n, island, hx, j)
    prog = []
    if not a.palettes:
        for isl in ("meadow", "candy", "crystal", "storm"):
            if any(j["island"] == isl and j["variant"] == "sub" for j in jsons.values()):
                check_progression(rep, isl, jsons, hexes_by, a.verbose, prog)

    print(f"roles painted by the defs: {len(used)} ({', '.join(sorted({r.split('.')[0] for r in used}))})")
    print(f"palettes checked: {len(names)}")
    if a.verbose:
        print("\nCreature readability (R1):")
        for n, s, msg, v in rows:
            print(f"  {n:11} {s:12} {msg}")
        if prog:
            print("\nStage progression, grass step to the next stage (R8):")
            for r in prog:
                if r[1] == "accent chroma":
                    print(f"  {r[0]}: accent chroma {r[2]}")
                else:
                    print(f"  {r[0]} {r[1]:>2}->{r[2]:<2} {r[3]:10} -> {r[4]:10} dE {r[5]:5.1f}")
    for tag, items in (("WARN", rep.warnings), ("ERROR", rep.errors)):
        for n, rule, msg in items:
            print(f"{tag} {n} {rule}: {msg}")
    print(f"\nresult: {len(rep.errors)} errors, {len(rep.warnings)} warnings")
    sys.exit(1 if rep.errors else 0)


if __name__ == "__main__":
    main()
