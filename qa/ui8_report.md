# UI pass 8: final pass against polish 8, report 4 and the owner's complaints

Tester: independent Studio QA agent, 14 Dec 2026. Build: `main` 143aefec (Studio v133).

**Proof sheets** are in `/mnt/user-data/outputs/s/`. Each row reads 1 BEFORE (owner 14 Dec or my oldest capture), then 2 TARGET (mock, where one exists), then 3 NOW:
- `ui8_proof_{pets,rebirth,map,quests,index,hud,gate,levelup,daily,settings}.png`
- `ui8_proof_overview.png`

**Captures:** `ui8_game_*.jpg` (21).

The session was cut to about 60 minutes so the hole agent can have Studio. What that left out is marked **n/e** (not exercised) and is not counted.

## Verdict

**The best it has looked: every rebuilt screen now reads as a designed game screen, and Rebirth and Map match their ui8 mocks closely. It is not premium yet, because the owner's own rule still fails on almost every panel: things touch.**

| Where | Elements that touch |
|---|---|
| Quests | Cards about 1 pt apart |
| Index | Tiles about 2 pt apart; the header card sits on the grid |
| Pets | Sort and Show 2 pt from the grid well; cards 6 pt apart |
| Daily | Claim button touches the streak card |
| Rebirth | The rows 3 to 5 pt apart |
| Goals | Cards and tabs |
| Map | Home 6 pt from Close |
| Phone welcome card | "Let's go" runs into the card edge |

Two more things a player hits:
- **Pets on PC still scrolls** (the grid is 216 pt over its window, and Get more pets sits below the fold), and it truncates "Puff... Lev..." and the fuse line.
- **The phone HUD covers more than in round 4:** 16.7% at spawn against 13.9%, and the centre box is 4.6% covered against 0.38%.

**Score: 22 PASS, 7 FAIL** (29 counted checks). **No blockers.**

## Sync and setup

- **Sync.** Studio Shared/Server/Client: 434 scripts, 3,698,864 bytes, identical to the repo at 143aefec.
- **PC run:** fresh `reset`, `passes none`; 1199 x 655 viewport, UIScale 0.829 on the HUD.
  1. Title, walk and sprint timing, auto-run.
  2. First tame by hand, "Your first creature" card.
  3. Gate 2 opened with E at the gate.
  4. `passes AutoTag,BiggerPen`, `grant`, `unlock Meadow_05` (card run).
  5. Pets, Quests, Index, Map, Daily (claimed), Settings (Always sprint on).
  6. `forceRare HaloRam` tame, then the level 5 card.
  7. `unlock Candy_20`: Rebirth "Show me", then Rebirth and Goals.
- **iPhone 14 run:** device set in Edit, fresh `reset`.
  1. Welcome card, spawn HUD, touch tiles, coverage.
  2. `unlock Meadow_05` card run, Pets.

  It stopped there for time.
- **"Touch" checker:** added to my harness. It looks at every visible element with a 3 pt-type Border UIStroke, takes its footprint as outline plus block edge (the Shadow sibling), and reports pairs 0.5 to 7.5 design pt apart (screen pt / UIScale), plus overlaps that are not nested. Visual checks back it up.
- **End state:** Play stopped, simulator stopped (1199 x 655). Nothing saved or published.

## Results

### A. Report 4 FAILs retested

| r4 row | Check | Now | Evidence |
|---|---|---|---|
| 4 | No duplicate card after a gate beat | PASS | Gate 2: no card or toast after the moment (log 264 to 314 s) |
| 10 | No "..." or clipped text | FAIL | Pets detail "Puff..." and "Lev..." (TEXT-DOTS); fuse line "Use other Common copies (3 for" cut at the card edge; HUD tracker "378 / 4.2K" (TEXT-DOTS) |
| 21 | One announcement per unlock | FAIL | Daily, Pods, Map and Rebirth cards are no longer followed by toasts (fixed). But "New pet slot unlocked" toasted three times, between each card (log 341.5, 351.0, 360.8 s) |
| 61 | Hero titles upper case | PASS | "CLOVER STEPS", "ALSO UNLOCKED", "LEVEL UP" |
| 19, 23, 54, 58, 59, 60, 62 | Flock banner over panels, pointer on tiles, icon sizes, bad-tone toast, long toasts, stale objective, "--50" | n/e | Not triggered in this short run |

