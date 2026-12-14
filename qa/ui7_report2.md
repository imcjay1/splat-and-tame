# UI pass 7b: in-game retest against the brand book and the ui7 report

Tester: independent Studio QA agent, 14 Dec 2026. Build: `main` 688900af (Studio v128, Rojo).
Proof sheets: `/mnt/user-data/outputs/s/ui7b_proof_{quests,index,hud,gate,skills,shop,pets,welcome}.png` (BEFORE red, TARGET yellow, NOW green).
Captures: `/mnt/user-data/outputs/s/ui7b_game_*.jpg` (54 files). Names below drop the `ui7b_game_` prefix.

## Verdict

**Not premium yet, and not on-brand everywhere.** The fix rounds landed the big structural items: the cursor is free on every
centre card, the gate is one card with beats, coins read past 10K, Quests and Index are fixed, panels hide the HUD, and the
3D icons are everywhere I scanned. But the build still has 4 blockers and 9 majors that a player meets in the first 10
minutes: the Goals panel leaves the whole HUD on screen, the tablet utility row sits on Roblox's jump button, the HUD runs
off the left edge, and the pet slot flow after gate 3 is broken. Several screens (gate unlock beats, Rebirth, Pets > Eggs,
Daily) still read as unfinished.

**Score: 24 PASS, 20 FAIL** (44 checks, table below).

## Setup and method

- **Sync check.** Studio holds 411 scripts under Client, Shared and Server: 3,381,486 bytes, identical to the repo at 688900af (same count, same total).
- **Profile.** DevHooks `reset`, then `passes none`. Studio has no DataStore access, so the store is in memory.
- **First minutes, played for real.**
  - Title "Click to play", then the spawn HUD. The first tame was a manual shot at the PuffBun.
  - Crossed to Burrow Green and tamed 4 more by clicking.
  - Then switched to `passes AutoTag` to speed later tames, the same way the last tester did.
  - Bought Fire Rate with the stand prompt (key E).
- **Gates.**
  - Gates 2 and 3 were opened with the real `UnlockStage` remote, fired from the client.
  - The barrier `ProximityPrompt` (Workspace.WorldClientBarriers.Barrier_Meadow_02) never raised `PromptShown` for my harness. A fresh test prompt spawned 4 studs away didn't show either, while the stand prompts did. So this looks like a harness or place quirk, but **Cameron should confirm by hand that "Open gate" appears** (src/Client/World/Gates.luau). Not a UI finding.
- **Later stages.**
  - Ran `unlock Meadow_12`, then teleported into stages 3 to 6. Entering a stage gives XP, which triggered the level-ups.
  - Then `unlock Candy_20` for Rebirth.
  - Also ran `grant` (to test 19.2K and 199K), `offline 6120` and `offline 3000`.
- **Capture method.** `screen_capture` shows the title screen until "Click to play" is pressed. After that it shows the live game.
- **Mouse input.** `user_mouse_input` takes GUI-space coordinates, i.e. y below the 58 pt top bar.
- **Taming harness.** A RenderStepped camera aims at the nearest creature and moves the character in range. My clicks then fire the real blaster. It changes no game code.
- **Monitor.** A client monitor sampled every 0.2 s:
  - `MouseIconEnabled` and `MouseBehavior`, and whether the crosshair is visible;
  - which centre gui is up, the toast lane, panels and the coach.
- **Audits.** I ran runtime audits for:
  - text truncation (`TextFits=false` with `TextTruncate`);
  - off-screen rects;
  - icon ids (atlas id, the `IconFallback` attribute, non-ui7 ids, and icons under 20 pt).
- **Sizes.**
  - PC: viewport 1482 x 655 pt. Captures are 1920 x 848.
  - **Phone: iPhone 14 landscape, 844 x 390** (game viewport 749 x 388 inside the safe area). I set it with `StudioDeviceSimulatorService` from the PlayClient. Touch input works: the input x is the device x, which includes the 47 pt left inset. I opened Quests, Index, Pets, Skills, Shop and Welcome back on the phone.
  - **Tablet: iPad 10th gen, 1180 x 820.** I checked the HUD and Skills.
  - Portrait: not checked (the game is landscape).
