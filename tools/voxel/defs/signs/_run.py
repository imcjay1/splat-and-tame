"""Looks at the signs with the game's own numbers (SignSpec.luau, SignMotion.luau through _lua.py).

  _run.py piece  out.png S_Meadow_Sign ...           pieces on their own
  _run.py still  out.png Meadow ...                  assembled signs at rest: front, three-quarter
  _run.py film   out.png Meadow [near] [from to n]   a filmstrip over one period
  _run.py gate   out.png Meadow                      a gate board: short, payable, opening, open
  _run.py small  out.png                             waypoint posts, group board, plot banner
  _run.py all    out.png                             every sign, six frames of its story, and the gates
  _run.py hub    out.png                             the signs in the hub, from where players stand
"""
import math
import os
import sys

os.environ.setdefault("PYTHONHASHSEED", "0")
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _film as F  # noqa: E402
import _lua  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
SPEC = _lua.to_py(_lua.load(os.path.join(REPO, "src/Shared/Boards/SignSpec.luau")))
MOTION = _lua.load(os.path.join(REPO, "src/Client/World/Signs/SignMotion.luau"))
PROP = _lua.to_py(_lua.load(os.path.join(REPO, "src/Shared/Boards/PropSpec.luau")).get("gate"))
PROPS = _lua.load(os.path.join(REPO, "src/Shared/Boards/PropSpec.luau"))
PERIOD = _lua.to_py(MOTION.get("PERIOD"))
rad = math.radians


def frame(sid):
    s = SPEC[sid]
    return F.T(*s["pos"]) @ F.R(0, rad(s["yaw"]), 0) @ F.VIEW


def pose(sid, t, near=0.0, aim=0.0):
    out = _lua.Table()
    _lua.callf(MOTION.get("pose"), [sid, float(t), float(near), float(aim), out])
    return _lua.to_py(out)


def items(sid, t=None, near=0.0, aim=0.0, base=None):
    s = SPEC[sid]
    P = pose(sid, t, near, aim) if t is not None else {}
    B = frame(sid) if base is None else base
    carry, out = {}, []
    for p in s["parts"]:
        J = F.T(*p["j"]) @ F.R(*(rad(a) for a in p.get("r", (0, 0, 0))))
        m = P.get(p["name"]) or [0, 0, 0, 0, 0, 0, 0 if p.get("hide") else 1]
        M = J @ F.T(*m[:3]) @ F.R(*m[3:6]) @ F._np().linalg.inv(J)
        up = carry.get(p.get("up"), F.T())
        carry[p["name"]] = up @ M
        if m[6]:
            out.append((p["kit"], B @ up @ M @ J @ F.T(*p["o"]) @ F.VIEW))
    return out


def view(sid):
    """centre (reader's frame) and span of a sign's words, for the cameras"""
    s = SPEC[sid]
    e = F.meshes(s["parts"][0]["kit"])[0]
    w, h, _ = e["footprintStuds"]
    return {"Storm": (0, 9, 0), "Fuse": (0, 6.5, 0), "Top": (0, 8, 0), "Candy": (0, 8, 0), "Catch": (0, 10, 0), "Pods": (0, 6, 0)}.get(sid, (0, h / 2, 0)), max(w, h * 1.3)


def shot(sid, its, side=0.0, high=0.1, w=560, h=400, fov=40, k=1.0):
    B = frame(sid)
    c, span = view(sid)
    d = span * 0.5 / math.tan(rad(fov / 2)) * 1.12 * k * max(1, h / w)
    tgt = (B @ [*c, 1])[:3]
    eye = (B @ [c[0] + d * math.sin(side), c[1] + d * high, c[2] + d * math.cos(side), 1])[:3]
    return F.draw(its, eye, tgt, w, h, fov)


def pieces(out, kids, cols=5, size=300):
    cells = []
    for k in kids:
        e, *_ = F.meshes(k)
        w, h, d = e["footprintStuds"]
        s = max(w, h, d)
        cells.append((f"{k} {e['tris']}t", F.draw([(k, F.T())], (-s * 0.75, h * 0.6 + s * 0.35, -s * 1.5), (0, h / 2, 0), size, size, 40)))
    F.sheet(cells, min(cols, len(cells))).save(out)


