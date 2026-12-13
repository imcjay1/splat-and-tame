#!/usr/bin/env python3
"""Pass 4 pacing sim (design director, 13 Dec 2026).

Prints time-to-milestone for a TYPICAL and an ENGAGED free player under the pass 4 numbers
(docs/pass4_design.md). It is a planning model, not the game: the constants below mirror
src/Shared/Config/{Combat,RarityTables,PetPower,Progression,StatTree,Retention,Rebalance}.luau and
tests/design4_contract.spec.luau pins the Luau side. Keep the two in step when tuning.

  python3 tools/sim/pass4_sim.py            # the milestone tables (pasted into the design doc)
  python3 tools/sim/pass4_sim.py --emit-lua # the derived gate table for Config/Rebalance.luau

How gate costs are derived: the typical player is run against the target reach time of every stage
(REACH below, the design intent). The coins that player has banked for the gate at that minute,
grossed up for the share the stage rewards pay, become the gate cost (2 significant figures). The
engaged player is then run against those fixed costs.
"""
import math
import random
import sys

ISLANDS = ["Meadow", "Candy", "Crystal", "Storm"]
RAR = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
INCOME = {"Common": 1, "Uncommon": 2.5, "Rare": 6, "Epic": 15, "Legendary": 40}

# ---- Config/Combat.luau (hp = Rarities.hitsToTame x Combat.hp.hpMultiplier)
HP = {"Common": 4, "Uncommon": 7, "Rare": 14, "Epic": 24, "Legendary": 45}
# Seconds of sustained fire the TYPICAL player needs for a Common, by island and band (the difficulty target).
# Stage toughness is derived from it, the same way gate coins are derived from REACH.
COMMON_TTK = {"Meadow": [1.6, 1.8, 2.0, 2.2], "Candy": [2.2, 2.3, 2.4, 2.5], "Crystal": [2.5, 2.6, 2.7, 2.8], "Storm": [2.8, 2.9, 3.0, 3.0]}
TOUGHNESS_MIN_STEP = 1.03  # a later stage is always at least this much tougher than the one before
EVADE = {"Common": 1.0, "Uncommon": 1.0, "Rare": 1.25, "Epic": 1.43, "Legendary": 1.43}  # shots lost to dodges: 1 / (1 - dodgeChance of the tier)
CRIT_CHANCE, CRIT_MULT = 0.08, 2  # Combat.blaster
PET_HIT_SHARE = 0.25  # Config/PetPower.attack
PET_INTERVAL = 3.1
PET_MIN_INTERVAL = 0.35  # Combat.pets.minIntervalPerOwner

# ---- Config/RarityTables.luau (island x band -> weights, percent)
WEIGHTS = {
    "Meadow": [(78, 20, 2, 0, 0), (68, 25, 6, 1, 0), (60, 27, 10, 2.8, 0.2), (54, 28, 13, 4.5, 0.5)],
    "Candy": [(50, 29, 15, 5.4, 0.6), (46, 29, 17.2, 7, 0.8), (42, 29, 19, 9, 1.0), (38, 29, 21, 10.7, 1.3)],
    "Crystal": [(34, 29, 23, 12.4, 1.6), (31, 28, 25, 14, 2.0), (28, 27, 27, 15.6, 2.4), (25, 26, 29, 17.2, 2.8)],
    "Storm": [(22, 25, 30, 19.7, 3.3), (19, 24, 31, 22.2, 3.8), (16, 23, 32, 24.6, 4.4), (13, 22, 33, 27, 5)],
}
SHINY_ONE_IN = 200
GOLD_ONE_IN = 5000
SHINY_INCOME, GOLD_INCOME = 2, 5

# ---- Config/Rebalance.stands (pass 4 stand curves; Paint Power becomes geometric)
STANDS = {
    "FireRate": dict(base=2.5, per=0.4, max=12, cost=40, growth=3.0),
    "Paint": dict(base=1, vgrowth=1.06, max=100, cost=60, growth=1.20),
    "Pen": dict(base=8, per=2, max=12, cost=120, growth=1.8),
}

# ---- Config/Progression.luau
TAME_XP = {"Common": 5, "Uncommon": 9, "Rare": 16, "Epic": 30, "Legendary": 80}
ISLAND_XP = [1, 2, 4, 8]
LEVEL_CAP = 100


def xp_to_next(level):
    return round(60 * level ** 1.6)


