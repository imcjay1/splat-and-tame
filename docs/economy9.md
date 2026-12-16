# Splat and Tame, pass 9: pacing and the reward budget (economy and data)

Branch `econ/pacing9`. Inputs: the pass 4 economy (`docs/pass4_design.md` section 9), the 14 Dec movement change
(walk 20, sprint 30), the design review `docs/retention9.md` section 3.1, and what landed on main during pass 9
(achievements, Team Tame, boosts). Chart: `econ9_timeline.png` (outputs folder of the session).

## 1. The model

`tests/lib/pacing.luau` is the one model, fed from the real Config and Logic. Pass 9 made it closer to the game:

- **Travel.** Time to the next creature = aim seconds + studs / speed, speed from `Config.Movement` and the share of
  travel spent sprinting (typical 30%). Pass 4's flat 5.0 s became 1.5 s + 56 studs (4.0 s at the new speeds).
  Walking into each new stage (90 studs) and the onboarding cards and bridge walk of the first sitting count too.
- **Quests** run through `Logic/Quests` itself: the real pool, 3 slots, targets, repeat caps and the daily cap.
  Pass 4 assumed one claim every 14 minutes.
- **Also modelled:** Retention milestones (tames, species), level pods (every 5th level) and luck (every 10th),
  Golden Flock (joined half the time), rush quests, Alphas, the away-coins claim as one lump at the start of each
  session, Stage Stamps (logged; paid once `Retention.stamps` lands), live EconBudget sources, Team Tame assists
  (`assistRate`, 0 for the solo player).
- **Players.** TYPICAL: 70% accuracy, first sitting 60 minutes, then 30 minutes a day. ENGAGED: as pass 4.
  DAILY20: the design review's player, one 20-minute session a day.
- **Tools.**
  - `lune run tests/lib/pacing_timeline.luau out.json 10` writes every event and a sample a minute.
  - `python3 tools/sim/pass9_timeline.py out.json --before old.json --png chart.png` prints the tables below and
    draws the chart.
  - `lune run tests/lib/pacing_tune9.luau tune.json`, then `tools/sim/apply_tune9.py` (with `--reach` from
    `pacing_reach9.luau`), re-tunes the gates, PlayerLevel requirements, rebirth costs and stage-egg prices.

A **beat** is anything new: a gate, a level-up, a quest or milestone claim, a new species, a stamp, a pod, a pet
slot, a flock, a rush, a chest or a rebirth. Stand purchases are spending, so they do not count.

## 2. What was wrong (pass 4 config, new model, typical player)

- **First hour.** 3 to 7 quiet spells over 3 minutes per seed, the longest 10.5 minutes.
- **Walls.** 1 to 3 gate gaps over 8 minutes between minute 30 and 60.
- **Quests.** All 9 of the day's quests were claimed by minute 10, so the rest of the first sitting had none.
- **Gate cost.** Meadow_16 to 20 cost 19 to 54 minutes of pen income and Sugar Shelf 45 to 130. Candy_20 to
  Crystal_01 cost 700, the rebirth cliff.
- **Rebirth 1** came at 6.0 hours and cost about 4 hours of income.
- **Hours 1 to 10.** Median gate gap 13.6 minutes, longest 44.5.

## 3. The pass 9 plan (`Config.Rebalance.pass9`)

- **First sitting: time targets** (minutes to first entry).

  | Stage | 02 | 03 | 04 | 05 | 06 | 07 | 08 | 09 | 10 | 11 | 12 | 13 | 14 |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | Minutes | 2.0 | 4.5 | 7 | 9.5 | 14 | 18.5 | 23.5 | 28.5 | 34 | 39.5 | 45.5 | 51.5 | 57.5 |

  The first four gates come every 2 to 3 minutes, and from minute 10 a gate comes every 4.5 to 6 minutes.
  Meadow_02 and Meadow_03 keep 640 and 1,900 coins, because the onboarding copy quotes them.
