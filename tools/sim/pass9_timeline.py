#!/usr/bin/env python3
"""Pass 9 pacing timeline (econ9, docs/economy9.md).

Reads the JSON written by the in-repo model (real Config and Logic):
  lune run tests/lib/pacing_timeline.luau /tmp/after.json 10
  python3 tools/sim/pass9_timeline.py /tmp/after.json [--before /tmp/before.json] [--png out.png]

Prints the milestone table (before and after when --before is given), dead zones and walls in the first hour,
gate cost in minutes of income per stage, the 1 to 10 h gate rhythm, the day 1 to 7 table for the 20-minute-a-day
player and the reward-source shares. --png draws the timeline chart (light theme, dataviz reference palette).
"""
import json
import statistics
import sys

# Beats: anything new the player gets. Stand purchases are spending, not a beat.
THINGS = {"Species", "Stamp", "Pod", "FirstPet", "PetSlot", "Flock", "Alpha", "FirstFuse", "FirstTame"}
COINS = {"Quest", "Milestone", "IndexMilestone", "Rush", "Chest", "Gift", "Spin"}
PROGRESS = {"Gate", "Level", "Rebirth"}
BEATS = THINGS | COINS | PROGRESS
BETWEEN = {"Quest", "Level", "IndexMilestone", "Milestone", "Species", "Stamp", "Pod", "Flock", "Rush", "Gift"}


def load(path):
    with open(path) as f:
        return json.load(f)


def first(run, kind, a=None):
    for e in run["events"]:
        if e["kind"] == kind and (a is None or e.get("a") == a):
            return e["t"] / 60
    return None


def gate_times(run):
    return [e["t"] / 60 for e in run["events"] if e["kind"] == "Gate"]


def mean(xs):
    xs = [x for x in xs if x is not None]
    return statistics.mean(xs) if xs else None


def milestones(data):
    runs = data["typical"]
    rows = []

    def add(label, fn):
        rows.append((label, mean([fn(r) for r in runs])))

    add("first tame", lambda r: first(r, "FirstTame"))
    add("first level-up", lambda r: first(r, "Level", 2))
    add("first gate (Meadow_02)", lambda r: first(r, "Gate", "Meadow_02"))
    add("gates opened by 10 min", lambda r: sum(1 for t in gate_times(r) if t <= 10))
    add("first pet (Meadow_03)", lambda r: first(r, "FirstPet"))
    add("first fuse ready", lambda r: first(r, "FirstFuse"))
    add("Meadow_10", lambda r: first(r, "Gate", "Meadow_10"))
    add("gates opened by 60 min", lambda r: sum(1 for t in gate_times(r) if t <= 60))
    add("Meadow_20 summit", lambda r: first(r, "Gate", "Meadow_20"))
    add("Candy_01", lambda r: first(r, "Gate", "Candy_01"))
    add("Candy_10", lambda r: first(r, "Gate", "Candy_10"))
    add("first rebirth", lambda r: (r["rebirthAt"][0] / 60) if r["rebirthAt"] else None)
    add("Candy_20 summit", lambda r: first(r, "Gate", "Candy_20"))
    add("gates opened by 10 h", lambda r: sum(1 for t in gate_times(r) if t <= 600))
    return rows


def first_hour(run):
    """Dead zones (> 3 min with no beat) and walls (> 8 min between gates) in the first 60 minutes."""
    beats = sorted(e["t"] / 60 for e in run["events"] if e["kind"] in BEATS and e["t"] <= 3600)
    beats = [0.0] + beats + [60.0]
    dead = [(a, b) for a, b in zip(beats, beats[1:]) if b - a > 3]
    gates = [0.0] + [t for t in gate_times(run) if t <= 60]
    walls = [(a, b) for a, b in zip(gates, gates[1:]) if b - a > 8]
    # a reward beat between every two gates from 10 to 60 minutes
    bare = []
    for a, b in zip(gates, gates[1:]):
        if a >= 10:
            inside = [e for e in run["events"] if e["kind"] in BETWEEN and a * 60 < e["t"] < b * 60]
            if not inside:
                bare.append((a, b))
    gaps = [b - a for a, b in zip(beats, beats[1:])]
    return dead, walls, bare, max(gaps), statistics.median(gaps)


