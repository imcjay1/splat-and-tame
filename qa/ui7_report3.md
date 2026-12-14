# UI pass 7c: round 3 retest against report 2

Tester: independent Studio QA agent, 14 Dec 2026. Build: `main` 8f36eb41 (Studio v129, Rojo).
Proof sheets: `/mnt/user-data/outputs/s/ui7c_proof_{quests,index,hud,gate,pets,rebirth,shop,welcome}.png` (BEFORE = my round 2 capture, red; NOW, green).
Captures: `/mnt/user-data/outputs/s/ui7c_game_*.jpg` (48 files). Names below drop the `ui7c_game_` prefix.

## Verdict

**Much closer, still not premium.** The round 2 blockers are fixed:
- Goals now sits in the shared panel.
- The tablet jump keep-out works.
- The objective plate stays on screen, including after a Mythic reveal.
- The pet slot now arrives when gate 3 opens.

The gate beats, Rebirth, the Eggs shelf, Index silhouettes and the compact phone HUD (22.7% coverage down to 10.4%, centre box clear) are real improvements.

What still reads as unfinished is text and onboarding polish:
- The coach pointer bubble prints ink text with a thick ink stroke, so it is an unreadable blob, and it sits on the Index button.
- The "Open gate" prompt card floats at the top edge under the coin plate.
- Titles are still cut ("AWAY EARNIN...", "Mushro...").
- The same unlock is announced twice, as a card and then as a toast.

**Score: 42 PASS, 14 FAIL** (56 counted checks). **2 blockers, 7 majors, 9 minors.**

## Setup and method

- **Sync.** Studio holds 414 scripts with 3,459,895 bytes of source, identical to the repo at 8f36eb41.
- **Profile.** DevHooks `reset`, then `passes none`.
- **Real play.**
  - Title, spawn, then a manual first tame.
  - More tames on Burrow Green: manual clicks, then `passes AutoTag`.
  - Fire Rate bought at the stand with E.
- **Gates.** Gate 2 and gate 3 were opened **by hand**: I walked up to the barrier and pressed E. There were no remote calls this time.
- **Later content.**
  - A Mythic reveal (`forceRare HaloRam`) and two level-ups. Level 5 came from entering stages.
  - `unlock Meadow_12` (cards, Map, Fuse, Daily), `offline 6120` and `offline 3000`, then `unlock Candy_20` (Rebirth).
- **Monitor.** The same client monitor as round 2. It samples every 0.2 s:
  - the cursor and the crosshair;
  - the centre gui and the onboarding card text;
  - toasts and panels.

  The objective plate's left edge was sampled every 0.5 s.
- **Sizes.** All three sizes were driven with `StudioDeviceSimulatorService` from the PlayClient.
  - PC: 1482 x 655 pt.
  - iPhone 14 landscape: game viewport 749 x 388.
  - iPad 10th gen: 1179 x 819.
  - I also ran a second Play session that **started** on iPhone 14, so the touch-only Players tile is built.
- **End state.** Play stopped and the simulator reset (Studio is at 1199 x 655 in Edit). Nothing was saved or published.

## Why "Open gate" did not appear in round 2

It works. Walking up and pressing E opened both gates (`gate2_1_stage_pc`, `gate3_1_stage_pointer_left_pc`).

My round 2 note was a harness artefact. The prompt only shows while the barrier part is on screen: `PromptShown` fired the moment I turned the camera to face the gate, and `PromptHidden` fired when I turned it away, at the same 15.4 stud distance. My round 2 teleports left the camera facing away.

The real defect is where the card is drawn:
- `PromptUi` adorns the BillboardGui to the barrier's centre plus 2.5 studs. That is 17.5 to 22.5 studs up, on a 20-stud-tall barrier.
- Standing at the gate, the card lands at the very top of the screen, and the HUD coin plate covers most of it. Billboards render under ScreenGuis.
- Evidence: `gate_prompt_hidden_top_pc`, `gate_prompt_behind_coinplate_pc` (only "...en" and the dark plate edge are visible above the coins).
- See B2.

