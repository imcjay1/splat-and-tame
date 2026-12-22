#!/usr/bin/env python3
"""Icon renders of the real pods, assembled from EggSpec.luau exactly as the world does it (rest pose).

  KIT_ROOT=/checkout/with/built/E_pieces python3 tools/ui7/render_pods.py OUTDIR [PodId ...] [size=640] [az=24] [el=12]
Build the pieces first: python3 tools/voxel/build.py eggs --jobs 1
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("KIT_ROOT") or os.path.dirname(os.path.dirname(HERE))
SPEC = open(f"{ROOT}/src/Client/World/Eggs/EggSpec.luau").read()
# An icon is 32 px high in places: parts that float far out would only make the egg itself smaller, so they stay out,
# and what hovers above an egg comes down on to it.
SKIP = {("Fizz", "Foam"), ("Fizz", "Bubble"), ("Bluff", "Islet"), ("Squall", "Rain"), ("Nimbus", "Halo"), ("Nimbus", "Puff"),
        ("Prism", "Mote")}
SHIFT = {("Crown", "Crown"): "0,-0.75,0", ("Prism", "Star"): "0,-0.9,0", ("Squall", "Cloud"): "1.2,0.4,1.6"}


def pods():
    body = SPEC[SPEC.index("Spec.PODS = {"):]
    for m in re.finditer(r"\n\t(\w+) = \{\n(.*?)\n\t\},", body, re.S):
        yield m.group(1), m.group(2)


def pieces(text):
    kit = re.search(r'kit = "(\w+)"', text).group(1)
    glow = re.search(r"glow = 0x(\w{6})", text).group(1)
    for ln in re.split(r"(?=\{ id = )", text[text.index("parts = {"):])[1:]:
        pid = re.search(r'id = "(\w+)"', ln).group(1)
        if (kit, pid) in SKIP:
            continue
        neon = re.search(r"neon = 0x(\w{6})", ln)
        ref = f"E_Pod_{kit}_{pid}@pods#{neon.group(1) if neon else glow}"
        ys = re.search(r"copies = (yaws|rolls)\((\d+)(?:, (-?[\d.]+))?\)", ln)
        if not ys:
            yield ref + (":" + SHIFT[(kit, pid)] if (kit, pid) in SHIFT else "")
            continue
        n, start = int(ys.group(2)), float(ys.group(3) or 0)
        ct = re.search(r"centre = \{ ([^}]*) \}", ln)
        cx, cy, _ = [float(v) for v in ct.group(1).split(",")] if ct else (0, 0, 0)
        for i in range(n):
            a = start + i * 360 / n
            # Roblox turns the other way round the upright axis than this file's X, Z plane
            yield f"{ref}:0,0,0:{-a}" if ys.group(1) == "yaws" else f"{ref}:0,0,0:0:1:{a},{cx},{cy}"


def main():
    out, want, opt = sys.argv[1], [], {"az": "24", "el": "12", "size": "640", "samples": "36", "sat": "1.2"}
    for a in sys.argv[2:]:
        if "=" in a:
            k, v = a.split("=")
            opt[k] = v
        else:
            want.append(a)
    for pid, text in pods():
        if want and pid not in want:
            continue
        cmd = [sys.executable, f"{HERE}/render_kit_icon.py", f"{out}/{pid}.png", *pieces(text), *[f"{k}={v}" for k, v in opt.items()]]
        r = subprocess.run(cmd, capture_output=True, text=True, env={**os.environ, "KIT_ROOT": ROOT})
        print(pid, "ok" if r.returncode == 0 and "Error" not in r.stderr else r.stderr[-600:])


main()
