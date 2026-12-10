# Test 1: core loop (independent tester)

Date: 10 Dec 2026. Build: `main` at f84eb53, synced into Studio (studio 92bee5f9). Played as a fresh profile (dev hook `reset`), PC, 1199x655 viewport.

## Verdict: FAIL

The core loop works on the server (tag, tame, pen income, upgrade purchase, Sky Ladder unlock), and the first tame is under 20 s. A real player cannot buy an upgrade, though: every upgrade stand board and Buy prompt is built at world origin (0,0,0), not at the stand. The Daily chest, Rebirth stand and Index board prompts are at origin too. "One upgrade at a stand" fails in real play, so the gate fails.

## Issues

1. **Blocker: stand boards and prompts are at world origin, so no upgrade can be bought at a stand.** (Interface; Orchestrator for streaming settings)
   - Seen: I stood 4 studs from Plot1 FireRateStand. No board and no prompt appeared. `StandAnchor.Position` is `0,0,0` for all 32 stands on all 8 plots. The `InteractAnchor` for DailyGift, Rebirth and Index on every plot is also at `0,0,0`. Only the Sky Ladder pad's anchor is correct, because it is a Part, not a Model. On Meadow (which is centred on the origin) a half-buried "Paint Power Lv 1 / 60" board floats in the middle of the creature field (see screenshot 8).
   - Cause: `Workspace.StreamingEnabled = true` and the stand models use `ModelStreamingMode.Default`. `Stands.attach` and `Interact.anchorFor` call `GetBoundingBox()` as soon as the tag arrives, before the model's parts have streamed in, so the box is at the origin with size 0.
   - Repro: reset, spawn on Plot1, walk to the blue stands. You get no prompt. In the client command bar: `workspace.Plots.Plot1.Stands.FireRateStand.StandAnchor.Position` returns `0,0,0`.
   - Proof the server side works: calling `BuyUpgrade("FireRate")` from 4 studs away returned `Ok`, level 1 to 2, and took 25 coins.
   - Knock-on: the goal card then says "Pen full. Buy Pen Space", which nobody can do.
   - Fix options: use `model.WorldPivot` / wait for `PrimaryPart` before placing the anchor (Interface), or set these models to `Atomic`/`Persistent` streaming (Orchestrator). Ideally both.

2. **Major: 12 of 19 creature textures fail to load, so creatures render grey/white.** (Art; Orchestrator owns uploads)
   - Seen: `ContentProvider:PreloadAsync` on every `TextureID` in `ReplicatedStorage.CreatureModels` gives Failure for AuroraRay, Emberbrush, Glimmerhorn, Gumdrop, HaloRam, Mudlet, PuffBun, Sherbet, Sugarflick, Taffycat, TempestWhale and Tundrabell. Success: Frostnip, Glacier, Nimbusneck, Shardhorn, Stormmane, Thunderpaw, Voltstripe. All four Meadow starters are in the failing set, so a new player's first island is all grey voxel blobs. The Index icons are in full colour, so the 3D models don't match the icons.
   - Likely cause: textures are still in moderation, or they were uploaded by a different creator than the experience owner. Check them in the Creator Dashboard.
   - Repro: Play, look at any Meadow creature. Or run the PreloadAsync check above.

3. **Major: the Meadow gate to Sugar Shelf sits on Plot1's bridge.** (Orchestrator: map)
   - Seen: `Islands.Meadow.Gate` (IslandId `Candy`, 10x1x10, at `63,0.6,0`) sits on the walkway from Plot1 to Meadow.
     - Before 3 tames, walking to Meadow pops a red "Sugar Shelf needs 3 tames" toast mid-bridge.
     - After unlock, the same walk teleports you to Sugar Shelf. Position log: x=72 on the bridge, then `-4,73,-107` 0.5 s later.
     - Trying to walk back to the plot from Sugar Shelf walked me off the island edge, and I respawned at home.
   - Only Plot1 is affected (the other bridges are at other angles).
   - Repro: Plot1, hold W toward Meadow for 9 s.

