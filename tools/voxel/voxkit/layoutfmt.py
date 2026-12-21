"""One layout schema for every island (README "Layout format" is the reference). validate_layout.py, preview.py,
build.py farlod and the Studio layout modules (assets/kit/Layouts/<Island>.luau, which BuildStages reads) all go
through normalise() / normalise_island(), so the four islands' different first-pass spellings meet here and nowhere
else.

Stage layout, after normalise():
  stageId, palette, cell [col, row], floorY, name?, origin? (island-local, from _island.json stageOrigins)
  pieces[]          {kit, p, yaw, solid, boxes, class?, role?, est?, palette?, flags...}; boxes = the piece takes its
                    manifest collision boxes (solid and not colliderInLayout)
  landmarkPieces[]  pieces left to the island Landmark (preview and validation only; BuildStages never spawns them):
                    skipBuild, landmarkAssembly, role "landmarkAssembly", an `assembly` field, or a kit of the island's
                    landmark assembly
  collision[]       {shape: box | wedge | cylinder, c, s, yaw, group: WorldGround | WorldProp, note?} stage-local,
                    c = centre. From `collision` (Meadow), `collisionSlabs` top level or under functional ({c, s} or
                    {tag, p, size} with p the bottom centre; tag containing "prop" means WorldProp)
  functional        waypoint, gateIn, gateOut, gateSign, spawnZones[], chest, eggAltar {p, yaw, eggId?, kit?},
                    stands[] {p, yaw, kit?, upgradeId?, slot?}, bouncePads[] {p, yaw?, kit?, launch}, gliderPad
                    {p, yaw?, to?}, islandPortal {p, yaw, to, back?} (pass 11: island ends, BuildStages builds the arch),
                    alphaSpot {p, radius?}, flockNest {p}, summit {p, badge?}, fallBarriers[] {c, s,
                    edge?}, bridgeLanding {p}; hints kept as given: vista, outpost, landmark
Island file, after normalise_island():
  island, palette, stageOrigins {StageId: [x, y, z]}, landmark {assembly?, islandLocal, yaw}
  shell[]   island-local pieces streamed Persistent (undersides, keel, sky clouds), each may carry its own palette
  massif[]  island-local pieces streamed as one Atomic chunk per 128-stud cell (massif blocks and crowns)
  chunks[]  {id, origin (island-local, cell centre at baseY), palette, pieces (chunk-local), collision (chunk-local)}:
            built like a stage without a StageZone
Hub file (assets/world/layouts/Hub/hub.json), after normalise_hub(): hub, palette, pieces[] (plaza art, hub-local =
  world), collision[], functional {portals[], eggShop {p, yaw, eggStands[] {slot, p, yaw}}, leaderboard, flockRing,
  puffBridge, fallBarriers[]}, shell[], plots {PlotN: {centre, yaw, spawn, dailyGift, rebirth, index, pen,
  startSpawnZone, stands[] {slot, p, yaw, kit, upgradeId?}, pieces[] (that plot's art, hub-local)}}
Every piece may carry its own `palette` (a PaletteId such as Meadow_B); without one it takes its stage, chunk, island
or hub palette. placements() lists the (KitId, palette) pairs that result: build bakes them, upload sends them.
"""
from __future__ import annotations

import copy
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
ASSEMBLIES = os.path.join(REPO, "assets", "kit", "assemblies")
LAYOUTS = os.path.join(REPO, "assets", "world", "layouts")
CELL = 128

ALIASES = {"alpha": "alphaSpot", "alphaSpawn": "alphaSpot", "glider": "gliderPad"}
SHELL_ROLES = {"shell", "underside", "keel", "skyCloud", "cloud"}


