#!/usr/bin/env python3
"""Writes the pass 9 tuner's output (tests/lib/pacing_tune9.luau) into Config.

  python3 tools/sim/apply_tune9.py /tmp/tune9.json
  lune run tests/lib/pacing_reach9.luau /tmp/reach9.json
  python3 tools/sim/apply_tune9.py /tmp/tune9.json --reach /tmp/reach9.json   # record the final config's reach

Config/Stages.luau: every gate's Coins amount, PlayerLevel level and reachMinutes.
Config/Rebalance.luau: gates[].coins, reachMinutes and playerLevel (the design record the contract tests read).
Config/Economy.luau: rebirth.costSchedule.
Config/Eggs.luau: StageEggs prices (1.0 x their stage gate).
"""
import json
import math
import re
import sys

ROOT = __file__.rsplit("/tools/", 1)[0]


def fmt(x):
    return f"{x:.0f}"


def main():
    res = json.load(open(sys.argv[1]))
    gates, reach, levels = res["gates"], res["reach"], res["levelReq"]
    if "--reach" in sys.argv:
        reach = json.load(open(sys.argv[sys.argv.index("--reach") + 1]))["reach"]

    path = f"{ROOT}/src/Shared/Config/Stages.luau"
    src = open(path).read()
    out, pos = [], 0
    for m in re.finditer(r'id = "(\w+_\d\d)", island', src):
        sid = m.group(1)
        start = m.start()
        end = src.find("reachMinutes", start)
        end = src.find("\n", end)
        block = src[start:end]
        if sid in gates:
            block = re.sub(r'(kind = "Coins", amount = )[0-9.e+]+', lambda mm: mm.group(1) + fmt(gates[sid]), block, count=1)
        if sid in levels:
            block = re.sub(r'(kind = "PlayerLevel", level = )\d+', lambda mm: mm.group(1) + str(levels[sid]), block, count=1)
        if sid in reach:
            block = re.sub(r"(reachMinutes = )[0-9.]+", lambda mm: mm.group(1) + f"{reach[sid]:.1f}".rstrip("0").rstrip("."), block, count=1)
        out.append(src[pos:start])
        out.append(block)
        pos = end
    out.append(src[pos:])
    open(path, "w").write("".join(out))

    path = f"{ROOT}/src/Shared/Config/Rebalance.luau"
    src = open(path).read()

    def row(mm):
        line = mm.group(0)
        sid = mm.group(1)
        line = re.sub(r"coins = [0-9.e+]+", f"coins = {fmt(gates[sid])}", line)
        line = re.sub(r"reachMinutes = [0-9.]+", f"reachMinutes = {reach[sid]:.1f}", line)
        if sid in levels:
            line = re.sub(r"playerLevel = \d+", f"playerLevel = {levels[sid]}", line)
        return line

    src = re.sub(r'\{ stageId = "(\w+)", order = \d+, coins = [^\n]*\},', row, src)
    sched = ", ".join(fmt(v) for v in res["rebirth"][:2])  # rebirths 1 and 2 (the island ones)
    src = re.sub(r"rebirthCostSchedule = \{[^}]*\}", f"rebirthCostSchedule = {{ {sched} }}", src)
    open(path, "w").write(src)

    # Stage eggs (Eggs.StageEggs): 1.0 x their stage's gate, 2 significant figures (Schema checks it).
    path = f"{ROOT}/src/Shared/Config/Eggs.luau"
    src = open(path).read()

    def sig2(x):
        import math
        e = math.floor(math.log10(x)) - 1
        return round(x / 10 ** e) * 10 ** e

    def egg(mm):
        line = mm.group(0)
        sid = mm.group(1)
        if sid in gates:
            want = 1.0 * gates[sid]  # Eggs.StageShop.priceGateFraction (16 Dec: 0.4 -> 1.0)
            price = sig2(want)
            if abs(price - want) > 0.025 * want:  # 2 significant figures, or 3 where 2 land too far off
                e = math.floor(math.log10(want)) - 2
                price = round(want / 10 ** e) * 10 ** e
            line = re.sub(r"price = [0-9.e+]+", f"price = {price:.0f}", line)
        return line

    src = re.sub(r'stageId = "(\w+)", island = "\w+", price = [0-9.e+]+', egg, src)
    open(path, "w").write(src)

    path = f"{ROOT}/src/Shared/Config/Economy.luau"
    src = open(path).read()
    sched = ", ".join(f"{v:.2g}" for v in res["rebirth"])
    src = re.sub(r"costSchedule = \{[^}]*\}", f"costSchedule = {{ {sched} }}", src, count=1)
    open(path, "w").write(src)
    print("applied", len(gates), "gates,", len(levels), "level requirements, rebirth", sched)


if __name__ == "__main__":
    main()
