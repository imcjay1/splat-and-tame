#!/usr/bin/env python3
"""Generate every palette JSON in this folder from specs.py.   python3 tools/voxel/palettes/generate.py

Naming: hub, meadow_a .. meadow_e, meadow_ab .. meadow_eb (b sub-variants), candy_*, crystal_a..e (draft), storm_a..e
(draft). The older names meadow, candy, crystal, storm, meadow_autumn and base are the proof-batch palettes and are
left alone."""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import palkit as pk
import specs

HERE = os.path.dirname(os.path.abspath(__file__))
ROLE_KEYS = ["choc", "sky", "berry", "orange", "jelly", "jelly_lime", "jelly_blue", "ice", "glass", "cloud", "cloud_grey", "cloud_dark", "scorch", "grass", "soil", "stone", "rock", "path", "wood", "bark", "leaf", "leaf_alt", "roof", "cloth", "cloth2", "metal",
             "gold", "trim", "accent", "accent2", "glow", "water", "snow", "flower_a", "flower_b", "window", "ink"]
RAMPED = [r for r in ROLE_KEYS if r not in ("glow",)]
MATERIALS = {"glow": {"material": "Neon"}, "water": {"material": "Glass", "transparency": 0.35},
             "jelly": {"material": "Glass", "transparency": 0.25}, "jelly_lime": {"material": "Glass", "transparency": 0.25},
             "jelly_blue": {"material": "Glass", "transparency": 0.25}}


def base_roles(island, a):
    d = dict(specs.ISLAND_DEFAULTS.get(island, specs.ISLAND_DEFAULTS["meadow"]))
    r = dict(d)
    for k in ("grass", "soil", "rock", "leaf", "path"):
        r[k] = pk.lch(*a[k][1:]) if isinstance(a[k], tuple) else a[k]
    r["accent"], r["accent2"] = a["accent"], a["accent2"]
    if island != "crystal":
        r["leaf_alt"] = a["accent2"]   # Glassreach keeps its own lilac leaf_alt
    r.setdefault("flower_a", a["accent"])
    r["flower_b"] = a.get("flower_b", a["accent2"] if island != "meadow" else "#FFF1D6")
    for k, v in a.items():
        if k in ROLE_KEYS and k not in ("grass", "soil", "rock", "leaf", "path"):
            r[k] = v
    if "flower_a" not in a:
        r["flower_a"] = a["accent"]
    r["gold"] = a.get("gold", r["gold"])
    r["_ramps"] = dict(specs.COMMON_RAMPS, **specs.ISLAND_RAMPS.get(island, {}), **a.get("ramps", {}))
    r["_soft"] = island in ("candy", "storm")
    r["_mat"] = a.get("materials", {})
    r["_cool"] = island in specs.COOL_SHADES
    r["_cliff"] = dict(specs.ISLAND_CLIFF.get(island, {}), **a.get("cliff", {}))
    return {k: (pk.clamp_light(v) if isinstance(v, str) else v) for k, v in r.items()}


