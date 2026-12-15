# Pass 10: first session and day-1 retention (ftue/first10)

## The model
`tests/lib/session_model.luau` (run: `lune run tests/lib/session_model.luau print`). This is a deterministic first sitting of a new player. It is built from the pacing model's typical player on the live Config (`tests/lib/pacing.luau`, 6 seeds) plus the first-session layer:
- the onboarding chips and cards (`Config.Onboarding` targetMinute);
- `Config.FirstSession`: the arrival, the starter nest and the tomorrow toasts.

Beat classes:
- **Reveal:** the first tame, a new species, a gate, a pod hatch, a pet slot, a blaster, the flock, the arrival, a nest hatch.
- **Reward:** a gift, the spin, a chest, a quest, a milestone, a stamp, a level, luck, the daily claim.
- **Goal:** an onboarding chip, a nest timer started, the tomorrow toast.
- **Minor:** a stand upgrade.

Dead air is the time since the last reveal, reward or goal.

Hazard constants (`SessionModel.K`), per minute m:

| Term | Value | Why |
| --- | --- | --- |
| base(m) | 2.5% + 1.0% x exp(-m/10) | 3.5% at minute 0, falling to 2.5% (brief: 3 to 4% early) |
| bounce, minute 0 | +10%, +0.5%/s first tame after 20 s, +4% per card before the first tame | Roblox first-play bounce |
| arrival / sparkle first tame | bounce x0.85 / x0.9 | judgement |
| dead air over 45 s | x(1 + 0.35 x (dead - 45)/60), up to x2.1 | brief |
| reveal / reward or new goal in the minute | x0.7 / x0.85 | |
| gate, stand, gift or nest hatch under 60 s away | x0.85 | visible goal |
| card shown | x1.08 each | interruption |

D1 return for a player who stops at minute m:
- 12% base;
- plus 0.4% a minute played, up to 30 minutes;
- plus 7% if an egg is timing in the nest;
- plus 3% if they have seen the tomorrow preview;
- plus 3% for the away-earnings chip;
- plus 2% for the streak started;
- capped at 60%.

`tests/session_model.spec.luau` pins these targets: median at least 15, p25 at least 8, D1 at least 30%, first tame by 20 s, a reward by 30 s, an upgrade by 90 s, a reveal by 4 min and a gate by 10 min. It also checks that no card comes before the first tame and that no dead stretch in the first 10 minutes is over 120 s.

## Before and after (main 0e5aa587 vs ftue/first10)

| | Median first-day min | p25 min | D1 return | Minute-0 quit | Survival at 10 min |
| --- | --- | --- | --- | --- | --- |
| Before | 26.4 | 7.7 | 24.4% | 12.6% | 71.3% |
| After | 28.6 | 9.5 | 32.9% | 10.3% | 74.4% |
| Pessimistic constants, before (bounce 15%, base 4% to 2.8%) | 21.1 | 4.4 | 23.5% | | |
| Pessimistic constants, after | 23.8 | 6.2 | 31.7% | | |

Honest reading:
- On the real config, the pacing model is denser in beats than the brief's earlier 10 to 12 minute estimate, so the median clears 15 either way.
- The real weak points were the first-minute bounce (p25) and D1. Both cross their targets with the central constants.
- Under the pessimistic constants, p25 is still 6.2, short of 8. The first minute is where the next gains are.

## Baseline drop-off spikes (before; seed 1, dead air over 45 s, first 30 minutes)

| Minute | Dead air | Hazard | Cause |
| --- | --- | --- | --- |
| 0 | - | 12.6% | first-play bounce |
| 3.1 to 4.1 | 60 s | 2.5% | between gift 2 and the Meadow_03 gate |
| 5.8 to 7.3 | 87 s | 3.0% | nothing between the quests and Meadow_04 |
| 12.1 to 13.3 | 72 s | 2.3% | after the 12-minute pod |
| 17.1 to 20.0 | 175 s | 3.9% | the longest: Meadow_06 to 07 with no gift |
| 21.9 to 24.3 | 144 s | 3.3% | Meadow_07 to 08 |
| 27.4 to 30.0 | 159 s | 3.6% | before the 30-minute gift |

