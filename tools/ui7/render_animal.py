#!/usr/bin/env python3
"""A store animal from its real model, posed by its own clip, lit and framed for icons (transparent PNG).

  python3 tools/ui7/render_animal.py GEN_DIR module OUT.png [Clip seconds yaw pitch] [size=800] [zoom=.72]
GEN_DIR is assets/creatures/ours12/gen of a checkout that has it. Without a clip the module's own HERO pose is used.
Read only: nothing is written next to the models.
"""
import importlib
import shutil
import sys
import tempfile

gen, name, out = sys.argv[1:4]
rest = [a for a in sys.argv[4:] if "=" not in a]
opt = dict(a.split("=") for a in sys.argv[4:] if "=" in a)
tmp = tempfile.mkdtemp()
shutil.copytree(gen, f"{tmp}/assets/creatures/ours12/gen")     # the C helper is built beside the scripts
sys.path.insert(0, f"{tmp}/assets/creatures/ours12/gen")
sys.argv = ["make.py"]
make = importlib.import_module("make")
m = importlib.import_module(name)
c = m.build().mesh()
clip, t, yaw, pitch = (rest[0], *map(float, rest[1:4])) if rest else getattr(m, "HERO", ("Idle", 0.0, -28, 10))
C = m.CLIPS[clip]
f = make.frames(c, C, C.get("fps", 20))
W = f[round(t / C["len"] * (len(f) - 1))]
for b in c.park:
    W[b] = W[b] if getattr(m, "ICON_LOOSE", False) else make.T4((0, 0, -9999))
st = make.Studio([(c, W, (0, 0, 0), None)], int(opt.get("size", 800)), int(opt.get("samples", 32)), clear=True)
st.reach = getattr(m, "REACH", None) or st.reach
st.key.data.energy = 3.0
st.shoot(out, yaw=yaw, pitch=pitch, zoom=float(opt.get("zoom", 0.72)))
shutil.rmtree(tmp)
