#!/usr/bin/env python3
"""Build kit pieces from every def group: meshes, textures, previews, entries, manifest.

  python3 tools/voxel/build.py                          # every def under tools/voxel/defs/ (all groups)
  python3 tools/voxel/build.py nature terrain           # whole groups (folder names under defs/)
  python3 tools/voxel/build.py N_Tree_Puff_M            # one def (all its variants) or one piece (N_Tree_Puff_M_A)
  python3 tools/voxel/build.py --jobs 2 --obj           # parallel; OBJ/MTL copies in tools/voxel/build/ (git-ignored)
  python3 tools/voxel/build.py --palettes meadow_c      # override the defs' palette list
  python3 tools/voxel/build.py --primary-preview        # one preview per piece (first palette) instead of one per palette
  python3 tools/voxel/build.py --check                  # build in memory only, report, write nothing
  python3 tools/voxel/build.py --validate               # build, then run validate_kit.py on what was built
  python3 tools/voxel/build.py --examples               # the toolsmith's reference pieces (tools/voxel/examples/)
  python3 tools/voxel/build.py nature --contact assets/kit/previews/contact_nature.png
  python3 tools/voxel/build.py --manifest-only          # merge entries + uploaded_ids.json into assets/kit/manifest.json
  python3 tools/voxel/build.py farlod Meadow [--tris 20000] [--skirt 8] [--inset 1.6]  # island far LOD; no island = all
  python3 tools/voxel/build.py --all                    # everything, every group, plus the group drivers' extras:
                                                        # what the uploader runs, since meshes, textures and
                                                        # per-piece previews are not in git (assets/kit/.gitignore);
                                                        # also every palette's area atlas
Every build also bakes each piece for the palettes the committed layouts place it with (assets/world/layouts/, the
stage palette; kit_config bakeLayoutPalettes), so a stage never needs an ad-hoc local bake.
Files starting with "_" (and folders starting with "_") are helpers and never built. Each def's voxel size comes from
META["voxel"] (0.25 / 0.5 / 1.0) or META["tier"] (F / S / T). Exit code 1 if anything fails, is over budget, or (with
--validate) fails validation.
"""
from __future__ import annotations

import argparse
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from voxkit import kit  # noqa: E402


def _job(args):
    ref_path, group, example, asset, params, opts = args
    try:
        ref = kit.DefRef(ref_path, group, example)
        return kit.build_asset(ref, asset, params, **opts)
    except Exception as e:  # keep the batch going; report at the end
        import traceback
        return {"kitId": asset, "error": f"{e}\n{traceback.format_exc()}"}


# Groups whose pieces the shared pipeline cannot build on its own (multi-piece assemblies): build.py --all runs
# their driver after the shared build. Any group may also add defs/<group>/_extras.py with after_build(results).
DRIVERS = {"landmarks": ["_landmarks_build.py"]}


def select(names: list[str], examples: bool = False):
    refs = kit.list_defs(examples_only=True) if examples else kit.list_defs()
    out = []
    for ref in refs:
        meta = kit.load_def(ref).META
        if "size" not in meta:  # assembly defs (landmarks) are built by their group driver
            continue
        for asset, params in kit.expand(ref):
            if not names or ref.group in names or ref in names or asset in names:
                out.append((ref, asset, params))
    return out


