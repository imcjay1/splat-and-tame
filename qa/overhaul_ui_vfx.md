# UI and VFX overhaul: independent test

Date: 10 Dec 2026. Build: `main` at 3cc73d6, synced into Studio (studio 92bee5f9). One Play session as one profile on PC, with a 1482x655 viewport (Studio desktop scale 0.83). I used the dev hooks `grant`, `unlock`, `forceRare` and `flock`. The checklist is `docs/ui_vfx_spec.md` section 8.

## Verdict: FAIL

One blocker. After the first Rare-or-better reveal, every later tame card is broken for the rest of the session (issue 1). In a Secret reveal you never see the SECRET word, the name or the odds. Two majors sit beside it: the Secret banner text is unreadable (issue 2), and Low effects barely cuts the particles (issue 3).

Most of the overhaul works. The HUD, panels, motion system, Golden Flock, ambient effects, stand cards, music ducking and the hold-to-rebirth button all work as the spec says. Fix issues 1 to 4 and re-run the reveal and celebration checks.

Lune: `lune run tests/run.luau` gives 692 passed and 0 failed. Grepping `src/` for characters at U+2000 and above finds nothing (no emoji or decorative symbols).

## Issues

1. **Blocker: the tier card grows taller than the screen after any shine, and stays broken.** (Builder C `Cinematics.luau`; Builder A `UiKit.luau` `Ui.shineLayer`)
   - Steps: `forceRare TempestWhale` (or AuroraRay), then tame any creature. Watch the card at about 5.5 s. Then tame a plain Common.
   - Expected: the card fits on screen, with SECRET, the name, the odds and "Tamed by".
   - Seen:
     - The AuroraRay card measured 368x802 screen px on a 655 px viewport, with its top at y -0.7.
     - The TempestWhale card measured 335x730. Its `ShineLayer` frame is 503 px tall, and the tier row sat at y 651, under the bottom letterbox.
     - On screen the card fills the space between the letterbox bars, with only the icon at the top and the Skip button. There's no readable SECRET, name or odds.
     - The next Common tame drew a 368x508 card with its top at y -115, off the top of the screen. Before the first Secret, the Common card was normal.
   - Cause: `Ui.shineLayer` parents a `Size (1, 1)` Frame into `SplatCinematic.Root.CardHolder.Card`. That card is a CanvasGroup with a vertical `UIListLayout` and `AutomaticSize.Y`, so the layer becomes a list row and inflates the card. `shineLayer` reuses an existing layer, so the damage stays until rejoin. Every tier with a card shine (Rare and up, per 5.1 and 5.2) triggers it.
   - Fix: keep the shine layer out of the list. Give it `UIListLayout`-proof placement (put it on the holder, outside the card's layout, or in a non-layout overlay sibling), or set `layer.LayoutOrder` and exclude it with a wrapper frame. Then re-test Rare, Epic, Legendary, Mythic and Secret, plus a Common after each.

2. **Major: the Secret announcement banner text can't be read.** (Builder C `Banners.luau`)
   - Steps: tame a forced TempestWhale or AuroraRay, then look at the bottom banner after the reveal.
   - Expected: white `heading` text on the aurora face (5.4).
   - Seen: "You tamed Tempest Whale. The whole sky changed colour." in near-black text on a near-black navy face with a purple border. It happened in both Secret reveals. The tier text colour is probably taken from Secret's `base` (0x1B1B2F), which section 1.1 forbids.
   - Other banners are fine. "Pen full. Follow the beam to Pen Space." reads well.

3. **Major: Low effects keeps about 90 percent of the particles.** (Builder D `CreatureFx.luau`)
   - Steps: Settings, Low effects on. Sum `ParticleEmitter.Rate` over enabled emitters in Workspace before and after, at Home with wild creatures nearby.
   - Expected: 40 percent or less (checklist 6.4, x0.4).
   - Seen: the total went from 91.8 to 83.0 per second.
     - `AmbientBox` went from 8 to 3.2 and `PenSparkles` from 7 to 3, so those scale correctly.
     - The emitters baked into creature templates don't scale at all: `Voltstripe.FxSparks` 38.4 (an Uncommon), `Shardhorn.FxSparkles` 24, `Nimbusneck.FxMist` 14.4. These make up 84 percent of the live rate.
     - The blur also stayed at Size 12 with the panel open after Low effects went on (spec: 0).

4. **Major: the island-unlock ribbon plays on top of the rebirth celebration.** (Builder C `Celebrations.luau`)
   - Steps: rebirth with at least 3 tames, using the hold to rebirth.
   - Expected: the 2.2 s rebirth stack on its own. Other celebrations queue behind it.
   - Seen: islands reset and Candy re-unlocks at once. The "New island unlocked: Sugar Shelf" ribbon drops in at the same moment, overlapping the "REBIRTH" word, with confetti from both.

5. **Minor (needs a clean re-check): reveal framing.** (Builder C `Cinematics.luau`)
   - Mythic freeze shot, a Halo Ram forced onto a Puff Bun next to the Egg Shop: the right half of the frame was a flat white blocky wall at close range. Nothing solid was there afterwards, so it was almost certainly the revealed Halo Ram's own fleece. The framing distance looks like it was set for the small creature it replaced.
   - AuroraRay fake-out shot: the frame centred a nearby Mudlet with the silhouette over it. The tamed creature wasn't clearly on screen.
   - Fix: frame using the revealed model's bounding box.
   - The camera never ended up inside the Egg Shop. Durations are within spec: the Mythic HUD returned at about 6.9 s; the Secret card arrived at 5.7 s and the HUD returned at about 8.8 to 9.0 s.

6. **Minor: the paint meter still sits across the avatar, and lingers.** (Builder A `Hud.luau`, `Layout`; carries over test 2 issue 8)
   - The meter centre is at about 55 percent of the screen height, straight across the avatar's torso in third person.
   - It also stayed up with an empty bar ("Common Puff Bun") long after the tame, across several captures, instead of hiding 0.6 s after losing the aim target.
   - The rarity chip, the segment dividers (4 for Glimmerhorn, Epic) and the name look right.

7. **Minor: coin float text lands on top of the coin amount.** (Builder A `Hud.luau` lines 806 and 839)
   - "+13", "+2.5M" and "+1/s" floats spawn at the pill centre and drift over the number, so the amount is unreadable for about 0.7 s every time. Seen in most captures after income started.
   - Floats are on `SplatFx` (DisplayOrder 40), so they also draw over open panels and the scrim, and they keep firing while the HUD is hidden in cinematics ("+400K/s" and "+1" floating in empty space during the Secret reveal).
   - Fix: spawn them under the pill or the income sub-pill, and skip them while `Hud.setHidden(true)`.

8. **Minor: overlaps near the coins pill.** (Builder C)
   - The Common tier card's top edge covers the bottom of the coins pill and the income sub-pill (the card top sits at about 19 percent of the screen height).
   - The island-unlock ribbon (28 percent from the top) covers the income sub-pill and the first toast row. In the Sugar Shelf unlock capture, the "Your daily gift is ready" toast is half under the ribbon.

9. **Minor: truncated labels.** (Builder B)
   - Index: the "NEW" pill on a found cell shows "N..." (`Panels/Index.luau`).
   - Shop, Boosts tab: the title "Luck Boost (30..." is cut.
   - Daily: day 4 "Cand..." and day 7 "Prism..." (the pod names don't fit the 76 px tiles).

10. **Minor: a held fire button keeps firing for ever. This explains the "tamed with no input" report.** (Builder D `BlasterController.luau`)
    - Nothing in code fires or moves the player by itself:
      - The server AutoTag loop needs the AutoTag pass, which this profile doesn't own.
      - With a server-side `FireShot` logger, no shots arrived while no button was held (0 shots between 19737.5 and 19754.8, and 0 after the final release).
    - But `mouseHeld` is only cleared by `InputEnded`. There's no `WindowFocusReleased` reset.
      - With the left button held in the world, shots went out about 2 per second for 86 s.
      - Aim assist tamed a Puff Bun that wandered under the cursor while I wasn't aiming at it (a hit on uid `c_test_53`).
    - If Studio loses focus with the button down, or any tool or person leaves it held, creatures get tamed "on their own".
    - Fix: clear `mouseHeld`, `padHeld` and `touchInput` on `UserInputService.WindowFocusReleased`.
    - Input I did not send (client `InputBegan`/`InputEnded` logger): a focus gain plus a right mouse button press and release at 19720.0 to 19722.4, and a focus loss at 20189.2. Someone else touched this Studio window during the run. The test 2 run also saw W and E held from another source.

11. **Minor: the Tempest Whale is just over the pen size cap.** (Creatures; Economy owns the scale numbers)
    - Pen bounding boxes:
      - TempestWhale 5.3 x 3.9 x 7.6 studs (cap 7)
      - AuroraRay 6.6 x 4.2 x 4.9
      - HaloRam 4.9 x 8.9 x 7.0 (Mythic; the height includes the halo)
    - All three stay inside the fence, and the pen no longer washes out white.
    - The Halo Ram now has all 78 parts, so test 2 issue 1 is fixed.

12. **Polish: Daily.**
    - Day 1's breathe ring is clipped by the content's left edge.
    - There's no dotted path between the tiles (4.4).
    - The lower half of the window is empty.

13. **Polish: Rebirth.**
    - The After card's rays spill past the card and out of the panel's right edge.
    - The hold button's glow ring overlaps the progress bar.
    - An early release never shows the 0.2 s drain. `resumeRender` rebuilds the button straight away, and the panel rebuilds about once per second while coins tick, so the fill just snaps to 0.
    - The hold itself works (see below).

14. **Polish: the goal card.**
    - At spawn the FirstTame goal's icon tile is an empty dark square. Later goals show their icons (plus, blaster, pen).
    - "Buy Fire Rate at the glowing stand" completes on any upgrade (`Goals.luau` checks any level above 1). I bought Range and the goal completed.

15. **Polish: the Shop "MOST POPULAR" ribbon** clips the end of the "2x Coins" title.

16. **Polish: fallback icons.** Pod icons in the Pod Shop are plain white ovals with no tint. The spec's fallback is a circle in the tint colour. Otherwise the shape fallbacks look intentional: book, gift, bag, cog, arrows, fence, bird, clover, clock, crown, blaster and the cloud.

17. **Observations.**
    - `musicCandy` is still `IsPlaying` at volume 0 after leaving Candy (test 2 issue 15 carries over).
    - A new asset id, `140491847094102`, logged "Asset content representation is being generated" three times after the Secret tames.
    - `PenCoin` billboards are created fresh every second (not pooled), but they clean up: only 1 is live at a time.
    - Crystal snow and Storm rain are hard to see with the fallback sparkle texture. That's expected until the art lands.

## What looks good, by section

1. **Intro.**
   - The logo, "Click to play" with its breathing ring, and the iris wipe into the game all work. The HUD is visible outside the closing circle.
   - The intro ScreenGui is removed afterwards, and there are no console errors.
   - Not seen: loading had already reached 100 percent before my first capture, so I didn't see the bar fill or the tips rotate. The tip "Tag creatures with paint to tame them" and the "Kaizen Games" line exist, both faded out by the prompt stage.
2. **HUD.**
   - The coin roll-up works (5.1K to 5.3K over about 0.2 s), and so does the income sub-pill.
   - Side buttons:
     - Hover lift is exact: UIScale 1.05 and Face y -2.
     - Press is exact: UIScale 0.92 and Face y +3.
     - The Daily badge appears when claimable. Rebirth turns gold with a badge and a breathing ring when affordable.
   - Chips:
     - The flock chip goes idle, then red warning (T-10), then gold active with a draining bar.
     - The pen chip turns red at "Pen full" and the pen "+1" float works.
     - Text is on one line. The smallest text on screen is 11 px (side labels) and the chips are 13 px.
3. **Panels.**
   - Open motion matches spec: scale 0.88 to an overshoot of 1.015, then 1.00; y +18 to 0; blur 0 to 12; fade in about 0.13 s.
   - With Reduce motion on, open is a 0.15 s fade only, with no scale or slide.
   - Close fades to 0 and the blur drops to 0.
   - The scrim covers the full screen, including the top inset strip (test 2 issue 12 fixed).
   - The close X is built from frames and measures 56.4 screen px.
   - Toasts sit above panels and wrap to 2 lines ("Daily gift claimed. Come back tomorrow.").
   - The tab pill slides in 0.2 s with decel. I couldn't measure the content fade, because my sampler held a stale reference after the re-render.
   - Each panel:
     - Index: island tabs plus Rares, set progress card with gradient bar, silhouettes and the detail popover all work.
     - Shop: 2 columns, gold-bordered pass cards, both ribbons, and "Coming soon" with the price caption.
     - Daily: lifted gold "today" tile, then the claim sequence with a coin burst, confetti, check stamp and countdown "Next gift in 30:12".
     - Rebirth: the hold fills linearly over about 1.2 s and fires. I went from x1 to x1.5.
     - Settings: every toggle slides, and Low effects and Reduce motion both apply live.
     - Pod Shop: clean.
   - Not reached: Offline (needs a rejoin with saved data) and Unlock (all gates were already open).
4. **Celebrations.**
   - The Common card slides in. White text was confirmed on the card face (the purple look in one capture was the CanvasGroup mid-fade).
   - Coin fly-to and the island-unlock ribbon work.
   - Mythic and Secret close the open panel instantly, hide the HUD, letterbox, desaturate and fake out with edge glow, and come back on time. Skip shows.
   - The rebirth stack plays "REBIRTH x1.5" with rays.
5. **World VFX.**
   - Muzzle star, ground splats on a miss (cylinder fallback stickers in `BlasterStickers`) and the Epic ground ring (Glimmerhorn) all show.
   - The Golden Flock now reads clearly gold: `FlockGold` Highlight fill 0xFFD54A at 0.45 with a 0xFFF3B0 outline, gold trail, glints, light, and the `SplatFlockTint` warm sky. Members read gold at about 60 studs (test 2 issue 2 fixed).
   - Ambient per island, on desktop:
     - Candy: sprinkles 4 x 5.5 plus twinkles 4.
     - Crystal: snow 26.4 plus glints 3.5.
     - Storm: rain 160.
     - Lightning struck 8.1 s apart with 3 bolt beams.
     - The island swap crossfades.
   - Stand cards are clear of the stand art with the price visible: green when affordable, red when not, and a gold stroke on the goal stand (test 2 issue 5 fixed).
   - Not verified: creature-hit stickers, hit flinch, flee dust and sweat, the tame bubble look, projectile trails, the Legendary haze and the Secret sky ribbons. They were too fast for the 1 to 5 s capture latency, or I didn't get a usable frame.
6. **Pen life.** Creatures sit inside the fence. Income "+N" pops appear every second. The Halo Ram and the whale are readable rather than a white blob. I didn't catch an arrival landing on camera.
7. **Audio.**
   - All 14 Sound instances report `IsLoaded = true`, and there are no audio errors in the console.
   - Music ducks during reveals: `musicMeadow` went from 0.30 to 0.18 within 0.6 s and came back to 0.30 about 4 s after the reveal, in both Mythic and Secret.
8. **Performance.**
   - The client render rate is capped at 15 fps (66.7 ms) in this session no matter what is on screen. An empty-sky view gives the same 66.7 ms (p50 66.8, p95 68.2) as Storm with the flock (p50 66.7, p95 68.8, max 82.1). That points to Studio throttling the viewport, so render frame time can't be judged here.
   - Under that load: Heartbeat ran at 54 per second and physics at 58 FPS, with 4 flock members, 52 live creatures and 21 enabled emitters at 253 particles per second. Instances were 150,749, and Studio total memory was 5.5 GB.
   - Pools held steady: 0 stickers after the fade, 6 BlasterEffects parts and 22 SplatFx descendants.
   - Needs a real-device or focused-window run.

## Device coverage (what I could not emulate)

- I couldn't switch the Studio device emulator through the tools. Everything visual was judged at PC 1482x655 only.
- At the spec sizes I probed the maths with Lune (a script kept outside the repo; `Layout.compute`, `Layout.hud` and `PanelModels.windowSize`):
  - iPhone 14 portrait: one centre column; the chips (176x46) sit at y 182 and 238; the window is 366x640.
  - iPhone 14 landscape: the chips are 168x44 and the window is 564x366.
  - iPhone SE landscape: scale 0.79 and a 504x450 window.
  - iPad portrait and landscape: a 620x600 window.
  - Desktop 1280x720: a 640x540 window.
  - The Lune layout tests confirm no HUD overlaps at these sizes.
- Chip text on a phone: "Golden Flock in 9:47" needs 113 design px at 14 px (BuilderSans ExtraBold, measured with TextService). About 114 px is available in a phone-landscape chip, so it fits on one line with about 1 px to spare.
- Not checked on any touch layout: the truncation issues (9), the tier card (1), and the Daily and Rebirth panels at phone heights.

## Screenshots (descriptions)

1. Intro: logo on a pastel sky, with "Click to play" and a gold breathing ring.
2. Iris wipe: the sky circle shrinking, with the HUD visible outside it.
3. HUD at spawn: goal card with an empty icon tile, a "0" coin pill, the Fire Rate stand card with "25 coins" in red, and the flock and pen chips.
4. Shop: blurred backdrop, pink header, 2x2 pass cards with gold borders, MOST POPULAR touching "2x Coins", and BEST VALUE on VIP.
5. Shop Boosts tab: "Luck Boost (30..." truncated.
6. Index: Puffmeadow tab, set card, 4 silhouettes. Later a found Puff Bun with "x4" and a "N..." pill, and the detail popover.
7. Common tame: COMMON card (mid-fade), the coin fly-to around the avatar, and "+1/s" over the coin number.
8. Sugar Shelf unlock ribbon over the coins pill, with the daily toast half covered.
9. Paint meter "Epic Glimmerhorn" across the avatar's torso.
10. Stands: four stands with pills; the Fire Rate card in gold with a green price; the toast "Range level 2" after buying.
11. Daily before the claim (the ring clipped on the left, truncated pod names). Then the claim: coin burst, confetti, check, two-line toast.
12. Settings: five rows with toggles, and a "+13" float over the panel header.
13. Flock: warning chip in red; active chip in gold with a bar; a gold Emberbrush close up with other gold members far off.
14. Mythic freeze: letterbox, silhouette, and a white fleece wall filling the right half.
15. Secret: a full-height card with only the whale icon and Skip. Afterwards the unreadable dark banner at the bottom.
16. AuroraRay fake-out: letterbox, purple edge glow, desaturated Meadow, with a Mudlet centred under the silhouette.
17. Pen full: red chip, warning toast, and the readable teal guide banner.
18. Rebirth panel: x1 to x1.5 cards, keep and reset lists, hold button. Then "REBIRTH x1.5" overlapped by the Sugar Shelf ribbon.
19. Pen overview: whale, Halo Ram and bunnies inside the fence.
20. Candy, Crystal and Storm views, with the ambient effects only faintly visible (fallback textures).
21. Pod Shop: 4 rows with white oval icons and green Buy buttons.

## How I tested (limits)

- The MCP `execute_luau` tool resets `CameraType` after every call (the Assistant logs say so). When a reveal starts during a long-running call, the reveal saves "Scriptable" as the previous camera and restores to it. That left the camera parked at the home pen twice.
  - With no tool call overlapping the reveal (the AuroraRay run), the camera returned correctly to Custom behind the player.
  - So I'm not reporting the stuck camera as a game bug.
- Tames: one real-mouse tame (aim assist), then client `FireShot` remote calls from a script, the same as tests 1 and 2.
- Captures arrive 1 to 5 s after the call, so fast VFX and exact reveal beats were sampled by script (camera, FOV, HUD alpha, music volume, card visibility every 0.1 s) rather than seen.
- Panel motion timings came from per-frame samplers. Tier cards were measured with `AbsoluteSize` and `AbsolutePosition`.
- I stopped Play at the end and did not save the place. No game scripts were changed. The only test setup was the dev hooks, client-side camera bindings and loggers, and my own character teleports.

## Re-check list

1. Rare, Epic, Legendary, Mythic and Secret cards fully on screen, then a Common card after each.
2. The Secret banner text in white.
3. Low effects at 40 percent or less, counting the template Fx emitters.
4. The rebirth stack with no unlock ribbon on top.
5. Reveal framing around big rares.
6. `WindowFocusReleased` clears held fire.
7. Phone emulation of the Daily, Shop and Index truncations.
8. Frame time on a focused window or a real phone.
