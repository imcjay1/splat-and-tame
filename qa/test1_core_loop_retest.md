# Test 1 re-test: core loop (independent tester)

Date: 10 Dec 2026. Build: `main` at 998b73b, synced into Studio (studio 92bee5f9). Played as a fresh profile (dev hook `reset`, then `LoadCharacter`) on PC, with a 1482x655 viewport (597 below the top bar). Previous report: `qa/test1_core_loop.md`.

## Verdict: PASS WITH ISSUES

Every gate item now works for a real player on PC:

| Gate item | Result |
| --- | --- |
| Tag | Pass, real mouse |
| Tame | Pass, real mouse, one hit |
| Pen income | Pass, +1.5/s after 1 tame, 32.3/s measured over 10 s at 8/8 |
| One upgrade at a stand | Pass, walked there with the keyboard, real E press, Fire Rate Lv 1 to 2, coins down 25 |
| First tame within 20 s | Pass, 6.5 s from spawn (most of that is tool round trips) |
| Save | Not testable here: Studio DataStore is blocked, so the in-memory store was used. Noted, not failed. Cameron must check on a device (list below). |

I judged the phone side from the `Layout.luau` maths only, not on a device. The 2 Major issues below are worth fixing before the 14 Dec play-test, but neither blocks the loop.

## Fixed since the last run

- Stand boards, Buy prompts, and the Daily, Rebirth and Index prompts are now at their props. Old blocker 1 is fixed. All 4 Plot1 stand anchors are at their stands (for example FireRate at 193, 3.5, -12).
- The Meadow gate is off Plot1's bridge (now at 48, 0.6, 20). I walked spawn to Meadow (x=19) with W and got no toast and no teleport. Old issue 3 is fixed.
- Creatures render in colour. Puff Bun, Mudlet and Glimmerhorn in the pen, and Sherbet and Gumdrop on Sugar Shelf, all match their Index icons. Old issue 2 is fixed visually (see note 13).
- The first creature spawns 14 studs out, to the left of the avatar, inside a glowing ring. It is visible in the first frame. Old issue 5 is fixed.
- `sideRows` is fixed. The side buttons are in one column on PC and iPad, with Rebirth last and muted. Old issues 4 and 9 are fixed (phone landscape exception: issue 7).
- The close X sits in a header band and no longer overlaps content. Old issue 6 is fixed.
- The Lune probe finds no overlaps between the paint meter and the fire zone at iPhone 14 (landscape and portrait), iPhone SE and iPad. Old issue 10 is fixed.
- The Shop shows prices, and the Auto Tag copy now reads "while you stand still". The coin number is centred in its pill. The Daily panel has no duplicate heading.

## Issues

1. **Major: stand boards overlap each other and the HUD, which hides prices.** (Interface, `src/Client/UI/Stands.luau`)
   - Seen: the 4 boards are fixed-pixel BillboardGuis (140x78 px, scaled by distance). They sit on stands 9 studs apart.
     - From spawn they stack on top of each other, and only the Fire Rate board's cost row is readable.
     - From the pen, each board's cost row is hidden under the next board.
     - Standing at the Fire Rate stand, the top of its board is cut off behind the coins pill ("re Rate").
     - From the Index board, the Range board sits behind the "Pen full" chip, and another board shows through behind the Index and Daily side buttons.
   - Repro: reset, spawn on Plot1, look right. Or walk to the Fire Rate stand.
   - Fix ideas:
     - Size the boards in studs (scale `Size`) or use a SurfaceGui on each stand, so they never overlap.
     - Or show only the nearest board's full card, and give the others a single title line.

2. **Major: the pen fence corner sits on the straight walk from spawn to the bridge.** (Orchestrator: map placement. Art: `assets/` if the pen art moves.)
   - Seen: holding W from spawn (197, 4, 0) toward Meadow, the avatar hits the corner of `Plot1.Art.PenFence` at about x 160 to 166, z -2 to +1. It slides to z=-4 and then sticks on the bridge rail post `Bridge_18` (143.5, 3, -4.5). It was stuck for over 5 s with W held.
   - You have to steer back (S, A, W) to get on the bridge. Once on the bridge it's 125 studs in about 8 s, with no gate.
   - A new player following the obvious line to Meadow gets stuck within 4 s.
   - Repro: reset, face Meadow, and hold W for 10 s while logging `HumanoidRootPart.Position`.
   - Fix: pull the pen's near corner 4 to 6 studs off the z=0 line, or flare the bridge entrance.

3. **Major (data): island-progression analytics are lost.** (Monetisation and analytics, `src/Server/Analytics/AnalyticsService.luau:120`)
   - Seen: the console shows `AnalyticsService: LogProgressionEvent failed: Unable to cast AnalyticsProgressionStatus to AnalyticsProgressionType` when Sugar Shelf unlocks.
   - Cause: the call passes `Enum.AnalyticsProgressionStatus.Complete`. The API wants `Enum.AnalyticsProgressionType.Complete`. The `(Enum :: any)` cast hid it from the type checker.
   - Every island-reach and rebirth progression event is dropped.
   - Repro: reach 3 tames and read the Output.

