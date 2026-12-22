"""Kit pipeline: def -> voxel grid -> mesh -> GLB + textures + preview + entry.

Files (AGENTS.md: shared folders, each modeller writes only its own KitId prefixes):
    tools/voxel/defs/<group>/<KitId>.py         a def; files and folders starting with "_" are helpers, never built
    assets/kit/meshes/<KitId>.glb               mesh (upload as Model)
    assets/kit/textures/<KitId>__<pal>.png      per-piece atlas per palette (unique-texture pieces, opt-in)
    assets/kit/textures/atlas__<pal>.png        shared area atlas per palette (the default; upload.py writes it)
    assets/kit/previews/<KitId>__<pal>.png      previews
    assets/kit/entries/<KitId>.json             build record: sizes, pivot, parts, tris, collision boxes, hashes
    assets/kit/uploaded_ids.json                Roblox ids (written only by the upload agent through upload.py)
    assets/kit/manifest.json                    merged view for Studio (build.py --manifest-only)
Reference examples (tools/voxel/examples/) build into tools/voxel/examples/_build/ instead, never into assets/kit.

API stability: list_defs() items are strings (the def name) with extra attributes; build_asset(), load_def(), expand()
accept a def name or a DefRef; the old keyword voxel= still overrides the tier.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import re
import sys
import time
import zlib
from dataclasses import dataclass

import numpy as np
from PIL import Image

from . import collision, export, luau, mesher, palette as palmod, render, roles
from .grid import VoxelGrid

TOOLS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # tools/voxel
REPO = os.path.dirname(os.path.dirname(TOOLS))
DEFS = os.path.join(TOOLS, "defs")
EXAMPLES = os.path.join(TOOLS, "examples")
KIT = os.path.join(REPO, "assets", "kit")
EXAMPLE_OUT = os.path.join(EXAMPLES, "_build")
UPLOADED = os.path.join(KIT, "uploaded_ids.json")
CONFIG = json.load(open(os.path.join(TOOLS, "kit_config.json")))
TIERS = {"F": 0.25, "S": 0.5, "T": 1.0}
TIER_OF = {v: k for k, v in TIERS.items()}
PREFIXES = {"T": "terrain", "K": "sky", "N": "nature", "C": "candy", "X": "crystal", "St": "storm", "G": "structures",
            "F": "structures", "O": "structures", "B": "structures", "H": "hub", "P": "hub", "L": "landmarks",
            "D": "decor", "W": "weapons",
            # premium12: animated signs, eggs with their altars, podiums and machines
            "S": "signs", "E": "eggs", "M": "machines"}
KITID = re.compile(r"^(St|T|N|C|X|G|F|O|H|P|L|K|B|D|W|S|E|M)_[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*$")


class DefRef(str):
    """A def: behaves as its name (old code does `d in names`, f"{d}.py"), and carries where it lives."""
    path: str
    group: str
    example: bool

    def __new__(cls, path: str, group: str, example: bool = False):
        obj = super().__new__(cls, os.path.splitext(os.path.basename(path))[0])
        obj.path, obj.group, obj.example = path, group, example
        return obj

    @property
    def stem(self) -> str:
        return str(self)

    @property
    def category(self) -> str:
        return self.group

    @property
    def rel(self) -> str:
        return os.path.relpath(self.path, REPO)


@dataclass
class Ctx:
    """What a builder gets besides the grid."""
    name: str
    params: dict
    voxel: float
    tile: int
    rng: np.random.Generator
    seed: int
    tier: str = "S"

    def studs(self, n: float) -> int:
        """Studs -> whole voxels at this piece's voxel size."""
        return max(1, int(round(n / self.voxel)))


def prefix_group(kid: str) -> str | None:
    m = KITID.match(kid)
    return PREFIXES.get(m.group(1)) if m else None