After: the 3 to 4, 6 to 7 and 10 to 13 minute gaps are filled (gifts at 2, 3.5 and 6.5 minutes, the nest timer at 3, the nest hatch at about 13.5, the tomorrow toast at 11.5). The longest gap in the first 10 minutes is now 54 s. Minutes 18 to 19, 23 to 24 and 28 to 29 are still the top spikes (dead air of 2 to 3 minutes). That is gate pacing (economy), which is the next lever.

## What changed
- **Arrival** (`FirstSessionArrival`): for a player who has never tamed, as the cover lifts the camera drops onto them over 1.4 s, with a paint splash at their feet. Input is never held. Reduced motion or skip cinematics gives the splash only.
- **Sparkle first tame:** the reserved first creature always lands Shiny (`FirstSession.firstTameFinish`, Engine.grantTame `firstEver`).
- **Starter nest:** a free Meadow Pod is nested on Quick (10 minutes) at minute 3 of the first session. Once it is collected, a free Overnight pod (Rare or better) goes in, ready tomorrow. That is two pods per account, ever (`StarterNestLogic`, `EconBudget.StarterNest` 0.05 pods/h; the Mastery placeholder goes from 0.25 to 0.2).
- **Tomorrow toasts** at minutes 11.5 and 21.5: the overnight egg's time left, otherwise tomorrow's daily gift and its day number.
- **Gift ladder:** 11 gifts instead of 9 (1, 2, 3.5, 5, 6.5, 8, 12, 15, 20, 25, 30 minutes). The coins are the same 10% of a gate by the same minutes; the reach times are unchanged (Meadow_08 23.7 against 23.6).
- **Bug fix:** the first-session pop-up budget read `stats.sessions`, which never reaches the client, so every session got the quiet budget. A first session is now one that starts under 10 minutes of play.

## Pass 10b: mid-session gaps and the first minute (econ/gaps10)

Model changes (`tests/lib/session_model.luau`): the 2nd and 3rd tame are reward beats (`K.tameGap` 14 s, 8 s with the assist); a `FirstStand` reward beat when the first gift pays for the cheapest stand; minute-0 bounce x0.92 when the third tame lands by 35 s and x0.95 when the first stand is bought by 45 s (judgement, like the arrival and sparkle cuts). `SessionModel.HARSH` (bounce 15%, base 4% to 2.8%) runs with `predict({ k = SessionModel.HARSH })`. No credit is given to passive gift toasts beyond the existing 11-gift ladder.

| | Median min | p25 min | D1 | Worst dead stretch, first 30 min (6 seeds) |
| --- | --- | --- | --- | --- |
| Before (main 1191ea10), normal constants | 28.6 | 9.5 | 32.9% | 175 s (seed 1) |
| After, normal constants | 29.6 | 10.4 | 33.2% | 103 to 159 s |
| Before, harsh constants | 23.8 | 6.2 | 31.7% | |
| After, harsh constants | 24.9 | 7.3 | 32.1% | |

Not met: dead air is not yet 90 s or less. Three goal beats leave 103 to 159 s stretches (worst seed 3). A 75 s drip of tiny gifts did reach 85 s but was rejected as toast spam. Harsh p25 is 7.3, not 8. Storm_20 is at 25.5 h (limit 25 to 30).

What changed:
- **First coin:** gift G1 moves to 30 s and pays 6.5% of Clover Steps (about 41 coins, the first stand at once). The rest of the 11-gift ladder keeps its minutes; coins a session are 15% of a gate (was 10%).
- **Three tame milestones** (`Config.Retention.milestones.tames` 120, 160, 200; `tameRewardAt`, 4% of a gate and 60 XP each, read by `Retention4` and the pacing model): visible goals the player works towards, landing at about minutes 17, 23 and 28. The 10% steps (10, 50, 100, 250 and up) are unchanged.
- **Early tame assist** (`Combat.hp.earlyTames`, `CombatMath.earlyDamage`, used in `CreatureService.damageCreature`): blaster paint counts x2 until the player has tamed 3 creatures. Blaster only, never pets or splash. The first tame, arrival and nest are untouched.
- Tests: the milestone steps and a 3 minute ceiling from minute 15, a harsh-constants row, `earlyDamage`, and the Storm_20 floor is now 25 h.