- **After that: a cap in minutes of pen income.** A gate costs `ratio` times the minutes of pen income the
  typical player has when they arrive at the stage before it.
  - The ratio ramps from 7 at Meadow_15 up to 11.5.
  - It holds at 11.5 to Candy_10. With the spread between seeds, the average lands at 12 to 15 minutes, which
    meets the review's 15-minute cap.
  - After Candy_10 the ratio is `11.5 x 1.06^k + 3.5 x k`, where k is the number of stages past Candy_10
    (`ratioGrowth`, `ratioSlope`).
    - It is smooth across island gates and has no cliff.
    - The straight-line part lifts the middle of the game more than its end, so the longest Storm gap stays near
      an hour.
- **Length pass (coordinator, 14 Dec).** Everything up to about hour 2 is unchanged. Past Candy_10 the
  per-session sources stop scaling with progress:
  - **Away coins** fall from 30% to 20% between Candy_10 and Candy_20 (`Retention.offline.lateRate`,
    `Design4.offlineBaseRate`, passed `highestStage` by the Engine).
  - **Gift, spin and quest coins** are multiplied by `EconBudget.sessionShare`: 0.93 a stage past Candy_10,
    never below 0.15.
    - Gifts and spin are scaled in `Pass4.grantBundle` (reasons Gift and Spin).
    - Quests are scaled in `QuestFlow` (`ctx.coinShare`, which `Logic/Quests.draw` applies).
- **Rebirth 1** opens at Candy_16 (`Economy.rebirth.minHighestStage = 36`, with `Unlocks.Rebirth` set to match)
  and costs 10 minutes of the income there. That is less than the next gate, so players take it at once.
- **Rebirth 2** (Thunderhead needs it) costs 20 minutes of income on arrival at Crystal_20.
- **PlayerLevel requirements** are 80% of the typical player's level. They are never above
  `PlayerData.seedLevel(order)`, so a migrated old save is never locked out.
- **Other tuning:**

  | Setting | Pass 4 | Pass 9 | Why |
  | --- | --- | --- | --- |
  | `Quests.dailyClaimCap` | 9 | 30 | Lasts the whole first sitting |
  | `Quests.repeatCap` | 3 | 6 | The repeatable quests no longer run out before the cap |
  | Quest targets | TameHere 5 to 14, EarnCoins 30% of a gate | TameHere 20 to 25, TameMore 45 to 50, EarnCoins 50%, EarnBig 100% | About 2 minutes each early, never 15 or more late |
  | `Progression` XP to the next level | 60 x L^1.6 | 30 x L^1.5 | A level-up every 3 to 6 minutes in the first hour, and they keep coming in hours 1 to 10 |
  | `Retention.offline.rate` | 0.40 | 0.30 | The welcome-back lump opened 4 cheap gates in one minute |
  | `Retention.rush.everyMinutes` | 20 | 12 | |

## 4. Before and after (typical player, mean of 6 seeds)

"Before" is the pass 4 Config on the pass 9 model, with the new movement speeds. "After" includes every pass 9
source that has landed, the budget tuning (section 5) and the length pass.

| Milestone | Pass 4 design target | Before | After |
| --- | --- | --- | --- |
| First tame | - | 12 s | 9 s |
| First level-up | - | 1.1 min | 9 s |
| First gate (Meadow_02) | 2.5 min | 2.4 min | 2.2 min |
| Gates by minute 10 | - | 3.3 | 3.8 |
| First pet (Meadow_03) | 5 min | 5.0 min | 4.7 min |
| First fuse ready (Meadow_08) | 23 min | 19.6 min | 23.7 min |
| Meadow_10 | 32 min | 30.2 min | 34.1 min |
| Gates by minute 60 | - | 12.2 | 12.7 |
| Candy_01 | 102 min | 94 min | 80 min |
| Candy_10 | 4.0 h | 3.4 h | 1.9 h |
| First rebirth | 7.9 h | 6.0 h | 2.6 h |
| Crystal_01 | 8.3 h | 6.8 h | 3.8 h |
| Storm_01 | 19.3 h | 15.6 h | 12.3 h |
| Storm_20 | 31.8 h | 25.0 h | 28.3 h (engaged player: 20.0 h) |