def gate_ratio(run, upto=45):
    """Gate cost in minutes of pen income at arrival (what the gate pop-up ETA reads)."""
    out = []
    for a in run["arrivals"]:
        if 2 <= a["order"] <= upto and a["income"] > 0 and a["gate"] > 0:
            out.append((a["id"], a["gate"] / a["income"] / 60))
    return out


def daily_table(data):
    """Day 1 to 7 for the 20-minute-a-day player: per session gates, stamps, species, pods, quests (seed mean)."""
    runs = data["daily20"]
    rows = []
    for day in range(1, 8):
        lo, hi = (day - 1) * 20, day * 20
        acc = {k: [] for k in ("Gate", "Stamp", "Species", "Pod", "Quest", "Level", "Flock")}
        stage = []
        for r in runs:
            for k in acc:
                acc[k].append(sum(1 for e in r["events"] if e["kind"] == k and lo * 60 <= e["t"] < hi * 60))
            reached = [a for a in r["arrivals"] if a["t"] < hi * 60]
            stage.append(reached[-1]["id"] if reached else "-")
        min_gs = min(g + s for g, s in zip(acc["Gate"], acc["Stamp"]))
        rows.append((day, max(set(stage), key=stage.count), {k: statistics.mean(v) for k, v in acc.items()}, min_gs))
    return rows


def later_days(data, first_day=8, last_day=30):
    """Days first_day..last_day for the typical player (first sitting 60 min, then one 30-minute session a day)."""
    runs = data["typical"]
    rows = []
    for day in range(first_day, last_day + 1):
        lo, hi = 60 + (day - 2) * 30, 60 + (day - 1) * 30
        acc = {k: [] for k in ("Gate", "Stamp", "Species", "Pod", "Quest", "Level", "Gift")}
        stage, zero = [], 0
        for r in runs:
            for k in acc:
                acc[k].append(sum(1 for e in r["events"] if e["kind"] == k and lo * 60 <= e["t"] < hi * 60))
            reached = [a for a in r["arrivals"] if a["t"] < hi * 60]
            stage.append(reached[-1]["id"] if reached else "-")
            if acc["Gate"][-1] == 0:
                zero += 1
        if not any(a["t"] >= lo * 60 for r in runs for a in r["arrivals"]) and stage[0] == runs[0]["arrivals"][-1]["id"]:
            pass
        rows.append((day, max(set(stage), key=stage.count), {k: statistics.mean(v) for k, v in acc.items()}, zero))
    return rows


def fmt(m):
    if m is None:
        return "-"
    if isinstance(m, float) and m >= 120:
        return f"{m / 60:.1f} h"
    if isinstance(m, int) or (isinstance(m, float) and m.is_integer() and m > 3):
        return f"{m:.0f}"
    return f"{m:.1f} min" if m >= 1 else f"{m * 60:.0f} s"


