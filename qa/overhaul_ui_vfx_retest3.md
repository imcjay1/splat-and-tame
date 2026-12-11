# UI and VFX overhaul: third re-test

Date: 11 Dec 2026. Build: `main` at 2512db2 (`qa/fix3` merged), synced into Studio (studio 92bee5f9).

Setup:
- One Play session as one profile on PC. The viewport is now **1199x655**, the spec's PC size (captures are 1920x1048).
- Dev hooks used: `grant`, `forceRare`, `unlock`.
- The Legendary banner came from one fake "RareTame" `Announcement` (userId 1). `forceRare` only handles Mythic and Secret, so I couldn't force a Legendary tame.
- Contrast was measured from capture pixels, the same method as before: glyph fill against the median face, as a WCAG ratio.

Lune: 759 passed, 0 failed. No characters at U+2000 or above in `src/`.

## Verdict: PASS WITH ISSUES

Six of the nine checks pass outright:
- panel switching;
- SECRET, MYTHIC and Legendary contrast;
- tier card heights;
- the Storm reveal camera;
- the 15 VFX images, which all load;
- the panel polish items.

Three things still need work before the 18 Dec gate:
1. **Toast outlines stay visible during reveals.** The toast fill now hides, but each row's border stroke is still drawn as an empty pill.
2. **The unlock ribbon plays inside a Mythic reveal.** New this run.
3. **Storm rain streaks lie horizontally and are barely visible.**

There's also a new major: the Skip button renders as a blank dark box because the vignette sits over it. None of these block play.

## Results for the orchestrator's list