4. **Minor: the Rebirth button is clipped at the bottom of the Rebirth panel.** (Interface)
   - Seen: on PC (597 px tall) the content overflows. A scrollbar appears and the Rebirth button is cut through the middle by the window edge. Phones are shorter, so it will be worse there.
   - Repro: click Rebirth on the side bar.
   - Fix: shrink the explainer text and gaps, or pin the button in a footer band like the header.

5. **Minor: the Sky Ladder pad sits in front of the Rebirth stand.** (Orchestrator: map)
   - Seen: the pad is at (153, 0.6, -16), 8x8. The Rebirth prompt anchor is at (153, 3.5, -24).
   - After Sugar Shelf unlocks, walking from the bridge side straight to Rebirth crosses the pad and sends you to Sugar Shelf (0, 73, -107). I triggered this by placing the avatar 5 studs in front of Rebirth.
   - From the side (160, -24) the Rebirth prompt shows normally.
   - Fix: move one of them 6+ studs, or put the Rebirth stand beside the pad.

6. **Minor: the Daily claim toast is truncated.** (Interface) After claiming, the toast reads "Daily gift claimed. Come back..." and the rest is cut off. Repro: Daily, then "Claim your gift".

7. **Minor: Rebirth is not last on phone landscape.** (Interface, `Layout.hud` and `Hud.luau:153`)
   - Seen: at iPhone 14 landscape (844x390) and iPhone SE landscape (667x375), the 5 side buttons need 2 columns (4 rows). Buttons fill column by column, so Rebirth ends up alone at the top of column 2, right next to Index. That is the loud spot the change was meant to remove.
   - PC, iPad and portrait are one column and correct.
   - Fix: fill row by row on 2 columns, or place Rebirth at the bottom of column 2.

8. **Minor: prompt copy.** (Interface)
   - The Daily chest prompt reads action "Daily", object "Daily Gift". "Open" or "Claim" would be clearer.
   - The Rebirth and Index prompts have an empty object text.
   - Stand prompts read "Fire Rate  40": a double space and a bare number with no "coins" and no coin icon.

9. **Minor: the Shop still cannot sell anything.** (Monetisation)
   - All 6 items show "Coming soon", because every `robloxId` is 0 (the console says "not for sale").
   - The copy and prices are now fine.
   - This is expected until products are created. It is listed so it isn't forgotten before publish.

10. **Minor: a few world spots still look placeholder.** (Art)
    - The Sugar Shelf play area is a large flat, featureless pale-pink plane, with props only at the edges.
    - The Daily chest is a plain yellow block with a pink lid.
    - A thin cyan line runs from Meadow up toward Sugar Shelf. It reads like a debug ray unless it is meant to be a guide beam.
    - The home ring, bridges, pens, egg shop and Meadow look good and consistent.

11. **Minor: Index layout.** (Interface)
    - The "Find all 4" boxes look like buttons but do nothing.
    - Each set row leaves an empty quarter on the right (4 tiles in a 5-tile width).
    - No overlaps. Text and contrast are fine.

12. **Observation: economy pace.** (Economy)
    - Scripted firing at about 2.5 shots/s gave 14 tames in 25 s.
    - The pen was full (8/8) and income 32/s by about 2 min.
    - The Day 1 gift is 19.2K, which is exactly 10 min of income at 32/s.
    - The goal card switches to "Pen full. Buy Pen Space" (120 coins), which is now reachable. Not a gate failure.