## PASS / FAIL

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Cursor free, blaster off, over every centre card | PASS | Monitor `mouse=true`, crosshair hidden for both gates, all cards, level-up and Welcome back |
| 2 | Gate is one card with beats, pips, nothing stacked | PASS | `gate2_1_stage_pc`, `gate2_4_summary_pc`, `gate3_1_stage_pointer_left_pc` |
| 3 | Unlock beats: 3D icon, one line, feature colour | PASS | `gate2_2_paint_beat_pc` (pink), `gate2_3_away_truncated_pc` (teal), `gate3_3_range_beat_pc` (orange) |
| 4 | No duplicate onboarding card for a gate-beat feature | PASS | After gate 3 no "Pets unlocked" card (log 723 to 741 s) |
| 5 | Gate 3 title in full, reward row filled | PASS | `gate3_1_stage_pointer_left_pc` |
| 6 | "Open gate" prompt works by hand | PASS | E opened gate 2 and gate 3 |
| 7 | "Open gate" prompt card readable on screen | FAIL | `gate_prompt_behind_coinplate_pc` (B2) |
| 8 | Coin count past 10K | PASS | 31.6K, 452K, 1.9M, 2.7M. Steady state: text right edge 760 vs chip 771 |
| 9 | No "..." or clipped words in panel titles, tabs, buttons (PC) | PASS | Audits on Quests, Index, Goals, Shop, Settings, Rebirth |
| 10 | No "..." or clipped words on HUD, cards, phone | FAIL | "AWAY EARNIN...", "Mushro...", tracker "Tame 5 creatures on", phone "Paint" for "Paint damage" (M1) |
| 11 | Gate beat eyebrow readable | FAIL | "UNLOCKED" half covered by the title on every beat (m1) |
| 12 | Locked: grey, corner padlock, never on a label | PASS | `spawn_hud_pc`, `quests_rush_locked_pc`, `pets_after_gate3_pc` |
| 13 | Objective plate inside the screen, PC (N3) | PASS | Left edge 6 pt on 900+ samples, including after the Halo Ram reveal (`hud_after_reveal_31k_pc`) |
| 14 | Objective plate inside the screen, tablet (N3) | PASS | Left edge 7 pt |
| 15 | Tablet: utility row clear of jump and fire (N2) | PASS | Utility y 139 to 239; jump 609 to 729; fire 436 to 562 (`hud_tablet`) |
| 16 | Only the coin plate with a panel open (PC) | PASS | All panels, Goals included |
| 17 | Goals inside the shared panel (N1) | PASS | `goals_in_panel_pc`; SplatUI.Root shows nothing while it is open |
| 18 | Coin plate shown once in Shop (N16) | FAIL | PC shows the dimmed HUD plate plus the header plate (`shop_passes_pc`). Phone shows one |
| 19 | No toast over an open panel (N8) | PASS | The 0-slot Equip reason is now an in-panel notice (`pets_noslot_notice_pc`) |
| 20 | No toast over a centre moment | PASS | None in any card capture |
| 21 | One announcement per unlock (N18, N5) | FAIL | Card then toast for Map, Fusion/"Fuse", Make Gold, Rebirth; 3 generic "New feature unlocked" toasts; "New pet slot unlocked" toast right after the gate tile (M4) |
| 22 | Coach and pointer hidden during centre moments | FAIL | Pointer ring and arrow stay on the left during gate 3 and level-up (`gate3_1_stage_pointer_left_pc`, `levelup_pointer_left_pc`) (M3) |
| 23 | Coach and pointer clear of HUD buttons (N7) | FAIL | "Pick your first skill" bubble lies on the Index tile and swallowed a tap at its centre (`pointer_bubble_covers_index_pc`) (B1) |
| 24 | Coach text legible | FAIL | Ink text with a 3 px ink stroke: `Coach.Bubble.Face.Text` TextColor = ink, UIStroke 3 ink (B1) |
| 25 | Quests: Claim clear of chip | PASS | `quests_today_pc`, `quests_phone` |
| 26 | Quests: claimed count updates | PASS | 0/9, then 2/9 |
| 27 | Locked Quests tabs (N22) | PASS | Full card with its own icon (`quests_rush_locked_pc`) |
| 28 | Index grid above the fold | PASS | `index_silhouettes_pc`, `index_phone` |
| 29 | Index silhouettes (N23) | PASS | 23 + 20 + 3 silhouettes on Puffmeadow, Thunderhead and Rares |
| 30 | Index ViewportFrame silhouette path | NOT EXERCISED | 0 ViewportFrames: every species in this build has an icon image, so the 3D fallback never ran (86 models are in ReplicatedStorage.CreatureModels) |
| 31 | Index island tab icons (m4) | PASS | Four distinct island icons |
| 32 | Pets slot flow after gate 3 (N4) | PASS | petSlots 0 -> 1 at the gate; "Team 0 of 1"; Equip -> "1 of 1, +4.9% coins" (`pets_after_gate3_pc`, `pets_equipped_pc`) |
| 33 | Equip with no free slot | PASS | Equip greys and locks; in-panel notice. Minor: the notice covers the Level up row, and the copy says "All 1 pet slots" |
| 34 | Pets > Eggs shelf (N15) | PASS | `pets_eggs_shelf_pc` |
| 35 | Fuse action above the fold | PASS | `pets_fuse_pc` |
| 36 | Rebirth reads as a panel (N12) | PASS | Perk tiles, labelled bar "1.9M / 10B", keep/reset row (`rebirth_pc`) |
| 37 | Welcome back: no scroll, Collect whole (N9) | PASS | PC: no ScrollingFrame visible (`welcome_back_pc`) |
| 38 | Welcome back phone: no plate on the title (N9) | PASS | `welcome_back_phone`. Collect's left outline is cut by about 2 pt (m6) |
| 39 | No stray scroll tracks (N24) | FAIL | Skills (PC): content 9 pt over its window with a 5 pt bar showing. Shop well track visible (m3) |
| 40 | Level-up card violet, skill-point token (N17) | PASS | `levelup_pointer_left_pc` |
| 41 | Skills PC: names, nine nodes, purchase | PASS | `skills_blaster_pc` |
| 42 | Skills phone: points plate, full rail names (N10) | PASS | `skills_phone` |
| 43 | Colour roles (N14) | PASS | Map Home blue, Continue green; Settings blue header, Invite green; Pets Level up blue when unlocked |
| 44 | Daily: streak card, button updates at once (N19) | PASS | "Next gift in" within 0.7 s (`daily_claimed_coinpunch_pc`) |
| 45 | Goals icons and copy (m1) | PASS | Per-row icons; "Own 1 Shiny pet" |
| 46 | Distinct egg art (m5) | FAIL | Prism Pod has its own art; three identical Meadow Pods remain (`shop_eggs_pc`) |
| 47 | Players tile on touch (m6) | PASS | In the "more" fan when the session starts on touch (`phone_more_fan_players`) |
| 48 | Badge counts (m2) | PASS | Goals "1", Pets "6", Skills "5". The "more" button dot has no count (minor) |
| 49 | Phone HUD coverage and centre box (N11) | PASS | 10.4%, centre 0.06% (table below) |
| 50 | Phone: "more" fan closes with its X | FAIL | 4 taps on the X (input confirmed on `More.Inner.More.Face`); the fan stayed open until its timer (M5) |
| 51 | Phone: objective fold | FAIL | Opens by tapping the trophy, but the plate slides 17 pt under the coin plate (`phone_objective_unfolded_under_coins`) (M6) |
| 52 | Phone: stage pill tap | PASS | Shows the gate chip and closes the fan (`phone_stagepill_tap`). The Golden Flock chip uses the gate icon (minor) |
| 53 | Phone stage name in full | FAIL | "Mushro..." (`hud_phone`) (M1) |
| 54 | Icons at least 20 pt, padlocks 24 to 28 (N20) | FAIL | Phone HUD padlocks are 16 pt (rect list); PC padlocks look about the same (m2) |
| 55 | No flat glyph | PASS | Visual check of every capture. I did not re-run the round 2 id scan this round |
| 56 | No game errors in the console | PASS | 0 game errors; Banners:66 is gone |
| 57 | Stray Pen/Flock chips gone | PASS | `spawn_hud_pc` |