def slab(s: dict) -> dict:
    """A collision entry in the canonical form {shape, c, s, yaw, group, note?}."""
    if "c" in s:
        c, size = list(s["c"]), list(s["s"])
    else:
        p, size = s["p"], list(s["size"])
        c = [p[0], p[1] + size[1] / 2, p[2]]
    tag = str(s.get("tag") or "")
    group = s.get("group") or ("WorldProp" if "prop" in tag.lower() else "WorldGround")
    out = {"shape": str(s.get("shape") or "box").lower(), "c": c, "s": size, "yaw": s.get("yaw", 0), "group": group}
    if s.get("note") or tag:
        out["note"] = s.get("note") or tag
    return out


def landmark_kits(island: str) -> set[str]:
    """KitIds of the island's landmark assembly (its pieces and far mesh)."""
    out: set[str] = set()
    if not os.path.isdir(ASSEMBLIES):
        return out
    for f in os.listdir(ASSEMBLIES):
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(ASSEMBLIES, f)))
            if str(a.get("island") or (a.get("placement") or {}).get("island") or "").lower() == island.lower():
                out |= {p["kit"] for p in a.get("pieces") or []}
                if (a.get("far") or {}).get("kit"):
                    out.add(a["far"]["kit"])
    return out


def assembly_for(island: str) -> str | None:
    if not os.path.isdir(ASSEMBLIES):
        return None
    for f in sorted(os.listdir(ASSEMBLIES)):
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(ASSEMBLIES, f)))
            if str(a.get("island") or "").lower() == island.lower():
                return f[:-5]
    return None


def is_landmark_piece(pc: dict, kits: set[str]) -> bool:
    return bool(pc.get("skipBuild") or pc.get("landmarkAssembly") or pc.get("assembly")
                or pc.get("role") == "landmarkAssembly" or pc.get("kit") in kits)


def _piece(pc: dict) -> dict:
    q = dict(pc)
    q.setdefault("yaw", 0)
    q["solid"] = pc.get("solid", True) is not False
    q["boxes"] = q["solid"] and not pc.get("colliderInLayout")
    if "cls" in q and "class" not in q:
        q["class"] = q.pop("cls")
    return q


def _split_gap(fb: dict) -> list[dict]:
    """A fall barrier with gap {x: [a, b]} or {z: [a, b]} (a bridge passes) as the one or two boxes either side."""
    gap = fb.get("gap")
    if not gap:
        return [fb]
    out = []
    for axis, i in (("x", 0), ("z", 2)):
        if axis in gap:
            a, b = sorted(gap[axis])
            lo, hi = fb["c"][i] - fb["s"][i] / 2, fb["c"][i] + fb["s"][i] / 2
            for s0, s1 in ((lo, min(a, hi)), (max(b, lo), hi)):
                if s1 - s0 > 0.01:
                    c, sz = list(fb["c"]), list(fb["s"])
                    c[i], sz[i] = (s0 + s1) / 2, s1 - s0
                    q = {k: v for k, v in fb.items() if k != "gap"}
                    q["c"], q["s"] = c, sz
                    out.append(q)
            return out
    return [{k: v for k, v in fb.items() if k != "gap"}]


def _functional(f: dict) -> dict:
    f = dict(f or {})
    for old, new in ALIASES.items():
        if old in f:
            v = f.pop(old)
            if f.get(new) is None:
                f[new] = v
    if isinstance(f.get("alphaSpot"), dict):
        a = dict(f["alphaSpot"])
        if "ring" in a and "radius" not in a:
            a["radius"] = a.pop("ring")
        f["alphaSpot"] = a
    pads = []
    for bp in f.get("bouncePads") or []:
        b = dict(bp)
        if "launchVelocity" in b and "launch" not in b:
            b["launch"] = b.pop("launchVelocity")
        pads.append(b)
    if pads:
        f["bouncePads"] = pads
    if f.get("fallBarriers"):
        f["fallBarriers"] = [b for fb in f["fallBarriers"] for b in _split_gap(fb)]
    for k in ("stands", "spawnZones", "bouncePads", "fallBarriers"):
        if f.get(k) is None:
            f.pop(k, None)
    for k in [k for k, v in f.items() if v is None]:
        del f[k]
    return f


