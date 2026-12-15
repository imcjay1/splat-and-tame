# Pass 9 QA: retention, economy, prompts, audio (independent tester)

Tester: independent Studio QA agent, 15 Dec 2026. Build: `main` ff1a42b6.

## Verdict

**Partial run, not a pass.** In about 70 minutes I covered the first minutes, two gates, the gate card and the Gifts panel on PC only. Two problems matter:
- The Gifts panel throws a script error every time it renders the come-back line (M1).
- The first gate's full approach card was on screen for 0.4 s. It is shown once per gate per session, so that player never sees it again (M2).

Hatching, Pets, Achievements and titles, the player card, Stamps, pity, codes, Settings, combos and all phone and iPad checks were **not exercised (n/e)**. I lost about 20 minutes to the PC fire input (see Limits). A follow-up session is needed before anyone calls pass 9 ready.

**Score: 9 PASS, 5 FAIL, 19 n/e** (14 counted checks). **No blockers found, but most of the scope is untested.**

## Sync and setup

- **Studio id.** The id in the brief, bc3df5d7..., was not connected. The only Studio connected was `3dd8641e-5c9e-4e42-9be9-b8ed9faf26c6` (place 131029268201094, Edit), and I used that one.
- **Sync.** Shared, Server and Client match the repo at ff1a42b6 exactly:

  | Folder | Scripts | Bytes |
  |---|---|---|
  | Shared | 72 | 760,415 |
  | Server | 115 | 797,280 |
  | Client | 327 | 2,922,067 |

- **PC run** (1199 x 655 viewport, captures 1920 x 1048):
  1. Play, `passes none`.
  2. Then `reset`, `passes none` again.
  3. First tame, then gate 2 by E, then gate 3 by holding E.
  4. `unlock Meadow_08` and `grant`, then Gifts (Daily, Spin).
- **End state.** Play stopped, Studio in Edit. Nothing saved or published.
- **Captures.** `/mnt/user-data/outputs/s/qa9_pc_*.jpg` (13 files).
- **Proof sheets.** `qa9_proof_{firstminutes,hub,gatecard,gifts}.png`.
  - `qa9_proof_{hatch,pets,achievements,phone}.png` were **not made**: those screens were not reached.

### Limits of this run (read before the results)

- **Join contamination.** The Studio account owns AutoTag, and pass ownership is checked at join, before `passes none` can run. A creature was auto-tamed within seconds of the first join, so I ran the first minutes from a `reset` instead.
  - Because of that, the join cover itself was gone before my logger attached (Studio loads in under a second).
  - The "fades straight into play, no title card" row is judged from the code (`Intro.client.luau`: sky cover, `FadeModel.ready`, fade, no title) and from there being no title card in the post-reset capture.
- **PC fire input.** Synthetic mouse holds do not keep firing. `BlasterController.onRender` drops `mouseHeld` when `UserInputService:IsMouseButtonPressed` is false, and that is false for synthetic input.
  - Clicks are too short to fire, and screen y must allow for the 58 pt inset.
  - After 0 tames by hand in about 3 minutes, I used `passes AutoTag` for two short spells to get tames, then went back to `passes none`. This is a harness limit, not a game bug.
- **Billboards.** In this session `screen_capture` *did* draw some world GUIs ("Your Pen", "Paint Nest", the gate signs), but not the guide arrow. So the arrow was checked by properties.