def list_defs(include_examples: bool = False, examples_only: bool = False) -> list[DefRef]:
    out: list[DefRef] = []
    if (include_examples or examples_only) and os.path.isdir(EXAMPLES):
        for f in sorted(os.listdir(EXAMPLES)):
            if f.endswith(".py") and not f.startswith("_"):
                out.append(DefRef(os.path.join(EXAMPLES, f), prefix_group(f[:-3]) or "misc", True))
    if examples_only:
        return out
    for root, dirs, files in os.walk(DEFS):
        dirs[:] = sorted(d for d in dirs if not d.startswith(("_", ".")))
        for f in sorted(files):
            if f.endswith(".py") and not f.startswith("_"):
                grp = os.path.relpath(root, DEFS).split(os.sep)[0]
                out.append(DefRef(os.path.join(root, f), "misc" if grp == "." else grp))
    return out


def _ref(d) -> DefRef:
    if isinstance(d, DefRef):
        return d
    for r in list_defs() + list_defs(examples_only=True):  # production defs win over examples
        if r == d:
            return r
    raise KeyError(f"no def named {d!r} under {os.path.relpath(DEFS, REPO)} or examples")


def load_def(d):
    ref = _ref(d)
    folder = os.path.dirname(ref.path)
    if folder not in sys.path:  # defs import their group's _helpers modules by plain name
        sys.path.insert(0, folder)
    spec = importlib.util.spec_from_file_location(f"voxdefs.{ref.group}.{ref}", ref.path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)  # type: ignore[union-attr]
    return mod


def kit_id(ref, meta: dict) -> str:
    return meta.get("kit") or meta.get("name") or str(ref)


def expand(d) -> list[tuple[str, dict]]:
    """A def with META['variants'] becomes one piece per variant (KitId_A, KitId_B ...), each its own mesh."""
    ref = _ref(d)
    meta = load_def(ref).META
    kid = kit_id(ref, meta)
    variants = meta.get("variants")
    if not variants:
        return [(kid, {})]
    return [(f"{kid}_{k}", dict(v, variant=k)) for k, v in variants.items()]


def _seed(name: str) -> int:
    return zlib.crc32(name.encode()) & 0x7FFFFFFF


def tier_and_voxel(meta: dict, override: float | None = None) -> tuple[str, float]:
    """META['voxel'] (0.25 / 0.5 / 1.0) or META['tier'] (F / S / T); default S. An explicit override wins."""
    if override:
        v = float(override)
    elif meta.get("voxel"):
        v = float(meta["voxel"])
    else:
        v = TIERS[meta.get("tier", "S")]
    return TIER_OF.get(v, "?"), v


def budget_for(kid: str, meta: dict, group: str) -> int:
    if meta.get("budget"):
        return int(meta["budget"])
    best = max((k for k in CONFIG["kitBudgets"] if kid.startswith(k)), key=len, default=None)
    if best:
        return int(CONFIG["kitBudgets"][best])
    b = CONFIG["budgets"]
    return int(b.get(meta.get("category", ""), b.get(group, b["default"])))


def build_grid(d, asset: str, params: dict, voxel: float | None = None):
    ref = _ref(d)
    mod = load_def(ref)
    meta = dict(mod.META)
    meta.update(params.get("meta", {}))
    tier, vox = tier_and_voxel(meta, voxel)
    tile = int(round(CONFIG["tileStuds"] / vox))
    W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
    seed = _seed(asset) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    mod.build(g, Ctx(asset, params, vox, tile, np.random.default_rng(seed), seed, tier))
    return g, meta, tier, vox


LAYOUTS = os.path.join(REPO, "assets", "world", "layouts")


def layout_files() -> list[str]:
    """Every committed stage layout and island shell file: assets/world/layouts/<Island>/<StageId>.json, _island.json."""
    out = []
    for isl in sorted(os.listdir(LAYOUTS)) if os.path.isdir(LAYOUTS) else []:
        d = os.path.join(LAYOUTS, isl)
        if os.path.isdir(d):
            out += [os.path.join(d, f) for f in sorted(os.listdir(d))
                    if f.endswith(".json") and (not f.startswith("_") or f == "_island.json")]
    return out


_LAYOUT_PALS: dict[str, set[str]] | None = None


