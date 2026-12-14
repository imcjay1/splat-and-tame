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
  - After Candy_10 it rises by 1.075 a stage (`ratioGrowth`). This is smooth across island gates and has no
    cliff.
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

"Before" is the pass 4 Config on the pass 9 model, with the new movement speeds. "After" includes the reward
sources that landed in pass 9 (gifts, spin, events, combos, stamps, achievements), tuned as in section 5.

| Milestone | Pass 4 design target | Before | After |
| --- | --- | --- | --- |
| First tame | - | 12 s | 12 s |
| First level-up | - | 1.1 min | 12 s |
| First gate (Meadow_02) | 2.5 min | 2.4 min | 2.3 min |
| Gates by minute 10 | - | 3.3 | 3.8 |
| First pet (Meadow_03) | 5 min | 5.0 min | 4.8 min |
| First fuse ready (Meadow_08) | 23 min | 19.6 min | 23.2 min |
| Meadow_10 | 32 min | 30.2 min | 33.9 min |
| Gates by minute 60 | - | 12.2 | 13.0 |
| Candy_01 | 102 min | 94 min | 76 min |
| Candy_10 | 4.0 h | 3.4 h | 1.7 h |
| First rebirth | 7.9 h | 6.0 h | 2.2 h |
| Crystal_01 | 8.3 h | 6.8 h | 2.7 h |
| Storm_01 | 19.3 h | 15.6 h | 6.4 h |
| Storm_20 | 31.8 h | 25.0 h | 13.9 h (engaged player: 11.7 h) |

### First hour

| | Before | After |
| --- | --- | --- |
| Quiet spells over 3 minutes, per seed | 3 to 7 | 1 to 4 (2.2 on average, all after minute 15) |
| Longest quiet spell | 10.5 min | 4.9 min |
| Walls (gate gaps over 8 minutes) | 1 to 3 per seed | 0 to 1 (9.1 minutes) |

The median gap between beats is 4 to 8 seconds. Every gap between two gates from minute 10 to 60 has a quest,
level-up, gift, milestone or species beat in it.

### Hours 1 to 10

| | Before | After |
| --- | --- | --- |
| Median gate gap | 13.6 min | 6.8 min |
| Longest gate gap | 44.5 min | 31.4 min |
| Beats an hour | 39 | 77 |
| Longest quiet spell | 19.3 min | 5.4 min |

### Rebirth 1

| | Before | After |
| --- | --- | --- |
| When | 6.0 h | 2.2 h |
| Coins given up | 236 min of income | 13 min of income |
| Income afterwards | x2.6 | x2.7 |
| Next gate | 44 min later | 6.9 min later |

### Gate cost in minutes of pen income on arrival, average (worst seed)

| Stage | Before | After |
| --- | --- | --- |
| Meadow_10 | 11 | 9 (9) |
| Meadow_16 | 26 | 9 (12) |
| Meadow_20 | 43 | 12 (15) |
| Candy_02 | 45 | 12 (14) |
| Candy_10 | 60 | 13 (16) |
| Candy_16 | 113 | 19 (22) |
| Candy_20 | 695 | 29 (35) |
| Crystal_02 | 171 | 26 (32) |

### Day 1 to 7, one 20-minute session a day (design review target: at least one gate or stamp a session)

| Day | Stage at end | Gates | Stamps | Species | Pods | Quests | Levels | Fewest gates + stamps on any seed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Meadow_07 | 6.0 | 5.5 | 8.3 | 4.2 | 13.0 | 9.5 | 10 |
| 2 | Meadow_13 | 5.8 | 6.0 | 7.7 | 3.0 | 12.5 | 5.3 | 8 |
| 3 | Candy_01 | 8.0 | 7.5 | 8.8 | 4.8 | 11.2 | 5.0 | 11 |
| 4 | Candy_07 | 6.3 | 6.7 | 7.2 | 3.3 | 8.8 | 4.8 | 12 |
| 5 | Candy_13 | 5.7 | 5.7 | 5.3 | 2.7 | 7.2 | 3.7 | 9 |
| 6 | Candy_18 | 4.8 | 4.3 | 3.3 | 3.0 | 7.5 | 3.2 | 7 |
| 7 | Crystal_02 | 4.0 | 4.3 | 4.5 | 3.8 | 5.5 | 3.0 | 3 |

Before (the pass 4 Config), days 4 to 7 opened 1.8 to 3.2 gates a session, with 0 to 2.8 pods.

**Beats as things** (design review 3.1). Species, stamps, pods and pets come 15 to 20 times a session in the
first week and about 12 times by day 7. The landed gifts carry a pod, a skill point and luck. Their coin gifts
were cut to a tenth of a gate a session.

## 5. The reward budget (for every pass 9 reward source)

The unit is the minute of progress: what the typical player at that stage climbs toward the next gate in one
minute of play.

    progressRate(order) = next gate / (average minutes per stage around it x 60)

The average is taken over 3 gaps, so one short gap never spikes a reward. A reward of 0.5 minutes is half a
minute of the player's own climb, at any stage.

**Where coins come from in the first 10 hours (typical player, after):**

| Source | Share |
| --- | --- |
| Pen income | 29% |
| Away coins | 21% |
| First entries | 10% |
| Chests | 10% |
| Quests | 9% |
| Playtime gifts | 6% |
| Rush | 5% |
| Spin | 4% |
| Index | 3% |
| Server events | 2% |
| Combos | 1% |
| Achievements | 1% |
| Stamps | 1% |

The pass 9 sources (gifts, spin, events, combos, achievements, stamps) together are 14%, inside the 15% cap.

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

Team Tame (creatures/teamtame9) is pinned: at a 15% assist rate the first hour opens fewer than 25% more gates.

Boosts (retention/boosts9) are not modelled. The friends bonus is for multiplayer only, the comeback boost is
for lapsed players only, and code rewards are one-off.

The landed code still multiplies `gateFraction` by the gate. The fractions above are the budgeted values. When
those files are next touched, `EconBudget.rewardFor` is the cleaner call.

## 6. Open points

- **The game is shorter.** Storm_20 now comes at about 14 hours of play for the typical player, about 4 weeks
  at 30 minutes a day. Pass 4 intended 31.8 hours.
  - The causes are the review's 15-minute cap to Candy_10, and the fact that per-session income (away coins,
    gifts, spin, quests) pays more than half of every gate.
  - `ratioGrowth` barely moves the length (1.07: 13.4 hours, 1.075: 14.2), because per-session sources keep
    pace. The real levers are `Retention.offline.rate` and the gift ladder.
  - Late gate pop-ups read up to about 7 hours of pen income at Storm_20.
  - Cameron's call.
- **Quiet spells.** The first hour still has about 2 quiet spells of 3 to 5 minutes per seed. They come after
  the gift ladder stops at minute 30 and through the end of the first sitting.
- **Model only.** Nothing here has been played in Studio. The model assumes a player who claims quests within
  20 seconds, joins half the flocks and takes 60% of rush offers.