### First hour

| | Before | After |
| --- | --- | --- |
| Quiet spells over 3 minutes, per seed | 3 to 7 | 1 to 3, all after minute 30 |
| Longest quiet spell | 10.5 min | 6.8 min |
| Walls (gate gaps over 8 minutes) | 1 to 3 per seed | 0 to 1 (9.1 minutes) |

Every gap between two gates from minute 10 to 60 has a quest, level-up, gift, milestone or species beat in it.

### Hours 1 to 10

| | Before | After |
| --- | --- | --- |
| Median gate gap | 13.6 min | 9.9 min |
| Longest gate gap | 44.5 min | 36.7 min |
| Beats an hour | 39 | 69 |
| Longest quiet spell | 19.3 min | 5.4 min |

### Rebirth 1

| | Before | After |
| --- | --- | --- |
| When | 6.0 h | 2.6 h |
| Coins given up | 236 min of income | 30 min of income |
| Income afterwards | x2.6 | x2.7 |
| Next gate | 44 min later | 14 min later |

### Gate cost in minutes of pen income on arrival, average (worst seed)

| Stage | Before | After |
| --- | --- | --- |
| Meadow_10 | 11 | 8 (9) |
| Meadow_20 | 43 | 12 (14) |
| Candy_02 | 45 | 12 (15) |
| Candy_10 | 60 | 15 (18) |
| Candy_14 | 106 | 31 (34) |
| Candy_20 | 695 | 71 (86) |
| Crystal_04 | 189 | 106 (129) |

The cap holds up to Candy_10. Past it the ratio climbs on purpose, while the per-session coins (away coins,
gifts, spin, quests) carry more of each gate.

### Day 1 to 7, one 20-minute session a day (design review target: at least one gate or stamp a session)

| Day | Stage at end | Gates | Stamps | Species | Pods | Quests | Levels | Fewest gates + stamps on any seed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Meadow_07 | 5.8 | 6.2 | 8.3 | 4.2 | 12.2 | 9.7 | 11 |
| 2 | Meadow_13 | 5.8 | 5.7 | 7.5 | 3.2 | 11.2 | 4.8 | 11 |
| 3 | Meadow_20 | 7.3 | 5.7 | 6.3 | 4.3 | 10.2 | 4.7 | 8 |
| 4 | Candy_06 | 6.2 | 5.7 | 7.7 | 3.3 | 7.5 | 4.3 | 10 |
| 5 | Candy_12 | 5.3 | 5.7 | 6.5 | 2.7 | 7.8 | 4.0 | 5 |
| 6 | Candy_15 | 3.2 | 4.0 | 2.8 | 2.7 | 4.8 | 2.2 | 5 |
| 7 | Candy_17 | 2.3 | 1.8 | 1.8 | 1.7 | 6.0 | 1.8 | 3 |

### Days 8 to 30, one 30-minute session a day (typical player)

| Days | Stage reached | Gates a session | Stamps + species | Pods | Quests | Seeds with no gate that day (of 6) |
| --- | --- | --- | --- | --- | --- | --- |
| 8 to 11 | Crystal_03 to Crystal_07 | 1.3 to 1.5 | 1.8 to 3.2 | 1.7 to 2.3 | 3.3 to 5.2 | 0 |
| 12 to 18 | Crystal_08 to Crystal_15 | 1.0 to 1.3 | 1.4 to 3.7 | 1.5 to 2.2 | 3.2 to 4.8 | 0 to 1 |
| 19 to 23 | Crystal_17 to Crystal_20 | 0.7 to 0.8 | 0 to 2.0 | 1.5 to 2.3 | 3.0 to 4.3 | 1 to 2 |
| 24 to 26 | Storm_01 to Storm_03 | 1.0 to 1.2 | 3.0 to 5.5 | 1.5 to 2.3 | 3.5 to 4.0 | 0 |
| 27 to 30 | Storm_04 to Storm_06 | 0.3 to 1.0 | 0.8 to 1.3 | 1.5 to 2.2 | 2.5 to 4.7 | 1 to 4 |