def layout_palettes() -> dict[str, set[str]]:
    """KitId -> palettes the committed layouts place it with: each piece's own `palette`, else its chunk's or its
    file's (stage palette; island palette for _island.json; hub palette) - layoutfmt.placements(). build_asset bakes
    these on top of the def's own list, so every placed piece has a texture for its stage or area."""
    global _LAYOUT_PALS
    if _LAYOUT_PALS is None:
        from . import layoutfmt
        known = set(palmod.available())
        out: dict[str, set[str]] = {}
        for f in layout_files():
            try:
                pairs = layoutfmt.placements(f)
            except (ValueError, KeyError):
                continue
            for kid, pal in pairs:
                if pal in known:
                    out.setdefault(kid, set()).add(pal)
        _LAYOUT_PALS = out
    return _LAYOUT_PALS


def texture_mode(kid: str, meta: dict, reason: bool = False):
    """'shared' (area atlas, the default: world_spec 2.3/2.4) unless the def sets META['texture'] or the KitId matches
    a kit_config textureUnique prefix (per-piece baked texture with AO, opt-in). build_asset also falls back to
    'unique' for a default piece that is over its triangle budget only with the area atlas (uniqueWhenOverBudget)."""
    if meta.get("texture"):
        m, why = meta["texture"], "META['texture']"
    elif any(kid.startswith(p) for p in CONFIG.get("textureUnique", [])):
        m, why = "unique", "kit_config textureUnique"
    else:
        m, why = CONFIG.get("textureMode", "shared"), "default"
    return (m, why) if reason else m


def is_ground_tile(meta: dict) -> bool:
    """A flat tileable ground tile: all four sides closed, so tiles abut and far-off mip levels see the neighbour."""
    tags = meta.get("tags", [])
    return "ground" in tags and "tileable" in tags and all(c in meta.get("closed", ()) for c in ("+x", "-x", "+z", "-z"))


def mesh_piece(g, meta: dict, asset: str, primary, vox: float, budget: int):
    """Mesh a piece in its texture mode. Returns (MeshResult, mode, reason, triangles with the area atlas or None)."""
    mode, why = texture_mode(asset, meta, reason=True)
    kw = dict(closed=tuple(meta.get("closed", ())), k=CONFIG.get("texelsPerVoxel", 4), name=asset)
    if is_ground_tile(meta):
        kw.update(pad=CONFIG.get("groundGutter", 16), wrap=True)
    try:
        res = mesher.mesh(g, primary, vox, mode=mode, **kw)
    except RuntimeError:
        if not kw.get("wrap"):
            raise
        kw["pad"] = 4  # a ground tile cut into many quads (icing dents) cannot carry the wide gutter in 1024 texels
        try:
            res = mesher.mesh(g, primary, vox, mode=mode, **kw)
        except RuntimeError:
            kw.update(pad=1, wrap=False)
            res = mesher.mesh(g, primary, vox, mode=mode, **kw)
    shared_tris = res.tris if mode == "shared" else None
    ratio = CONFIG.get("uniqueWhenTrisRatio")
    over = res.tris > budget and CONFIG.get("uniqueWhenOverBudget", True)
    if why == "default" and mode == "shared" and (over or ratio):
        # the area atlas keeps each colour role a separate merge, so hand-painted mottling multiplies triangles; a
        # piece that only fits its budget with a per-piece texture gets one (reported in the entry). Optional:
        # also when the atlas costs more than uniqueWhenTrisRatio x the per-piece triangles.
        alt = mesher.mesh(g, primary, vox, mode="unique", **kw)
        if over and alt.tris < res.tris:
            res, mode, why = alt, "unique", "over budget with the area atlas"
        elif ratio and res.tris > ratio * alt.tris:
            res, mode, why = alt, "unique", f"area atlas costs over {ratio:g}x the triangles"
    return res, mode, why, shared_tris


