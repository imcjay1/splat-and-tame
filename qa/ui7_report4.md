# UI pass 7d: round 4 proof pass against report 3

Tester: independent Studio QA agent, 14 Dec 2026. Build: `main` dec6c648 (Studio v131, Rojo).

**Proof sheets** are in `/mnt/user-data/outputs/s/`. Each row reads 1 BEFORE (red, owner 14 Dec or my round 2 capture), then 2 TARGET (yellow, brand mock), then 3 NOW (green):
- `ui7d_proof_{quests,index,hud,gate,pets,shop,rebirth,skills,welcome}.png`
- `ui7d_proof_overview.png`: a 3 x 3 grid of the best NOW captures, PC (green frame) and iPhone 14 (blue frame).

There is no mock for Quests, Index or Rebirth, so panel 2 says so.

**Captures:** `/mnt/user-data/outputs/s/ui7d_game_*.jpg` (66 files). Names below drop the prefix.

## Verdict

**On-brand in the panels. Not yet premium in the moment-to-moment messaging.**

Both round 3 blockers are fixed:
- The coach bubble is readable (no ink stroke, INKSTROKE audit clean) and sits to the right of the rail.
- The gate prompt is anchored 4 studs above the barrier base. Measured on screen at y 319 to 327 of 655, it is well below the coin plate.

Also fixed and verified:
- Quests, Index, Shop, Skills, Pets (team strip on phone too), Welcome back and Rebirth now look like the mocks on PC and phone.
- One coin plate per panel.
- The objective plate is stable.
- The phone fan, fold and stage pill all work.

What still stops "premium", in order:

1. **Refusal toasts are unreadable.** Dark red on the ink plate (`toast_ink_on_ink_pc`).
2. **The same news is still announced two or three times.** Card, then card, then toast, plus a toast flicker between cards (M4 not fixed).
3. **Toasts are clipped** on PC and phone ("...96K coi", "Puff Bun colle...", "Pen full. Release a crea...").
4. **Phone gate reward tiles truncate** ("Paint...", "New pet...", "Range...").
5. **The Golden Flock banner draws over open panels.**
6. **Hero titles render in mixed case** ("PeTS", "PAInT POWeR").

None of these is a blocker. Items 1 to 3 are what a player reads every minute.

**Score: 52 PASS, 11 FAIL** (63 counted checks: the 55 counted round 3 rows plus 8 new rows). **0 blockers, 5 majors, 19 minors.**

## Setup and method

- **Sync.** Studio holds 414 scripts and 3,487,862 bytes of source, identical to the repo at dec6c648.
- **PC run** (fresh `reset`, `passes none`):
  1. Title, manual first tame, "Your first creature" card, tames on Burrow Green.
  2. Fire Rate bought at the stand with E.
  3. `grant 600`, then walked to gate 2 and pressed E. Quests and Index panels.
  4. Walked to gate 3 and pressed E. Pets slot 0 to 1, Equip.
  5. Skills, then `unlock Meadow_12` (card run).
  6. `forceRare HaloRam` Mythic reveal, then the level 5 card.
  7. Fuse, Map, Daily, `offline 6120`, `unlock Candy_20`, Rebirth.

  Late PC tames used `passes AutoTag,BiggerPen` after the pen filled.
- **iPhone 14 run** (device set in Edit before Play, so the touch-only Players tile builds; fresh `reset`, `passes none`):
  1. Intro tap, tames by holding the fire button.
  2. `grant 600`, gate 2 by hand (E).
  3. Fan, fold and stage pill.
  4. Quests (claim), Index, Shop (Passes and Eggs).
  5. `grant 3000`, walked to gate 3, opened with E. Pets: team strip, Equip.
  6. `unlock Meadow_05` and `unlock Meadow_09` (card run, Map "Show me").
  7. `forceRare HaloRam`, held fire to reach level 5, then level 6.
  8. Skills (buy), `offline 6120` (Welcome back), `unlock Candy_20`, Goals, Settings.
