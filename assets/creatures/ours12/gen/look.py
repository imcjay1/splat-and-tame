"""Quick look while modelling: python3 look.py <module> static | <Clip> [t0 t1 n yaw] | check | size"""
import sys, importlib, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from vox12 import *
a = sys.argv[1:]; m = importlib.import_module(a[0]); c = m.build().mesh(); R = getattr(m, "REACH", None)
print("tris", c.tris, "parts", len(c.parts), "top", c.top, "atlas", c.W, c.H, "studs", [round(float(v) * c.stud, 1) for v in (lambda q: q.max(0) - q.min(0) + 1)(np.array(list(c.owner)))])
for job in a[1:]:
    j = job.split(":"); o = "/tmp/p12/%s_%s.png" % (a[0], j[0])
    if j[0] == "static":
        W = m.pose0(c) if hasattr(m, "pose0") else None
        ims = [shot(c, W, yaw=y, size=420, reach=R) for y in (-32, 0, 60, 90, 150, 180)]; tiny = np.full((420, 420, 3), 225, "u1")
        for i, y in enumerate((-32, 0, 60)): tiny[20 + 130 * i:60 + 130 * i, 20:60] = cv2.resize(ims[i], (40, 40), interpolation=cv2.INTER_AREA); tiny[20 + 130 * i:140 + 130 * i, 90:210] = cv2.resize(ims[i], (120, 120), interpolation=cv2.INTER_AREA)
        sheet(ims + [tiny], o, 4)
    elif j[0] == "parts": print({n: int((c.qp == i).sum()) * 2 for i, n in enumerate(c.parts)})
    elif j[0] == "check": print("\n".join(check(c, m.CLIPS)) or "clean")
    elif j[0] == "size":
        r, s = rig(c, m.CLIPS); print({n: {b: v for (q, b), v in PER.items() if q == n} for n in ('Trick', 'Reveal', 'Idle')}); print({k: s[k] for k in s}, "packed KB", round(sum(s.values()) / 1024, 1), "json KB", len(json.dumps(r)) // 1024)
    else:
        L = m.CLIPS[j[0]]["len"]; t0, t1, n, y = [float(v) if v else d for v, d in zip(j[1:] + [""] * 4, (0, L, 12, -32))]; strip(c, m.CLIPS, j[0], o, int(n), t0, t1, veil=getattr(m, 'veil', None), skin2=c.bake(m.build(dict(m.K, **m.COATS['CoatViolet']))) if hasattr(m, 'COATS') else None, yaw=y, size=270, reach=R, zoom=float(j[5]) if len(j) > 5 else 1.)