def run_group_extras(results) -> int:
    import importlib.util
    import subprocess
    bad = 0
    groups = sorted({os.path.relpath(os.path.dirname(r.path), kit.DEFS).split(os.sep)[0] for r in kit.list_defs()}
                    | set(DRIVERS))
    for grp in groups:
        gdir = os.path.join(kit.DEFS, grp)
        for script in DRIVERS.get(grp, []):
            path = os.path.join(gdir, script)
            if os.path.exists(path):
                print(f"group driver: {os.path.relpath(path, kit.REPO)}", flush=True)
                bad += subprocess.call([sys.executable, path]) != 0
        hook = os.path.join(gdir, "_extras.py")
        if os.path.exists(hook):
            spec = importlib.util.spec_from_file_location(f"voxextras.{grp}", hook)
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)  # type: ignore[union-attr]
            if hasattr(mod, "after_build"):
                print(f"group extras: {os.path.relpath(hook, kit.REPO)}", flush=True)
                mod.after_build([r for r in results if r.get("group") == grp])
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", help="groups, def names or KitIds (default: everything)")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    ap.add_argument("--palettes", nargs="*", default=None)
    ap.add_argument("--primary-preview", action="store_true")
    ap.add_argument("--no-preview", action="store_true", help="no previews (upload rebuilds)")
    ap.add_argument("--obj", action="store_true")
    ap.add_argument("--check", action="store_true", help="build in memory, write nothing")
    ap.add_argument("--validate", action="store_true", help="run validate_kit.py on the built pieces afterwards")
    ap.add_argument("--examples", action="store_true", help="build tools/voxel/examples into examples/_build")
    ap.add_argument("--size", type=int, default=None, help="preview size in px")
    ap.add_argument("--contact", default=None, help="write a contact sheet PNG of the built pieces")
    ap.add_argument("--title", default="Splat and Tame voxel kit")
    ap.add_argument("--manifest-only", action="store_true")
    ap.add_argument("--all", action="store_true", help="every group plus group drivers' extras (landmarks)")
    ap.add_argument("--tris", type=int, default=None, help="farlod: triangle target per island (default 20000)")
    ap.add_argument("--skirt", type=float, default=None, help="farlod: outer skirt depth in studs (default 8; 0: none)")
    ap.add_argument("--inset", type=float, default=None, help="farlod: outer edges this far inside the rim (default 1.6)")
    a = ap.parse_args()
    if a.names and a.names[0] == "farlod":
        from voxkit import farlod, layoutfmt
        for isl in a.names[1:] or layoutfmt.islands():
            kw = {k: v for k, v in (("skirt", a.skirt), ("inset", a.inset), ("target_tris", a.tris)) if v is not None}
            e = farlod.build(isl, **kw)
            print(f"{e['kitId']}: {e['tris']} tris, {e['spec']['cellStuds']}-stud cells, "
                  f"{e['atlas']['width']}x{e['atlas']['height']} texture -> {e['files'].get('glb')}")
        m = kit.manifest()
        print(f"manifest: {len(m['assets'])} pieces -> assets/kit/manifest.json")
        return
    if a.all:
        a.names = []
    if a.manifest_only:
        m = kit.manifest()
        print(f"manifest: {len(m['assets'])} pieces -> assets/kit/manifest.json")
        return

    sel = select(a.names, a.examples)
    if not sel:
        sys.exit("no matching defs")
    opts = dict(palettes=a.palettes, obj=a.obj, preview_size=a.size, write=not a.check,
                previews="none" if a.no_preview else ("primary" if a.primary_preview else "all"))
    jobs = [(ref.path, ref.group, ref.example, asset, params, opts) for ref, asset, params in sel]
    t0 = time.perf_counter()
    if a.jobs > 1 and len(jobs) > 1:
        with ProcessPoolExecutor(a.jobs) as ex:
            results = list(ex.map(_job, jobs))
    else:
        results = [_job(j) for j in jobs]
    wall = time.perf_counter() - t0

    bad = 0
    print(f"{'piece':28} {'tier':4} {'voxels':>12} {'studs':>14} {'tris':>6} {'budget':>6} {'col':>3} {'mesh s':>6} {'rend s':>6}")
    for r in results:
        if "error" in r:
            bad += 1
            print(f"{r['kitId']:28} ERROR {r['error']}")
            continue
        t = r["timings"]
        fp = "x".join(f"{v:g}" for v in r["footprintStuds"])
        flag = "  OVER BUDGET" if r["overBudget"] else ""
        print(f"{r['kitId']:28} {r['tier']:4} {'x'.join(map(str, r['voxels'])):>12} {fp:>14} {r['tris']:>6} "
              f"{r['budget']:>6} {len(r['collision']):>3} {t['mesh']:>6.3f} {t['render']:>6.3f}{flag}")
        bad += r["overBudget"]
    print(f"{len(results)} pieces in {wall:.1f} s wall")
    if a.all and not a.check:
        bad += run_group_extras(results)
        atl = kit.write_atlases()
        print(f"area atlases: {len(atl)} palettes -> assets/kit/textures/atlas__<palette>.png")
    if not a.check and not a.examples:
        m = kit.manifest()
        print(f"manifest: {len(m['assets'])} pieces -> assets/kit/manifest.json")
    if a.contact and not a.check:
        from PIL import Image
        from voxkit import render
        items = []
        for r in results:
            if "error" in r:
                continue
            p = (a.palettes or r["palettes"])[0]
            items.append((f"{r['kitId']}  {r['tris']} tris  {r['footprintStuds'][0]:g}x{r['footprintStuds'][2]:g}"
                          f"x{r['footprintStuds'][1]:g}", Image.open(os.path.join(kit.REPO, r["files"][f"preview:{p}"]))))
        sheet = render.contact_sheet(items, cols=4, title=f"{a.title} (grey block = 2x5 stud player)")
        out = a.contact if os.path.isabs(a.contact) else os.path.join(kit.REPO, a.contact)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        sheet.save(out, optimize=True)
        print(f"contact sheet -> {os.path.relpath(out, kit.REPO)}")
    if a.validate and not a.check:
        import validate_kit
        names = [r["kitId"] for r in results if "error" not in r]
        bad += validate_kit.run(names, examples=a.examples)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
