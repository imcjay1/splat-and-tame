# Unlock moments: the timing sheets

Written before the code, 21 Dec 2026. The numbers live in `src/Client/UI/CinematicTimeline.luau`; if the two ever
disagree, the code is right and this page needs fixing.

## The idea
One animal, one splash of paint, one ribbon. Every rank plays the same five-part sentence, and each rank says it with
more confidence:

**arrive** (it comes in), **wind** (it holds its breath), **burst** (paint and light, on one frame), **trick** (what this
animal does), **hero** (it holds a pose and looks at you), then **out** (it leaps away to the pen).

Rules that hold for all seven:
- The animal is planted. It picks a facing once, three quarters to the camera, and moves in its own space. The camera
  moves round it by a few degrees; it never orbits and never drags the animal with it.
- One thing arrives at a time: word, ribbon, name, stamp, odds, income. Nothing overlaps, nothing appears empty.
- The colour belongs to the animal and its paint. The sky and the ground are left alone.
- Ranks 1 to 4 never take the screen: a paint sticker rides above the animal while play goes on. Ranks 5 to 7 are a
  stage: the HUD steps out, other popups wait and are shown afterwards, and Skip appears once it has opened.
- Repeat catches keep the short "+1" beat above the animal.

| s | Common | Uncommon | Rare | Epic | Legendary | Mythic | Secret |
| --- | --- | --- | --- | --- | --- | --- | --- |
| arrive | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| wind | 0.04 | 0.05 | 0.10 | 0.20 | 0.90 | 1.20 | 1.40 |
| **burst** | **0.12** | **0.16** | **0.32** | **0.60** | **1.60** | **2.40** | **3.00** |
| trick | 0.40 | 0.45 | 0.60 | 0.90 | 1.95 | 2.80 | 3.45 |
| hero | 0.70 | 0.85 | 1.25 | 1.70 | 3.05 | 4.30 | 5.30 |
| out | 0.92 | 1.18 | 1.62 | 2.25 | 4.15 | 5.90 | 7.40 |
| end | 1.15 | 1.42 | 1.90 | 2.60 | 4.60 | 6.40 | 8.00 |

## Common: a paint pop (1.15 s)
0.00 crouch. 0.12 hop, six paint cubes, one ring, soft pop. 0.12 the sticker's paint blob lands above it; 0.16 the ribbon
opens from the middle; 0.20 the name's letters pop in; 0.30 the grey tier tag; 0.42 NEW; 0.50 the income line.
0.92 it leaps, shrinks, and a paint drop flies to Pets. No camera, no flash, no waiting.

## Uncommon: a double pop (1.42 s)
As Common, with a second hop, a half turn, a second ring in its own accent colour, and green on the tag.

## Rare: a colour splash (1.90 s)
A real crouch with sparkles drawn in. 0.32 a jump with one full spin, sixteen cubes that bounce on the floor, two rings.
A short taste of the animal's own finale. A shine crosses the ribbon, ten pieces of confetti.

## Epic: the camera nods (2.60 s)
0.00 a dark silhouette with a violet rim. The view tightens six degrees to 0.55. 0.60 the silhouette cracks open and the
view breathes out. The animal runs a small lap (or loops, if it flies). One second of its finale. Odds join the ribbon.
The camera is still the player's own.

## Legendary: the stage (4.60 s)
0.00 HUD out, camera eases in over half a second. The animal trots, floats or swoops in as a gold-rimmed silhouette onto a
low paint plinth. 0.90 it crouches; cubes spiral in and rings tick. **1.60** burst: paint flies, the silhouette opens,
LEGENDARY slams onto a splat at 1.68. 1.95 its trick, while the cubes gather into its emblem behind it. 2.15 ribbon and
name, 2.60 NEW, 2.75 the odds count up, 3.05 income. 3.05 hero pose, eyes to camera, finale running. 4.15 all of it
folds away in a quarter of a second, the animal leaps, coins and a paint drop land in the HUD.

## Mythic: the paint fights back (6.40 s)
The stage, longer. During the wind (1.20 to 2.40) the rim steps grey, blue, violet: which will it be? **2.40** pink. Soft
light rays stand behind the emblem. A longer trick, a slow push in, and time to just look at it (4.30 to 5.90).

## Secret: hush, then everything (8.00 s)
The rim climbs five tiers while the heartbeat speeds up. From 2.86 to 3.00 everything stops: rings, cubes, shake. **3.00**
the burst. S, E, C, R, E, T land one letter at a time from 3.12. The trick has two parts. The emblem pulses again on
the hero beat (5.30). 7.40 out. The only sky effect is on the owner's plot: one slim, soft beam that is gone in five
seconds; the owner also gets a four percent tint. Everybody else sees the beam and a line of text.

## Where things sit
Portrait first (iPhone 14, 390 x 844): word at 17 percent of the height, animal between word and ribbon, ribbon at 70,
chips under it, Skip in the middle under those, clear of the thumbstick and the jump button. Landscape: the same order,
tighter, Skip top right. The camera
frames the animal inside the gap the layout leaves (`CinematicLayout.stage`), so it can never sit behind the UI.

## Kinder versions
- **Low effects**: no cubes or emblem, no plinth drips, half the particles, no rays, no depth of field.
- **Reduced motion**: about seven tenths of the length, no camera arc, push, shake, spins or slams; things fade in place.
- **Skip cinematics** setting, or a full queue: the sticker alone, for any rank.
- **Skip**, death, leaving or a second reveal: one clean-up path puts back the camera, HUD, toasts and every effect.