def collision_policy(kid: str, meta: dict) -> tuple[str, int]:
    """(mode, box limit). mode: 'kit' (greedy boxes from the voxels), 'layout' (META['collision'] = 'layout': large
    walkable pieces whose collision the layout's collisionSlabs own) or 'none' (META['collision'] = 'none', or a
    kit_config noCollisionPrefixes KitId: island undersides and the keel, which nobody walks on). Limit: META
    max_col_boxes, else the longest kit_config collisionBoxLimits prefix (massif masses 24), else maxCollisionBoxes."""
    flag = meta.get("collision")
    if flag in ("layout", "none"):
        mode = flag
    elif any(kid.startswith(p) for p in CONFIG.get("noCollisionPrefixes", [])):
        mode = "none"
    else:
        mode = "kit"
    if meta.get("max_col_boxes"):
        return mode, int(meta["max_col_boxes"])
    lim = CONFIG.get("collisionBoxLimits", {})
    best = max((p for p in lim if kid.startswith(p)), key=len, default=None)
    return mode, int(lim[best]) if best else int(CONFIG["maxCollisionBoxes"])


def atlas_path(palette: str) -> str:
    return os.path.join(KIT, "textures", f"atlas__{palette}.png")


def write_atlases(palettes=None) -> dict[str, dict]:
    """Area atlas PNG per palette (git-ignored, like every texture) and its hash: what upload.py sends as Images."""
    out = {}
    os.makedirs(os.path.join(KIT, "textures"), exist_ok=True)
    for p in palettes or palmod.available():
        img = palmod.load(p).atlas()
        path = atlas_path(p)
        Image.fromarray(img, "RGB").save(path, optimize=True)
        out[p] = {"file": os.path.relpath(path, REPO), "atlasHash": hashlib.sha1(img.tobytes()).hexdigest()[:16]}
    return out


def out_dirs(example: bool) -> dict[str, str]:
    root = EXAMPLE_OUT if example else KIT
    return {k: os.path.join(root, k) for k in ("meshes", "textures", "previews", "entries")}