Report 4 PASS rows were rechecked only where those screens were opened. All of these still held:
- gate beats and colours;
- the prompt opens by hand;
- coins past 10K;
- objective plate on screen;
- one coin plate per screen;
- Goals in the shared panel;
- Quests and Index layout;
- Settings and Map colour roles;
- the level-up card.

### B. Polish 8 top 15 against their acceptance lines

| # | Item | Result | Evidence |
|---|---|---|---|
| 1 | Rail in full colour | PASS | Quests orange, Pets pink, Index blue, Map green, Shop gold once unlocked (`hud_after_gate2_rail_colour_pc`, `hud_tracker_toast_pc`) |
| 2 | Toast text from the plate fill; one style; Flock waits for panels | PASS (part) | Toasts are white on the ink plate and readable. Bad tone and the Flock banner were not triggered |
| 3 | Floating coin plate and pointer hidden under panels and moments | PASS | No floating plate under Quests, Index, Map, Daily, Settings or Goals; Pets and Rebirth dock coins in the header; moments keep only coins |
| 4 | Quest tracker as an ink plate | PASS | White unstroked text, compact bars. Defects: value truncated; the third row uses a smaller font |
| 5 | Left-column gaps outline to outline | PASS | HUD checker: 0 pairs under 7.5 design pt. Rail gap is 8.4 design pt, which meets "nothing touches" but not A1's 12 pt for PC siblings |
| 6 | `progress` and `waiting` buttons | PASS | Rebirth "38.3K / 10B COINS", Goals "3/5" fill, Daily "NEXT GIFT IN" with a clock |
| 7 | Quest card anatomy | PASS | Icon tile, title, bar, reward chip. "Reward inside Claim" not seen (nothing was claimable) |
| 8 | Staged level-up | PASS | `levelup5_pc` |
| 9 | Settings switches and tile grid | PASS | `settings_pc` |
| 10 | Gate scrim, rays, sub-line | PASS | Blur, dark scrim and rays are visible in the capture (`gate2_stage_scrim_pc`) |
| 11 | Daily: today, day 7 prize, claimed not gold | PASS | `daily_pc`, `daily_claimed_pc` (the TODAY tag covers "Day 1") |
| 12 | Index: no padlocks, rarity bands, header | FAIL | Header and "?" tags are done; no rarity bands visible on tiles |
| 13 | Map path, nodes, detail card | PASS | Close to `ui8_mock_map`; "You are here" appears twice |
| 14 | Rebirth hero and perk grid | PASS | Close to `ui8_mock_rebirth` |
| 15 | Hover shine, press depth, idle shine | n/e | Motion cannot be judged from stills |

### C. Owner complaints

| Check | Result | Evidence |
|---|---|---|
| No two UI elements touch | FAIL | See Verdict. Checker output for Pets: 31 pairs, including GAP-Y 2.0 for Sort and Show vs the grid well, and GAP-X 5.0 for the grid well vs the detail card. Quests: cards overlap by 1 pt, tabs 2 pt apart |
| Pets on one page, no tabs | PASS | Team, grid, detail, Equip, Level up, Release, Upgrade (Stars/Shiny/Gold), fuse toggle, Get more pets (`pets_onepage_pc`) |
| Pets on PC without scrolling | FAIL | Grid window 389 x 269 with canvas 485 tall (216 over); Get more pets off-screen (OFF in audit) |
| Phone Level up "coin + 4.6K" reads clearly | n/e | No pet was reached on phone in time (`pets_phone_empty`). On PC "Level up [coin] 40" reads clearly |
| HUD rail in full colour after unlocks | PASS | Row B1 |

### D. Movement