Every session still has 3 to 5 quests, 1.5 to 2 pods and a level-up about every other day. From day 19 one or
two seeds in six can go a whole session without a gate.

## 5. The reward budget (for every pass 9 reward source)

The unit is the minute of progress: what the typical player at that stage climbs toward the next gate in one
minute of play.

    progressRate(order) = next gate / (average minutes per stage around it x 60)

The average is taken over 3 gaps, so one short gap never spikes a reward. A reward of 0.5 minutes is half a
minute of the player's own climb, at any stage.

**Where coins come from in the first 10 hours (typical player, after):**

| Source | Share |
| --- | --- |
| Pen income | 36% |
| Away coins | 24% |
| First entries | 11% |
| Chests | 10% |
| Rush | 7% |
| Quests | 2% |
| Index | 2% |
| Server events | 2% |
| Spin | 1% |
| Gifts | 1% |
| Combos | 1% |
| Stamps | 1% |
| Achievements | 1% |

The pass 9 sources together are about 9%. They were 14% before the late session decay.

**Rules (`Config.EconBudget`, checked by `Schema.validateEconBudget` and `EconBudget.check`):**

1. All pass 9 sources together pay at most 15% of an hour's progress (`extraShareCap`), which is 9 minutes an hour.
2. No single grant pays more than 10 minutes of progress, and none pays more than a quarter of the next gate.
3. Free pods from all of them: at most 3 an hour, since things are the point. Luck-boost minutes: at most 25 an
   hour.
4. Prices follow the stage, never the player's own income, so passes and pets do not inflate gifts or events.
5. A source is `live = true` in the same change that lands it. The pacing model then pays it and the gate tuner
   prices it in. Gifts, spins and stamps are paid where they fall; the rest are paid as a stream. The pins in
   `tests/econ9_pacing.spec.luau` fail if a source pushes the curve out.

**Budget by source** (typical player, 30-minute sessions; a once-a-session source counts 2 an hour):

| Source | Minutes per grant | Grants an hour | Biggest grant (min) | Minutes an hour | Pods an hour | Luck min an hour | Live |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PlaytimeGift | 0.25 | 8 | 1.5 | 2.0 | 2 | 10 | yes |
| DailySpin | 1.0 | 2 | 5 | 2.0 | 0.5 | 5 | yes |
| ServerEvent | 0.75 | 2 | 1.5 | 1.5 | 0 | 5 | yes |
| Achievement | 0.3 | 2.5 | 3 | 0.75 | 0.25 | 5 | yes |
| ComboStreak | 0.04 | 25 | 0.2 | 1.0 | 0 | 0 | yes |
| Mastery | 1.0 | 0.5 | 2 | 0.5 | 0.25 | 0 | no |
| StageStamp | 0.15 | 8 | 0.5 | 1.2 | 0 | 0 | yes |
| **Total** | | | | **8.95 (14.9%)** | **3.0** | **25** | |

**API (`src/Shared/Logic/EconBudget.luau`, pure, Config passed in):**

    local coins = EconBudget.rewardFor(Config, "Mastery", { highestStage = data.highestStage })
    local jackpot = EconBudget.rewardFor(Config, "DailySpin", { highestStage = data.highestStage, multiplier = 5 })
    local xp = EconBudget.xpFor(Config, "Achievement", data.level)
    local Budget = EconBudget.bind(Config); Budget.rewardFor("Mastery", data.highestStage)

`multiplier` is clamped to `maxMinutes / minutes`. Unknown sources pay 0. Bad input never errors.

### Tuned against the budget (everything landed on main during this pass)