- **iPad 10th gen:** a fresh session for the keep-out and HUD recheck.
- **Monitors.** The client harness from round 3: a 0.2 s log, the objective-plate x sampler, the text audit (dots, scaled, clip, off-screen, ink stroke), and HUD rects for coverage.
- **End state.** Play stopped and the simulator stopped (Studio back to 1199 x 655 in Edit). Nothing saved or published.

### Limits of this harness (read before the gate results)

- **`screen_capture` never draws BillboardGuis.** Probe billboards in red, blue and green, adorned to an attachment, the head and a part, all failed to show. So the "Open gate" card cannot appear in any capture.
  - This also means my round 3 B2 evidence ("prompt behind the coin plate") cannot have shown the prompt; that reading was wrong. The fix is verified numerically instead: the anchor is `Barrier_X.PromptAnchor` at the barrier base + 4 studs, and its screen position was y 319 to 327 on a 655 pt viewport.
- **Synthetic taps do not reach BillboardGui buttons.** Gates were opened at the gate with the prompt's key E, on PC and phone. On phone the E press hides the touch controls until the next tap, which is a harness artefact.
- **Phone input does not reach the last ~47 pt on the right** (the device safe-inset offset). The Rebirth tile in the "more" fan (GUI x 719) could not be tapped, so phone Rebirth was not captured. The other four fan tiles opened.
- **Level 5 on phone used DevHooks** (`forceRare` + stage unlocks + grants). Real tames and real gates were used up to gate 3.

## PASS / FAIL

Rows 1 to 57 are report 3's rows. Rows 58 to 65 are new.

