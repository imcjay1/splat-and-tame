# UI and VFX overhaul: re-test 5 (Skip and unlock ribbon)

Date: 11 Dec 2026. Build: `main` at 7a075cf, synced into Studio (studio 92bee5f9).

Setup:
- One Play session on PC at 1482x655.
- Dev hooks used: `forceRare` and `unlock`.
- Tames were scripted `FireShot` calls. The Skip click was a real mouse click through the tool.
- The only outside input logged was my own Skip click (24782.9).

Lune: 759 passed, 0 failed.

## Verdict: PASS

Both fixes work.

| # | Check | Result |
| --- | --- | --- |
| 1 | Skip renders as a button and a real click skips a repeat Mythic | **Pass** |
| 2 | Third-tame forced Halo Ram: the unlock ribbon waits until the reveal ends | **Pass** |
| 3 | Candy sprinkles over Storm (observation only) | Expected crossfade tail; one optional polish note |

## 1. Skip: pass

Rendering:
- In the repeat Halo Ram reveal, the capture shows a proper button in the bottom-right corner, inside the letterbox: a lilac gradient face, an ink border, and a white "Skip" label.
- It's no longer a flat shadow box.
- `SplatCinematicSkip.Root.Skip` (the holder) becomes visible at about 0.9 s, which matches skip-from 1.0 s on a repeat. It stays at 1338,476 GUI px and hides when the card phase ends.

Click:
- A real mouse click on the Face at 4.17 s logged `MouseButton1`, then `Activated` at 4.24 s.
- The cinematic ended at **4.54 s**, against the normal 6.6 to 6.7 s for a full Mythic.
- So the skip works, and it cleaned up into the normal HUD.

## 2. Unlock ribbon: pass

Steps:
1. Fresh profile, 2 Common tames.
2. `forceRare HaloRam`.
3. A third tame, which unlocks Sugar Shelf.

Per-frame probe:
- The reveal ran from 0.0 s to **6.6 s** (396 frames).
- The "New island unlocked: Sugar Shelf" ribbon first appeared at **7.3 s**.
- The ribbon was visible in **0** cinematic frames.

The freeze-shot capture shows a clean letterbox, the silhouette and Meadow, with no ribbon.

## 3. Candy sprinkles over Storm: observation

Moving from Candy to Storm, the `AmbientBox` emitter rates crossfade as designed:

| Time | Sprinkles | Rain |
| --- | --- | --- |
| 0.0 s | 22.0 | 0 |
| 1.0 s | 13.2 | 64 |
| 2.0 s | 1.5 | 149 |
| 2.5 s | 0 | 160 |

At about 3 s on Storm, a few pastel sprinkle pieces are still drifting in the frame (visible in the capture). These are particles already emitted before the fade: their lifetime is 4 to 6 s, and the box follows the camera, so they travel with you. They're gone after about 6 to 8 s.

This isn't a bug, but it reads as "candy on the storm island" for a few seconds.

Optional polish (Builder D): when the island changes, also cut the old island's particle lifetime, or call `:Clear()` on its emitters once its rate reaches 0.

Play is stopped. The place was not saved and no game scripts were changed.