def report(after, before=None):
    a_rows = milestones(after)
    b_rows = milestones(before) if before else None
    print("Milestones, typical free player (first sitting 60 min, then 30 min a day), mean of %d seeds" % len(after["typical"]))
    print(f"{'milestone':28} {'before':>10} {'after':>10}")
    for i, (label, v) in enumerate(a_rows):
        bv = b_rows[i][1] if b_rows else None
        isn = label.startswith("gates")
        f = (lambda x: "-" if x is None else f"{x:.1f}") if isn else fmt
        print(f"{label:28} {f(bv):>10} {f(v):>10}")
    print()
    for name, data in (("before", before), ("after", after)):
        if data is None:
            continue
        print(f"First hour, {name}: dead zones (> 3 min without a beat), walls (> 8 min between gates), bare gaps (10-60 min, no reward beat)")
        for i, r in enumerate(data["typical"]):
            dead, walls, bare, mx, med = first_hour(r)
            print(f"  seed {i + 1}: dead {len(dead)} {[(round(x, 1), round(y, 1)) for x, y in dead][:4]}  walls {len(walls)} {[(round(x, 1), round(y, 1)) for x, y in walls][:3]}  bare {len(bare)}  longest quiet {mx:.1f} min  median {med * 60:.0f} s")
        print()
    print("Gate cost in minutes of pen income on arrival (typical, mean of seeds / worst seed), every other stage to Crystal_05")
    for name, data in (("before", before), ("after", after)):
        if data is None:
            continue
        per = {}
        for r in data["typical"]:
            for i, v in gate_ratio(r):
                per.setdefault(i, []).append(v)
        ids = list(per)
        print(f"  {name:6} " + "  ".join(f"{i}:{statistics.mean(per[i]):.0f}/{max(per[i]):.0f}" for i in ids[::2]))
    print()
    print("Day 1 to 7, one 20-minute session a day (mean of seeds; 'min g+s' = fewest gates + stamps in any seed)")
    for name, data in (("before", before), ("after", after)):
        if data is None:
            continue
        print(f"  {name}")
        print(f"  {'day':>3} {'stage at end':>13} {'gates':>6} {'stamps':>6} {'species':>7} {'pods':>5} {'quests':>6} {'levels':>6} {'min g+s':>7}")
        for day, stage, m, mgs in daily_table(data):
            print(f"  {day:3d} {stage:>13} {m['Gate']:6.1f} {m['Stamp']:6.1f} {m['Species']:7.1f} {m['Pod']:5.1f} {m['Quest']:6.1f} {m['Level']:6.1f} {mgs:7d}")
    print()
    print("Days 8 to 30, one 30-minute session a day (typical, mean of seeds; 'no gate' = seeds with no gate that day)")
    print(f"  {'day':>3} {'stage at end':>13} {'gates':>6} {'stamps':>6} {'species':>7} {'pods':>5} {'quests':>6} {'levels':>6} {'no gate':>7}")
    for day, stage, m, zero in later_days(after):
        print(f"  {day:3d} {stage:>13} {m['Gate']:6.1f} {m['Stamp']:6.1f} {m['Species']:7.1f} {m['Pod']:5.1f} {m['Quest']:6.1f} {m['Level']:6.1f} {zero:7d}")
    print()
    print("Hours 1 to 10 (typical, mean of seeds): gate gap median / longest, beats an hour, longest quiet spell")
    for name, data in (("before", before), ("after", after)):
        if data is None:
            continue
        rows = []
        for r in data["typical"]:
            gs = [t for t in gate_times(r) if 60 <= t <= 600]
            gaps = [b - a for a, b in zip(gs, gs[1:])]
            beats = sorted(e["t"] / 60 for e in r["events"] if e["kind"] in BEATS and 3600 <= e["t"] <= 36000)
            quiet = max(b - a for a, b in zip(beats, beats[1:]))
            rows.append((statistics.median(gaps), max(gaps), len(beats) / 9, quiet))
        m = [statistics.mean(c) for c in zip(*rows)]
        print(f"  {name:6} gate gap median {m[0]:.1f} min, longest {m[1]:.1f} min; {m[2]:.0f} beats an hour; longest quiet {m[3]:.1f} min")
    print()
    print("First rebirth (typical, mean of seeds): when, cost in minutes of income, income before and after")
    for name, data in (("before", before), ("after", after)):
        if data is None:
            continue
        rows = []
        for r in data["typical"]:
            ev = [e for e in r["events"] if e["kind"] == "Rebirth"]
            if not ev:
                continue
            t = ev[0]["t"]
            pre = [x for x in r["samples"] if x["t"] <= t][-1]
            post = [x for x in r["samples"] if x["t"] > t][:2][-1]
            nxt = [g for g in gate_times(r) if g * 60 > t]
            prev = [g for g in gate_times(r) if g * 60 <= t]
            rows.append((t / 60, (ev[0]["b"] or 0) / pre["income"] / 60, post["income"] / pre["income"], (nxt[0] - t / 60) if nxt else 0, (t / 60 - prev[-1]) if prev else 0))
        if rows:
            m = [statistics.mean(c) for c in zip(*rows)]
            print(f"  {name:6} at {m[0] / 60:.1f} h, coins given up = {m[1]:.0f} min of income, income x{m[2]:.1f} after, next gate {m[3]:.1f} min later")
    print()
    r = after["typical"][0]
    total = r["earned"] + sum(r["sourceCoins"].values())
    print("Where coins came from in the first 10 h (typical seed 1, share of all coins)")
    print("  pen income " + f"{100 * r['earned'] / total:.0f}%  " + "  ".join(f"{k} {100 * v / total:.1f}%" for k, v in sorted(r["sourceCoins"].items(), key=lambda kv: -kv[1])))