| # | Check | r3 | r4 | Evidence / note |
|---|---|---|---|---|
| 1 | Cursor free, blaster off over centre cards | PASS | PASS | No crosshair in any card capture; log `mouse=true` on cards (PC) |
| 2 | Gate is one card with beats, pips | PASS | PASS | `gate2_1_stage_pc`, `gate3_1_stage_pc`, `phone_gate3_stage` |
| 3 | Unlock beats: 3D icon, one line, feature colour | PASS | PASS | Paint pink, Away teal, Pets pink, Range orange (PC and phone) |
| 4 | No duplicate onboarding card for a gate-beat feature | PASS | **FAIL** | PC after gate 2: separate "Earn while you are away" card after the Away beat (`gate2_dup_away_card_pc`), then "Quests unlocked". Phone showed no duplicate card |
| 5 | Gate 3 title in full, reward row filled | PASS | PASS | "MUSHROOM HOLLOW", 3 tiles |
| 6 | "Open gate" works by hand | PASS | PASS | E at the gate: gates 2 and 3 on PC and on phone |
| 7 | "Open gate" card readable on screen (B2) | FAIL | PASS (numeric) | Anchor 4 studs above barrier base, screen y 319 to 327 / 655. Cannot be captured (see limits) |
| 8 | Coin count past 10K | PASS | PASS | 213K, 1.3M, 3.1M fit the plate |
| 9 | No "..." in panel titles, tabs, buttons (PC) | PASS | PASS | Audits on Quests, Index, Shop, Skills, Settings, Rebirth |
| 10 | No "..." or clipped words on HUD, cards, phone (M1) | FAIL | **FAIL** | Fixed: stage pill, tracker rows, phone "Paint damage". New and remaining below this table |
| 11 | Gate beat eyebrow readable (M2) | FAIL | PASS | Eyebrow, mega title and description in their own rows (`gate2_2_paint_beat_pc`) |
| 12 | Locked: grey, corner padlock | PASS | PASS | HUD tiles, Rush card, locked pods |
| 13 | Objective plate in screen, PC | PASS | PASS | x = 6 pt on 1126 samples (one 36 pt sample mid-animation) |
| 14 | Objective plate in screen, tablet | PASS | PASS | Face at about 6 pt (`tablet_hud`) |
| 15 | Tablet: utility row clear of jump and fire | PASS | PASS | Fire x 862 to 988 / y 436 to 562; jump x 1009 to 1129 / y 551 to 671; utility row y 81 to 181 |
| 16 | Only the coin plate with a panel open (PC) | PASS | PASS | All panels |
| 17 | Goals inside the shared panel | PASS | PASS | `goals_pc`, `goals_phone` |
| 18 | Coin plate once in Shop (M7) | FAIL | PASS | Header plate only, PC and phone (`shop_passes_pc`, `shop_passes_phone`) |
| 19 | Nothing drawn over an open panel | PASS | **FAIL** | The Golden Flock banner "The Golden Flock is here. Tag them fast." draws over Settings (`settings_flock_banner_over_panel_pc`). Banners DisplayOrder 26 > Panels 20 |
| 20 | No toast over a centre moment | PASS | PASS | Note: "Upgrade unlocked" flickers for 0.2 to 0.4 s *between* cards |
| 21 | One announcement per unlock (M4) | FAIL | **FAIL** | See M2 below. Phone: "Pen Space unlocked" after the card run (`phone_showme_map_pointer_over_shop`), "Rebirth unlocked" after its card (`phone_dup_toast_rebirth_unlocked`) |
| 22 | Coach and pointer hidden in centre moments (M3) | FAIL | PASS | Gate 2, gate 3, level-up: pointer and coach hidden |
| 23 | Coach and pointer clear of HUD buttons (B1) | FAIL | **FAIL** | Bubble fixed. The orange pointer diamond still sits on tiles: it fully covers the phone Shop tile after "Show me" on Map (`phone_showme_map_pointer_over_shop`), and the Pets/Index corner on PC |
| 24 | Coach text legible (B1) | FAIL | PASS | No stroke; INKSTROKE audit clean |
| 25 | Quests: Claim clear of chip | PASS | PASS | `quests_today_pc`, `quests_claim_phone` |
| 26 | Quests: claimed count updates | PASS | PASS | PC 0/9 to 2/9; phone 0/9 to 1/9 |
| 27 | Locked Quests tabs | PASS | PASS | `quests_rush_locked_pc` "Reach Sunflower Rows to unlock" |
| 28 | Index grid above the fold | PASS | PASS | `index_pc`, `index_phone` |
| 29 | Index silhouettes (m7) | PASS | PASS | Solid black now (22 on Puffmeadow); grid aligned under the tabs |
| 30 | Index ViewportFrame path | n/e | n/e | Still 0 ViewportFrames. Not counted |
| 31 | Index island tab icons | PASS | PASS | |
| 32 | Pets slot flow after gate 3 | PASS | PASS | petSlots 0 to 1 on PC and phone; "1 of 1 out, +4% coins" |
| 33 | Equip with no free slot (m5) | PASS | PASS | "Your pet slot is in use. Unequip your pet first" above a locked Equip; row not covered (`pets_noslot_reason_pc`) |
| 34 | Eggs shelf | PASS | PASS | |
| 35 | Fuse above the fold | PASS | PASS | `pets_fuse_pc` |
| 36 | Rebirth reads as a panel (m8) | PASS | PASS | Big perk icons, "Level 0/20", bar "3.1M / 10B", "Need 10B more", captioned keep/reset, x2 preview (`rebirth_pc`) |
| 37 | Welcome back PC | PASS | PASS | `welcome_back_pc` |
| 38 | Welcome back phone (m6) | PASS | PASS | Collect whole (`welcome_back_phone`) |
| 39 | No stray scroll tracks (m3) | FAIL | PASS | Skills scroll bar 0; no Shop well track |
| 40 | Level-up card violet, skill-point token | PASS | PASS | `levelup5_pc`, `levelup5_phone`. Phone icons popped in late on first show (minor) |
| 41 | Skills PC | PASS | PASS | `skills_bought_pc` |
| 42 | Skills phone: full stat names (skills3) | PASS | PASS | "Paint damage +4% to +8%" (`skills_bought_phone`) |
| 43 | Colour roles | PASS | PASS | Map Home blue / Continue green; Settings blue, Invite green |
| 44 | Daily: button updates at once | PASS | PASS | `daily_claimed_pc` |
| 45 | Goals icons and copy | PASS | PASS | |
| 46 | Distinct egg art, one card per pod (m4) | FAIL | PASS | Prism, Meadow, plus locked Candy, Crystal and Storm pods, each with its own art (`shop_eggs_pc`) |
| 47 | Players tile on touch | PASS | PASS | `phone_fan_open` |
| 48 | Badge counts (m9) | PASS | PASS | "more" now shows a count (1); Pets 6/7, Skills 5/4 |
| 49 | Phone HUD coverage and centre box | PASS | PASS | 10.5%, centre 0.06% at spawn. Mid-game 17.4% / 3.5% (see table) |
| 50 | Phone "more" fan closes with X (M5) | FAIL | PASS | X is red; stays open 3 s untouched; closes within 0.7 s of a tap (`phone_fan_open`) |
| 51 | Phone objective fold (M6) | FAIL | PASS | Right edge 291.9 vs coins 296.2: 4 pt clear (`phone_objective_unfolded`) |
| 52 | Phone stage pill tap | PASS | PASS | "Next gate: 1.9K" chip (`phone_stagepill`) |
| 53 | Phone stage name in full | FAIL | n/e | Only "Clover Steps" and "Burrow Green" were on the pill (both full). "Mushroom Hollow" not seen on the pill. Not counted |
| 54 | Icons >= 20 pt, padlocks 24 to 28 (m2) | FAIL | **FAIL** | Phone HUD padlocks measure 20 and 24 pt; Rebirth keep/reset icons 16 to 18 pt |
| 55 | No flat glyph | PASS | PASS | Visual |
| 56 | No game errors in the console | PASS | PASS | 0 game script errors (table at the end) |
| 57 | Stray Pen/Flock chips gone | PASS | PASS | |
| 58 | NEW: toast text readable in every tone | | **FAIL** | "bad" tone renders near-black red on the ink plate (`toast_ink_on_ink_pc`). M1 |
| 59 | NEW: toasts fit their plate | | **FAIL** | PC "Index milestone: 3 species found. Reward: 96K coi" (`toast_clipped_after_reveal_pc`); phone "Puff Bun colle..." under the x3 chip and over the objective (`phone_toast_clipped_over_objective`); phone "Pen full. Release a crea..." under the coin plate (`phone_toast_penfull_clipped`) |
| 60 | NEW: objective matches state | | **FAIL** | "Equip your first pet" stayed up with a pet equipped (`hud_stale_objective_pc`) |
| 61 | NEW: hero titles in upper case (book) | | **FAIL** | Luckiest Guy lowercase glyphs: "PeTS", "PAInT POWeR", "AWAY eARnings", "RAnge STAnD" |
| 62 | NEW: coin spend float correct | | **FAIL** | "--50" floated over the HUD on phone while coins were rolling up (`phone_toast_penfull_clipped`) |
| 63 | NEW: phone Pets team strip (kit3) | | PASS | "Team 1 of 1 out" with slot (`pets_equipped_phone`) |
| 64 | NEW: locked next-island pods (shop4) | | PASS | Candy, Crystal and Storm "Opens at ..." with Locked buttons |
| 65 | NEW: Rebirth gain preview (shop4) | | PASS | "Income now x1 to After rebirth x2" |