| # | Check | Result |
| --- | --- | --- |
| 1 | Panel switching from each side button; backdrop tap closes | **Pass** (details below). |
| 2 | Toast rows and their Shadow frames hidden in Mythic and Secret | **Partly (major, issue 1).** Fills and shadows are hidden; the outline strokes are not. |
| 3 | SECRET (Storm), MYTHIC and Legendary contrast from pixels | **Pass.** SECRET title on Storm 13.7:1 (#AEF0EF on #111A2B dark plate); MYTHIC title 7.8:1; Secret card tier plate 13.7:1; own Secret banner 7.3:1; Legendary banner 5.2:1 (now white text, #FFFFFB on #9B5E1B). |
| 4 | Storm rain visible as streaks | **Fail (major, issue 3).** Rate 160, Size 0.2, Squash +3: sparse horizontal hairlines. |
| 5 | Tier card heights, Secret then Common; no overlap with ribbon or toasts | **Heights pass; overlap minor (issue 5).** |
| 6 | Secret reveal camera on Storm doesn't clip into rock | **Pass.** 0 parts within 0.6 studs of the camera over the whole reveal, camera sampled every 0.1 s. |
| 7a | Shop glow behind products | **Pass.** The brown disc is gone; dark well with a soft glow. |
| 7b | e3 window shadow | **Pass.** It now fades smoothly over about 30 px, with only a faint final step. |
| 7c | Index claim layout | **Pass for the locked state.** The bar stops at about 1105 px and the claim column starts at about 1120. No set was complete this session, so I couldn't see the claimable or claimed state. |
| 7d | Daily pod colour matches the Pod Shop | **Pass.** Day 4 Candy pod is pink. |
| 7e | Daily label sizes | **Pass.** Values 19 to 24 px ("10m", "30m", "Candy", "Prism", "1.7B"), all `TextFits`, none scaled. |
| 8 | The 15 VFX images | **Pass.** See below. |
| 9 | Regression scan: HUD, panels, intro | **Pass with one polish note (issue 7).** |

### 1. Panel switching

A title watcher logged every change while I clicked side buttons by instance path:

1. Index (opened Creature Index)
2. then Daily: Daily Gift
3. then Shop: Shop
4. then Settings: Settings
5. then Rebirth: Rebirth
6. then Index: Creature Index
7. then Rebirth: Rebirth
8. then Daily: Daily Gift
9. Daily again: closed. Tapping the open panel's own button toggles it closed; that's acceptable.
10. Shop: Shop
11. Tap the backdrop at (1100, 560): closed, blur 0.

Every target was correct.

### 3. Tier card heights

From a per-frame watcher, in screen px on a 655 px viewport:

| Reveal | Card | Content | Top |
| --- | --- | --- | --- |
| Mythic | 279 | 279 | 260 |
| Common (new) | 147 | 147 | 121 |
| Mythic | 304 | 304 | 248 |
| Secret | 279 | 279 | 260 |

The card now always matches its content, so there's no empty band.

Overlap:
- The card never overlapped the unlock ribbon.
- It overlapped a visible toast in 4 frames, at the card's exit as the toasts returned.
- In a capture, the Uncommon "Voltstripe" card covers the second toast row (issue 5).

### 8. VFX images

`ContentProvider:PreloadAsync` returned **Success** for all 15:
- muzzle star, droplet, splat burst, all four decals, paint streak;
- smoke, sweat, ring, speed lines, bubble swirl;
- aurora ribbon, lightning bolt.

The console has no "Asset content representation is being generated" lines this session.

## Issues

1. **Major (carried over, narrower now): toast outlines stay drawn during reveals.** (Builder C `Toasts.luau`)
   - Steps: tame a Common (toasts appear), set `forceRare HaloRam`, and tame again while the toasts are still up.
   - Seen:
     - The probe counted 0 opaque toast frames from 0.0 to 6.6 s, and the rows came back at 7.1 s, so the fills and Shadow frames now hide.
     - But in the freeze-shot capture, the two rows are still drawn as empty dark-outlined pills at the top centre, over the scene.
   - Cause: the outline is the UIStroke on the row's CanvasGroup face. A CanvasGroup's own stroke is not affected by its `GroupTransparency`.
   - Fix: disable or fade the UIStroke as well, or hide the whole holder.

2. **Major (new): the island-unlock ribbon plays during a Mythic reveal.** (Builder C `Celebrations.luau`)
   - Steps: be two tames short of an island unlock with a forced Mythic queued, then make the unlocking tame the Mythic.
   - Seen: in the freeze shot, between the letterbox bars, "New island unlocked: Sugar Shelf" with rays and confetti sits right over the silhouette.
   - The rebirth gate exists (`UnlockGate`), but nothing defers the ribbon while a cinematic is playing.
   - Fix: queue it until `Cinematics.isPlaying()` is false, the same way Banners uses its cinematic probe.

3. **Major (carried over): Storm rain is still effectively invisible, and the streaks lie sideways.** (Builder D `AmbientController`)
   - Settings now: Rate 160, Size 0.2, Squash +3, Transparency 0.4, colour 0x9CB6D0, `Orientation = VelocityParallel`, speed 60 to 70, life 0.55. The box is 60x30x48, placed about 12 studs above the camera.
   - Seen: with the camera at head height looking level across Thunderhead, the only rain on screen was one or two short, thin, **horizontal** grey hairlines. There was no vertical streaking, and nothing visible against the blue-grey floor.
   - The positive Squash stretched the particle across the fall direction, so the original sign was right after all; the drops were just too small.
   - Fix:
     - Go back to a negative Squash (about -3) with a much larger size (about 0.25 to 0.35).
     - Lower the transparency to about 0.2, or lighten the colour (about 0xD8E6F5).
     - Check by eye against the Storm floor and sky.
   - Lightning was not re-checked this run (it passed last run).

4. **Major (new): the Skip button renders as a blank dark box.** (Builder C `Cinematics.luau` / `SkipPlace`, `FxScreen` vignette)
   - Steps: any Mythic or Secret reveal; look at the bottom-right corner during shots 3 and 4.
   - Seen: a dark rounded rectangle about 136x51 px with no "Skip" text and no button colour. Seen in all three Mythic and Secret reveals.
   - What I measured:
     - Skip's own properties are correct: a visible white TextButton face and a white "Skip" label at ZIndex 5.
     - It now sits in the bottom-right corner (1054,476 to 1191,527 GUI px).
     - The `SplatFx` vignette (DisplayOrder 40, above `SplatCinematic` at 30, darkest at the corners) draws over it.
   - Players won't see Skip as a button.
   - Fix: put Skip on a ScreenGui above `SplatFx`, or keep the vignette out of the Skip corner.
   - It no longer overlaps the card: 0 overlapping frames.

5. **Minor (carried over): the tier card covers the second toast row.**
   - The Uncommon card (top about 343 px in the capture) hides most of the green "<creature> tamed" toast beneath the warn toast.
   - Toasts are not paused for small cards, so the two compete. Either stack the toasts above the card's top, or offset the card.

6. **Minor (carried over): reveal framing.**
   - Halo Ram at home and on Storm: the ram's white fleece fills one half, or all, of the frame in shots 1 and 3.
   - The Tempest Whale shot-3 rays centre on empty floor with the whale off-frame above.
   - Nearby wild creatures can sit between the camera and the subject (a Voltstripe filled the left half of the AuroraRay fake-out).
   - The camera never clips into terrain now. This is about composition only.

7. **Polish (new): the spawn view shows the Fire Rate stand card behind the HUD chips.**
   - At spawn, the large world billboard for the Fire Rate stand (the goal stand) sits behind the flock and pen chips, cut off on the right.
   - It's only at the default spawn angle. Consider facing the spawn camera away from the stands, or scaling the goal-stand card down at close range.

## What I could not check

- **Index claim:** the claimable and claimed states (no set was complete in this session).
- **Legendary:** the reveal card and its tier word. `forceRare` doesn't support Legendary, so only the Legendary banner was measured.
- **Device emulation:** all visuals are PC 1199x655.

## Outside input

A focus gain at 23978.1 was followed by about 20 seconds of WASD that I didn't send. This came after my reveal tests, so no result above depends on it.

Play is stopped. The place was not saved and no game scripts were changed.