def normalise(layout: dict, path: str | None = None, island: dict | None = None) -> dict:
    L = copy.deepcopy(layout)
    raw_f = L.get("functional") or {}
    coll = [slab(c) for c in (L.get("collision") or [])]
    coll += [slab(c) for c in (L.pop("collisionSlabs", None) or [])]
    coll += [slab(c) for c in (raw_f.get("collisionSlabs") or [])]
    L["collision"] = coll
    f = dict(raw_f)
    f.pop("collisionSlabs", None)
    L["functional"] = _functional(f)
    isl_name = str(L.get("stageId", "")).split("_")[0]
    kits = landmark_kits(isl_name) if isl_name else set()
    keep, lm = [], []
    for pc in L.get("pieces") or []:
        (lm if is_landmark_piece(pc, kits) else keep).append(_piece(pc))
    L["pieces"], L["landmarkPieces"] = keep, lm
    if island is None and path:
        ip = os.path.join(os.path.dirname(path), "_island.json")
        island = normalise_island(json.load(open(ip))) if os.path.exists(ip) else None
    if island and L.get("stageId") in (island.get("stageOrigins") or {}):
        L["origin"] = island["stageOrigins"][L["stageId"]]
    return L


def load(path: str) -> dict:
    return normalise(json.load(open(path)), path)


def normalise_island(I: dict, stages: dict | None = None) -> dict:
    """Canonical island file (see module note). stages: {StageId: normalised layout}, used for stage origins and the
    fallback palette when the file has none."""
    out = {"island": I.get("island"), "palette": I.get("palette"), "stageOrigins": dict(I.get("stageOrigins") or {}),
           "landmark": None, "shell": [], "massif": [], "chunks": []}
    lm = I.get("landmark") or {}
    name = str(lm.get("assembly") or lm.get("kit") or "").split("/")[-1].replace(".json", "")
    if not name and I.get("island"):
        name = assembly_for(I["island"]) or ""
    if lm or name:
        # p is island-local unless the entry names the stage it is local to (Crystal: "stage": 20)
        here = lm.get("islandLocal") or lm.get("origin") or (lm.get("p") if "stage" not in lm else None)
        out["landmark"] = {"assembly": name, "islandLocal": here, "yaw": lm.get("yaw", 0)}
    for st in (stages or {}).values():
        if st.get("stageId") and st["stageId"] not in out["stageOrigins"] and st.get("cell") is not None:
            col, row = st["cell"]
            out["stageOrigins"][st["stageId"]] = [col * CELL + CELL / 2, st.get("floorY", 0), row * CELL + CELL / 2]
    if not out["palette"] and stages:
        first = sorted(stages)[0]
        out["palette"] = stages[first].get("palette")
    # Candy / Storm: one top-level pieces list split by role; Meadow: shell {pieces} and chunks [...]
    for pc in I.get("pieces") or []:
        q = _piece(pc)
        (out["shell"] if (pc.get("role") in SHELL_ROLES) else out["massif"]).append(q)
    sh = I.get("shell")
    if isinstance(sh, dict) and isinstance(sh.get("pieces"), list):
        org = sh.get("origin") or [0, 0, 0]
        for pc in sh["pieces"]:
            q = _piece(pc)
            q["p"] = [q["p"][0] + org[0], q["p"][1] + org[1], q["p"][2] + org[2]]
            q.setdefault("role", "shell")
            q.setdefault("palette", sh.get("palette"))
            out["shell"].append(q)
    for ch in I.get("chunks") or []:
        out["chunks"].append({
            "id": ch.get("id"), "origin": ch.get("origin"), "palette": ch.get("palette") or out["palette"],
            "pieces": [_piece(p) for p in ch.get("pieces") or []],
            "collision": [slab(c) for c in ch.get("collision") or []]})
    return out


