# UI and VFX overhaul: re-test 4 (four fixes plus the reveal flow)

Date: 11 Dec 2026. Build: `main` at 386f944, synced into Studio (studio 92bee5f9).

Setup:
- One Play session on PC at 1199x655.
- Dev hooks used: `forceRare` and `unlock`.
- Tames were scripted `FireShot` calls. The Skip click was a real mouse click through the tool.

Lune: 759 passed, 0 failed.

## Verdict: PASS WITH ISSUES

| # | Item | Result |
| --- | --- | --- |
| 1 | Toast outlines hidden during reveals | **Pass** |
| 2 | Unlock ribbon held until the reveal ends | **Fail (major)**: a race, see issue 1 |
| 3 | Skip above the vignette | **Fail (major)**: draws as a blank box and did not respond to a click, see issue 2 |
| 4 | Storm rain visible as streaks | **Pass** |
| 5 | Reveal flow regression scan (Mythic, Secret, then Common) | **Pass** |

## Details

### 1. Toast outlines: pass

Two Common tames left 6 visible toast strokes on screen. Then a Mythic reveal ran.

The probe counted visible toast strokes and fills on every frame while `SplatCinematic` was enabled. Of 424 frames, 12 had any visible stroke or fill: those were the first frames, while the hide tween was still fading.

The freeze-shot capture shows no toast pills. The rows return when the reveal ends.

### 2. Unlock ribbon: still plays inside the reveal

Steps:
1. Fresh profile, 2 tames done.
2. `forceRare HaloRam`.
3. Tame a third creature. That tame unlocks Sugar Shelf.

Seen:
- The "New island unlocked: Sugar Shelf" ribbon, with rays, sits across the freeze shot over the silhouette.
- It was visible in 196 of the 424 cinematic frames.

### 3. Skip: in the right place, but blank and not clickable

What's correct:
- `SplatCinematicSkip` exists at DisplayOrder 45 and is enabled together with the cinematic.
- Scale is 0.91, the same as the cinematic gui.
- Skip sits at the bottom right (1054,476, 136x51 GUI px) and never overlapped the card.
- During the reveal, the holder, Face and Label all report `Visible = true`.
- `GetGuiObjectsAtPosition` lists Label, Gloss and Face above Shadow.

What's wrong:
- **Rendering:** in four captures (two Mythic, one Secret, plus one zoomed crop), the button is a flat box of exactly RGB(62,66,103), which is the Shadow frame's colour (0x3E4266). There's no light face gradient, no ink stroke and no "Skip" text.
- **Click:** in a repeat Halo Ram reveal (skip is allowed from 1.0 s), a real mouse click on `SplatCinematicSkip.Root.Skip.Face` at about 2 s:
  - fired `MouseEnter` on the Face;
  - did **not** fire `InputBegan` (MouseButton1) or `Activated`;
  - did not skip: the reveal ran its full 6.7 s.
- An earlier click at about 1.5 s didn't skip either.

### 4. Storm rain: pass

Settings: Rate 160, Size 0.35, Squash -3, Transparency 0.1, colour 0xE1EBFA, LightEmission 0.3, `VelocityParallel`.

With the camera at head height on Thunderhead, thin pale vertical streaks fall across the whole frame: against the sky, the rocks and the floor. The density reads as light rain, neither heavy nor invisible. The emitter was off (rate 0) while I was on Candy and came on once I was on Storm, so the island switch works.

### 5. Reveal flow regression: pass

Card heights from a per-frame watcher:

| Card | Height | Content | Top |
| --- | --- | --- | --- |
| Common (new) | 124 | 124 | 136 |
| Common | 124 | 124 | 140 |
| Mythic | 279 | 279 | 260 |
| Secret | 279 | 279 | 260 |
| Mythic (repeat) | 279 | 279 | 260 |
| Common, straight after | 124 | 124 | 147 |

- No size carry-over between cards.
- The Mythic ran 6.7 s.
- The Secret card ("SECRET NEW", "Tempest Whale", "1 in 189,808", counting) reads well on Storm.
- The HUD comes back after each reveal.
- No game errors in the console.

## Issues

1. **Major: the unlock ribbon still plays inside the reveal (race).** (Builder C `Celebrations.luau`; server order in `CreatureService`)
   - Cause:
     - `DataService.grantTame` flushes its notifies, including `Notify("IslandUnlocked")`, **before** CreatureService fires `TameResult` (CreatureService.luau, the `Net.fire("TameResult", ...)` after `grantTame`, around line 862).
     - So `Celebrations.onToast("IslandUnlocked")` runs while `Cinematics.isPlaying()` is still false, and the ribbon plays at once.
     - The reveal then starts on top of it, and nothing hides or defers a ribbon that is already showing.
   - Fix, either of:
     - When an unlock arrives, wait about 0.5 s (one TameResult round trip) before checking `isPlaying()`.
     - Or have `Cinematics.play` hide or re-queue a visible ribbon and replay it after the reveal.
   - Optionally, fire the Notify after `TameResult` on the server (that's Creatures/Data ownership).

2. **Major: the Skip button draws as a blank box and a real click didn't skip.** (Builder C `Cinematics.luau`, the Skip move into `SplatCinematicSkip`)
   - The vignette is no longer the cause: Skip is now above it. Only the Shadow frame actually renders, even though the Face and Label report visible and on top.
   - The Face got `MouseEnter` but no MouseButton1 input or `Activated`.
   - Likely causes to check:
     - Moving the existing holder into a new ScreenGui after `Motion.press` / `Ui.button` wired it may have left the Face in a state that doesn't render or hit-test properly.
     - Something above may be sinking the click.
   - Suggested fix: build the Skip button directly in `SplatCinematicSkip` instead of reparenting it. Then confirm by eye that it shows "Skip" and that a real click ends the reveal.
   - Without a working Skip, players can't skip Mythic and Secret reveals.

3. **Polish:** coloured confetti or sprinkle pieces were still drifting in the Storm sky about 3 s after I moved there from Candy. This is likely Candy sprinkles still fading out. Not investigated.

Play is stopped. The place was not saved and no game scripts were changed. No input from anyone else was logged during this run.
