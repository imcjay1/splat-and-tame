# UI and VFX overhaul: second re-test (real art in)

Date: 11 Dec 2026. Build: `main` at 8747b6c, which includes `qa/fixui2` and all 47 images wired in `Assets`, `FxAssets` and `AmbientAssets`. It was synced into Studio (studio 92bee5f9).

Setup:
- One Play session as one profile on PC, viewport 1482x655 (captures are 1920x848).
- Dev hooks used: `grant`, `forceRare`, `flock` and `unlock`.
- Banner tiers came from single fake "RareTame" `Announcement` events (userId 1) fired from the server.
- To hold transient particles still for a capture, a client script set `ParticleEmitter.TimeScale = 0` for a few seconds, then put it back to 1.
- Text legibility was measured from capture pixels: glyph fill (98.5th-percentile luminance) against the face (median) in each text box, as a WCAG contrast ratio.

Lune: 744 passed, 0 failed. No characters at U+2000 or above in `src/`.

## Verdict: PASS WITH ISSUES

Most of the list is fixed and the real art looks good. Banners and toasts at every tier are light and legible, the reveals hand off cleanly, Skip never covers the card, the rebirth toast waits for the stack, Low effects holds at about a third, and the UI art is crisp.

There are three new majors, none a blocker:
1. Side-button switching opens the wrong panel (always the button one row lower).
2. Hidden toasts leave their coloured shadow pills over Mythic and Secret reveals.
3. The SECRET title is unreadable on darker islands.

Storm rain is still invisible, and 15 of the new VFX images were still processing on Roblox's side during this run. Fix the three majors and confirm the images resolve before the 18 Dec gate.

## Results for the orchestrator's list

| # | Check | Result |
| --- | --- | --- |
| 1 | Banner and toast text renders light (pixels), every tier | **Pass.** See the table below. |
| 2a | Toasts hide during Mythic and Secret and come back | **Partly (major, issue 2).** The text and face hide (0.7 s to 7.3 s) and all 3 rows return at 7.5 s, but the rows' Shadow frames stay drawn as blank coloured pills. |
| 2b | "Rebirth complete" only after the celebration | **Pass.** The stack shows 1.8 to 3.6 s, the toast appears at 4.0 s, and no unlock ribbon plays. |
| 3a | Skip never overlaps the card | **Pass.** 0 overlapping frames across Rare, Epic, Mythic and Secret cards (per-frame watcher). |
| 3b | The MYTHIC/SECRET title fades before the card | **Pass.** The title fades 0.00 to 0.68 by 4.8 s and the card appears at 5.1 s, with 0 frames of both. |
| 4a | Daily labels not truncated | **Pass** (`TextFits` everywhere). "60.1M", "Candy" and "90.2M" auto-shrink to about 12 px next to 20 px values (polish). |
| 4b | Rebirth glow ring off the bar | **Pass.** |
| 4c | Pod Shop header icon tinted | **Pass** (pink, matching the Candy pod). |
| 5a | A side-button tap while a panel is open switches panel | **Fail (major, issue 1).** It opens the wrong panel. |
| 5b | A backdrop tap away from the buttons closes | **Pass** (window transparency 1, blur 0). |
| 6 | Real art everywhere | **Mostly pass.** See section 6. |
| 7 | Effects with real textures | **Partly verified.** See section 7. |
| 8 | Low effects with real textures | **Pass.** Idle 111.6 to 35.7 per second (32 percent); flock on Meadow 176.4 to 63.7 (36 percent). |

### 1. Text contrast measured from captures

| Surface | Text | Face | Contrast |
| --- | --- | --- | --- |
| Banner, Rare | #FCFFFF | #2C70D5 | 4.8:1 |
| Banner, Epic | #FFFEFF | #8640DF | 5.5:1 |
| Banner, Legendary | #D7DCD8 | #8F560F | **4.3:1** |
| Banner, Mythic | #FBFFFF | #D82579 | 4.7:1 |
| Banner, Secret (other player) | #FFFEFF | #5F41C3 | 6.9:1 |
| Banner, Secret (own) | #FFFEFF | #5C40BB | 7.2:1 |
| Banner, info ("Pen full. Follow the beam") | #FEFFFF | #26766D | 5.4:1 |
| Toast, good ("Puff Bun tamed", "Sugar Shelf unlocked") | #FFFEFF | #27843D | 4.7:1 |
| Toast, warn ("Pen full. Release a creature") | #FCFFFF | #A3660D | 4.7:1 |
| Tier card, COMMON plate | #E9EDF0 | #2E2F43 | 11.1:1 |
| Tier card, name | #FFFFFF | #392F76 | 11.4:1 |

Legendary is the one tier under 4.5:1: its text is off-white rather than white. It's bold heading text, where 3:1 is the large-text bar, so this is polish (issue 8).

### 6. Real art