13. **Note (tooling, not counted):**
    - `ContentProvider:PreloadAsync` reports 17 of 19 SurfaceAppearance ColorMaps and 11 of 17 TextureIDs as Failure. But every creature I looked at renders with its texture, so this looks like a Studio false negative. Art should still check the Crystal and Storm creatures on a device (I didn't visit those islands).
    - `screen_capture` does not draw the default ProximityPrompt UI. I confirmed the prompts through `PlayerGui.ProximityPrompts` (adornee and text) and by buying with a real E press.
    - The `rbxassetid://203785492` console noise is a Studio plugin, as before.

## What passed

- **First tame:** real left-mouse hold on the reserved Puff Bun, aim-assist locked on, one hit, then "Tame 3 to unlock the Sky Ladder". The pen showed 1/8 and income +1.5/s.
- **Upgrade:**
  - I walked from spawn to the Fire Rate stand with D and W: 5 studs from the anchor.
  - The board turned green when affordable, and the prompt was "Buy / Fire Rate 25" on E.
  - A real E key press took coins from 80.75 to 58.80 (25 spent plus about 3 s of income). FireRate went from 1 to 2, and the next cost shows 40.
- **Pen income:** 32.32 coins/s measured server-side over 10 s, against 32/s reported. The HUD shows "+32/s".
- **Sky Ladder:** Sugar Shelf (Candy) unlocked automatically at 3 tames. The Plot1 pad and Meadow gate "Unlock Sugar Shelf" prompts switched off.
- **Walk to Meadow:** once on the bridge, there's no gate and no toast. See issue 2 for the fence snag before it.
- **Prompts at props:** I stood within 5 to 6 studs of each prop and the prompt showed there.
  - DailyGift (197, -24)
  - Rebirth (153, -24)
  - Index (197, 24): E opens the Creature Index.
- **HUD panels:** I opened and closed Index, Daily, Shop, Settings and Rebirth with real clicks and screenshotted each one.
  - No emojis, no "bot" wording, no internal IDs.
  - Contrast is readable everywhere.
  - The close X is clear of the content.
  - The Daily claim with a real click gave +19.3K and the button changed to "Come back tomorrow".
- **Console:** no game errors apart from issue 3, plus the expected in-memory store notice.
- **Lune:** `lune run tests/run.luau` ran 430 tests with 0 failures.

## How I tested (honest limits)

- **Real input:**
  - mouse aim and fire for the first tame
  - keyboard walking to the stand and across the bridge
  - E key presses for the upgrade purchase and the Index board
  - mouse clicks on every side button, panel close, the Daily claim and the Shop scroll
- **Scripted, with reasons:**
  - Tames 2 to 14 were client `FireShot` calls at the nearest Meadow creature. Wild creatures move faster than the tool can re-aim, at 1 to 4 s per round trip.
  - I moved the avatar to the Rebirth, Index and Daily props server-side to check prompts and screenshots, and to look at Sugar Shelf.
- **Viewport note for future runs:** the input tool's y coordinate is the GUI space below the top bar. Click at the creature's `WorldToViewportPoint` y minus 58. My first 3 clicks missed because of this. The 64.6 s timing from those attempts is discarded.
- **Phone:** judged from a Lune probe of `Layout.hud` at iPhone 14 (landscape and portrait), iPhone SE landscape and iPad landscape. There were no rect overlaps.
- I stopped Play at the end and did not save the place.

## Timings

| Measure | Result |
| --- | --- |
| Spawn (`LoadCharacter`) to first tame, real mouse | 6.5 s server-side, including 3 tool round trips. Game-side it's one hit. PASS (under 20 s) |
| First creature distance at spawn | 14 studs, front-left, visible in frame 1 |
| Hits to tame a Common | 1 |
| Spawn to Fire Rate stand (keyboard) | under 1 s of input (D 0.55 s, W 0.15 s) |
| Pen income | 1.5/s after 1 tame. 32.3/s at 8/8 (10 s sample) |
| Bridge (x 143) to Meadow (x 19) | about 8 s at 16 studs/s. Spawn to bridge is about 3 s if you don't hit the fence (issue 2) |
| Scripted tames | 14 in 25 s (Candy unlocked at 3) |
| CreatureStepMs (server) | 0.44 to 0.49 ms with 47 to 52 live creatures |
| Server physics | 60 FPS |

## Cameron's phone check (published private game)

1. Fresh profile, phone, landscape:
   - Is the glowing creature in view at spawn without moving?
   - Tap and hold on it and time spawn to tame. It must be under 20 s.
2. Turn right to the 4 stands:
   - Can you read every board's name **and price**, or do they overlap each other or the coins bar (issue 1)?
   - Walk to Fire Rate. Does a Buy prompt appear? Does tapping it take 25 coins and show Lv 2?
3. Walk straight from spawn toward Meadow (the bridge with the big green island). Do you get stuck on the pen fence or the bridge post (issue 2)? The bridge itself should have no gate or popup.
4. Daily chest, Rebirth stand and Index board: does a prompt appear at each? Does the Index one open the Index?
5. Are the creatures in colour on Meadow and Sugar Shelf? If you get to Glassreach or Thunderhead, check those too.
6. Side buttons in landscape:
   - Is Rebirth at the top next to Index (issue 7)?
   - Open every panel. Can you reach the Rebirth button without scrolling (issue 4)?
   - Is the X easy to hit with a thumb?
   - Does the paint meter stay clear of your fire thumb?
7. Save:
   - Note your coins, pen count, Fire Rate level, tames, Index entries, and whether Sugar Shelf is unlocked.
   - Leave, wait 60 s and rejoin. Everything should match, with coins equal or higher.
   - Claim the Daily gift, rejoin, and check it still says "Come back tomorrow".
   - Rejoin on PC and check it's the same profile.
8. Open the dev console (type /console in chat). There should be no "IN-MEMORY STORE" warning and no red errors. The LogProgressionEvent line (issue 3) is expected until it's fixed.
9. Is the frame rate smooth on Meadow with about 50 creatures around?