def build_asset(d, asset: str, params: dict, voxel: float | None = None, palettes: list[str] | None = None,
                obj: bool = False, preview_size: int | None = None, write: bool = True, previews: str = "all") -> dict:
    ref = _ref(d)
    t0 = time.perf_counter()
    g, meta, tier, vox = build_grid(ref, asset, params, voxel)
    W, H, D = g.shape
    t_build = time.perf_counter() - t0
    pals = list(palettes or meta.get("palettes") or meta.get("islands") or ["meadow"])
    own_pals = list(pals)
    if not palettes and CONFIG.get("bakeLayoutPalettes", True):
        pals += sorted(layout_palettes().get(asset, set()) - set(pals))
    primary = palmod.load(pals[0])
    budget = budget_for(asset, meta, ref.group)
    t1 = time.perf_counter()
    res, mode, why, shared_tris = mesh_piece(g, meta, asset, primary, vox, budget)
    t_mesh = time.perf_counter() - t1
    t2 = time.perf_counter()
    texs = {p: mesher.texture(g, res, palmod.load(p), ao=CONFIG.get("ao", True)) for p in pals}
    t_bake = time.perf_counter() - t2
    walk_y = meta.get("ground_y") if "walkable" in meta.get("tags", []) else None
    col_mode, col_limit = collision_policy(asset, meta)
    cols = [] if col_mode != "kit" else collision.boxes(g, vox, tier, walkable_y=walk_y, max_boxes=col_limit)

    files: dict[str, str] = {}
    t_render = 0.0
    glb_hash = None
    dirs = out_dirs(ref.example)
    if write:
        for p in dirs.values():
            os.makedirs(p, exist_ok=True)
        glb = os.path.join(dirs["meshes"], f"{asset}.glb")
        # shared-atlas GLBs carry UVs but no image: the area atlas is uploaded once per palette and set as TextureID,
        # so a palette edit never changes a mesh upload
        export.write_glb(glb, res, primary, texs.get(pals[0]), asset,
                         embed=CONFIG.get("embedTexture", True) and mode == "unique")
        files["glb"] = os.path.relpath(glb, REPO)
        glb_hash = hashlib.sha1(open(glb, "rb").read()).hexdigest()[:16]
        if mode == "unique":
            for p, t in texs.items():
                if t is not None:
                    tp = os.path.join(dirs["textures"], f"{asset}__{p}.png")
                    Image.fromarray(t, "RGB").save(tp, optimize=True)
                    files[f"texture:{p}"] = os.path.relpath(tp, REPO)
        if obj:
            od = os.path.join(TOOLS, "build", asset)
            os.makedirs(od, exist_ok=True)
            if texs.get(pals[0]) is not None:
                Image.fromarray(texs[pals[0]]).save(os.path.join(od, f"{asset}.png"))
            export.write_obj(os.path.join(od, f"{asset}.obj"), res, primary, f"{asset}.png")
        tr = time.perf_counter()
        pres, ptex, poffs = res, texs, None
        if meta.get("preview_tile"):
            nx, nz = meta["preview_tile"]
            pres = mesher.mesh(g, primary, vox, closed=(), mode=mode, k=CONFIG.get("texelsPerVoxel", 4), name=asset,
                               **({"pad": res.pad, "wrap": res.wrap} if res.wrap else {}))
            ptex = {p: mesher.texture(g, pres, palmod.load(p), ao=CONFIG.get("ao", True)) for p in pals}
            poffs = [((i - (nx - 1) / 2) * W * vox, 0, (j - (nz - 1) / 2) * D * vox) for i in range(nx) for j in range(nz)]
        for p in (own_pals if previews == "all" else [] if previews == "none" else pals[:1]):
            img = render.render(pres, palmod.load(p), ptex[p], size=preview_size or CONFIG["previewSize"],
                                offsets=poffs, label=f"{asset}  [{p}]  {res.tris} tris  tier {tier}"
                                + (f"  (tiled {len(poffs)})" if poffs else ""))
            pp = os.path.join(dirs["previews"], f"{asset}__{p}.png")
            img.save(pp, optimize=True)
            files[f"preview:{p}"] = os.path.relpath(pp, REPO)
        t_render = time.perf_counter() - tr

    # same formula as the first pipeline (solid voxels + dims + voxel + closed sides), so entries built before stay
    # comparable; pieces whose mesh also depends on roles (extra parts, shared-atlas UVs) add those
    h = hashlib.sha1(np.ascontiguousarray(g.solid).tobytes() + repr((W, H, D, vox, meta.get("closed"))).encode())
    if mode == "shared" or len(res.parts) > 1:
        for p in res.parts:
            h.update(p.name.encode() + p.positions.tobytes() + p.uvs.tobytes())
    ghash = h.hexdigest()[:16]
    thash = ({} if mode == "shared" else
             {p: hashlib.sha1(t.tobytes()).hexdigest()[:16] for p, t in texs.items() if t is not None})
    size_mesh = res.bounds_max - res.bounds_min
    centre = (res.bounds_max + res.bounds_min) / 2
    roles_used = sorted({r for i, r in enumerate(g.roles) if i and (g.data == i).any()})
    entry = {
        "name": asset,
        "kitId": asset,
        "def": ref.rel,
        "variant": params.get("variant"),
        "group": ref.group,
        "category": meta.get("category", ref.group),
        "example": ref.example,
        "tier": tier,
        "texture": mode,
        "textureReason": why,
        "sharedTris": shared_tris if shared_tris is not None else None,
        "tags": meta.get("tags", []),
        "solid": bool(meta.get("solid", any(t in ("solid", "solid-trunk") for t in meta.get("tags", [])))),
        "island": meta.get("island", "any"),
        "palettes": pals,
        "voxelSize": vox,
        "voxels": [W, H, D],
        "span": int(max(W, H, D)),
        "footprintStuds": [round(W * vox, 4), round(H * vox, 4), round(D * vox, 4)],
        "meshSizeStuds": [round(float(x), 4) for x in size_mesh],
        # vector from the MeshPart centre (Roblox puts it at the mesh bounds centre) to the anchor (bottom centre of
        # the footprint): set MeshPart.PivotOffset = CFrame.new(pivotOffset)
        "pivotOffset": [round(float(-c), 4) for c in centre],
        "groundY": None if meta.get("ground_y") is None else round(meta["ground_y"] * vox, 4),
        "closedSides": meta.get("closed", []),
        "tris": res.tris,
        "budget": budget,
        "overBudget": bool(res.tris > budget or res.tris > CONFIG["budgets"]["hardCap"]),
        "voxelCount": g.count(),
        "roles": roles_used,
        "atlas": {"width": res.atlas_size[0], "height": res.atlas_size[1], "texelsPerVoxel": res.k},
        "parts": [{
            "name": p.name, "material": p.material, "textured": p.textured, "tris": p.tris,
            "transparency": p.transparency, "role": p.role,
            "size": [round(float(x), 4) for x in (p.positions.max(0) - p.positions.min(0))],
            "centre": [round(float(x), 4) for x in (p.positions.max(0) + p.positions.min(0)) / 2],
            "colour": None if p.textured else {pl: palmod.load(pl).hex(p.role) for pl in pals},
        } for p in res.parts],
        "collision": cols,
        "collisionMode": col_mode,  # kit: boxes above; layout: the layout's collisionSlabs own it; none: never collides
        "collisionLimit": col_limit,
        "geometryHash": ghash,
        "glbHash": glb_hash,  # the exact file uploaded; changes with exporter fixes even when the voxels do not
        "textureHash": thash,
        "spec": meta.get("spec", {}),
        # attach points, sign faces ... (structures); may be a function of the variant params, as in their driver
        "sockets": (meta["sockets"](params) if callable(meta.get("sockets")) else meta.get("sockets")),
        "files": files,
        "timings": {"build": round(t_build, 3), "mesh": round(t_mesh, 3), "bake": round(t_bake, 3),
                    "render": round(t_render, 3)},
    }
    if write:
        path = os.path.join(dirs["entries"], f"{asset}.json")
        if os.path.exists(path):
            try:
                old = json.load(open(path))
            except ValueError:  # a half-written entry from a crashed build: replace it
                old = {}
            if old.get("roblox"):  # legacy per-entry ids (proof batch): kept; manifest checks the hashes
                entry["roblox"] = old["roblox"]
            # timings change on every build; keep the old file when nothing else did, so rebuilds give clean diffs
            if old and old.get("timings") is not None and \
                    {k: v for k, v in old.items() if k != "timings"} == \
                    json.loads(json.dumps({k: v for k, v in entry.items() if k != "timings"})):
                write = False
    if write:
        tmp = f"{path}.{os.getpid()}.tmp"
        with open(tmp, "w") as f:
            json.dump(entry, f, indent=2)
            f.write("\n")
        os.replace(tmp, path)  # never leave a half-written entry behind
    return entry