- **End state.** Play stopped and the simulator reset to default. Studio is in Edit at 1199 x 655. Nothing was saved or published.

## PASS / FAIL

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Cursor visible and free, blaster off, over every centre card | PASS | Monitor: `mouse=true`, crosshair hidden for the whole gate 2 moment (20.7 s), gate 3 (14.6 s), each onboarding and unlock card, level-up and Welcome back. `gate2_1_stage_pc`, `levelup_pc` |
| 2 | Gate is one card with beats inside it, pips, no stacking | PASS | `gate2_1_stage_pc`, `gate2_3_away_pc`, `gate2_4_summary_pc`, `gate3_1_stage_pc` |
| 3 | Gate unlock beat content (3D icon, one line, feature colour) | FAIL | `gate2_3_away_pc` (no icon, no line, blue), `gate3_2_pets_beat_pc` (blue, no line) |
| 4 | Gate 3 title in full and reward row filled | PASS | `gate3_1_stage_pc` ("MUSHROOM HOLLOW"; New pet slot, Pets, Range) |
| 5 | Coin count past 10K | PASS | `coins_19k_hud_pc` (19.2K label 104 pt, bounds 101). 199K fits (bounds 94). Phone 356K |
| 6 | No "..." in panel titles, tabs and buttons (PC) | PASS | Audit is clean on Quests, Skills and Settings. `skills_blaster_pc`, `pets_pc`, `quests_today_pc` |
| 7 | No "..." on HUD, coach or phone | FAIL | See B4 below. `after_gate2_hud_pc`, `unlock12_hud_pc`, `skills_phone`, `quests_phone`, `hud_phone` |
| 8 | Locked = grey with a corner padlock that never covers a label | PASS | `spawn_hud_pc`, `quests_today_pc` (Rush/Weekly), `pets_pc` (Fuse, Level up), `skills_companion_pc` |
| 9 | Every HUD piece inside the screen (PC, tablet) | FAIL | Objective plate face at x = -7 pt on PC and tablet (audit; the star icon is cut in `spawn_hud_pc`) |
| 10 | Touch keep-outs (tablet jump zone) | FAIL | `hud_tablet`: the Daily, Goals, Rebirth and Settings tiles sit on the jump button |
| 11 | Only the coin plate shows with a panel open, never under the header (PC) | PASS | `quests_today_pc`, `index_puffmeadow_pc`, `skills_blaster_pc` |
| 12 | The same for Goals | FAIL | `goals_hud_behind_pc`: objective, quest tracker, rail, strip, utility row and XP bar all stay up, and the strip runs under the Goals header |
| 13 | Phone coin plate rides in the header without covering the title | FAIL | `welcome_back_phone` (plate covers "Welcome back!"). OK on `index_phone`, `quests_phone` |
| 14 | No toasts over panels | FAIL | `pets_equip_toast_over_panel_pc` ("All pet slots are full" drawn over the panel's bottom edge) |
| 15 | No toasts over centre moments | PASS | No toast in any card capture (`onboarding_card_quests_pc`, `unlock_card_pods_pc`, `levelup_pc`) |
| 16 | Coach tip and edge arrow hidden during centre moments | PASS | Monitor: `coach=false` for both gates and all cards |
| 17 | Coach tip and edge arrow clear of HUD buttons | FAIL | `tip_covers_index_pc`, `coins_19k_hud_pc` (the pill lies over Pets/Index; the arrow disc sits on the tiles). The disc also peeks out above the bottom tip pill: `firerate_bought_edge_disc_pc` |
| 18 | Quests: Claim clear of the reward chip | PASS | `quests_today_pc`, `quests_phone` |
| 19 | Quests: claimed count updates | PASS | 0/9, then 1/9, then 2/9: `quests_claimed1_pc`, `quests_rush_pc` |
| 20 | Index grid above the fold | PASS | `index_puffmeadow_pc`, `index_phone` |
| 21 | Index milestones as tiles, not plain text | PASS | `index_rewards_pc` |
| 22 | No flat glyph anywhere | PASS | Icon scan of HUD, Settings, Skills and panels: 0 atlas ids and 0 `IconFallback`. Toast tick and Settings icons are 3D (zoom crops). The Golden Flock quest row was not on screen in the panel, but its key now maps to the ui7 `flock` art |
| 23 | Every icon at least 20 pt | FAIL | HUD padlocks 13 pt (book: 24 to 28), gate chip icon 14 pt, quest chip icon 18 pt |
| 24 | Welcome back: no scroll bar, Collect not clipped | FAIL | `welcome_back_pc`, `welcome_back_edge_zoom` (track line; Collect's right end cut; canvas 227.4 pt in a 225.6 pt frame) |
| 25 | Welcome back at popup size | PASS | `welcome_back_pc` |
| 26 | Shop prices inside the gold buttons | PASS | `shop_passes_pc`, `shop_boosts_pc` |
| 27 | Pets: team well, denser grid, count chip (PC) | PASS | `pets_pc` |
| 28 | Pets: slot flow after gate 3 | FAIL | `pets_pc`, `pets_equip_toast_over_panel_pc` |
| 29 | Fuse action above the fold | PASS | `pets_fuse_pc` |
| 30 | Rebirth action above the fold, no overlap | PASS | `rebirth_pc` |
| 31 | Level-up card in the new style, OK inside the card | PASS | `levelup_pc` |
| 32 | Skills: full branch names, nine nodes, purchase works (PC, tablet) | PASS | `skills_blaster_pc`, `skills_companion_pc`, `skills_tablet` |
| 33 | Skills on phone | FAIL | `skills_phone` ("Compa..."; header shows coins, not skill points) |
| 34 | Colour roles (Map, Settings) | FAIL | `map_pc` (Home grey, Continue gold), `settings_pc` (Invite gold) |
| 35 | Stray Pen/Flock chips gone | PASS | `spawn_hud_pc`; both `Visible = false` |
| 36 | Stands:256 error gone (102x last pass) | PASS | 0 in this session's log |
| 37 | Phone HUD leaves the centre clear | FAIL | `hud_phone`; the coverage overlay is on the hud sheet |
| 38 | Daily streak chip | PASS | `daily_claimed_pc` |
| 39 | Goals icons and copy (m1) | FAIL | `goals_hud_behind_pc` (the same star on every row; "Own 1 Shiny pets") |
| 40 | Players tile on touch (m6) | FAIL | `hud_phone` (no Players tile) |
| 41 | Distinct egg art (m5) | FAIL | `shop_eggs_pc` (4 identical pods) |
| 42 | Island tab icons (m4) | FAIL | `index_puffmeadow_pc`, `map_pc` |
| 43 | Badge counts (m2) | FAIL | Pets and Skills now show counts, but Daily and Goals are still empty red dots (`hud_stage4_badges_pc`) |
| 44 | No game errors in the console | FAIL | `Banners:66` 3x (see the console section) |

## Phone HUD coverage (before figure for ui7/phone-hud)

Measured on iPhone 14 landscape. The game viewport is 749 x 388 pt inside the 844 x 390 device. I took the union of every visible
opaque rect in SplatUI and the coach guis at a 2 pt grid, then cross-checked it from the exported rect list. Roblox's own
thumbstick and jump button are not counted.

| Measure | Value |
|---|---|
| HUD union, share of the game viewport | **22.7%** (20.0% of the full 844 x 390 device) |
| Share of the area below Roblox's top bar row | 26.7% |
| HUD plus the 58 pt top-bar row | 37.7% |
| Top 55% of the screen | 39.2% covered |
| Centre box (x 25 to 75%, y 30 to 80%) | **not clear: 13.6% covered**. The objective plate (y 107 to 147) and the left end of the utility row (x 543 to 591) intrude. Brand book section 11 says this box is never covered by standing HUD |

The pieces, as (x, y, w x h) in pt:

| Piece | Position | Size |
|---|---|---|
| Rail (3 x 2, 56 pt tiles) | 0, 58 | 210 x 154 |
| Coin plate | 263, 58 | 221 x 71 |
| Objective | 230, 91 | 287 x 66 |
| Stage strip with gate chip | 525, 57 | 223 x 94 |
| Utility row (4 x 48 pt) | 520, 113 | 228 x 95 |
| XP bar | 248, 347 | 250 x 40 |

The overlay (HUD rects in red, centre box in blue) is on `ui7b_proof_hud.png`.

## Bugs, ranked

### Blockers

- **N1. The Goals panel leaves the whole HUD on screen.** Goals is its own `SplatGoals` gui (DisplayOrder 21) and never triggers the hide.
  - With Goals open, Root still shows Coins, Goal, Strip, Side, Utility, Quests and Xp.
  - The panel also sits at a different y from the other panels, and the stage strip runs under its header.
  - Evidence: `goals_hud_behind_pc`.
  - Owner: `src/Client/Retention/GoalsPanel.luau`. Either route it through `Panels` or call the `Hud` panel-open hook.
- **N2. Tablet: the utility row covers Roblox's jump button.**
  - On iPad 10th gen, the Daily, Goals, Rebirth and Settings tiles (52 pt) sit right on the jump button, and the fire button touches the Daily tile.
  - This breaks the keep-out in book section 5.
  - Evidence: `hud_tablet`.
  - Owner: `src/Client/UI/Layout.luau` (tablet keep-out and utility anchor).
- **N3. The HUD still runs off the left edge.**
  - The objective plate's face starts at x = -7 pt on PC and tablet, so the star icon is cut.
  - On phone the stage strip is at y = -1 (minor).
  - Owner: `src/Client/UI/Hud.luau` (Goal card) / `Layout.luau`.
- **N4. The pet slot flow after gate 3 is broken.**
  - What the player sees:
    - The gate card and the "Pets unlocked" card both promise a new pet slot, and the card's button says "Choose a pet".
    - The objective says "Equip your first pet".
    - The Pets panel shows "Team 0 of 0 out" with the slot locked "Stage 3", while Equip is green.
    - Pressing Equip raises "All pet slots are full". The copy is wrong (there are no slots), and the toast is drawn over the panel.
  - Cause: the slot is only granted on first entry to stage 3 (`petSlots` was 0 after the gate and 1 after entering).
  - Evidence: `gate3_1_stage_pc`, `gate3_after_pets_card_pc`, `pets_pc`, `pets_equip_toast_over_panel_pc`.
  - Owners:
    - `src/Client/UI/PetsUi/DetailCard.luau` (Equip state with 0 free slots);
    - `PetsUi/PetsCopy.luau` (the 0-slot message);
    - Onboarding / `StageBanner.luau` (don't promise the slot or push "Choose a pet" before it exists);
    - the grant timing is Economy's (`src/Server/Data`).

### Major

- **N5. Gate unlock beats are unfinished.**
  - The "Away earnings" beat has no icon and no line. The "Pets" beat has an icon but no line.
  - Both are blue instead of the feature colour (Pets should be pink, Away earnings teal).
  - The stage badge stays on top, and two-thirds of the face is empty.
  - The same unlocks are then announced again by full onboarding cards ("Quests unlocked", "Pets unlocked"), so one unlock is shown twice.
  - Evidence: `gate2_3_away_pc`, `gate3_2_pets_beat_pc`, `onboarding_card_quests_pc`, `gate3_after_pets_card_pc`.
  - Owners: `src/Client/UI/StageBanner.luau`, `GateMoment.luau`, `Onboarding/UnlockCards.luau` (suppress the card when a gate beat already covered it).
- **N6. Text is still truncated outside the panels** (audit `TextFits=false`):

  | Where | What shows | Evidence |
  |---|---|---|
  | Objective plate | "Tap Quests to see today's quests..." (two lines, then dots) | `after_gate2_hud_pc` |
  | Coach tip pill | "Tap Quests to see today's..." | `after_gate2_hud_pc` |
  | Strip sub-line | "Cross the bridge to..." | `spawn_hud_pc` |
  | Gate chip | "Next pet slot in 2...", "Gives 90.4K coins,...", "Pet XP in 3..." on phone | `stage1_arrive_pc`, `unlock12_hud_pc`, `hud_phone` |
  | Quest tracker rows | "Catch a new species...", "Tame 5 creatures on..." | `after_gate2_hud_pc` |
  | Phone quest reward chip | "1.9B coins + Luck boost 5..." | `quests_phone` |
  | Phone Skills rail | "Compa..." | `skills_phone` |

  Owners: `Hud.luau`, `Onboarding/Coach.luau`, `StageStrip.luau`, `QuestChip.luau`, `Panels/Quests.luau`, `StatTree/TreeView.luau`.
- **N7. The onboarding tip pill and edge arrow sit on the rail.**
  - "Pick your first skill" lies across the Index tile; "Equip your first pet" across Pets.
  - The arrow disc overlaps the Skills/Pets tiles, and still peeks out above the bottom tip pill.
  - Evidence: `tip_covers_index_pc`, `coins_19k_hud_pc`, `firerate_bought_edge_disc_pc`.
  - Owner: `src/Client/Onboarding/Coach.luau`, `HudPointer.luau`.
- **N8. A toast is drawn over an open panel.**
  - Action-result toasts (error tone) bypass the panel hold: SplatNotify is DisplayOrder 25, above SplatPanels at 20.
  - Evidence: `pets_equip_toast_over_panel_pc`.
  - Owner: `src/Client/UI/Notify.luau` / `ToastQueue.luau`.
- **N9. Welcome back.**
  - PC: a thin scroll-track line runs down the right of the content, and Collect's right end is clipped. The content canvas is 227.4 pt in a 225.6 pt frame (ScrollBarThickness 0, scrolling off).
  - Phone: the coin plate is drawn on the header over "Welcome back!".
  - Evidence: `welcome_back_pc`, `welcome_back_edge_zoom`, `welcome_back_phone`.
  - Owners: `Panels/Offline.luau`, `UI.client.luau` (`phonePlateSpot`) / `Layout.plateInHeader`. Skip the plate on popups, or reserve room for it.
- **N10. Phone Skills.** The header shows the coin plate where the book wants the skill-point plate, and the rail label is "Compa...". Evidence: `skills_phone`. Owner: `UI.client.luau` (phone plate is per panel) / `StatTree/TreeView.luau`.
- **N11. Phone HUD covers the centre** (13.6% of the centre box; see the coverage section). This is the before figure for ui7/phone-hud.
- **N12. Rebirth still reads as a form.**
  - The four perk buttons are text only, with no icons.
  - The progress bar is empty and has no label.
  - Keep/reset is a sentence of small text, and "Income" is selected in gold (the money colour).
  - Evidence: `rebirth_pc`. Owner: `Panels/Rebirth.luau`.
- **N13. A client error stops some banners.**
  - `Banners:66: attempt to index nil with 'FindFirstChild'` (3x): `faceStroke` is nil in `skin()`, so those banners never show.
  - Owner: `src/Client/UI/Banners.luau`.

### Minor

- **N14. Colour roles (M10 still open).** Map: Home is grey and Continue is gold. Settings: Invite is gold. The Settings header slab is grey (grey is reserved for locked). The Pets "Level up" button is grey when it is unlocked. Owners: `Panels/Map.luau`, `Panels/Settings.luau`, `PetsUi/DetailCard.luau`.
- **N15. Pets > Eggs tab.** The "Open pods" button straddles the card's bottom border, and 60% of the panel is empty. Evidence: `pets_eggs_tab_pc`. Owner: `Panels/Pets.luau` / `PetsUi`.
- **N16. Coin plate.** It shows twice in Shop (HUD plate plus the header plate). On PC it is dimmed under the scrim, so it reads as disabled. Owners: `Hud.luau`, `Panels/Shop.luau`.
- **N17. Level-up card.** The header is green where the book says violet for level/skill. The skill point uses the generic star instead of the skill-point token. Level 5 (an every-5 reward) gets no bigger moment. Evidence: `levelup_pc`. Owner: `Notify.luau` / `Celebrations.luau`.
- **N18. Toasts.**
  - Some wrap to two lines: "Your pen keeps earning for 2h while you are away", "Daily gift claimed. Come back tomorrow."
  - Repeats are not merged: "Your daily gift is ready" showed twice back to back.
  - "Pen full..." fires about every 30 s.
  - Owners: `Toasts.luau`, `NotifyStack.luau`, `UI.client.luau`.
- **N19. Daily.** The button kept "Claim day 1" for about 2 s after claiming. The copy says "Streak 1 days". About 35% of the panel is empty. Owners: `Panels/Daily.luau`, `RetentionCopy.luau`.
- **N20. Small icons.** HUD corner padlocks are 13 pt (book: 24 to 28 px), the gate chip icon is 14 pt, and the quest chip icon is 18 pt. Owners: `UiKit.luau` (`Ui.lockTile`), `StageStrip.luau`, `QuestChip.luau`.
- **N21. Still open from the last pass.**
  - m1: Goals uses the same star on every row, and says "Own 1 Shiny pets".
  - m2: Daily and Goals badges are empty dots.
  - m4: all island tabs share one icon.
  - m5: identical egg art, and three Meadow Pods.
  - m6: no Players tile on touch.
- **N22. Locked Quests tabs.** Rush and Weekly show one small card in an otherwise empty panel, and the card uses the scroll icon, not the tab's own icon. Evidence: `quests_rush_pc`.
- **N23. Index unknowns.** They are 22 identical "?" text tiles. Silhouettes would keep the "locked is a promise" rule.
- **N24. Stray scroll tracks.** A thin track shows on the Skills detail column and the Shop boosts well even when the content fits.
- **N25. Firing dismisses onboarding cards.** A player still clicking at creatures dismisses a card after the 0.6 s guard. I saw one card up for only 0.9 s. This follows the spec, but players will miss copy; consider a 1.2 s guard for onboarding cards.

## Console (end of session)

| Side | Errors | Warnings |
|---|---|---|
| Client | 9 | 2 |
| Server | 8 | 10 |

My own harness lines are excluded.

- **Client errors:**
  - Game: 3x `Banners:66` (N13).
  - Environment: 6x `Failed to upload TexturePack ... Referenced Asset 8 is NOT found`.
- **Client warnings:** `rbxassetid://203785492` asset type mismatch; `rbxassetid://120593929377105` "content representation is being generated".
- **Server errors:** all environment.
  - 2x DataStore `StudioAccessToApisNotAllowed` (PlayerData_v1, HighestStage_v1);
  - 6x TexturePack.
- **Server warnings:** in-memory store notices (5 lines), the same two asset warnings, and 2x "inside locked Meadow_02, pushed back" from my teleport harness.
- **Fixed:** last pass's `Stands:256` error (102x) did not occur.

## What is now good and worth keeping

- **Cursor and centre lane.** Every centre item frees the pointer and turns the blaster off. Centre items queue one at a time, and toasts and the tip wait behind them.
- **Gate stage beat.** Island card, badge, GATE OPEN, full mega title, reward tiles, pips and the "Next:" line, held for 15 to 21 s.
- **Panels.** HUD hidden behind every `Panels` panel; Quests, Index and Fuse fixed; Shop prices fit.
- **Phone panels.** The coin plate moves into the header on Index, Quests, Pets and Shop.
- **Coin plate** reads correctly up to 199K.
- **Icons.** The ui7 3D icons are everywhere I scanned; no atlas glyphs and no IconShapes fallbacks.