4. **Major: `Layout.hud` returns the toast row count as `sideRows`, so the side buttons use the wrong grid.** (Interface)
   - Seen: in `src/Client/UI/Layout.luau`, `local rows = 3` (toasts) shadows the earlier side-button `rows`, and the return uses `sideRows = rows`. `Hud.luau:146-147` uses `sideRows` to place buttons.
   - Results from a Lune probe with 5 buttons:
     - PC: the rect is 1 column of 5, but you get 3+2 in 2 columns. That's the Index/Rebirth, Daily/Settings, Shop grid in every screenshot.
     - iPhone 14 landscape: computed 2 columns, actual 3.
     - iPhone 14 portrait: computed 1 column, actual 3 (x 8 to 192), which runs under the toast column (x 72 to 382, y 311 to 405).
   - `ui_layout.spec` passes because it only checks the `side` rect, never `sideRows`.
   - Repro: `lune run` a script that calls `Layout.hud(Layout.compute(390,844,true),5)` and compare `sideRows` with `side.h`.

5. **Major: the first-tame creature is hidden behind the player's own avatar at spawn.** (Orchestrator: StartSpawnZone placement; Creatures)
   - Seen: the reserved Puff Bun spawns about 15 studs straight ahead. From the default camera it projects to screen (591,323), which is the middle of the avatar's back. The goal card says "Tag the glowing creature" and the first screenshot shows no creature at all. It only shows once you move (ring and "Puff Bun" meter visible), and even then it's mostly covered.
   - On top of that it renders grey (issue 2), on a grey/white spawn area.
   - Repro: reset, `LoadCharacter`, take a screenshot.
   - Fix: offset StartSpawnZone 30 to 45 degrees to one side, or raise it, so it's in clear view.

6. **Minor: the close X overlaps content.** (Interface) In Settings and Shop it sits over the top-right of the first row. In Index it covers the top of the scrollbar.

7. **Minor: the Shop is a placeholder.** (Economy for copy in `Config/Products.luau`; Commerce not built yet)
   - All four items say "Coming soon" with no prices.
   - The Auto Tag text "Tags the nearest creature in range while the player stands still." reads like a spec. Player copy should say "while you stand still".

8. **Minor: empty space and duplication in panels.** (Interface)
   - Daily: the "Day 1" heading repeats the highlighted tile, the 4+3 grid leaves a hole, and the bottom quarter is empty.
   - Rebirth: the bottom third is empty.
   - The coins pill is 260 px wide with the number left-aligned, so the right half is empty.

9. **Minor: Rebirth is the loudest button for a zero-coin player.** (Interface) It's bright orange and in the top row next to Index, but it costs 1M. This is partly a result of issue 4.

10. **Minor: the paint-meter rect overlaps the reserved fire thumb zone on every touch layout** (iPhone landscape, portrait, SE, iPad; from the Lune probe). (Interface)

11. **Minor: there's no on-screen warning about the in-memory store, only the console box.** (Economy and data) This is fine for Studio. I'm noting it because the brief said a banner shows. It doesn't fail the gate.

12. **Observation: economy pace.** (Economy)
    - Commons take 1 hit.
    - Firing at the cap through the remote, I got 16 tames in about 20 s.
    - Pen was full (8/8) at about 3 min, with income at 58/s and 17.4K coins at about 6 min.
    - The Day 1 gift is 34.8K coins (10 min of income).
    - Not a gate failure. Check it against the first-minutes curve in the plan.

13. **Note:** the console shows `rbxassetid://203785492 ... Asset type does not match` three times. That ID isn't in the place or the repo; it's probably a Studio plugin. Not counted.

## What passed

