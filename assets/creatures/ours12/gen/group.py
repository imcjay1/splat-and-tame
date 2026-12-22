"""All six at their true sizes in one picture: python3 group.py [width samples]"""
import sys; A = sys.argv[1:]; sys.argv = sys.argv[:1]
from make import *
W_, SM_ = (int(A[0]), int(A[1])) if A else (1800, 40); REF = .15
SPOT = dict(rollodillo=((-66, 16, 0), 26), astrotter=((-2, 36, 19), 10), swatchtail=((66, 16, 0), -12), dribbles=((-34, -14, 0), 10), sledgehog=((0, -16, 0), -14), blendle=((33, -14, 0), -20))
things = []
for n, (off, yaw) in SPOT.items():
    m = importlib.import_module(n); c = m.build().mesh(); cl, t = m.HERO[:2]; C_ = m.CLIPS[cl]; f = frames(c, C_, C_.get("fps", 20)); W = f[round(t / C_["len"] * (len(f) - 1))]
    k = c.stud / REF; S = T4((0, 0, 0), rotm(0, 0, yaw)) @ np.diag([k, k, k, 1.])
    for b in c.park: W[b] = T4((0, 0, -9999))
    things.append((c, {b: S @ w for b, w in W.items()}, off, None))
st = Studio(things, W_, SM_, disc=98); st.reach = 60
for o in bpy.data.objects:
    if o.name.startswith("Cylinder"): o.location.y = 14
st.shoot(SHOW + "/group.png", yaw=0, pitch=9, zoom=.45, at=(1, 8, 28), w=W_, h=int(W_ * .62))