Row 30 is not counted. The score is the remaining 56 rows: 42 PASS, 14 FAIL.

## Phone HUD coverage (iPhone 14 landscape, same method as round 2)

Method: the union of visible opaque rects in SplatUI, SplatCoinsTop and the coach guis, on a 2 pt grid, inside the 749 x 388 game viewport. Roblox's thumbstick and jump are not counted.

| Measure | Round 2 (before) | Round 3 (now) |
|---|---|---|
| HUD union, share of the game viewport | 22.7% | **10.4%** |
| Share of the full 844 x 390 device | 20.0% | 9.1% |
| Below Roblox's top bar row | 26.7% | 12.2% |
| HUD plus the 58 pt top-bar row | 37.7% | 25.3% |
| Top 55% band | 39.2% | 17.8% |
| Centre box (x 25 to 75%, y 30 to 80%) | 13.6% covered | **0.06%: clear** |

The 0.06% is a 2 x 2 pt corner of the "more" button. The builders claimed 12.6%; I measure 10.4% with the fan closed and no tip pill. With the "more" fan open, the four or five fan tiles cover x 601 to 741 and y 117 to 213, which is outside the centre box.

## Bugs, ranked

### Blockers

- **B1. The coach pointer bubble is unreadable and blocks the Index button.**
  - The bubble label is ink `#1B1D42` with a 3 px ink `UIStroke`, so "Pick your first skill" renders as a solid blob. This breaks the book's "ink text never has a stroke" rule.
  - The bubble sits across the Index tile from the first level-up until a skill is bought. Clicking the Index tile centre hit the bubble, and Index did not open.
  - The PC tip pill "Open the gate to Clover Steps" shows the same blob (20 pt text, 3 px stroke). On phone the same pill rendered legibly.
  - Evidence: `pointer_bubble_covers_index_pc`, `gate_prompt_hidden_top_pc`, `hud_after_reveal_31k_pc`.
  - Owner: `src/Client/Onboarding/Coach.luau` (bubble and tip label stroke; HudRects avoidance misses the Index tile).