def put(base, spec, m=(0, 0, 0, 0, 0, 0), size=1.0):
    j = spec.get("j", spec["p"])
    o = [spec["p"][i] - j[i] for i in range(3)]
    S = F._np().diag([size, size, size, 1.0])
    return base @ F.T(*j) @ F.T(*m[:3]) @ F.R(*m[3:6]) @ S @ F.T(*o) @ F.VIEW


def small(name, t, seed=0):
    return _lua.callf(MOTION.get("SMALL").get(name), [float(t), float(seed)])


def gate(isl, state, t, base=None):
    B = F.VIEW if base is None else base
    out = [("G_GateArch_" + isl, B @ F.VIEW, {"Meadow": "meadow_a", "Candy": "candy_a", "Crystal": "crystal_a", "Storm": "storm_a"}[isl]),
           (f"S_Gate_Bracket{isl}", put(B, PROP["Bracket"]))]
    k = 1.0
    if state in ("short", "ready"):
        x, y, z, rx, ry, rz, up = _lua.callf(MOTION.get("lock"), [state, float(t), 0.0])
        body, sh, flip = (x, y, z, rx, ry, rz), (x, y + up, z, rx, ry, rz), 0
    else:
        b = _lua.to_py(_lua.callf(MOTION.get("burst"), [float(t)])[0])
        flip = b["flip"]
        body, sh = (b[n] if b[n][6] else None for n in ("body", "shackle"))
        k = PROP["openScale"] if flip > math.pi / 2 else 1.0
    out.append((f"S_Gate_Board{isl}", put(B, PROP["Board"], (0, 0, 0, flip, 0, 0), k)))
    if body:
        out += [(f"S_Gate_Lock{isl}", put(B, PROP["Lock"], body)), (f"S_Gate_Shackle{isl}", put(B, PROP["Shackle"], sh))]
    return out


def world(kid, p, yaw=0, pal=None):
    m = F.T(*p) @ F.R(0, rad(yaw), 0)
    return (kid, m, pal) if pal else (kid, m)


