# UI and VFX overhaul: re-test

Date: 11 Dec 2026. Build: `main` at 6b1575b, synced into Studio (studio 92bee5f9). This re-tests the FAIL in `qa/overhaul_ui_vfx.md`.

Setup: one Play session as one profile on PC, viewport 1482x655. I used the dev hooks `grant`, `forceRare` and `flock`. To get a Mythic banner (only other players' rare tames show one), I fired a single `Announcement` "RareTame" event from the server with a fake userId. That changed nothing in the place or the scripts.

## Verdict: PASS WITH ISSUES

The blocker is fixed. The tier card stays the same size through Secret, then Common, then Mythic, then Mythic, and through 13 reveals in a row.

Low effects, the rebirth unlock ribbon, held fire, the floats, the HUD meter, the Pod Shop tints, the FirstTame icon, the Rebirth rays and drain, and the whale's pen size all pass.

One major remains: banner text is still too dark to read. The label colour is now right, but the cause was never the text colour. That and one new major, toasts showing during the reveal and naming the creature, should be fixed before the 18 Dec gate. Neither blocks play.

Lune: 733 passed, 0 failed (it was 692). No characters at U+2000 or above in `src/`.

## Results for the orchestrator's list

| # | Check | Result |
| --- | --- | --- |
| 1 | Tier card size after a Secret, then a Common, then repeats | **Pass.** See the table below. |
| 2 | Secret and Mythic banner legibility | **Fail (major, issue 1).** The label's TextColor3 is 0xFFFFFF with the stroke off, but the text renders dark. |
| 3 | No unlock ribbon on top of REBIRTH | **Pass.** No `UnlockRibbon` for 6 s after the hold completed; the stack ran 3.5 to 5.4 s. |
| 4 | Low effects at 40 percent or less | **Pass.** 137.2 to 43.4 per second (31.6 percent). Ambient 22.0 to 8.8, creature emitters 115.2 to 34.6. The blur is 0 on a fresh open with Low effects on. |
| 5 | Fire stops on focus loss | **Pass by code review, plus a live hold check.** I can't fire `WindowFocusReleased` from the tools. |
| 6 | "+N" floats under the pill, under panels, hidden in reveals | **Pass.** |
| 7 | Paint meter gone from the HUD | **Pass.** |
| 8a | Label truncation | **Partly fixed (minor, issue 3).** Index NEW and Shop titles fit. Three Daily tiles are still cut. |
| 8b | Daily ring and dots | **Pass.** |
| 8c | Rebirth rays and drain | **Pass** (the glow ring still overlaps the bar: polish). |
| 8d | FirstTame icon | **Pass.** A green paint drop on the goal tile at spawn. |
| 8e | Pod tints | **Pass.** Candy pods pink, Meadow and Prism green. The Pod Shop header icon is still an untinted white oval (polish). |
| 8f | Reveal framing on the Halo Ram | **Pass for clipping.** See below. |
| 9 | Tempest Whale pen size of 7 or less in any direction | **Pass.** |

### 1. Tier card

Card sizes were logged on every reveal by a per-frame watcher, in screen px on a 655 px viewport:

| Reveal | Card W x H | Top | Bottom |
| --- | --- | --- | --- |
| Common (first tame, icon row) | 368 x 328 | 149 | 477 |
| Secret, Tempest Whale | 379 x 328 | 232 | 560 |
| Common straight after | 368 x 124 | 125 | 249 |
| 5 more Common and Uncommon | 368 x 124 | 125 to 128 | 249 to 251 |
| Mythic, Halo Ram (x3) | 379 x 328 | 232 | 560 |

- No growth after a Secret or a Mythic.
- Every card fits between the letterbox bars.
- The Common card's top is now below the coins pill (y 125 or more; the pill ends at 69 and the income sub-pill at 86).

### 2. Banners

| Banner | TextColor3 | Stroke | Face |
| --- | --- | --- | --- |
| Secret ("You tamed Tempest Whale. The whole sky changed colour.") | ffffff | off (thickness 1, disabled) | CanvasGroup with a UIGradient 130e29 to 06050e |
| Mythic ("TestPlayer tamed a Halo Ram (Mythic). 1 in 5,000") | ffffff | off | CanvasGroup with a UIGradient 734560 to 580c30 |

On screen the Secret text is near-black on near-black, as before. The Mythic text reads as dark maroon on a darker face. See issue 1.

### 5. Held fire

Code (`BlasterController.luau`, `HeldGuard.luau`): the held state is released on:
- `WindowFocusReleased`
- `TextBoxFocused`
- a press swallowed by a GUI
- death, CharacterAdded and CharacterRemoving
- `setEnabled(false)`
- a touch object reporting End or Cancel
- a touch held 5 s with no input at all

Every frame it also drops `mouseHeld` when `IsMouseButtonPressed(MouseButton1)` is false. That guard alone ends the "button down for ever" case even if a focus event is missed.

Live: a 3.3 s left-button hold in the world fired shots for exactly the held window (21777.8 to 21781.1, about 2.2 per second) and stopped on release. The engine-state poll doesn't cut real holds short.

### 6. Floats

- The floats live on their own ScreenGui `SplatHudFx`, at DisplayOrder 15. That's under `SplatPanels` (20), so they no longer draw over open panels.
- They spawn at y 88 to 100, under the income sub-pill (y 61 to 86). The coin amount stays readable ("+1.2M", "-7.1K", "+37.4K/s").
- In the Mythic reveal the sampler counted 0 floats from 1.0 s (HUD hidden) to 7.2 s (HUD back).

### 7. Paint meter

- `SplatUI.Root.PaintMeter` still exists but is held hidden by `Hud.PAINT_METER = false`.
- The creature's head billboard is now the only paint indicator. It also hides once the creature is tamed, revealed or fleeing, which fixes the lingering bar.
- Note for the spec: this reverses spec 3.6, which removed the billboard and kept the HUD bar. Update `docs/ui_vfx_spec.md` so the next builder doesn't restore it.

### 8. Other fixes

- **Daily:** the Day 1 breathe ring is no longer clipped, and dot connectors now link the tiles.
- **Rebirth:**
  - The After card's rays are clipped inside the card.
  - Early release now drains visibly: the fill went 0.72, 0.40, 0.00 over about 0.2 s before the rebuild.
  - The full hold fills 0 to 1.00 in about 1.2 s and fires (x1 to x1.5).
- **Reveal framing:**
  - In both Halo Ram reveals the camera stayed in open ground next to the Egg Shop. There was no white wall.
  - The fake-out showed the silhouette in clear air.
  - During the card phase the card sits over the screen centre, so the creature is mostly hidden behind it; that's by design.
  - In the Secret shot-3 frame the whale wasn't visible (open meadow behind the SECRET word). I couldn't confirm the whale is framed during its orbit because of capture lag; re-check by eye.

### 9. Pen size

Measured on the model's own axes and on world axes (`PenFootprint` keeps the horizontal diagonal at 7 or less, so any wander rotation stays inside 7):

| Creature | Size (studs) | Horizontal diagonal |
| --- | --- | --- |
| Tempest Whale | 4.0 x 2.9 x 5.8 | 7.0 |
| Halo Ram (x3) | 4.0 x 7.1 x 5.7 | 7.0 |

The Halo Ram is 7.1 tall including the halo. That's within any sensible reading of the rule; flagged only because the cap was asked "in any direction".

## Issues

1. **Major (carried over, root cause found): banner text is darkened by its own face gradient.** (Builder C `Banners.luau`; the same pattern in `Toasts.luau`)
   - Steps:
     - Secret: tame a forced TempestWhale and read the bottom banner.
     - Mythic: another player tames a Mythic. To reproduce alone, from the Server datamodel: `game.ReplicatedStorage.Remotes.Announcement:FireClient(player, "RareTame", { userId = 1, displayName = "TestPlayer", creatureId = "HaloRam", rarity = "Mythic", finish = "None", oddsOneIn = 5000 })`.
   - Expected: white text on a coloured face.
   - Seen: near-black text (Secret) and dark maroon text (Mythic), though `TextColor3` is 0xFFFFFF.
   - Cause:
     - `SplatBanner.Root.Banner.Face` is a CanvasGroup. `skin()` calls `Ui.gradient(face, top, bottom, 90)` (lines 80, 86 and 94), which parents a UIGradient to the CanvasGroup.
     - A UIGradient on a CanvasGroup tints the whole composited group, so every child, the white label included, is multiplied by the gradient.
     - The contrast fix (`TierStyle.infoFace`, darkening the face toward black) darkens the text by exactly the same factor. Effective text is about 0x734560 on a near-black face for Mythic, roughly 2.5:1. Secret is worse.
   - Toasts use CanvasGroup rows too. "Your daily gift is ready" also rendered with dimmed text next to the Mythic banner.
   - Fix: put the gradient on a background Frame inside the CanvasGroup (under the text, the same as `Ui.surface`'s Face), not on the CanvasGroup itself. Then check a contrast ratio of 4.5 or more against the rendered colours, not the property values.

2. **Major (new): toasts already on screen stay up through big reveals and give the result away.** (Builder C `Toasts.luau` `setPaused`, `Cinematics.luau` line 465)
   - Steps: `forceRare HaloRam`, tame a Common, and watch the freeze and fake-out shots (0 to 3 s).
   - Expected: no toasts during the reveal; they resume in shot 5 (spec 5.2).
   - Seen: during the freeze shot, between the letterbox bars, the rows "Halo Ram tamed" and "Pen full. Release a creature or buy Pen Space. x2" sit over the silhouette. The creature's name shows before the fake-out has played.
   - Cause: `setPaused(true)` only queues new toasts. Rows already visible stay, and their timers stop (the Heartbeat returns early while paused), so they stay frozen on screen for the whole reveal.
   - Fix: on pause, hide (or fade) the visible rows and resume their timers afterwards. Make sure the tamer's own "<creature> tamed" toast is queued, not shown before `Cinematics.play` pauses.
   - Also: the "Rebirth 1 complete. Income x1.5" toast shows during the 2.2 s rebirth stack, just above the REBIRTH word. Spec 5.3 says "Toast after". That part is polish.

3. **Minor (carried over): three Daily tiles are still truncated.** (Builder B `Panels/Daily.luau`)
   - Steps: rebirth (or start a fresh track), then open Daily.
   - Seen: day 2 "10..." (10 min), day 4 "Can..." (Candy) and day 6 "30..." (30 min). Each label is a 52x22 box with `TextFits = false`.
   - "Prism" on day 7 fits.
   - Fix: allow two lines, use a smaller `micro` size for non-coin rewards, or short forms such as "10m".

4. **Minor (new): the Skip button overlaps the bottom of the Mythic and Secret card.** (Builder C `Cinematics.luau`)
   - Steps: any Mythic or Secret reveal; look at about 5 to 6.5 s.
   - Seen: the card bottom is at y 560, and `Skip` spans y 535 to 586 (centred, same x range). Skip covers the bottom 25 px of the card, where the "Tamed by" meta row sits.
   - Fix: raise the card (or its centre) by about 30 px for the tall cards, or move Skip to the bottom-right during the card phase.

5. **Minor (new): two tier words on screen when the card arrives.** (Builder C)
   - The big "MYTHIC" title stays at the top while the card's own "MYTHIC" plate is visible. Spec 5.2 says the title moves into the card's top row.
   - The card's plate also renders dark text on a dark plate (same CanvasGroup tint pattern, Card is a CanvasGroup), though it was mid-fade in my one capture.
   - Re-check once issue 1 is fixed.

6. **Polish:**
   - The Rebirth hold button's glow ring still overlaps the progress bar.
   - The Pod Shop header icon is an untinted white oval.
   - Clicking a side button while another panel is open closes the open panel instead of switching to the new one (a backdrop tap). Spec 4.1 says opening while another is open should crossfade. Low impact.

## Outside input (again)

The client input logger caught a second person driving this Studio window twice during the run:
- 21499.4 to 21535.3: a focus gain, right-mouse camera drags, about 40 left clicks, WASD, then a focus loss. This tamed 5 creatures (c_test_55, 1, 2, 15, 7) and filled the pen.
- 21842.6 to 21858.0: a focus gain, about 20 clicks, WASD and an E press. This tamed c_test_3.

Every press had a matching release, so this is a real person at the machine, not the game. It's the same pattern as the original "tamed with no input" report.

## Not re-checked this time

Ambient effects, the flock, stands, audio and performance were not re-run; nothing in this merge touched them apart from emitter budgets, which item 4 covers. Device emulation is still not reachable from the tools: all visuals are PC 1482x655.

Play is stopped and the place was not saved.