| Check | Result | Evidence |
|---|---|---|
| Spawn to Meadow_01 rim (zone edge), PC | PASS | Walk **14.2 s** at WalkSpeed 20; sprint (Shift held) **9.4 s** at 30. Path-followed from Plot1 spawn (-96, 3, -76) to the Meadow_01 StageZone. Config claims 13.1 s and 8.7 s on a straighter line |
| Same on phone | n/e | Speeds are server-set and the same; not timed separately |
| Touch tiles clear of jump and fire | PASS | AUTO 616-671 / SPRINT 686-741 x, y 131-186 (screen). Fire circle at about y 221-295; jump at y 298-368. At least 33 pt clear |
| Auto-run stops at walls | PASS | R: ran at 20 studs/s into the Meadow_02 barrier, then MoveDirection 0 about 1.0 s after it stopped moving. It also stopped at the Meadow_01 edge wall |
| Auto-run steers | n/e | Keys move the character freely; a clean mid-run steer was not isolated |
| Rejoin keeps Always sprint, no auto-start | n/e | Studio uses the in-memory store, so a new Play session is a new profile. In session: the Always sprint switch set WalkSpeed to 30 at once. Code: `SettingSync.restore` always returns `autoRun = false` |

### E and F. Gate scrim, and the playthrough

| Check | Result | Evidence |
|---|---|---|
| Gate scrim visible in captures | PASS | `gate2_stage_scrim_pc` |
| PC fresh profile to level 5 | PASS | Real first tame and gate 2 by hand; stage unlocks and the Halo Ram via DevHooks |
| Phone fresh profile to level 5 | FAIL | Not reached. Held fire for 6 s at spawn with no tame, then stopped for time |
| Phone HUD coverage and centre box | FAIL | Up from 13.9% to 16.7%, centre 0.38% to 4.6% (table below) |

Counted: 22 PASS, 7 FAIL.

## Phone HUD coverage (iPhone 14, same method)

| Measure | r2 | r3 | r4 spawn + tip | r8 spawn (tip, AUTO, SPRINT) |
|---|---|---|---|---|
| Union of the 749 x 388 viewport | 22.7% | 10.4% | 13.9% | **16.7%** |
| Device 844 x 390 | 20.0% | 9.1% | 12.3% | 14.8% |
| With the top bar | 37.7% | 25.3% | 28.9% | 31.7% |
| Centre box | 13.6% | 0.06% | 0.38% | **4.56%** |

The rise comes from two things:
- the AUTO and SPRINT tiles (2 x 55 pt);
- the tip pill moving up into the centre box (it now sits at y 296 to 340, where it was at 309 to 353).

## Bugs, ranked

### Major

1. **Elements touch across the panels** (owner's rule, A1). Fix the gaps in the panel content builders: Quests card list padding, Index grid padding, Pets body layout, Daily button margin, Rebirth left column, Goals list, Map header buttons, and the phone onboarding card button width.
2. **Pets PC scrolls and truncates.** The grid needs a row height that fits 2 full rows plus Get more pets, or smaller cards. The detail name needs wrap or fit. The fuse label overflows its card. Owner: `src/Client/UI/PetsUi/*`.
3. **Phone HUD coverage regressed** (16.7%, centre 4.6%). Fold the AUTO/SPRINT tiles into one, or move the tip pill back below y 310. Owner: `Movement/MovementLayout.luau`, `Hud.luau` tip.
4. **"New pet slot unlocked" repeats** between every card of a run (3 times). Owner: `Notify` / `UnlockCards` queue.

### Minor

- Tracker value "378 / 4.2K" is truncated, and row 3 is in a smaller font.
- Index has no rarity bands (top-15 item 12).
- Daily: the TODAY tag covers "Day 1".
- Map: "You are here" appears twice; the progress chip is misaligned.
- Phone Pets empty state prints the same line twice.
- The 0-coin plate is still a wide empty bar (A9).
- The objective is shown twice, as the top plate and the bottom tip, on PC, phone and tablet.
- The "GATE OPEN" pill nearly touches the title.
- The gate summary beat leaves half the card empty.
- Settings: Invite friends label is about 10 pt, and two rows share the lightning icon.
- The stage-strip island tile touches Continue.

## Console (PC session)

| Type | Count |
|---|---|
| TexturePack upload failures | 17 |
| DataStore Studio access | 2 |
| Asset type mismatch warnings (203785492) | 3 |
| Game script errors | **0** |

The phone session showed the same environment errors only.
