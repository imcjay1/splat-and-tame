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
  - After Candy_10 it rises by 1.07 a stage. This is smooth across island gates and has no cliff.
  - `ratioGrowth` sets how long the game is past Candy_10: 1.065 ends near 15 hours, 1.07 near 16.5,
    1.075 near 20.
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

"Before" is the pass 4 Config on the pass 9 model, with the new movement speeds.

| Milestone | Pass 4 design target | Before | After |
| --- | --- | --- | --- |
| First tame | - | 12 s | 12 s |
| First level-up | - | 1.1 min | 12 s |
| First gate (Meadow_02) | 2.5 min | 2.4 min | 2.4 min |
| Gates by minute 10 | - | 3.3 | 3.7 |
| First pet (Meadow_03) | 5 min | 5.0 min | 5.1 min |
| First fuse ready (Meadow_08) | 23 min | 19.6 min | 23.6 min |
| Meadow_10 | 32 min | 30.2 min | 34.0 min |
| Gates by minute 60 | - | 12.2 | 12.8 |
| Candy_01 | 102 min | 94 min | 82 min |
| Candy_10 | 4.0 h | 3.4 h | 1.9 h |
| First rebirth | 7.9 h | 6.0 h | 2.5 h |
| Crystal_01 | 8.3 h | 6.8 h | 3.0 h |
| Storm_01 | 19.3 h | 15.6 h | 7.2 h |
| Storm_20 | 31.8 h | 25.0 h | 16.6 h |

### First hour

| | Before | After |
| --- | --- | --- |
| Quiet spells over 3 minutes, per seed | 3 to 7 | 1 to 6 (2.8 on average) |
| Longest quiet spell | 10.5 min | 6.2 min |
| Walls (gate gaps over 8 minutes) | 1 to 3 per seed | 0 to 1 (9.4 minutes) |

The median gap between beats is 6 to 9 seconds. Every gap between two gates from minute 10 to 60 has a quest,
level-up, milestone or species beat in it.

### Hours 1 to 10

| | Before | After |
| --- | --- | --- |
| Median gate gap | 13.6 min | 7.3 min |
| Longest gate gap | 44.5 min | 30.6 min |
| Beats an hour | 39 | 50 |

### Rebirth 1

The player gives up 26 minutes of income (it was 236), income goes up 2.7 times, and the next gate opens 6.6
minutes later.

### Gate cost in minutes of pen income, average (worst seed)

| Stage | Before | After |
| --- | --- | --- |
| Meadow_10 | 11 | 9 |
| Meadow_16 | 26 | 9 |
| Meadow_20 | 43 | 12 |
| Candy_02 | 45 | 13 (23) |
| Candy_10 | 60 | 13 (20) |
| Candy_16 | 113 | 19 |
| Crystal_02 | 171 | 30 |

### Day 1 to 7, one 20-minute session a day (design review target: at least one gate or stamp a session)

| Day | Stage at end | Gates | Stamps | Species | Pods | Quests | Levels | Fewest gates + stamps on any seed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Meadow_07 | 6.0 | 5.8 | 8.2 | 3.0 | 11.8 | 9.0 | 10 |
| 2 | Meadow_13 | 5.8 | 5.0 | 8.3 | 1.7 | 10.7 | 5.0 | 8 |
| 3 | Candy_02 | 7.8 | 2.8 | 8.2 | 3.5 | 8.5 | 5.3 | 7 |
| 4 | Candy_08 | 5.8 | 2.7 | 6.3 | 2.2 | 8.3 | 4.2 | 5 |
| 5 | Candy_13 | 5.5 | 3.2 | 5.5 | 1.7 | 6.5 | 3.8 | 5 |
| 6 | Candy_17 | 4.2 | 1.8 | 3.2 | 1.7 | 5.8 | 2.5 | 4 |
| 7 | Candy_17 | 2.8 | 2.3 | 1.8 | 1.0 | 6.7 | 2.2 | 1 |

Before (pass 4 config), days 4 to 7 opened only 1.8 to 3.2 gates a session.

**Beats as things** (design review 3.1). Species, stamps, pods (level and first-entry), pets and flock creatures
come 10 to 20 times a session early and 4 to 6 times by day 7. Coin toasts were not added.

## 5. The reward budget (for every pass 9 reward source)