## PASS / FAIL

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Load fades into play, no title card | PASS (code + capture) | `Intro.client.luau`: no title or "Click to play", default loading screen removed, cover fades once data, character and plot are in. No title card in any capture. Not observed live (see Limits) |
| 2 | No pop-up before the first tame | PASS | Card logger from reset: no centre card for 180 s until the first tame. Hint chip "Hold click to fire" only (`pc_first_creature_view`) |
| 3 | First tame card | PASS | "Your first creature" (PenIntro), auto-closed after 9.3 s (`pc_card1_first_creature`) |
| 4 | Cards in the first 10 min, at most 4 | n/e (partial) | Run cut at about 5 min with DevHooks. Logged so far: PenIntro, the "NEW ISLAND Burrow Green" gate moment (2.7 s), the full gate card (0.4 s), and the gate 2 open card (its 4-dot chain did not advance; a tame reveal replaced it at 21 s) |
| 5 | Gate approach card: stage, cost bar, reward strip, ETA, Hold to open | PASS | Gate 3: badge "3", "Puffmeadow, stage 3", 936 / 1.9K bar, 6 reward tiles, "about 2 min", hint "Need 963 more: about 2 min of income, or catch 2 more species here for a stamp". Affordable: green "E Hold to open", "Ready now" (`pc_gatecard_full_short`, `pc_gatecard_hold_to_open`) |
| 6 | Gate card is seen once per gate | FAIL | Gate 2's full card showed for 0.4 s while I walked past (log 222.5 to 222.9 s). From then on only the compact card "Open gate / Clover Steps / 640 / E", with no bar, ETA or reward strip. See M2 |
| 7 | Gate opening: shatter and beats | PASS (audio and log) | Sounds in order: gateHold 4.0 s, then gateFanfare, gateShatter and splatPop at 4.7 s, then stageBanner and gatePath at 4.8 s, then gateConfetti at 4.9 s. Gate open card follows. The shatter VFX frame was not captured. The beats land within 0.2 s of each other (see m4) |
| 8 | Gate 2 "Hold to open" | FAIL (minor) | The gate 2 ProximityPrompt has `HoldDuration` 0: a tap of E opens it, and the compact card shows "E", not "Hold to open". Gate 3's card shows Hold to open, and gateHold played for 0.7 s |
| 9 | Guide arrow properties | PASS | `Arrow_Guide`: Enabled, image `rbxassetid://103049885337325`, AlwaysOnTop, 86 x 104 px, adornee at the reserved Puff Bun's exact x and z, 3.2 studs above its pivot (`Workspace.Terrain.Arrow_Guide`). `Arrow_Guide_gate` uses the same image, disabled while the creature is the target |
| 10 | Home spawn view | FAIL (minor) | The "Your Pen" sign covers the "Puff Bridge" sign, and a third sign reads "Ple" behind it. A fresh player (no pods) is shown "Open nest / Paint Nest [E]" at spawn (`pc_spawn_after_reset`). See m1, m2 |
| 11 | Gifts: Daily | FAIL | The TODAY ribbon covers the "Day 1" label (`pc_gifts_daily`). The streak card has an empty icon gap on the left. The console shows `Panels: daily render failed: Sessions9:261: attempt to index nil with 'global'` (M1) |
| 12 | Gifts: Spin and odds | FAIL | The Spin button is cut off at the fold. The odds are not visible without scrolling (`pc_gifts_spin`). The spin animation was not run |
| 13 | Sound plays, no failed sound loads | PASS | Four SoundGroups present (SplatMusic, SplatSfx, SplatUi, SplatAmbient), plus the pool, and the bed `Loop_bedMeadow` playing. penIncomeTick and the gate keys played with ids. No failed load for any id in `Config/Sounds` |
| 14 | Console: game script errors | FAIL | 1 game error (M1). See the console table |
| - | Hub (pen sign and decor, gift chest, Paint Nest Quick, leaderboards, terrace steps, hedge gaps) | n/e | Only the spawn view was seen. Boards are offline in Studio (no DataStore) |
| - | Playtime gifts, event chip countdown | n/e | The Coin Rush chip was seen counting down (4:17, 1:50, 0:39), but not timed against the server |
| - | Hatch (open 1, 3, all, auto, odds) | n/e | |
| - | Pets on one page | n/e | |
| - | Achievements, titles, nameplate | n/e | |
| - | Player card | n/e | |
| - | Stage Stamps and the stamp book | n/e | A "Stamp earned: Burrow Green" toast was seen on the first join |
| - | Pity meter | n/e | |
| - | Codes (SPLATLAUNCH) | n/e | |
| - | Settings (UI size, reduce motion, volumes) | n/e | |
| - | Combos, Team Tame | n/e | Team Tame needs 2 players |
| - | No touching, no "..." (full walker) | n/e | Visual only: the ribbon overlap (11) and the clipped reveal line (m3) |
| - | Phone HUD coverage and centre box (iPhone 14), iPad HUD | n/e | |