- **B2. The "Open gate" prompt card is drawn at the top edge, under the coin plate.**
  - Opening gates is the core progression action. The card is adorned to the barrier centre (y +10 on a 20-stud barrier) plus 2.5 studs, so near the gate it renders at the top of the screen, where the coin plate covers it.
  - Fix: adorn to a low attachment (about 4 studs above the barrier's base), or pass a `UIOffset` / `StudsOffsetWorldSpace` down.
  - Evidence: `gate_prompt_behind_coinplate_pc`.
  - Owners: `src/Client/UI/PromptUi.luau` (StudsOffset) / `src/Client/World/Gates.luau` (prompt parent).

### Major

- **M1. Truncated or clipped text remains.**

  | Where | What shows | Evidence |
  |---|---|---|
  | Gate beat title | "AWAY EARNIN..." | `gate2_3_away_truncated_pc` |
  | Phone stage pill | "Mushro..." | `hud_phone` |
  | HUD quest tracker | "Tame 5 creatures on" (wraps, second line clipped) | `pointer_bubble_covers_index_pc` |
  | Phone Skills detail stat | "Paint" for "Paint damage" | `skills_phone` |

  Owners: `StageBanner.luau` / `GateMoment.luau`, `StageStrip.luau`, `QuestChip.luau`, `StatTree/TreeView.luau`.
- **M2. The gate beat eyebrow "UNLOCKED" is half covered** by the mega title on every unlock beat. Evidence: `gate2_2_paint_beat_pc`, `gate3_3_range_beat_pc`. Owner: `StageBanner.luau`.
- **M3. The HUD pointer ring and arrow stay up during centre moments**, while the rest of the HUD hides (gate 3, level-up). Evidence: `gate3_1_stage_pointer_left_pc`, `levelup_pointer_left_pc`. Owner: `src/Client/Onboarding/HudPointer.luau` (listen to `Present` busy).
- **M4. Unlocks are announced twice.**
  - A card ("Map unlocked", "Fusion unlocked", "Make Gold", "Rebirth unlocked") is followed 10 to 20 s later by a toast with the same news.
  - Three toasts say only "New feature unlocked", with no name.
  - "New pet slot unlocked" toasts right after the gate card showed the "New pet slot" tile.
  - Owners: `Onboarding/UnlockCards.luau`, `Locks.luau` / `Notify.luau`.
- **M5. Phone: the "more" fan's X does not close the fan.**
  - Four taps landed on `More.Inner.More.Face` (the only active object at that point) and the fan stayed open. It folds only on its timer or after another HUD tap.
  - The open state's X is also green, where close is red in the book.
  - This may be the simulator's emulated touch. Confirm on a device.
  - Owner: `src/Client/UI/Hud.luau` (More `onClick` / `setFan`, about line 552).
- **M6. Phone: the unfolded objective slides under the coin plate.** The goal face reaches x 301 while the coin plate starts at x 284 (17 pt overlap), and the coin plate is drawn on top. Evidence: `phone_objective_unfolded_under_coins`. Owner: `Hud.luau` / `Layout.luau` (compact goal width).
- **M7. The coin plate shows twice on the PC Shop**: the dimmed HUD plate above, and the header plate. Evidence: `shop_passes_pc`. Owner: `Hud.luau` / `Panels/Shop.luau`.

### Minor

- **m1.** Coin count punch: while the count ticks up after a big reward, the number grows over the +n/s chip for about half a second (`daily_claimed_coinpunch_pc`). The steady state is fine.
- **m2.** Padlocks are 16 pt on phone HUD tiles; the book says 24 to 28. Owner: `UiKit.luau` (`Ui.lockTile`).
- **m3.** Stray scroll tracks: Skills (PC) content is 9 pt over its window with the bar showing; the Shop well track shows. Owner: `Panels/init.luau` scroll rule.
- **m4.** Three identical Meadow Pods in Shop/Eggs. Owner: `Panels/Shop.luau` / pod data.
- **m5.** The Pets 0-slot notice covers the Level up / Release row, and the copy says "All 1 pet slots are in use". Owners: `PetsUi/DetailCard.luau`, `PetsCopy.luau`.
- **m6.** Phone Welcome back: Collect's left outline is clipped flat by about 2 pt. Owner: `Panels/Offline.luau`.
- **m7.** Index: the grid is indented about 45 pt from the tab row, and the Rares rewards row sits below the fold. Silhouettes are the icon tinted ink at 0.15 transparency, so some colour shows through. Owner: `Panels/Index.luau`, `Silhouette.luau`.
- **m8.** Rebirth: perk icons are about 30 pt in 300 pt tiles, the keep/reset icons have no labels, and the bottom 15% is empty. Owner: `Panels/Rebirth.luau`.
- **m9.** Phone Pets still has no team well. The "more" button's badge is an empty dot. The Golden Flock chip uses the gate icon.

## Console (end of the main session)

| Side | Errors | Warnings |
|---|---|---|
| Client | 6 | 1 |
| Server | 8 | 7 |

My harness lines are excluded. **Every one is environmental.**

- Client errors: 6x TexturePack upload. That is 3x "Referenced Asset 8 is NOT found" and 3x HTTP 429, which comes from asset uploads running in the same session.
- Client warning: the `rbxassetid://203785492` type mismatch.
- Server errors: 2x DataStore `StudioAccessToApisNotAllowed` and 6x TexturePack.
- Server warnings: the in-memory store notices and the same asset warning.
- **No game script errors.** `Banners:66` is gone.

## What is now good

- **Gate moment.** Big island card, every beat with its own 3D icon, one line and feature colour; no duplicate cards; opened by hand with E.
- **Pet slot flow.** The slot is granted at the gate, Equip is honest, and the no-slot reason shows inside the panel.
- **Panels.** Goals, Rebirth, Eggs shelf, locked Quests tabs, Index silhouettes, Welcome back and Daily all match the book.
- **HUD.** It stays on screen at every size and after reveals. The tablet keep-outs hold, and the compact phone HUD halves coverage and clears the centre.