What looks right:
- HUD atlas icons: book, gift, bag, cog, arrows, bird, fence, paint drop and plus. They're crisp, correctly cropped, and have no shape fallback underneath.
- The coin: gold with the splat emboss, on the pill, the stands and the price rows.
- Shop: the six product images (coin stack, Auto Tag blaster with gear, fence with plus, VIP crown, clover, clock). Both ribbons read well and MOST POPULAR clears "2x Coins".
- Index: the 9-slice rarity frames (grey, green, blue, purple) are clean with no stretched corners, and the `cell_bg_radial` glow sits behind each creature.
- The panel header pattern is visible as a subtle drip texture on every header.
- Rays behind the Daily "today" tile and the Rebirth After card.
- The confetti atlas: squiggles, triangles, moons and stars on the Index claim.
- The `splat_ui` blobs in the Secret shot 3.
- The Daily day 7 chest.

What needs work:
- **The `glow_soft` art isn't used on Shop cards.** Each product sits on a flat circular Frame (0xFFC93C at 0.78 transparency), which reads as a muddy brown disc (polish, issue 9).
- **The day 7 chest renders pale beige with low contrast.** Its tint is 0xFFFFFF, so that's the art itself. The spec calls for 0x6B4B3A wood and 0xFFC93C trim (art lead, polish).
- **The Daily day 4 "Candy" pod icon is teal,** while the Pod Shop draws Candy pods pink. The Prism pod is green in the Pod Shop, the same as Meadow (polish).
- **Elevation-3 panel window shadow.**
  - Under the window there's the solid 8 px offset shadow, then the `shadow_soft_9s` band.
  - The soft band ends in a hard horizontal edge about 20 px below the window: luminance steps from (29,68,49) to (35,77,57) at y 800 instead of fading.
  - Together they look heavier than the spec's soft drop. The slice or size of the soft shadow probably cuts off its fade (polish, issue 10).
- **The "Claim set bonus" button overlaps the progress bar.** On the Index set card, the button overlaps the right end of the progress bar, and its breathe glow spills past the card's left and right edges. After claiming, the "+10% income" float draws over the "+10% income" pill (minor, issue 6).

### 7. World effects

| Effect | How verified | Result |
| --- | --- | --- |
| Ambient petals (Meadow) | Seen | Real petal shapes. One petal drifted in front of the camera and blurred about a quarter of the screen (polish, issue 11). |
| Ambient sprinkles (Candy) | Seen | Pastel capsules, correct. |
| Ambient snow (Crystal) | Seen | Real snowflake shape, but hard to see white on the near-white floor (polish). |
| Storm rain | Properties | **Not visible (major, issue 4).** |
| Lightning | Instances | Strikes 10.9 s apart, each spawning a bolt Beam with `amb_lightning_bolt`. Visible only 0.15 s, so not caught on camera. |
| Ground splat decal | Seen | Magenta splat with droplets, crisp. |
| Creature splat | Seen | Seen on a Mudlet. |
| Epic ground ring | Seen | Real `vfx_ring`. Purple on Storm, near-white and faint on Meadow grass (polish). |
| Smoke puff | Seen | Soft grey puffs. |
| Sparkle 4-point | Seen | Crisp on aura and flee bursts (frozen frame). |
| Flock glint | Instances | `sparkle_4pt`. |
| Secret aurora ribbons | Instances | 5 Beams with `vfx_aurora_ribbon` during the reveal, gone by 10.5 s. Not caught on screen. |
| Muzzle star, paint streak, splat-burst flipbook, sweat drop, speed lines | Code and ids | Wired. Not caught on camera, even with the emitter freeze (the shot timing missed). |
| Bubble swirl | Code and ids | Not tested: the pen was full, every tame was released for coins, and Pen Space returned `ok = false` four times. |

Asset processing (major, issue 5): 15 of the new VFX images logged "Asset content representation is being generated" three times each on first use. See issue 5 for the list.

## Issues

1. **Major (new): tapping a side button while a panel is open opens the button one row lower.** (Builder B `Panels/init.luau`, backdrop `Activated` handler)
   - Steps: open any panel, then tap a HUD side button.
   - Expected: that button's panel opens.
   - Seen:
     - With Rebirth open, Index then Shop ended on **Settings**.
     - With Settings open, tapping Index opened **Daily Gift**.
     - Tapping Rebirth (the last button) closes the panel instead.
   - Cause: `PanelModels.hitButton` tries `UserInputService:GetMouseLocation()` first. That point includes the 58 px top inset (logged mouse 35,164 for Index, centre 35,106). `Hud.sideRects` are `AbsolutePosition`s without the inset, and the side buttons are 64.7 px apart, so the hit lands one button lower.
   - Fix: subtract `GuiService:GetGuiInset()` from the mouse location, or test the `input.Position` candidate first. Add a Lune case with an inset.