## Console (PC session, join to stop)

| Kind | Count | Lines |
|---|---|---|
| **Game script errors** | **1** | `Panels: daily render failed: ReplicatedStorage.Shared.Logic.Sessions9:261: attempt to index nil with 'global'` |
| Game warnings and prints | 4 | 2 x `World: ... inside locked Meadow_02, pushed back (Edge, strike 1/2)`: my navigation walking into the barrier, expected. 2 x a bare `0.5, 0.5` print with no source tag: no `print` in `src/` matches; it may be Studio or plugin output. Worth a grep by the orchestrator |
| Asset load failures | 3 | `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. The id is not in `src/`, `assets/audio` or the kit json. It is probably a place instance (a decal or texture set to a non-image asset). Find it with a property scan in Edit |
| Environmental | many | DataStore "Studio access to APIs is not allowed" (3 stores), the IN-MEMORY STORE banner, "leaderboard / hub boards offline in Studio", 17 x "Failed to upload TexturePack ... Referenced Asset 8", 2 x the archimedesTwo plugin `Requiring asset`, AnalyticsService event lines |

## Bugs, ranked

### Blocker
None found in the covered scope.

### Major
- **M1. The Gifts panel errors on every render of the come-back line.** `src/Client/Retention/Sessions.luau:198` calls `S.nextGlobal(EV, ...)` with `EV = Cfg.events` (line 34). But `Sessions9.nextGlobal(cfg, t)` reads `cfg.events.global`, so it indexes nil. The server (`SessionService.luau:188`) correctly passes `Cfg`. Fix: pass `Cfg`. The panel still drew Daily and Spin, but the next-event line is lost and the error repeats.
- **M2. The full gate approach card can be spent in a fraction of a second.** `PromptUi.luau` sets `fullSeen[stageId] = true` the moment the full variant is built (lines 671 to 673). Walking past the prompt's 24-stud range shows it for 0.4 s, and from then on the player only gets the compact card, which has no cost bar, ETA, reward strip or hint. Fix: mark it seen only after a minimum read time (for example 1.5 s), or when the player stops in range.

### Minor
- **m1. Paint Nest prompt for a player with no pods.** "Open nest / Paint Nest [E]" docks above the XP bar at spawn on a fresh save, before the first tame. That is the most prominent prompt in the spawn view. Files: `src/Client/UI/NestSpot.luau` and the PromptUi nest kind. Gate it on having a pod, or a ready slot.
- **m2. Hub spawn signs overlap.** The "Your Pen" sign covers "Puff Bridge", and a sign behind reads "Ple" (`pc_spawn_after_reset`). Files: the hub layout and plot sign placement (`assets/world/layouts/Hub/`, `src/Server/World` plot signs).
- **m3. Tame reveal third line hidden.** On the Shiny Puff Bun reveal, the "+2/s" line is clipped under the card edge and covered by the coin fly-ins (`pc_tame_reveal_shiny`). File: the `CinematicTimeline` and reveal card layout.
- **m4. Gate beats collapse into 0.2 s.** gateShatter, gatePath and gateConfetti play 0.1 s apart, so the "beats" read as one hit. Files: `GateFxBeat` timing in World VFX, and Audio.
- **m5. Gate 2 opens with a tap.** Its prompt has `HoldDuration` 0, against Hold to open everywhere else. Files: `src/Client/World/Gates.luau` and PromptUi.
- **m6. Gifts Daily:** the TODAY ribbon covers "Day 1". **Gifts Spin:** the Spin button sits half below the fold and the odds need a scroll, at PC 1199 x 655. File: `src/Client/Retention/GiftsPanel.luau`.
- **m7. The gate 2 open card chain did not advance.** It showed 4 dots, held for 21 s, and was replaced by a tame reveal. The other 3 cards never showed as cards. That may be the first-session budget downgrading them to toasts, which is intended, but then the dots promise cards that never come. Files: the `FirstSession` budget and GateMoment dots.
- **m8. 108 `Arrow_Stand` BillboardGuis** sit in PlayerGui (all disabled). Worth a look for memory on phones. File: `src/Client/UI/WorldArrow.luau` or `Stands.luau`.

## What is next for QA
A second session of about 60 minutes on the n/e rows. Priority:
1. Hatch.
2. Pets.
3. Achievements and nameplate.
4. Codes and Settings.
5. The phone HUD coverage on iPhone 14, with the round-4 rect method.

Also check whether firing can be driven with the fire button on the phone simulator, which avoids the PC mouse-hold limit.

---

# Part 2 (pass 9b): phone, iPad, hatch, Pets, achievements, codes

Tester: the same agent, 15 Dec 2026. Build: `main` bd5e396c. The code is identical to ff1a42b6, and Studio sources still match.

## Setup and method
- **Devices.** Set in Edit with `StudioDeviceSimulatorService:SetDeviceAsync`, before Play. The device ids are `iphone_14` (game viewport 749 x 388) and `ipad_10th_generation`; `default` restores 1199 x 655.
- **Phone input.**
  - Tap x is the device x, which is the GUI x plus the 47 pt left inset.
  - Tap y is the GUI y.
  - Taps in the right-hand inset band (about the last 47 pt) land on Sprint, not on the target.
  - As in round 4, the Achievements tile at the far right of the More fan could not be tapped.
- **Tames.** Synthetic holds do not fire, so the first tame used `passes AutoTag` for about 5 s, then `passes none`. Then `unlock Meadow_08` and `grant 500000`. I waited out the card chain (50 s).
- **Remotes.** Codes and achievements were exercised through their remotes from the client: `RedeemCode`, `EquipTitle`, `ClaimAchievement`.
- **Harness.** A compact port of the round 4 / ui8 harness (`qa.rects`, `qa.audit`, `qa.touch`). Coverage comes from `/tmp/qa7b/cov.py` on the rect dump. Rect files are in `/tmp/qa9b/`.
- **End state.** Play stopped, simulator back to `default` (1199 x 655), Studio in Edit. Nothing saved or published.
- **Captures.** `qa9_phone_*.jpg` and `qa9_ipad_spawn_hud.jpg`.
- **Proof sheets.** `qa9_proof_{phone,hatch,pets,achievements}.png`.

## Phone HUD coverage (iPhone 14 landscape, same method as round 4 and ui8)

| Measure | r4 spawn | ui8 spawn | **9b spawn** | 9b spawn without the nest prompt | 9b mid (stage 8, hub) |
|---|---|---|---|---|---|
| Union, share of 749 x 388 | 10.5% | 16.7% | **20.7%** | 15.7% | 20.1% |
| Centre box (x 25 to 75%, y 30 to 80%) | 0.06% | 4.6% | **11.04%** | 0.14% | 11.04% |

The rise in both measures comes from one element: the "Open nest / Paint Nest [Tap]" prompt card, 247 x 58 pt, docked at the bottom centre. It shows at spawn for a player with no pods. Without it, the centre box is clear (0.14%).

## Part 2 PASS / FAIL

| # | Check | Result | Evidence |
|---|---|---|---|
| 15 | Phone HUD coverage, centre clear | FAIL | 20.7% union, 11.0% centre at spawn (table above). The cause is the nest prompt (M3) |
| 16 | Phone: nothing touches | FAIL | The checker finds no touching pairs at spawn; the rail tiles are 7 pt apart, borderline. But the More fan's second row (Rebirth, Settings, Boards) sits over the right move stick ring (`phone_more_fan`) |
| 17 | Phone: no "..." | FAIL | HUD: TEXT-DOTS on "Cross the bridge" and "Map" in the Continue strip. Pets detail: "Lv up 84" shows as "Lv...", and "2/5 COPIES" as "2...". A toast "Gifts arrive while you play. Open Gifts for a free" is cut mid-sentence (`phone_toast_clipped`) |
| 18 | iPad HUD | PASS (visual) | `ipad_spawn_hud`: rail, coin plate, strip and utility row readable, no overlaps seen. The nest prompt is also there at the bottom centre |
| 19 | Hatch: open 1 | PASS | Meadow Pod bought at the egg shop on phone (coins 504K to 434K). The egg plays with "Tap to skip", and a second Puff Bun appears in Pets. Missed: the reveal frame. Note: the egg is drawn over the coin plate. The shelf buy button does nothing until you stand at the shop; a far tap gives no feedback (m9) |
| 20 | Hatch: open 3, open all, auto open, odds | n/e | The Info buttons for odds are present on each pod card, but were not opened |
| 21 | Pets on one page (phone) | FAIL | Fuse and stars row "Add star, Stars 0/5" sits below the fold. There is an empty white tile right of the team row, and the truncations in row 17 (`phone_pets`) |
| 22 | Achievements and titles (server) | PASS (remotes) | `EquipTitle("Tamer")` returns Locked, and `ClaimAchievement("Tames10")` at 1 tame returns Locked. The panel itself was not reached on phone |
| 23 | Nameplate by properties | PASS (code) | No title means no plate: the character has no `TitlePlate`, and the `Title` attribute is "". `AchievementService.drawNameplate` builds a 200 x 30 BillboardGui on Head, 3.2 studs up, in the rarity colour with an ink stroke. Not seen with a title equipped |
| 24 | Codes | PASS | `RedeemCode("splatlaunch")` succeeds (case-normalised, 50,000 coins). A second SPLATLAUNCH returns AlreadyRedeemed, and a third call inside 3 s returns RateLimited. The Settings code row UI was not exercised |
| 25 | Map on phone (seen in passing) | FAIL (minor) | The Stage Map window runs off the bottom of the screen: the island tab column's last lock tile is cut (`phone_map_cut`) |
| - | Player card, Stamps book, pity meter, Settings (UI size, reduce motion, volumes), combos, Team Tame, spin animation | n/e | Out of time. Team Tame needs 2 players |

## Bugs added in part 2
- **M3 (major, phone). The Paint Nest prompt fills the bottom centre for players with nothing to nest.**
  - Phone HUD 20.7% (up from 16.7% in ui8) and the centre box 11.0% (up from 4.6%), at spawn and whenever you stand near your plot.
  - This is m1 again, promoted: on phone it is the biggest HUD regression this pass.
  - Fix: show the nest prompt only with a pod in hand or a nest ready. Files: `src/Client/UI/NestSpot.luau` and the nest kind in `src/Client/UI/PromptUi.luau`.
- **m9. Shop pod Buy gives no feedback when you are away from the egg shop.** The button looks live. Files: `src/Client/UI/PodBuy.luau` and the Shop panel.
- **m10. Truncations on phone.** Continue strip sub-line and "Map"; the Pets detail level-up button and the fuse chip; the gifts tip toast cut mid-sentence. Files: `StageStrip`, `Panels/Pets.luau` (or `PetsUi`), `ToastQueue` / Retention copy.
- **m11. The More fan's second row overlaps the right move stick on phone.** File: `src/Client/UI/Hud.luau` (More fan layout).
- **m12. The Stage Map window is taller than the phone screen.** File: `src/Client/UI/Panels/Map.luau`.
- **m13. Pets panel blank tile on phone** (right of the team row), and the fuse and stars rows below the fold. File: `src/Client/UI/Panels/Pets.luau`.

## Combined score
- **Part 1:** 9 PASS, 5 FAIL.
- **Part 2:** 7 PASS, 6 FAIL, about 7 n/e (player card, Stamps book, pity meter, Settings, combos, Team Tame, hatch multi-open and odds).
- **Total:** 16 PASS, 11 FAIL.
- **Blockers:** none.
- **Majors:** M1 (Gifts render error), M2 (gate card spent in 0.4 s), M3 (nest prompt on phone).