Counted: rows 1 to 65, minus rows 30 and 53. That is 63 rows: **52 PASS, 11 FAIL** (rows 4, 10, 19, 21, 23, 54, 58, 59, 60, 61, 62).

### Row 10 detail: what is still cut

| Where | Shows | Evidence |
|---|---|---|
| Phone gate reward tiles | "Paint...", "New pet...", "Range..." | `phone_gate2_stage`, `phone_gate3_stage` |
| Phone Pets team slot (36 pt) | "Pu...", with the Lv chip and the tick over the pet | `pets_equipped_phone` (audit TEXT-DOTS `Team...Slot1...Name` 23 x 17) |
| PC Pets team slot | "Puff..." | `pets_equipped_pc` |
| Phone Skills capstone | "Stag..." | `skills_phone` |
| Toasts | Row 59 | |

## Phone HUD coverage (iPhone 14 landscape, same method as rounds 2 and 3)

| Measure | r2 | r3 | r4 spawn | r4 spawn + tip pill | r4 mid-game (after gate 3) |
|---|---|---|---|---|---|
| Union, share of 749 x 388 viewport | 22.7% | 10.4% | **10.5%** | 13.9% | 17.4% |
| Share of 844 x 390 device | 20.0% | 9.1% | 9.2% | 12.3% | 15.4% |
| Below the 58 pt top bar | 26.7% | 12.2% | 12.3% | 16.4% | 20.5% |
| With the top-bar row | 37.7% | 25.3% | 25.4% | 28.9% | 32.4% |
| Centre box (x 25 to 75%, y 30 to 80%) | 13.6% | 0.06% | **0.06%** | 0.38% | 3.47% |