def with_ramps(roles):
    roles = dict(roles)
    overrides = roles.pop("_ramps", {})
    warm = not roles.pop("_cool", False)
    soft = roles.pop("_soft", False)
    mat = roles.pop("_mat", {})
    cliff = roles.pop("_cliff", {})
    out = dict(roles)
    for k in RAMPED:
        out[k + ".shade"] = pk.shade(roles[k], warm)
        out[k + ".light"] = pk.light(roles[k])
        out[k + ".dark"] = pk.dark(roles[k])
    out["glow.light"] = pk.light(roles["glow"])
    if soft:
        # Sugar Shelf lawns: the generic x0.80 / x1.25 ramp makes the GrassTile patches and tufts loud. Candy gets a gentle
        # ramp (lightness x0.92 / x1.07, a little less saturated) so the speckle reads as sugar-dusting, not noise.
        hh, l, s = pk.hls(roles["grass"])
        import colorsys
        out["grass.shade"] = pk.rgb2h(colorsys.hls_to_rgb(hh, l * 0.92, s * 0.85))
        out["grass.light"] = pk.rgb2h(colorsys.hls_to_rgb(hh, min(1.0, l * 1.07), s * 0.85))
        overrides = dict(overrides, **{"grass.shade": out["grass.shade"], "grass.light": out["grass.light"]})
    for k, v in overrides.items():   # identity ramps: e.g. russet canopy tops (the Tree paints tops with leaf.light)
        out[k] = pk.clamp_light(v)
    # exterior rock (T_Rock_* rim, lobes, underside): its own ramp so it can be darker than the island's prop rock;
    # by default a copy of the final rock ramp
    for sfx in ("", ".light", ".shade", ".dark"):
        out["cliff" + sfx] = cliff.get(sfx.lstrip(".") or "base", out["rock" + sfx])
    cl_over = {"cliff" + ("" if k == "base" else "." + k) for k in cliff}
    cl_over |= {"cliff" + k[len("rock"):] for k in overrides if k in ("rock.light", "rock.shade", "rock.dark")}
    out["_overrides"] = sorted(set(overrides) | cl_over)
    out["_mat"] = mat
    return out


def sub_variant(roles, a):
    hue, dl = a["b"][:2]
    sat = a["b"][2] if len(a["b"]) > 2 else 1.0
    r = dict(roles)
    r["grass"] = pk.shift(roles["grass"], hue, dl, sat)
    r["leaf"] = pk.shift(roles["leaf"], hue, dl)
    return r


def lighting(island, a):
    p = specs.PRESETS[island]
    l = a["light"]
    return {
        "preset": island,
        "clockTime": round(p["clock"] + l["clock"], 2), "clockDelta": l["clock"],
        "densityDelta": l["density"], "saturationDelta": l["sat"],
        "skyTop": l["sky_top"], "skyHorizon": l["sky_horizon"],
        "atmosphereColour": p["fog"], "atmosphereDecay": p["decay"], "outdoorAmbient": p["ambient"],
        "colourShiftTop": p["shift"], "colourCorrectionTint": p["tint"],
        "fog": pk.mix(l["sky_horizon"], p["fog"], 0.5),
    }


def write(name, island, area, roles, status, variant, lit, stages, parent=None):
    overrides = roles.pop("_overrides", [])
    mats = dict(MATERIALS, **roles.pop("_mat", {}))
    data = {
        "name": name, "extends": "base", "island": island, "area": area["key"], "title": area["name"], "variant": variant,
        "stages": stages, "status": status, "jitter": 0.03 if island == "candy" else 0.05, "rampOverrides": overrides,
        "note": f"{island} {area['name']} ({variant}). Generated by tools/voxel/palettes/generate.py from specs.py; do not hand edit.",
        "roles": {k: roles[k].upper() for k in sorted(roles)},
        "materials": mats,
        "lighting": lit,
    }
    with open(os.path.join(HERE, f"{name}.json"), "w") as f:
        json.dump(data, f, indent=1)
        f.write("\n")


def stage_list(island, key, b):
    i = "abcde".index(key)
    ks = range(i * 4 + 1, i * 4 + 5)
    return [k for k in ks if (k % 2 == 0) == b]   # odd stages main, even stages sub-variant


def main():
    n = 0
    for island, areas in specs.AREAS.items():
        for a in areas:
            roles = with_ramps(base_roles(island, a))
            lit = lighting(island, a)
            if island == "hub":
                write("hub", "hub", a, roles, "final", "main", lit, [])
                n += 1
                continue
            status = "draft" if island in ("crystal", "storm") else "final"
            write(f"{island}_{a['key']}", island, a, roles, status, "main", lit, stage_list(island, a["key"], False))
            n += 1
            if True:
                rb = with_ramps(sub_variant(base_roles(island, a), a))
                write(f"{island}_{a['key']}b", island, a, rb, status, "sub", lit, stage_list(island, a["key"], True))
                n += 1
    print(f"wrote {n} palettes")


if __name__ == "__main__":
    main()