def chart(after, before, path):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    # dataviz reference palette (references/palette.md), light mode
    TEXT, TEXT2, GRID, SURF = "#191919", "#666666", "#e6e6e6", "#ffffff"
    S1, S2, S3, S4 = "#257de0", "#f47230", "#00b894", "#f2a600"
    lanes = [("Gates", PROGRESS - {"Level"}, S1), ("Level-ups", {"Level"}, S2),
             ("Things: species, stamps, pods, pets", THINGS, S3), ("Coin claims: quests, milestones", COINS, S4)]
    plt.rcParams.update({"font.size": 10, "axes.edgecolor": GRID, "axes.labelcolor": TEXT2, "xtick.color": TEXT2,
                         "ytick.color": TEXT2, "font.family": "DejaVu Sans"})
    fig = plt.figure(figsize=(12, 9.2), facecolor=SURF)
    gs = fig.add_gridspec(3, 1, height_ratios=[1.15, 1.15, 1.3], hspace=0.55)

    def strip(ax, data, title):
        run = data["typical"][0]
        for i, (name, kinds, col) in enumerate(lanes):
            ts = [e["t"] / 60 for e in run["events"] if e["kind"] in kinds and e["t"] <= 3600]
            y = len(lanes) - 1 - i
            ax.scatter(ts, [y] * len(ts), s=46, color=col, edgecolors=SURF, linewidths=2, zorder=3)
        dead, walls, bare, mx, _ = first_hour(run)
        for a, b in dead:
            ax.axvspan(a, b, color="#ec4647", alpha=0.10, lw=0, zorder=1)
        ax.set_yticks(range(len(lanes)))
        ax.set_yticklabels([n for n, _, _ in lanes][::-1], color=TEXT)
        ax.set_xlim(0, 60)
        ax.set_ylim(-0.6, len(lanes) - 0.4)
        ax.set_xticks(range(0, 61, 5))
        ax.grid(axis="x", color=GRID, lw=0.8, zorder=0)
        for s in ("top", "right", "left"):
            ax.spines[s].set_visible(False)
        ax.tick_params(axis="y", length=0)
        ax.set_title(title + f"   longest quiet spell {mx:.1f} min, {len(dead)} over 3 min (shaded)", loc="left", color=TEXT, fontsize=11)
        ax.set_xlabel("minutes of play (first sitting)")

    strip(fig.add_subplot(gs[0]), before, "Before: first 60 minutes, typical player, seed 1")
    strip(fig.add_subplot(gs[1]), after, "After: first 60 minutes, typical player, seed 1")

    ax = fig.add_subplot(gs[2])
    for data, name, col, mk in ((before, "before", "#9c9c9c", "o"), (after, "after", S1, "o")):
        ts = gate_times(data["typical"][0])
        ts = [t for t in ts if t <= 600]
        gaps = [b - a for a, b in zip([0] + ts, ts)]
        ax.plot([t / 60 for t in ts], gaps, color=col, lw=2, marker=mk, ms=4, label=name, zorder=3)
        ax.annotate(name, (ts[-1] / 60, gaps[-1]), xytext=(6, 0), textcoords="offset points", color=TEXT, va="center")
        for k, t in enumerate(data["typical"][0]["rebirthAt"]):
            if t <= 36000:
                ax.axvline(t / 3600, color=col, lw=1, ls=(0, (3, 3)), zorder=2)
                ax.annotate(f"rebirth {k + 1} ({name})", (t / 3600, 1), xycoords=("data", "axes fraction"),
                            xytext=(4, -14 if name == "after" else -28), textcoords="offset points", color=TEXT2, fontsize=9)
    ax.set_xlim(0, 10.5)
    ax.set_ylim(bottom=0)
    ax.set_xlabel("hours of play")
    ax.set_ylabel("minutes since the previous gate")
    ax.grid(axis="y", color=GRID, lw=0.8, zorder=0)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    ax.legend(frameon=False, loc="upper left")
    ax.set_title("Hours 0 to 10: minutes between gates, typical player, seed 1 (dashed: rebirths)", loc="left", color=TEXT, fontsize=11)
    fig.savefig(path, dpi=150, facecolor=SURF, bbox_inches="tight")
    print("wrote", path)


def main():
    args = sys.argv[1:]
    after = load(args[0])
    before = load(args[args.index("--before") + 1]) if "--before" in args else None
    report(after, before)
    if "--png" in args:
        chart(after, before or after, args[args.index("--png") + 1])


if __name__ == "__main__":
    main()