The mid-game figure includes three things that come and go:
- the objective tip pill at the bottom centre;
- the onboarding edge-arrow disc;
- the Golden Flock pill under the stage strip.

The centre is still mostly clear. Overlays: `ui7d_proof_hud.png`. Rect files: `/tmp/qa7b/phone_rects_d_*.txt`.

## Bugs, ranked

### Blockers

None.

### Major

- **M1. Refusal toasts are unreadable** (new, regression from the contrast helper).
  - `src/Client/UI/Toasts.luau` about line 153 to 156 calls `TierStyle.ensureContrast(tone[1], Theme7.colours.plate, 4.5)`.
  - `ensureContrast` (`TierStyle.luau:139`) only darkens the colour toward black. On the dark plate that lowers contrast, so "bad" 0xE0485A (about 3.9:1) is pushed to near-black.
  - Every "Not unlocked yet" style refusal is dark red on ink. Good and warn tones already pass and are unchanged.
  - Fix: lighten toward white on dark plates, or use the tone as an icon/edge colour and keep the text white.
  - Evidence: `toast_ink_on_ink_pc`.
- **M2. Unlocks are still announced more than once** (report 3 M4, not fixed).
  - **PC, after gate 2:** the beats, then an "Earn while you are away" card, then a "Quests unlocked" card. Then the toast "Your pen earns for 2h while away", which also appears on phone.
  - **Card run** (`unlock Meadow_12` PC; `Meadow_05`/`Meadow_09` and `Candy_20` phone): every card is followed by a toast with the same news ("Pen Space unlocked", "Rebirth unlocked", Daily/Map/Fuse, Make Gold). An "Upgrade unlocked" toast flickers for 0.2 to 0.4 s between cards.
  - Owners: `src/Client/Onboarding/UnlockCards.luau` (skip a card whose feature the gate beat covered: `StageBanner.covered`), `Notify.luau` / `Locks.luau` (suppress the toast when a card showed).
- **M3. Toasts clip on both sizes.** PC "...Reward: 96K coi". Phone "Puff Bun colle..." (also slides under the x3 chip and over the folded objective). Phone "Pen full. Release a crea..." under the coin plate.
  - The phone toast column is 187 pt wide between the tiles and the coins.
  - Owners: `Toasts.luau` / `ToastQueue.luau`: wrap to two lines or shorten the copy (`Copy.luau` PenFull, Index milestone).
- **M4. The Golden Flock banner draws over open panels**, and it has no icon. `SplatBanner` is DisplayOrder 26 and Panels is 20. Hide or queue banners while a panel is open. Owner: `src/Client/UI/Banners.luau`. Evidence: `settings_flock_banner_over_panel_pc`.
- **M5. Phone gate reward tiles truncate** ("Paint...", "New pet...", "Range..."). Allow two lines or a smaller fit on compact. Owner: `src/Client/UI/StageBanner.luau` (stage beat tiles). Evidence: `phone_gate2_stage`, `phone_gate3_stage`.