- Tag and tame: the first tame worked with real mouse input (hold left button near the creature, aim-assist locks, one hit). The server registered it, the pen went to 1/8, a creature appeared in the pen, and the goal card moved on.
- Goal card: "Tag the glowing creature", then "Tame 3 to unlock the Sky Ladder" with a progress bar, then "Pen full. Buy Pen Space". The copy is clear, but see issues 1 and 5.
- Pen income: +1/s after the first tame. Server coins went 22.28 to 32.38 in 10 s, and the HUD ticked 33, 34, 35, 36, 37, 38 once a second.
- Upgrade (server path): BuyUpgrade FireRate returned Ok, level 2, minus 25 coins.
- Sky Ladder: Sugar Shelf (Candy) unlocked automatically at 3 tames. `islands` now includes Candy and the pad's "Unlock" prompt switched off.
- HUD panels: Index, Daily, Settings, Shop and Rebirth all open and close with real clicks. I saw no emojis, no "bot" wording and no internal IDs. Contrast is readable everywhere.
- Console: no game errors or warnings during the run besides the expected DataStore/in-memory notice.
- Lune: `lune run tests/run.luau` ran 357 tests, 0 failed.

## How I tested (honest limits)

- Real input:
  - keyboard walking (W/S/D)
  - mouse aim and fire for the first tame
  - mouse clicks on every HUD button and panel close
- Scripted, with reasons:
  - Tames 2 to 16 used `FireShot` from the client with a real uid and direction, at 2 shots/s. Wild creatures flee faster than the tool can re-aim the mouse (1 to 2 s per round trip), so real-mouse tagging of wild creatures was impractical. A human chasing them is a different case.
  - The upgrade used the `BuyUpgrade` remote because the stand prompt is unreachable (issue 1).
- Phone: I judged it from `Layout.luau` maths at iPhone 14 (landscape and portrait), iPhone SE and iPad, not on a device.
- Client FPS read 15 in Studio. The window was probably throttled in the background, so I don't trust that number. Check on a phone.
- Play was stopped at the end. I didn't save the place.

## Timings

| Measure | Result |
| --- | --- |
| Spawn (LoadCharacter) to first tame | 15.8 s, measured server-side, including about 4 tool round trips of 1 to 4 s each. Game-side it's one hit, so a person who can see the creature should be at 3 to 6 s. Under 20 s: PASS |
| Hits to tame a Common | 1 |
| Pen income after first tame | 1.0 coin/s (server 10 s sample), HUD ticks every second |
| Walk from Plot1 spawn to Meadow edge | about 8 s at 16 studs/s (if the gate doesn't teleport you, see issue 3) |
| CreatureStepMs (server) | 0.45 to 0.47 ms with 52 live creatures |
| Server physics | 60 FPS |

## Cameron's phone check (published private game)

1. Fresh profile, phone, landscape: can you see the glowing creature at spawn without moving? Time spawn to first tame. It must be under 20 s.
2. Walk to the four blue stands. Does a board show above each one, does a Buy prompt appear when close, and does tapping it buy Fire Rate and take 25 coins? (Expected to fail until issue 1 is fixed.)
3. Daily chest, Rebirth stand and Index board on your plot: does a prompt appear at each?
4. Creatures on Meadow (Puff Bun, Mudlet, Glimmerhorn, Emberbrush): do they show colour, or grey/white blocks?
5. Side buttons: tidy, nothing under toasts, Rebirth not shouting. Open and close every panel. Is the X clear of the rows? Can you tap everything easily with a thumb?
6. Save:
   - Note your coins, pen count, Fire Rate level, tames and Index entries, and whether Sugar Shelf is unlocked.
   - Leave, wait 60 s and rejoin. Everything should match, with coins equal or higher.
   - Claim the Daily gift, rejoin, and check it stays claimed.
   - Rejoin on PC and check it's the same profile.
7. Open the dev console (type /console in chat). There should be no "IN-MEMORY STORE" warning and no red errors.
8. Is the frame rate smooth on Meadow with about 50 creatures around?