# ---- Config/PetPower.luau
RARITY_POWER = {"Common": 1, "Uncommon": 1.6, "Rare": 2.6, "Epic": 4.2, "Legendary": 7}
LEVEL_CAP_PET = {"Common": 10, "Uncommon": 15, "Rare": 20, "Epic": 25, "Legendary": 30}
ISLAND_POWER = [1, 2.5, 6, 15]
FUSE_MULT = [1, 1.3, 1.7, 2.2, 2.9, 3.8]
SLOT_ORDERS = [3, 8, 15, 21, 30]


def pet_power(rarity, level, star, order):
    island, index = (order - 1) // 20, (order - 1) % 20 + 1
    return 100 * RARITY_POWER[rarity] * (1 + 0.06 * (level - 1)) * FUSE_MULT[star] * ISLAND_POWER[island] * 1.02 ** (index - 1)


def pet_damage_boost(power):
    return 0.05 * (power / 100) ** 0.45


def pet_coin_boost(power):
    return 0.04 * (power / 100) ** 0.40


# ---- Config/Retention.luau
OFFLINE_RATE, OFFLINE_CAP_H = 0.40, 2

# ---- Config/Rebalance.luau: design intent, minutes of ACTIVE play to first entry of each stage
def reach_targets():
    t = [0, 2.5, 5, 8, 11.5, 15, 19, 23, 27.5, 32, 37, 42, 47.5, 53, 59, 65, 71, 77, 83, 89]  # Meadow
    cur = 102  # Candy_01: the island gate is a push
    step = 13.0
    for i in range(20):
        t.append(cur)
        cur += step
        step += 0.55
    cur += 30  # rebirth 1 then Glassreach
    step = 26.0
    for i in range(20):
        t.append(cur)
        cur += step
        step += 0.5
    cur += 45  # rebirth 2 then Thunderhead
    step = 34.0
    for i in range(20):
        t.append(cur)
        cur += step
        step += 0.6
    return t


REACH = reach_targets()
REBIRTH_BEFORE = {41: 25.0, 61: 35.0}  # order -> minutes before that gate the rebirth happens