### Minor

- **m1.** Hero and mega titles render mixed case ("PeTS", "PAInT POWeR"): Luckiest Guy has lowercase glyphs and the strings are not upper-cased. Upper-case hero text in `StageBanner.luau` / `GateMoment.luau` (and the Ui "hero" type).
- **m2.** Stale objective "Equip your first pet" after equipping. Owner: objective source (`Hud.luau` goal / onboarding step).
- **m3.** The coin spend float shows "--50".
  - `Hud.luau:1649` floats `"-" .. Format.coins(from - target)`, where `from` is the rolling display value. When a spend lands while a gain is still rolling, the result is negative, which produces the double minus, and the amount is wrong.
  - Fix: float the spend amount itself.
- **m4.** Pets team slot is too small for its label on phone (36 pt: "Pu...", chip and tick over the pet) and on PC ("Puff..."). Owner: `PetsUi` team strip.
- **m5.** The onboarding pointer diamond sits on HUD tiles:
  - it fully covers the phone Shop tile after "Show me" on Map;
  - it overlaps the Pets/Index corner on PC;
  - the edge-arrow disc (`SplatOnboardingEdge`, DisplayOrder 18) stays visible under the panel scrim.

  Owner: `Onboarding/HudPointer.luau`.
- **m6.** The coach bubble's icon overlaps the word "Tap". Owner: `Coach.luau`.
- **m7.** Non-spending panels keep the HUD coin plate (Quests, Index, Pets, Settings, Map). PC Skills shows both the coin and points plates, while phone Skills shows only points. Pick one rule.
- **m8.** Locked Goals "Claim" and Fuse buttons do not say what unlocks them.
- **m9.** Rebirth keep/reset icons are 16 to 18 pt; phone HUD padlocks are 20 pt on some tiles (book: 24 to 28).
- **m10.** A "Pods unlocked" card appears at stage 5, but Shop > Eggs sells pods from stage 2 (`Unlock_EggShop = Stage:Meadow_05`).
- **m11.** Card button order differs: gate beats put Show me left and Got it right; unlock cards put Got it left and Show me right.
- **m12.** Map: the second row of stages snakes right to left (PC). On phone the stage grid starts below the fold.
- **m13.** The coin plate at small values ("0", "70", "92") is a wide plate with an empty middle.
- **m14.** Phone Settings: the "Invite friends" button label is about 10 pt.
- **m15.** Level-up card icons (header and skill point) were blank for the first frames on phone (first asset load).
- **m16.** Phone Welcome back has about 80 pt of empty card under Collect.
- **m17.** Tablet shows the objective twice: the top-left plate and the bottom tip pill have the same text. The mock uses different texts.
- **m18.** The prompt card is 270 pt wide; on phone it can overlap the fire button depending on camera (computed x 519 to 789 vs fire 565 to 644). Not observable in captures.
- **m19.** Goals milestone rewards read "4.8B coins" at a 1.3M balance after `unlock Candy_20`. This is probably a DevHooks artefact (rewards scale to highest stage). Flag only if real players can reach that state.

## Console

| Session | Errors | Warnings | Game script errors |
|---|---|---|---|
| PC, client | 6 (3 TexturePack "Referenced Asset 8", 3 TexturePack HTTP 429) | 2 (asset 84948078457933 "being generated", 203785492 type mismatch) | 0 |
| PC, server | 8 (2 DataStore StudioAccess, 6 TexturePack) | 9 (in-memory store notices, 1 "inside locked Meadow_02 pushed back" from my teleport, the two asset warnings, the leaderboard offline notice) | 0 |
| Phone session log | 18 TexturePack upload failures, 2 DataStore StudioAccess, 1 from my own harness command (`SplatCoinsTop` lookup) | 3 x 203785492 asset type mismatch | 0 |

All errors are environment errors: Studio API access, TexturePack upload, and asset ids that are not uploaded yet.