def hub_items(t=None):
    """The hub as the layout has it (what is built here), with every sign of ours in its place."""
    import json
    d = json.load(open(os.path.join(REPO, "assets/world/layouts/Hub/hub.json")))
    out = [F.box((288, 1, 288), F.T(0, -0.52, 0), (0.45, 0.75, 0.38))]
    for q in d["functional"]["parts"]:
        c = q["colour"]
        out.append(F.box(q["s"], F.T(*q["c"]), tuple(int(c[i:i + 2], 16) / 255 for i in (0, 2, 4))))
    pal = {"H_Portal_Meadow": "meadow_a", "H_Portal_Candy": "candy_a", "H_Portal_Crystal": "crystal_a", "H_Portal_Storm": "storm_a"}
    skip = {"H_Lawn_A"}
    for pc in d["pieces"]:
        k = pc["kit"]
        if k in skip or not os.path.exists(os.path.join(F.kit.KIT, "meshes", k + ".glb")):
            continue
        out.append(world(k, pc["p"], pc.get("yaw", 0), pal.get(k) or ("hub" if "hub" in F.meshes(k)[0]["palettes"] else None)))
    if t is not False:
        for sid in SPEC:
            out += items(sid, t)
        P = _lua.to_py(PROPS)
        for i, pl in enumerate(P["plots"]):
            at = F.T(pl["side"] * P["postAt"]["x"], 0, pl["z"] + P["postAt"]["z"])
            B = at @ F.R(0, rad(270 if pl["side"] > 0 else 90), 0) @ F.VIEW
            out.append(("S_Way_Post", put(B, P["post"]["Post"])))
            for n, dz in (("ArmCatch", -1), ("ArmPods", 1 if pl["z"] < 22 else -1)):
                sp = P["post"][n]
                j = (B @ [*sp["j"], 1])[:3]
                J = F.np.eye(4)
                J[:3, 0] = (0, 0, -dz); J[:3, 1] = (0, 1, 0); J[:3, 2] = F.np.cross((0, 0, -dz), (0, 1, 0)); J[:3, 3] = j
                m = small("Nudge", t or 0, i * 0.45 + (0 if n == "ArmCatch" else 1.8))
                out.append(("S_Way_" + n, J @ F.T(*m[:3]) @ F.T(*[sp["p"][k] - sp["j"][k] for k in range(3)]) @ F.VIEW))
        for p in _lua.to_py(_lua.callf(PROPS.get("prints"), [])[0]):
            up = _lua.callf(MOTION.get("trail"), [float(t or 0), p["along"]])[0]
            out.append(("S_Way_Paw", F.T(p["x"], P["trail"]["y"] - 0.8 + up, p["z"]) @ F.R(0, p["yaw"], 0)))
        for k, x in enumerate((-20, 0, 20)):
            B = F.T(x, 0, 136) @ F.VIEW
            m = small("Medal", t or 0, k * 1.1)
            out += [("S_Top_Back", put(B, P["board"]["Back"])),
                    (["S_Top_MedalCoin", "S_Top_MedalPaint", "S_Top_MedalReb"][k], put(B, P["board"]["Medal"], m))]
        for pl in P["plots"]:
            f = F.R(0, rad(90 if pl["side"] > 0 else 270), 0)
            B = F.T(pl["side"] * (112 - 25.5), 2.15, pl["z"]) @ f @ F.VIEW
            out.append(F.box((34, 3.6, 0.4), F.T(pl["side"] * (112 - 25.3), 2.15, pl["z"]) @ f, (0.18, 0.6, 1.0)))
            out.append(F.box((48, 5, 10), F.T(pl["side"] * (112 - 20), 2.5, pl["z"]) @ f, (0.6, 0.38, 0.22)))
            for n in ("Frame", "PawL", "PawR"):
                out.append(("S_Plot_" + n.rstrip("LR") if n != "Frame" else "S_Plot_Frame", put(B, P["plot"][n])))
        G = F.T(122, 0, 22) @ F.R(0, rad(90), 0) @ F.VIEW
        for n, mir in (("HandL", 1), ("HandR", -1)):
            m = list(small("Clap", t or 0))
            m[0] *= mir; m[4] *= mir; m[5] *= mir
            out.append(("S_Plot_Hand", put(G, P["group"][n], m)))
    return out


VIEWS = {"spawn at plot 1, turned to the street": ((-52, 8, -22), (0, 9, -60)), "street, half way, north": ((0, 9, -10), (0, 22, -130)), "from 100 studs": ((0, 9, -30), (-20, 24, -130)),
         "the portals": ((-20, 9, -66), (-26, 27, -130)), "the bridge": ((44, 9, -100), (48, 15, -143)), "plot 4, turned to the street": ((52, 8, 66), (0, 9, 30)), "pod shop": ((-22, 9, 22), (-72, 13, 22)),
         "fuse and skills": ((17, 9, 19), (75, 24, 22)), "fuse and skills, from the pod shop side": ((-24, 11, 40), (75, 20, 22)), "top players": ((0, 9, 78), (0, 13, 136)), "plot 7, turned north": ((-46, 9, 126), (10, 12, 40))}