def income_scale(order):
    return 1.16 ** (order - 1) * 3 ** ((order - 1) // 20)


def band(order):
    return ((order - 1) % 20) // 5


def sig2(x):
    if x <= 0:
        return 0
    e = math.floor(math.log10(x)) - 1
    return round(x / 10 ** e) * 10 ** e


class Profile:
    def __init__(self, name, acc, seek, active, best_of, chest, quest_minutes, sink, dmg_pts, coin_pts, session_min, sessions_day, star_rate):
        self.name, self.acc, self.seek, self.active, self.best_of = name, acc, seek, active, best_of
        self.chest, self.quest_minutes, self.sink = chest, quest_minutes, sink
        self.dmg_pts, self.coin_pts = dmg_pts, coin_pts
        self.session_min, self.sessions_day, self.star_rate = session_min, sessions_day, star_rate


TYPICAL = Profile("typical", acc=0.70, seek=5.0, active=0.75, best_of=1, chest=0.7, quest_minutes=14, sink=0.35,
                  dmg_pts=0.30, coin_pts=0.30, session_min=30, sessions_day=1, star_rate=0.0)
ENGAGED = Profile("engaged", acc=0.90, seek=3.5, active=0.90, best_of=2, chest=1.0, quest_minutes=7, sink=0.30,
                  dmg_pts=0.40, coin_pts=0.40, session_min=60, sessions_day=2, star_rate=1.0)

# pass 4 reward fractions of the NEXT gate (Config/Rebalance.rewards)
def first_entry_fraction(order):
    return 0.10 + 0.05 * (order - 1) / 79


def chest_fraction(order):
    return 0.15 + 0.05 * (order - 1) / 79


QUEST_FRACTION = 0.06
QUEST_DAILY_CAP = 9


class Sim:
    def __init__(self, prof, gates=None, level_req=None, rebirth_costs=None, toughness=None, seed=7):
        self.p = prof
        self.rng = random.Random(seed)
        self.gates = gates  # None = derive
        self.level_req = level_req or {}
        self.rebirth_costs = rebirth_costs
        self.toughness = dict(toughness) if toughness else {1: 1.0}
        self.t = 0.0  # active seconds
        self.order = 1
        self.bank = 0.0  # coins kept for the gate
        self.sinkpot = 0.0
        self.credit = 0.0  # derive mode: share of the next gate paid by rewards
        self.stand = {"FireRate": 1, "Paint": 1, "Pen": 1}
        self.pen = []  # incomes
        self.pen_rar = []
        self.xp, self.level = 0.0, 1
        self.rebirths = 0
        self.tames = 0
        self.quests_today, self.next_quest = 0, prof.quest_minutes * 60
        self.session_left = prof.session_min * 60
        self.session_no, self.day = 1, 1
        self.out_gates, self.out_levels, self.out_rebirth = {}, {}, []
        self.marks = {}
        self.ttk_log = {}
        self.income_at = {}

    # ---- derived power
    def stand_value(self, k):
        s = STANDS[k]
        if "vgrowth" in s:
            return s["base"] * s["vgrowth"] ** (self.stand[k] - 1)
        return s["base"] + s["per"] * (self.stand[k] - 1)

    def points(self):
        return (self.level - 1) + 2 * self.rebirths

    def tree_damage(self):
        return min(1.5, 0.04 * self.points() * self.p.dmg_pts)

    def tree_coins(self):
        return min(1.5, 0.04 * self.points() * self.p.coin_pts)

    def tree_rate(self):
        return min(0.2, 0.01 * self.points() * 0.5)

    def pets(self):
        slots = sum(1 for o in SLOT_ORDERS if self.order >= o)
        if slots == 0 or not self.pen_rar:
            return []
        best = sorted(self.pen_rar, key=lambda r: RAR.index(r[0]), reverse=True)[:slots]
        out = []
        island = (self.order - 1) // 20
        star = min(5, int(self.p.star_rate * (1 + island)))
        for rar, order in best:
            lvl = min(LEVEL_CAP_PET[rar] + 5 * star, 1 + int((self.order - order) * 1.5) + int(self.tames / 150))
            out.append(pet_power(rar, max(1, lvl), star, order))
        return out

    def hit_damage(self):
        pet = min(8.0, sum(pet_damage_boost(pw) for pw in self.pets()))
        perk = 1.0
        # CombatService stat providers: percents from the tree and the pets ADD
        return self.stand_value("Paint") * (1 + self.tree_damage() + pet) * perk

    def dps(self):
        d = self.hit_damage()
        rate = self.stand_value("FireRate") * (1 + self.tree_rate())
        n = len(self.pets())
        pets = PET_HIT_SHARE * d * min(n / PET_INTERVAL, 1 / PET_MIN_INTERVAL)
        return d * rate * self.p.acc * (1 + CRIT_CHANCE * (CRIT_MULT - 1)) + pets

    def income(self):
        cap = int(self.stand_value("Pen"))
        inc = sum(sorted(self.pen, reverse=True)[:cap])
        pet = min(4.0, sum(pet_coin_boost(pw) for pw in self.pets()))
        return inc * (2 ** self.rebirths) * (1 + pet) * (1 + self.tree_coins())

    # ---- progression
    def add_xp(self, amount):
        self.xp += amount
        while self.level < LEVEL_CAP and self.xp >= xp_to_next(self.level):
            self.xp -= xp_to_next(self.level)
            self.level += 1
            self.out_levels.setdefault(self.level, self.t / 60)

    def earn(self, coins):
        self.bank += coins * (1 - self.p.sink)
        self.sinkpot += coins * self.p.sink
        self.spend_sinks()

    def spend_sinks(self):
        while True:
            best, cost = None, None
            for k, s in STANDS.items():
                lv = self.stand[k]
                if lv >= s["max"]:
                    continue
                c = s["cost"] * s["growth"] ** (lv - 1)
                if cost is None or c < cost:
                    best, cost = k, c
            if best is None or cost > self.sinkpot * 0.6:  # the other 40% of sinks goes on pets and eggs
                return
            self.sinkpot -= cost
            self.stand[best] += 1

    def next_gate_cost(self):
        if self.gates is None:
            return None
        return self.gates.get(self.order + 1, self.gates[max(self.gates)] * 1.25)

    def reward(self, fraction):
        if self.gates is None:
            self.credit += fraction
        else:
            self.bank += fraction * self.next_gate_cost()

    def pass_time(self, dt):
        dt_wall = dt / self.p.active
        # offline earnings are spread evenly over play (one capped claim per session), so no gate gets a lump
        # ...and there is none in the first session.
        away = OFFLINE_RATE * OFFLINE_CAP_H * 60 / self.p.session_min if self.session_no > 1 else 0
        self.earn(self.income() * dt_wall * (1 + away))
        self.t += dt_wall
        self.session_left -= dt_wall
        if self.t >= self.next_quest and self.quests_today < QUEST_DAILY_CAP:
            self.next_quest = self.t + self.p.quest_minutes * 60
            self.quests_today += 1
            self.reward(QUEST_FRACTION)
            self.add_xp(60 * ISLAND_XP[(self.order - 1) // 20])
        if self.session_left <= 0:
            self.session_left = self.p.session_min * 60
            self.session_no += 1
            if (self.session_no - 1) % self.p.sessions_day == 0:
                self.day += 1
                self.quests_today = 0

    def tame(self):
        island = ISLANDS[(self.order - 1) // 20]
        w = WEIGHTS[island][band(self.order)]
        picks = [self.rng.choices(RAR, weights=w)[0] for _ in range(self.p.best_of)]
        rar = max(picks, key=RAR.index)
        hp = HP[rar] * self.toughness[self.order]
        ttk = hp / self.dps() * EVADE[rar]
        key = (island, band(self.order), rar)
        self.ttk_log.setdefault(key, []).append(ttk)
        self.pass_time(self.p.seek + ttk)
        self.tames += 1
        inc = INCOME[rar] * income_scale(self.order)
        r = self.rng.random()
        if r < 1 / GOLD_ONE_IN:
            inc *= GOLD_INCOME
        elif r < 1 / SHINY_ONE_IN:
            inc *= SHINY_INCOME
        self.pen.append(inc)
        self.pen_rar.append((rar, self.order))
        if len(self.pen) > 40:
            idx = sorted(range(len(self.pen)), key=lambda i: self.pen[i], reverse=True)[:40]
            self.pen = [self.pen[i] for i in idx]
            self.pen_rar = [self.pen_rar[i] for i in idx]
        self.add_xp(TAME_XP[rar] * ISLAND_XP[(self.order - 1) // 20])

    def enter(self):
        self.order += 1
        if self.gates is None:
            isl = ISLANDS[(self.order - 1) // 20]
            want = self.dps() * COMMON_TTK[isl][band(self.order)] / HP["Common"]
            self.toughness[self.order] = max(self.toughness[self.order - 1] * TOUGHNESS_MIN_STEP, want)
        self.marks[self.order] = (self.t / 60, self.day, self.level)
        self.income_at[self.order] = (self.income(), int(self.stand_value("Pen")), self.hit_damage(), self.stand_value("FireRate") * (1 + self.tree_rate()))
        self.reward(first_entry_fraction(self.order))
        if self.rng.random() < self.p.chest:
            self.reward(chest_fraction(self.order))
        self.add_xp(40 * self.order ** 1.15)

    def rebirth(self, cost):
        self.out_rebirth.append((self.t / 60, cost))
        self.bank, self.sinkpot, self.credit = 0.0, 0.0, 0.0
        # Stand levels are kept (design doc 9.4): with geometric toughness a reset would only be a re-buy chore.
        self.rebirths += 1

    def run(self, last=80, max_minutes=60 * 400):
        self.marks[1] = (0, 1, 1)
        while self.order < last and self.t / 60 < max_minutes:
            nxt = self.order + 1
            if nxt in REBIRTH_BEFORE and self.rebirths < (1 if nxt == 41 else 2):
                if self.gates is None:
                    if self.t / 60 >= REACH[nxt - 1] - REBIRTH_BEFORE[nxt]:
                        self.rebirth(sig2(self.bank))
                        continue
                else:
                    cost = self.rebirth_costs[self.rebirths]
                    if self.bank >= cost:
                        self.rebirth(cost)
                        continue
                self.tame()
                continue
            if self.gates is None:
                if self.t / 60 >= REACH[nxt - 1]:
                    cost = sig2(self.bank / (1 - min(0.6, self.credit)))
                    prev = self.out_gates.get(self.order, 0)
                    if nxt not in (41, 61):
                        cost = max(cost, sig2(prev * 1.08))  # gates never fall inside an island
                    self.out_gates[nxt] = cost
                    self.out_levels.setdefault(("req", nxt), self.level)
                    self.bank, self.credit = 0.0, 0.0
                    self.enter()
                    continue
            else:
                cost = self.gates[nxt]
                if self.bank >= cost and self.level >= self.level_req.get(nxt, 1):
                    self.bank -= cost
                    self.enter()
                    continue
            self.tame()
        return self


def fmt_minutes(m):
    return f"{m:6.1f} min" if m < 120 else f"{m / 60:6.1f} h  "


MILESTONES = [(2, "Meadow_02 open"), (3, "Meadow_03 (first pet)"), (6, "Meadow_05 done"), (8, "Meadow_08 (fusion)"), (11, "Meadow_10 done"),
              (20, "Meadow_20 summit"), (21, "Candy_01 (Meadow done)"), (30, "Candy_10"), (40, "Candy_20 summit"), (41, "Crystal_01 (rebirth 1)"),
              (60, "Crystal_20 summit"), (61, "Storm_01 (rebirth 2)"), (80, "Storm_20 summit")]


def main():
    derive = Sim(TYPICAL).run()
    gates = dict(derive.out_gates)
    rebirth_costs = [c for _, c in derive.out_rebirth]
    # Level requirements on the 5th, 10th, 15th and 20th stage of each island and on each island gate:
    # 80% of the level the typical player holds there, so playing normally never meets them.
    level_req = {}
    for order in range(2, 81):
        idx = (order - 1) % 20 + 1
        if idx in (1, 5, 10, 15, 20):
            level_req[order] = max(1, int(derive.out_levels[("req", order)] * 0.8))

    if "--emit-lua" in sys.argv:
        print("\tgates = {")
        for order in range(2, 81):
            isl, idx = ISLANDS[(order - 1) // 20], (order - 1) % 20 + 1
            lv = f", playerLevel = {level_req[order]}" if order in level_req else ""
            print(f"\t\t{{ stageId = \"{isl}_{idx:02d}\", order = {order}, coins = {gates[order]:.0f}, toughness = {derive.toughness[order]:.4g}, reachMinutes = {REACH[order - 1]:.1f}{lv} }},")
        print("\t},")
        print("\trebirthCostSchedule = { " + ", ".join(f"{c:.0f}" for c in rebirth_costs) + " },")
        return

    tough = derive.toughness
    typ = Sim(TYPICAL, gates, level_req, rebirth_costs, tough).run()
    eng = Sim(ENGAGED, gates, level_req, rebirth_costs, tough, seed=11).run()

    print("Pass 4 pacing sim: active play time to each milestone (free player, no passes)")
    print(f"{'milestone':28} {'target':>10} | {'typical':>10} {'day':>4} {'lvl':>4} | {'engaged':>10} {'day':>4} {'lvl':>4}")
    for order, label in MILESTONES:
        tm, em = typ.marks.get(order), eng.marks.get(order)
        tt = f"{fmt_minutes(tm[0])} {tm[1]:4d} {tm[2]:4d}" if tm else f"{'not reached':>20}"
        et = f"{fmt_minutes(em[0])} {em[1]:4d} {em[2]:4d}" if em else f"{'not reached':>20}"
        print(f"{label:28} {fmt_minutes(REACH[order - 1])} | {tt} | {et}")
    print("typical: 1 session of 30 min a day, 70% accuracy, takes what is nearest, finds 70% of chests, a quest every 14 min")
    print("engaged: 2 sessions of 60 min a day, 90% accuracy, chases the better of 2 targets, every chest, a quest every 7 min, fuses")
    print()
    print("Player level reached (active minutes)")
    for lv in (2, 3, 5, 10, 15, 20, 30, 40, 50, 60):
        a, b = typ.out_levels.get(lv), eng.out_levels.get(lv)
        print(f"  level {lv:3d}: typical {fmt_minutes(a) if a is not None else '   -   '}   engaged {fmt_minutes(b) if b is not None else '   -   '}")
    print()
    print("Time to tame, typical player at the power they hold there (seconds of sustained fire, median)")
    print(f"{'island band':16}" + "".join(f"{r:>11}" for r in RAR))
    for isl in ISLANDS:
        for b in range(4):
            row = f"{isl + ' ' + 'ABCD'[b]:16}"
            for r in RAR:
                v = sorted(typ.ttk_log.get((isl, b, r), []))
                row += f"{v[len(v) // 2]:11.1f}" if v else f"{'-':>11}"
            print(row)
    print()
    print("Typical player on arrival: pen income, blaster and the gate ahead")
    print(f"{'stage':12} {'pen':>4} {'coins/s':>10} {'paint/hit':>10} {'shots/s':>8} {'next gate':>10} {'min of income':>14}")
    for order in (2, 5, 10, 15, 20, 21, 30, 40, 41, 50, 60, 61, 70, 79):
        inc, pen, dmg, rate = typ.income_at[order]
        nxt = gates[order + 1]
        isl, idx = ISLANDS[(order - 1) // 20], (order - 1) % 20 + 1
        print(f"{isl + '_' + format(idx, '02d'):12} {pen:4d} {inc:10.3g} {dmg:10.3g} {rate:8.1f} {nxt:10.3g} {nxt / inc / 60:14.1f}")
    print()
    print("Gate coins and toughness (first 10, then every 5th):")
    for order in list(range(2, 12)) + list(range(15, 81, 5)):
        isl, idx = ISLANDS[(order - 1) // 20], (order - 1) % 20 + 1
        req = f"  level {level_req[order]}" if order in level_req else ""
        print(f"  {isl}_{idx:02d}: {gates[order]:.3g} coins, toughness x{tough[order]:.3g}{req}")
    print("Rebirth costs 1 and 2:", ", ".join(f"{c:.3g}" for c in rebirth_costs))


if __name__ == "__main__":
    main()