def load_island(island: str) -> tuple[dict, dict]:
    """(normalised island file, {StageId: normalised stage layout}) for assets/world/layouts/<island>/."""
    d = os.path.join(LAYOUTS, island)
    raw_isl = json.load(open(os.path.join(d, "_island.json"))) if os.path.exists(os.path.join(d, "_island.json")) else {}
    stages = {}
    for f in sorted(os.listdir(d)):
        if f.endswith(".json") and not f.startswith("_"):
            lay = json.load(open(os.path.join(d, f)))
            if "stageId" in lay:
                stages[lay["stageId"]] = normalise(lay, None, normalise_island(raw_isl))
    isl = normalise_island(raw_isl, stages)
    isl["island"] = isl["island"] or island
    return isl, stages


def normalise_hub(H: dict) -> dict:
    """Canonical hub file (see module note): plot pieces (field `plot`) move under their plot."""
    f = dict(H.get("functional") or {})
    out = {"hub": H.get("hubId") or "Hub", "palette": H.get("palette") or "Hub", "pieces": [], "plots": {},
           "collision": [slab(c) for c in (H.get("collision") or [])]
                        + [slab(c) for c in (H.get("collisionSlabs") or [])]
                        + [slab(c) for c in (f.pop("collisionSlabs", None) or [])],
           "shell": []}
    plots = f.pop("plots", None) or {}
    out["functional"] = _functional(f)
    for pid, pl in sorted(plots.items()):
        q = copy.deepcopy(pl)
        q["plotId"] = q.get("plotId") or pid
        q["pieces"] = []
        out["plots"][pid] = q
    for pc in H.get("pieces") or []:
        q = _piece(pc)
        pid = pc.get("plot")
        if pid and pid in out["plots"]:
            out["plots"][pid]["pieces"].append(q)
        else:
            out["pieces"].append(q)
    sh = H.get("shell")
    for pc in (sh.get("pieces") if isinstance(sh, dict) else sh) or []:
        q = _piece(pc)
        q["solid"], q["boxes"] = False, False
        out["shell"].append(q)
    return out


def load_hub() -> dict | None:
    p = os.path.join(LAYOUTS, "Hub", "hub.json")
    return normalise_hub(json.load(open(p))) if os.path.exists(p) else None


def placements(path: str) -> list[tuple[str, str]]:
    """(KitId, palette) for every piece a layout file places, the palette lower-case: the piece's own `palette`, else
    its chunk's, else the file's (a stage's palette; _island.json: the island palette or the first stage's; hub.json:
    the hub palette). Landmark-assembly pieces are left out (the assembly bakes its own palette)."""
    raw = json.load(open(path))
    base = str(raw.get("palette") or "")
    name = os.path.basename(path)
    if not base and name == "_island.json":
        first = os.path.join(os.path.dirname(path), f"{os.path.basename(os.path.dirname(path))}_01.json")
        base = str(json.load(open(first)).get("palette") or "") if os.path.exists(first) else ""
    out = []

    def add(pcs, pal):
        for pc in pcs or []:
            if isinstance(pc, dict) and pc.get("kit") and not (pc.get("skipBuild") or pc.get("landmarkAssembly")
                                                               or pc.get("role") == "landmarkAssembly"):
                out.append((pc["kit"], str(pc.get("palette") or pal or "").lower()))

    add(raw.get("pieces"), base)
    sh = raw.get("shell")
    if isinstance(sh, dict):
        add(sh.get("pieces"), sh.get("palette") or base)
    elif isinstance(sh, list):
        add(sh, base)
    for ch in raw.get("chunks") or []:
        add(ch.get("pieces"), ch.get("palette") or base)
    return [(k, p) for k, p in out if p]


def islands() -> list[str]:
    return sorted(d for d in os.listdir(LAYOUTS) if os.path.isdir(os.path.join(LAYOUTS, d))
                  and any(f.endswith(".json") and not f.startswith("_") and f.split("_")[0] == d
                          for f in os.listdir(os.path.join(LAYOUTS, d))))