| Source | Before | After |
| --- | --- | --- |
| Achievements (`Config.Achievements.rewards`, ui9/social) | Bronze 4%, Silver 8%, Gold 15% of the next gate: 2 to 3 times the budget | Bronze 3%, Silver 5%, Gold 8% |
| Playtime gifts (`Config.Sessions.gifts`, retention/sessions9) | G1 3%, G2 5%, G4 8%, G7 12%: 28% of a gate a session | G1 1%, G2 2%, G4 3%, G7 4% |
| G8 gift | 10 luck minutes | 5 luck minutes |
| Spin jackpot (`Config.Sessions.spin`) | Half a gate, a wall-skip | A quarter of a gate (the single-grant cap). The other slices average 5.7% of a gate and are within budget. |
| Coin Rush (`Config.Sessions.events`) | x2 coins for 5 minutes an hour, double the ServerEvent budget | x1.5 |
| Stage Stamps (`Config.Retention.stamps`, progression/stamps9) | 5% of the current gate per stamp, at 5 to 8 stamps a session early | 1.5%. The stamp and the skill point every 5 are the reward. |
| Combos (`Config.Combat.combo`, feel/juice9) | | Unchanged. About 1 minute of progress an hour, within budget; a break never costs anything. |

Also checked against the budget after main a41d60fe:

- **Paint Nest** multiplies the luck of pods the player has bought or been given, under the global luck cap. It
  pays no coins and no extra pods, so it is within budget.
- **Hub plot decor, audio and flow9** have no economy effect. The flow9 onboarding chips are in the model's
  first-session time.
- **Combo count past x10.** The combo count now runs past x10, but `ComboLogic.bonus` clamps the step to
  `maxStep = 10`, so the coin bonus and the ComboStreak budget are unchanged.

Team Tame (creatures/teamtame9) is pinned: at a 15% assist rate the first hour opens fewer than 25% more gates.

Boosts (retention/boosts9) are not modelled. The friends bonus is for multiplayer only, the comeback boost is
for lapsed players only, and code rewards are one-off.

The landed code still multiplies `gateFraction` by the gate. The fractions above are the budgeted values. When
those files are next touched, `EconBudget.rewardFor` is the cleaner call.

### Blaster tiers (blasters9): a sink, not a reward source

`Config.Blasters` (rules in `Logic/BlasterTiers`): six paint blasters that open at a stage and are bought once with
coins (kept through rebirth). They pay nothing, so they are outside the reward budget above (`EconBudget.check` is
unchanged); the price is `priceGateShare` x the gate after the unlock stage (`EconBudget.nextGate`, two significant
figures), so it follows the stage, never the player's income (rule 4).

| Tier | Opens at | Price | Minutes of progress | Paint speed | Splash |
| --- | --- | --- | --- | --- | --- |
| Splat Pistol | Meadow_01 | free | - | x1.00 | - |
| Sprinkler | Meadow_05 | 14,000 (0.5 gate) | 1.9 | x1.08 | - |
| Bubble Blaster | Meadow_12 | 380,000 (0.5) | 3.2 | x1.12 | 4% |
| Rainbow Repeater | Candy_01 | 2.6M (0.5) | 2.8 | x1.16 | 6% |
| Storm Cannon | Candy_16 | 740M (0.8) | 9.7 | x1.29 | 8% |
| Prism Launcher | Crystal_12 | 690B (1.0) | 25.8 | x1.38 | 10% |

Paint speed = (1 + damage) x (1 + fire rate), added to the tree's percents through CombatService's one combiner.
The pacing model (`tests/lib/pacing.luau`, `Pacing.blasters`) buys the next tier from the 40% of the sink pot the
stands leave alone, once it is open, and leaves splash out (so it errs slow). Typical player, mean of 4 seeds, blasters
off -> on: Candy_01 1.33 -> 1.29 h, Crystal_01 3.78 -> 3.76 h, Storm_20 27.5 -> 26.7 h (inside the 25 to 30 hour
target); the first hour is unchanged, every `econ9_pacing` pin holds, and every stage's recorded `reachMinutes` stays
inside 70% of the `contracts_stages` tolerance, so Stages.luau needs no re-tune. The model buys the Sprinkler at about
38 minutes and the Prism Launcher about 2.3 hours after it opens. Stronger cuts (x1.48 and x1.92 at the top) put
Storm_20 at 25.3 and 23.8 hours, moved Candy_14 out of its recorded reach and pushed Candy_10 past the 17-minute
income cap (the Bubble Blaster and Rainbow Repeater bumps are what that pin is sensitive to), which is why the bumps
are modest: the tiers are a visible progression first and a stat second.