# ---- uploads and manifest ---------------------------------------------------------------------------------------

def _merge_entry(entry: dict):
    """Original API (used by group drivers): write an entry, keeping any legacy per-entry Roblox ids."""
    entry.setdefault("kitId", entry.get("name"))
    path = _entry_path(entry["kitId"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        old = json.load(open(path))
        if old.get("roblox") and not entry.get("roblox"):
            entry["roblox"] = old["roblox"]
    with open(path, "w") as f:
        json.dump(entry, f, indent=2)
        f.write("\n")


def _entry_path(name: str) -> str:
    return os.path.join(KIT, "entries", f"{name}.json")


def all_entries(include_examples: bool = False) -> dict[str, dict]:
    out: dict[str, dict] = {}
    dirs = [os.path.join(KIT, "entries")] + ([os.path.join(EXAMPLE_OUT, "entries")] if include_examples else [])
    for d in dirs:
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".json"):
                try:
                    e = json.load(open(os.path.join(d, f)))
                except (FileNotFoundError, json.JSONDecodeError):
                    continue  # taken out or half written by another run as we listed (sealmerge cell meshes)
                e.setdefault("kitId", e.get("name"))
                if e["kitId"] in out and e.get("example"):
                    continue  # a production piece wins over the reference example with the same KitId
                out[e["kitId"]] = e
    return dict(sorted(out.items()))


all_meta = all_entries  # older name


def load_uploaded() -> dict:
    d = json.load(open(UPLOADED)) if os.path.exists(UPLOADED) else {}
    for k in ("pieces", "images", "legacy"):
        d.setdefault(k, {})
    return d


def save_uploaded(data: dict):
    for k in ("pieces", "images"):
        data[k] = dict(sorted(data[k].items()))
    with open(UPLOADED, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def record_upload(name: str, kind: str, asset_id: str | None = None, palette: str | None = None,
                  operation: str | None = None, parts: list | None = None):
    """Record an uploaded Model (kind 'model'), its parts' mesh ids (kind 'parts') or an Image (kind 'image')."""
    e = all_entries(include_examples=True)[name]
    up = load_uploaded()
    stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    rec = up["pieces"].setdefault(name, {})
    if kind == "model":
        rec.clear()
        rec.update({"modelId": str(asset_id), "geometryHash": e["geometryHash"], "glbHash": e.get("glbHash"),
                    "tris": e["tris"],
                    "operation": operation, "uploadedAt": stamp, "file": e["files"].get("glb")})
    elif kind == "parts":
        rec["parts"] = parts
        textured = next((p for p in parts if p.get("textureId")), None)
        if textured and e.get("texture", "unique") == "unique":
            prim = e["palettes"][0]
            rec.setdefault("textures", {})[prim] = {"imageId": textured["textureId"],
                                                    "textureHash": e["textureHash"].get(prim),
                                                    "source": "model-import", "uploadedAt": stamp}
    elif kind == "image":
        rec.setdefault("textures", {})[palette] = {"imageId": str(asset_id), "textureHash": e["textureHash"][palette],
                                                   "operation": operation, "uploadedAt": stamp,
                                                   "file": e["files"].get(f"texture:{palette}")}
    else:
        raise SystemExit(f"unknown kind {kind}")
    save_uploaded(up)


def record_atlas(palette: str, asset_id: str, operation: str | None = None):
    """Record an uploaded area atlas Image for a palette (shared-texture pieces take it as TextureID)."""
    up = load_uploaded()
    img = palmod.load(palette).atlas()
    up["images"][palette] = {"imageId": str(asset_id), "atlasHash": hashlib.sha1(img.tobytes()).hexdigest()[:16],
                             "slots": len(roles.slot_table()), "operation": operation,
                             "uploadedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                             "file": os.path.relpath(atlas_path(palette), REPO)}
    save_uploaded(up)


def atlas_ids(up: dict | None = None) -> dict[str, str | None]:
    """palette -> uploaded atlas image id, only where the upload matches the palette's current atlas."""
    up = up or load_uploaded()
    out = {}
    for p, v in up["images"].items():
        try:
            cur = hashlib.sha1(palmod.load(p).atlas().tobytes()).hexdigest()[:16]
        except FileNotFoundError:
            continue
        out[p] = v.get("imageId") if v.get("atlasHash") == cur else None
    return out


def ids_for(e: dict, up: dict) -> dict:
    """Ids that still match the built art: uploaded_ids.json first, then a legacy per-entry 'roblox' block."""
    rec = up["pieces"].get(e["kitId"])
    if rec and rec.get("geometryHash") == e["geometryHash"]:
        # textures depend on the voxels and UV layout only; the model also on the exact GLB bytes (exporter fixes)
        tex = {p: t["imageId"] for p, t in (rec.get("textures") or {}).items()
               if t.get("textureHash") == e["textureHash"].get(p) and t.get("source") != "model-import"}
        model_ok = not rec.get("glbHash") or not e.get("glbHash") or rec["glbHash"] == e["glbHash"]
        if model_ok:
            tex.update({p: t["imageId"] for p, t in (rec.get("textures") or {}).items()
                        if t.get("textureHash") == e["textureHash"].get(p)})
            return {"modelId": rec.get("modelId"), "parts": {p["name"]: p.get("meshId") for p in rec.get("parts") or []},
                    "textures": tex, "stale": False}
        return {"modelId": None, "parts": {}, "textures": tex, "stale": True}
    legacy = e.get("roblox") or {}
    lm = legacy.get("model") or {}
    if lm and lm.get("geometryHash") == e["geometryHash"]:
        tex = {p: t["imageId"] for p, t in (legacy.get("textures") or {}).items()
               if t.get("textureHash") == e["textureHash"].get(p)}
        return {"modelId": lm.get("assetId"), "parts": {p["name"]: p.get("meshId") for p in lm.get("parts") or []},
                "textures": tex, "stale": False}
    return {"modelId": None, "parts": {}, "textures": {}, "stale": bool(rec or lm)}


def write_layout_modules() -> list[str]:
    """assets/kit/Layouts/<Island>.luau for every island folder under assets/world/layouts, and Hub.luau from
    Hub/hub.json (ServerStorage.Kit.Layouts)."""
    from . import layoutfmt
    out_dir = os.path.join(KIT, "Layouts")
    os.makedirs(out_dir, exist_ok=True)
    done = []
    for name in layoutfmt.islands():
        isl, stages = layoutfmt.load_island(name)
        luau.write_layouts(os.path.join(out_dir, f"{name}.luau"), isl, stages)
        done.append(name)
    hub = layoutfmt.load_hub()
    if hub:
        luau.write_hub(os.path.join(out_dir, "Hub.luau"), hub)
        done.append("Hub")
    return done


def manifest() -> dict:
    """Merge every entry with uploaded_ids.json into assets/kit/manifest.json (what Studio reads)."""
    up = load_uploaded()
    ents = {}
    for kid, e in all_entries().items():
        ids = ids_for(e, up)
        texture = e.get("texture", "unique")
        ents[kid] = {
            "category": e.get("category"), "group": e.get("group"),
            "tier": e.get("tier") or TIER_OF.get(e["voxelSize"]), "tags": e.get("tags", []),
            "solid": e.get("solid", False), "island": e.get("island"), "texture": texture,
            "modelAssetId": ids["modelId"],
            "meshId": next((m for m in ids["parts"].values() if m), None),
            "stale": ids["stale"],
            "textures": {p: ids["textures"].get(p) for p in e["palettes"]} if texture == "unique" else None,
            "variants": e["palettes"],
            "voxelSize": e["voxelSize"], "voxels": e["voxels"],
            "sizeStuds": e["meshSizeStuds"], "footprintStuds": e["footprintStuds"],
            "pivotOffset": e["pivotOffset"], "groundY": e.get("groundY"), "tris": e["tris"],
            "parts": [{"name": p["name"], "material": p["material"], "textured": p["textured"], "role": p.get("role"),
                       "transparency": p.get("transparency", 0), "colour": p.get("colour"), "size": p.get("size"),
                       "centre": p.get("centre"), "meshId": ids["parts"].get(p["name"])} for p in e["parts"]],
            "collision": e.get("collision"),
            "sockets": e.get("sockets"),
            "glb": e["files"].get("glb"),
        }
    data = {
        "version": 2,
        "tiers": TIERS,
        "note": "Generated by tools/voxel/build.py --manifest-only from assets/kit/entries/*.json and "
                "assets/kit/uploaded_ids.json. Do not edit by hand. +Y up, front -Z. sizeStuds is the mesh bounds "
                "(MeshPart.Size); part.centre is the part's centre relative to the anchor (bottom centre of the "
                "footprint); collision boxes are {c, s} in the same frame. Unique-texture pieces take "
                "TextureID = textures[<palette>]; shared-atlas pieces take atlases[<palette>].",
        "atlases": atlas_ids(up),
        "assets": ents,
    }
    with open(os.path.join(KIT, "manifest.json"), "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    # compact module Rojo maps to ServerStorage.Kit.Manifest; flat (Neon, ...) part colours for every palette, so a
    # piece placed in any area gets that area's glow
    flat_roles = sorted({p["role"] for a in ents.values() for p in a["parts"] if not p["textured"] and p.get("role")})
    cols = {}
    for pal in palmod.available():
        pm = palmod.load(pal)
        cols[pal] = {}
        for r in flat_roles:
            try:
                cols[pal][r] = pm.hex(r)
            except KeyError:
                pass
    luau.write(os.path.join(KIT, "Manifest.luau"), data, cols)
    write_layout_modules()
    return data