2. **Major (new): hidden toasts leave blank coloured pills over Mythic and Secret reveals.** (Builder C `Toasts.luau`)
   - Steps: have 2 or 3 toasts on screen (for example "Pen full" and "<creature> tamed"), then trigger a Mythic reveal.
   - Expected: the rows disappear.
   - Seen: in the freeze shot, three solid bars (amber, green, green) sit over the silhouette with no text.
   - Cause: the sampler shows each row's CanvasGroup face going transparent from 0.7 s, but each row's `Shadow` frame (e1 shadow, outside the CanvasGroup) stays drawn.
   - Fix: fade or hide the row holder, not only the face.

3. **Major (new regression): the SECRET title can be unreadable.** (Builder C `Cinematics.luau`, `TierWord`)
   - Steps: Secret reveal on Thunderhead (`forceRare AuroraRay`, tame a Storm creature).
   - Seen: the SECRET word measured **1.7:1**, purple #8954FE on a purple plate #6331CE under the purple shot-3 wash. In the previous run it was 4.2:1 on Meadow.
   - The plate is now tinted toward the aurora purple, which matches the word's own gradient.
   - Fix: use a dark plate for Secret (0x161233) with the light aurora gradient on the text, or add a light ink outline. Check against the brightest and darkest island backdrops.

4. **Major (carried over from the original run): Storm rain is invisible.** (Builder D `AmbientController`; spec 6.3)
   - Steps: stand on Thunderhead.
   - Seen: the `rain` emitter runs at 160 per second with `amb_rain_streak`, but no streaks are visible.
   - Cause:
     - Size is 0.08 studs with `Orientation = VelocityParallel` and `Squash = -3`. In Roblox, a negative Squash widens and shortens a particle, so each drop is a tiny flat blip.
     - The spec's "Squash -3 so it stretches" has the sign backwards.
   - Fix: use a positive Squash (around +3) and a larger size (about 0.15 to 0.25), then check by eye. Lightning works.

5. **Major (environment, needs a re-check): new VFX images were still processing.**
   - The console logged "failed due to: Asset content representation is being generated" three times each for:
     - `vfx_smoke_puff`, `vfx_bubble_swirl`, `vfx_muzzle_star`, `vfx_sweat_drop`, `vfx_paint_droplet`, `vfx_splat_burst`
     - `vfx_ring`, `vfx_paint_streak`, all four `vfx_splat_decal_*`, `vfx_speed_lines`
     - `amb_lightning_bolt`, `vfx_aurora_ribbon`
   - The decals and the ring did render later in the session, so this is Roblox's processing backlog, not wrong ids.
   - Re-check in a fresh session before the gate. Any effect used before its image finishes processing renders blank.

6. **Minor (new): tier card layout.**
   - The Common card right after a tall card (first tame, Rare, Epic and up) can measure 328 px with only 124 px of content. That leaves about 200 px of empty card face (seen twice; later Commons were 124 px).
     - Cause: `FillBg` and `ShineLayer` are scale (1,1) children of an `AutomaticSize.Y` CanvasGroup, so the card keeps its last height until a layout pass settles.
     - Fix: size the card from `Content` explicitly.
   - The Common card also covered the Sugar Shelf unlock ribbon's island name when a third tame unlocked Sugar Shelf.
   - The card's top edge overlaps the second toast row.
   - On the Index set card, the Claim button overlaps the bar, and the claim float draws over the reward pill (see section 6).

7. **Minor (carried over): Secret reveal camera framing on Storm.** In shot 3 the camera was pressed against Thunderhead rock; the frame was filled with a close voxel wall and the creature was hard to make out.

8. **Polish: Legendary banner text is off-white** (#D7DCD8, 4.3:1). Use pure white like the other tiers.

9. **Polish: Shop product glow.** It's a flat brown disc; use the uploaded `glow_soft` image.

10. **Polish: the panel e3 shadow has a hard bottom edge.** See section 6.

11. **Polish: ambient effects.**
    - Petals can pass right in front of the camera and fill a quarter of the screen. Keep the emitter volume clear of the camera position, or fade particles near it.
    - Snow is hard to see on Crystal.
    - The Epic ring is faint on Meadow.

12. **Polish: Daily.**
    - "60.1M", "Candy" and "90.2M" are auto-shrunk to about 12 px.
    - The day 7 chest art is pale.
    - The pod colours don't match the Pod Shop.

## Outside input (third run in a row)

The client logger recorded a focus gain at 22456.1 and a focus loss at 22617.5. In between there were right-drags, about 30 clicks and WASD that I didn't send.

That person:
- tamed several creatures (the pen filled and Sugar Shelf unlocked during my banner tests);
- closed my Rebirth panel;
- did a rebirth (x1 to x1.5) before I could sample one.

My rebirth checks used a second rebirth (x1.5 to x2) that I drove myself.

## Not covered

- Device emulation: still not reachable from the tools. Everything visual is PC 1482x655.
- Not caught on camera: the bubble, muzzle, streak, sweat and speed lines. The ids are wired, but those images were also among the ones still processing.

Play is stopped. The place was not saved and no game scripts were changed.