def main(a):
    cmd, out, rest = a[0], a[1], a[2:]
    if cmd == "piece":
        return pieces(out, rest)
    if cmd == "gate":
        cells = []
        for isl in rest:
            for st, ts in (("short", (0.5,)), ("ready", (0.8, 1.3)), ("opening", (0.2, 0.5, 0.75, 0.95, 1.9))):
                for t in ts:
                    cells.append((f"{isl} {st} {t:g} s", F.draw(gate(isl, st, t), (6, 9, -44), (0, 15, 0), 330, 300, 44)))
        return F.sheet(cells, 8).save(out)
    if cmd == "small":
        P, cells = _lua.to_py(PROPS), []
        for t in (0.3, 0.6, 0.85, 1.25):
            its = []
            for i, isl in enumerate(("Meadow", "Candy", "Crystal", "Storm")):
                B = F.T((i - 1.5) * 11, 0, 0) @ F.VIEW @ F.VIEW
                its.append(("S_Way_Stake", put(B, P["stake"]["Stake"]), {"Meadow": "meadow_a", "Candy": "candy_a", "Crystal": "crystal_a", "Storm": "storm_a"}[isl]))
                its.append(("S_Way_Vane" + isl, put(B @ F.T(0, 0, 0), P["stake"]["Vane"], small("Vane", t + 0.3 * i))))
            cells.append((f"way posts {t:g} s", F.draw(its, (6, 11, 46), (0, 8, 0), 420, 240, 44)))
        for t in (0.3, 0.8, 1.13, 1.3):
            its = [("H_GroupBoard_A", F.VIEW)]
            for n, mir in (("HandL", 1), ("HandR", -1)):
                m = list(small("Clap", t)); m[0] *= mir; m[4] *= mir; m[5] *= mir
                its.append(("S_Plot_Hand", put(F.T(), P["group"][n], m)))
            cells.append((f"group board {t:g} s", F.draw(its, (5, 13, 34), (0, 11, 0), 420, 240, 44)))
        for t in (0.3, 0.55, 0.93, 1.6):
            its = [F.box((34, 3.6, 0.4), F.T(0, 0, -0.2), (0.18, 0.6, 1.0)), F.box((48, 5, 6), F.T(0, 0.35, -3.6), (0.6, 0.38, 0.22)), ("S_Plot_Frame", put(F.T(), P["plot"]["Frame"]))]
            for n, mir in (("PawL", 1), ("PawR", -1)):
                m = list(small("Pat", t)); m[0] *= mir; m[4] *= mir; m[5] *= mir
                its.append(("S_Plot_Paw", put(F.T(), P["plot"][n], m)))
            cells.append((f"plot banner {t:g} s", F.draw(its, (8, 6, 50), (0, 0, 0), 420, 240, 50)))
        return F.sheet(cells, 4, "Small signs: one motion each").save(out)
    if cmd == "all":
        cells = []
        for sid in SPEC:
            for i in range(6):
                t = PERIOD[sid] * (i + 0.35) / 6
                cells.append((f"{sid} {t:.1f} of {PERIOD[sid]:g} s", shot(sid, items(sid, t), 0.18, 0.04, 330, 236)))
        for isl in ("Meadow", "Candy", "Crystal", "Storm"):
            for st, t in (("short", 0.5), ("ready", 0.8), ("opening", 0.2), ("opening", 0.55), ("opening", 0.8), ("open", 1.9)):
                cells.append((f"gate {isl} {st} {t:g} s", F.draw(gate(isl, st, t), (6, 9, -44), (0, 15, 0), 330, 236, 44)))
        return F.sheet(cells, 6, "signs12: posed by SignMotion.luau").save(out)
    if cmd == "hub":
        t = float(rest[0]) if rest else 3.0
        its = hub_items(t)
        return F.sheet([(n, F.draw(its, e, tg, 844, 390, 60)) for n, (e, tg) in VIEWS.items() if len(rest) < 2 or any(w in n for w in rest[1:])], 2, "The hub on a phone (844 x 390)").save(out)
    if cmd == "still":
        cells = []
        for sid in rest:
            its = items(sid)
            tris = sum(F.meshes(i[0])[0]["tris"] for i in its)
            cells += [(f"{sid} rest, {tris} tris, {len(its)} pieces", shot(sid, its, 0, 0.0)), (sid, shot(sid, its, 0.6, 0.12))]
        return F.sheet(cells, 2 if len(rest) < 3 else 4).save(out)
    if cmd == "film":
        sid = rest[0]
        near = float(rest[1]) if len(rest) > 1 else 0.0
        t0, t1, n = (float(rest[2]), float(rest[3]), int(rest[4])) if len(rest) > 4 else (0, PERIOD[sid], 12)
        cells = []
        for i in range(n):
            t = t0 + (t1 - t0) * i / n
            cells.append((f"t = {t:.2f} s" + (f"  near {near:g}" if near else ""), shot(sid, items(sid, t, near, 0.8 * near), 0.18, 0.04, 400, 290)))
        return F.sheet(cells, 4, f"{sid}: {PERIOD[sid]} s").save(out)


if __name__ == "__main__":
    main(sys.argv[1:])