The unit is the minute of progress: what the typical player at that stage climbs toward the next gate in one
minute of play.

    progressRate(order) = next gate / (minutes between the two stages' reachMinutes x 60)

A reward of 0.5 minutes means half a minute of the player's own climb, at any stage.

**Where coins come from in the first 10 hours (typical player):**

| Source | Share |
| --- | --- |
| Pen income | 41% |
| Away coins | 29% |
| First entries | 9% |
| Chests | 8% |
| Quests | 6% |
| Index | 3% |
| Rush | 2% |
| Achievements | 1% |

The pass 4 sources already pay about a third of every gate.

**Rules (`Config.EconBudget`, checked by `Schema.validateEconBudget` and `EconBudget.check`):**

1. All pass 9 sources together pay at most 15% of an hour's progress (`extraShareCap`), which is 9 minutes an hour.
2. No single grant pays more than 10 minutes of progress, and none pays more than a quarter of the next gate.
3. Free pods from all of them: at most 2 an hour. Luck-boost minutes: at most 20 an hour.
4. Server events are the same for everyone at a stage: `rewardFor` prices by stage, never by the player's own
   income, so passes and pets do not inflate them.
5. A source is `live = true` in the same change that lands it, so the pacing model and the gate tuner price it in.
   The pins in `tests/econ9_pacing.spec.luau` fail if a live source pushes the curve out.

**Budget by source** (typical player, 30-minute sessions; a once-a-day source counts 2 an hour):

| Source | Minutes per grant | Grants an hour | Biggest grant (min) | Minutes an hour | Pods an hour | Luck min an hour | Live |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PlaytimeGift | 0.5 | 4 | 1.5 | 2.0 | 1 | 5 | no |
| DailySpin | 1.0 | 2 | 5 | 2.0 | 0.5 | 5 | no |
| ServerEvent | 0.75 | 2 | 1.5 | 1.5 | 0 | 5 | no |
| Achievement | 0.3 | 2.5 | 3 | 0.75 | 0.25 | 5 | yes |
| ComboStreak | 0.04 | 30 | 0.2 | 1.2 | 0 | 0 | no |
| Mastery | 1.0 | 0.5 | 2 | 0.5 | 0.25 | 0 | no |
| StageStamp | 0.25 | 4 | 0.5 | 1.0 | 0 | 0 | no |
| **Total** | | | | **8.95 (14.9%)** | **2.0** | **20** | |

**API (`src/Shared/Logic/EconBudget.luau`, pure, Config passed in):**

    local coins = EconBudget.rewardFor(Config, "PlaytimeGift", { highestStage = data.highestStage })
    local jackpot = EconBudget.rewardFor(Config, "DailySpin", { highestStage = data.highestStage, multiplier = 5 })
    local xp = EconBudget.xpFor(Config, "Achievement", data.level)
    local Budget = EconBudget.bind(Config); Budget.rewardFor("Mastery", data.highestStage)

`multiplier` is clamped to `maxMinutes / minutes`. Unknown sources pay 0. Bad input never errors.

### Applied to what landed

- **Achievements (ui9/social).** The tiers paid 4%, 8% and 15% of the next gate. With about 25 achievements in
  the first 10 hours, that was 2 to 3 times their budget. They now pay Bronze 3%, Silver 5% and Gold 8%, which
  is 0.2 to 0.6 minutes of progress. The Achievement source is live.
- **Team Tame (creatures/teamtame9).** At a 15% assist rate the first hour opens fewer than 25% more gates. That
  is pinned.
- **Boosts (retention/boosts9: friends, comeback, codes).** Not modelled: the friends bonus is for multiplayer
  only, the comeback boost is for lapsed players only, and code rewards are one-off.

### For the branches still in flight

Use `rewardFor`; do not use gate fractions.

- **retention/sessions9.**
  - Gifts. The current values total 28% of a gate per session plus a pod, a skill point and 15 luck minutes,
    which is about 2 times the PlaytimeGift budget. Suggested values:
    - G1 0.3 minutes, G2 0.4, G4 0.6, G7 0.8 (`multiplier = minutes / 0.5`)
    - Keep G5 (pod) and G3 or G8 (luck 5).
    - Drop either the skill point or the second luck.
  - Spin.
    - The coin slices average 5.7% of a gate. Use multipliers 0.5, 1, 2 and 5 for CoinsSmall, CoinsMid,
      CoinsBig and Jackpot.
    - The 0.5-gate jackpot is a 3 to 5 minute wall-skip and over the cap.
  - Events.
    - CoinRush (2x coins for 5 minutes every hour) is 5 minutes of income an hour, about 3 minutes of progress:
      double the ServerEvent budget. Make it every 2 hours, or 1.5x.
    - LuckyHour is within budget.
  - Flip PlaytimeGift, DailySpin and ServerEvent to `live = true` when the branch lands, then re-tune.
- **progression/stamps9.** `Retention.stamps.gateFraction = 0.05` per stamp, at 5 to 8 stamps a session early,
  pays 25 to 40% of a gate a session. Use `rewardFor(Config, "StageStamp", ...)` (about 2% of a gate). The stamp
  and a skill point every 5 are the reward.
- **feel/juice9 combos.** Pay `rewardFor(Config, "ComboStreak", { multiplier = tier })` at each tier reached
  (tier at most 5). Never take coins away when a combo breaks.

## 6. Open points

- **The game is shorter.** Storm_20 now comes at about 16.6 hours of play for the typical player (pass 4
  intended 31.8). The 15-minute cap to Candy_10 is the main cause, because away coins and quests pay half of
  every gate. Raising `ratioGrowth` to 1.075 brings it to about 20 hours. Higher values make late gate pop-ups
  read 5 to 7 hours of pen income. Cameron's call.
- **The first hour still has about 3 quiet spells of 3 to 6 minutes per seed, late in the sitting.** They close
  when stamps pay and when the playtime gifts land.
- **Model only.** Nothing here has been played in Studio. The model assumes a player who claims quests within
  20 seconds and joins half the flocks.