## 6. Open points

- **Length.** Storm_20 now comes at about 28 hours of play for the typical player (20 for the engaged one), as
  the coordinator asked (25 to 30). The cost is a thinner late game:
  - from day 19 at 30 minutes a day, about 1 gate a session, and some sessions with none;
  - late gate pop-ups read up to about 6.5 hours of pen income at Storm_20.
  - The levers, all in Config: `Rebalance.pass9.ratioGrowth` and `ratioSlope`, `EconBudget.sessionDecay`,
    `Retention.offline.lateRate`.
- **Display paths not updated.** `Server/Retention/RetentionService` shows the offline rate without the stage
  (it reads the 30% base rate). Gift and spin previews in the UI, if any show coins before the grant, show them
  before the session share is applied. The granted amounts are correct.
- **Quiet spells.** The first hour still has about 2 quiet spells of 3 to 5 minutes per seed, after the gift
  ladder stops at minute 30.
- **Model only.** Nothing here has been played in Studio. The model assumes a player who claims quests within
  20 seconds, joins half the flocks and takes 60% of rush offers.

## 7. Pet reach (17 Dec, branch pets/reach1)

- **Pets.** Base reach 28 -> 70 studs (Combat.pets hard limit 40 -> 160, owner gate 0.35 -> 0.2 s), hit 25% -> 50% of the
  owner's hit every 2.0 s (was 3.1). Reach and hit scale by rarity, stars and finish (`PetPower.attack`). A starter team
  of 4 Commons adds 1.0 blaster-hits of dps against 0.32: the time to tame falls from 15% to 35% against the blaster alone.
- **Pet Range and Pet Power stands** (`Config.Upgrades`, level 10 costs 109k and 330k coins, percent bonuses that add to the
  tree's PetRange and PetDamage; Whistle, Fetch and Pack Hunter ranks were raised). The model buys no new stand, so the
  pacing numbers are the conservative case.
- **Rebalance.** The model's pet dps rose, so `ratioGrowth` 1.06 -> 1.066 and `endgameFirstMinutes` 45 -> 60, then the
  tuner re-ran (gates, level requirements, rebirth costs, stage eggs). Storm_20 stays at 25.3 hours; the contracts_stages
  and econ9_pacing tests hold.

## 8. Egg altars (16 Dec rework, branch `eggs/altar1`)

- **No stock.** Altars never sell out: the per-restock stock (3 per egg) and its `eggShop.bought["stage:..."]`
  count are gone. The hub pod shop keeps its own stock and restock (a separate system, unchanged).
- **Price.** `Eggs.StageShop.priceGateFraction` 0.4 -> 1.0: one altar egg costs one gate of its stage (2.5x).
  On main's current gates: Windmill Pod 3,300 -> 8,300; Orchard 100K -> 250K; Crown 880K -> 2.2M; Sugarloaf
  3.2B -> 8.1B; Crown Shard 1.6T -> 4.0T; Thunder 1.44Q -> 3.6Q. Stage-1 altars sell the island pod at the same
  fraction. `tools/sim/apply_tune9.py` now writes 1.0 x gate.
- **Odds.** A bought altar egg weights Rare and better by `StageShop.rareWeightBoost` = 1.2 (+20% relative
  weight; Meadow_10 moves Rare-and-better from 7.0% to 8.3%: Rare 6% -> 7.1%, Epic 1% -> 1.2%). Hub pods and free first-entry pods keep the
  stage weights. The pity counters still count every altar tame.
- **Pacing.** The model does not buy pods (section 1), so Storm_20 stays at about 28 hours; `econ9_pacing` and
  `econ9_budget` pass unchanged. The altar is a coin sink on top of that line, not part of it.
- **Multi-open.** `BuyStageEggs(stageId, count)` opens up to `Eggs.Hatch.maxPerBuy` (10) per press.
