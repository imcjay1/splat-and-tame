# Test 2 early run: art and content in (independent tester)

Date: 10 Dec 2026 (early run; the formal gate is Fri 18 Dec). Build: `main` at b515952, already synced into Studio (studio 92bee5f9). Played as one profile on PC (1482x655 viewport). I used the dev hook to `reset`, `grant` 1e9 and `unlock` Candy, Crystal and Storm. Previous reports: `qa/test1_core_loop.md`, `qa/test1_core_loop_retest.md`.

## Verdict: FAIL

| Gate item | Result |
| --- | --- |
| All 4 islands reachable and dressed | **Pass.** I walked through every gate in a chain, Meadow > Candy > Crystal > Storm. The Candy return gate goes home and the Sky Ladder goes to Candy. Every island has an underside, floor detail, props, gate arches and rune pads. |
| 16 regular species in colour | **Pass.** 10 were seen live on their islands. All 16 render in colour from their templates (see note). No grey or white blocks. |
| Rares in colour with effects | **FAIL.** Halo Ram has no head, no horns and no halo (issue 1). Tempest Whale and Aurora Ray are fine apart from their size in the pen (issue 4). |
| Rebirth | **Pass.** Real mouse clicks: x1 to x1.5, rebirths 0 to 1, and income went up by exactly 1.5x (2,081,034.5 to 3,121,551.75/s). |
| Golden Flock | **Works, but it isn't golden** (issue 2). It spawns, can be tagged, and the chip, banner and sounds all fire. |
| No blocky placeholder visible | **FAIL.** From spawn, the Index board shows its blank back (issue 3). The plot floor is bare (issue 9). |

Two blockers stop this passing: the headless Halo Ram and a "Golden" Flock that is not gold. The rest is polish. Fix issues 1 to 3 and re-run, and this should pass on the 18th.

## Fixed since Test 1 re-test

- **Fence snag (old issue 2): fixed.** `MoveTo` from spawn (197, 0) straight to x=120 goes clean along z=0, with no snag on the pen fence or the bridge post.
- **Island-progression analytics (old issue 3): fixed.** `LogProgressionEvent` now fires on every unlock and on rebirth. The cast error has gone.
- **Rebirth button clipped (old issue 4): fixed.** The whole panel fits on PC, with room to spare under the button.
- **Sky Ladder in front of the Rebirth stand (old issue 5): fixed.** The pad moved to (175, -24), 22 studs from Rebirth.
- **Stand boards overlapping (old issue 1): mostly fixed.** Boards are now sized in studs, and only the nearest stand shows the full card. The others show a one-line pill. See issue 5 for what remains.

## Issues

1. **Blocker: Halo Ram spawns with no head, no horns and no halo.** (Creatures; Art if the model is rebuilt)
   - Seen: in the pen, the Halo Ram is a white fleece body on 4 legs and nothing else. The pen copy has 43 parts. The template `ReplicatedStorage.CreatureModels.HaloRam` has 78.
   - The 35 missing parts are `Head` plus every horn, `HaloCore`, `HaloDrips` and all 18 `HaloRing` parts.
   - Cause: there's no joint holding `Head` to the body. The template has Motor6Ds Root>Body and Body>Leg x4, but nothing for `Head`. `Head` is unanchored, so it falls into the void and is destroyed, along with everything welded to it.
   - I walked the joint graph of all 19 templates. Halo Ram is the only one with loose parts.
   - The reveal card's icon is correct: it shows the ram with its halo. So the card promises a creature the pen doesn't show.
   - Repro: `forceRare HaloRam`, tame anything, then look in the pen. Or count the BaseParts in the pen model against the template.
   - Fix: add a `Body>Head` Motor6D to the template (or the build script), then re-export.

2. **Blocker: Golden Flock creatures are not golden.** (Creatures; Art)
   - Seen: flock members render in their normal colours. I saw a blue-grey Nimbusneck, a normal Thunderpaw and Stormmane, and a red Emberbrush.
   - The only flock-specific visuals are a dark outline (`Highlight` with fill transparency 1 and a near-black outline) and a faint pale trail made on the client.
   - Even 16 studs away, nothing reads as "Golden Flock".
   - Repro: `flock 2`, then look at any member with `IsFlock = true`.
   - Fix: a gold tint or override on the body (Highlight fill gold at about 0.5 transparency, or a gold `SurfaceAppearance` variant). Make the trail clearly gold.
   - The mechanic itself works. 4 creatures spawned, with the chip "Golden Flock! 0:26 left" and the banner "The Golden Flock is here. Tag them fast." 4 sounds played: 9113652301, 9120769674, 9038514384, and 15675059323 looping about every 2 s. I tagged a Stormmane until it was tamed, and it went into the pen.

3. **Major: the Index board faces the void, so players see a blank dark slab.** (Art; Orchestrator map if the prop is rotated in the place)
   - Seen: `Plot1.Art.IndexBoard` has its panel (`IndexBoard_4`) facing (-0.68, 0, -0.74). The coloured "pages" (the white strips and coloured tiles) sit about 1 stud behind it, on the side facing the plot's outer corner.
   - From spawn and from the pen, players see a dark brown/grey slab on two legs. It reads as placeholder.
   - The face is only visible from about (206, 33), out at the plot edge.
   - Repro: stand on the spawn pad and look at (197, 24).
   - Fix: rotate the board 180 degrees, or mirror the strips to the other side of the panel. Check all 8 plots.

4. **Major: Secret creatures are too big for the pen.** (Creatures; Economy owns the scale numbers)
   - Seen: Secret scale 4.0 makes the Tempest Whale 20x10x14 studs and the Aurora Ray 20x12x14, inside a 28-stud pen.
   - One whale already pokes through the fence posts.
   - With its aurora and ribbon, the whale's glow washes out the whole pen. Two or more rares make it an unreadable white blob (I had 4 whales by the end).
   - A real player owning several Secrets is rare. One Secret clipping the fence happens every time.
   - Fix: cap the pen display scale (about 2.0) or give rares a podium spot outside the fence.

5. **Major: the full stand card is cut off by its own stand.** (Interface `src/Client/UI/Stands.luau`, `StandBoard`; or Art for the stand height)
   - Seen: the full card is a 6.8x3.9-stud BillboardGui at `StandAnchor` (y 3.5) with `StudsOffset` 0 and AlwaysOnTop off. The stand prop is 10 studs tall, so its top cuts through the card.
   - At the Fire Rate stand, the value row is half hidden ("2.5 > 2.9 shots/s"). The cost row (coin and price) is completely behind the purple stand top.
   - The price, the one thing a player needs, is hidden.
   - Repro: walk up to any stand until its full card shows.
   - Fix: give the board a `StudsOffset` of about (0, 8, 0), or set AlwaysOnTop.

6. **Major: reveal camera clips into scenery.** (Interface `src/Client/UI/Cinematics.luau`)
   - Seen: the Orbit camera has no collision check. During the Halo Ram reveal in Meadow, the whole background was a flat white wall: the camera was inside the white Egg Shop building.
   - The camera also orbits "a point in front of the player", not the tamed creature, so the reveal never shows the creature in the world. During the Secret reveal it circled a Mudlet under the coin burst.
   - Repro: `forceRare HaloRam`, then tame a Puff Bun about 10 studs from the Egg Shop.
   - Fix: raycast from the pivot to the camera and pull in. Better still, use the tamed model's last position as the pivot.

7. **Minor: the SECRET tier label on the reveal card can't be read.** (Interface)
   - Seen: on the Tempest Whale card, the tier word under the icon is dark text on the dark card. MYTHIC on the Halo Ram card is pink and reads fine.
   - Name, odds ("1 in 250,000") and "Tamed by" are fine. Icons are correct for all 3 rares, matching `Config/Icons.luau`.

8. **Minor: the aim target bar sits on top of the avatar.** (Interface)
   - Seen: the creature name plus an empty dark bar (for example "Sherbet", "Voltstripe", "Emberbrush") sits at a fixed spot in the middle of the screen, about (830 to 1090, 535 to 570) on the 1920-wide capture. That's straight across the avatar's torso in third person.
   - It shows whenever a creature is near.
   - Fix: move it above the reticle or under the coin pill.

9. **Minor: the home plot floor is bare.** (Art)
   - `Plot1.Ground` is a flat 64x64 Shamrock SmoothPlastic slab with no floor detail.
   - Every island has a floor layer (MeadowFloor, CandyFloor and so on). The plot, where players spend most of their time, is the plainest surface in the game.

10. **Minor: the pen floor slab sticks out past the fence.** (Art) On the side facing the Index board, the beige `PenFloor` edge shows outside the fence posts. Visible from the spawn/Index side.

11. **Minor: three asset IDs fail on every rare tame.** (Creatures/Interface to trace)
    - Each rare tame logged 9x "Asset content representation is being generated":
      - `rbxassetid://98748473259940` after Halo Ram
      - `106419905428559` after Tempest Whale
      - `121556749127297` after Aurora Ray
    - None of these IDs is in the repo, or in any MeshId, TextureID, attribute or StringValue in the place. Something builds them at runtime, probably CreatureIcon or the reveal.
    - Likely newly uploaded meshes still processing. Check they resolve on a published server.

12. **Minor: the modal backdrop leaves the top strip undimmed.** (Interface) With the Rebirth panel open, the top 58 px (the GUI inset) stays bright above the dimmed backdrop. Set `IgnoreGuiInset` on the backdrop's ScreenGui, or extend the frame upwards.

13. **Minor: the Rebirth confirm runs out quietly.** (Interface)
    - The first click arms "Tap again to confirm". A second click about 8 s later re-armed it instead of rebirthing. Two clicks 0.6 s apart rebirthed.
    - That's fine as a design, but show a countdown, or keep it armed for about 5 s with the label visibly reverting.

14. **Observation: the pen can be over capacity after a rebirth.** (Economy)
    - After the rebirth, PenSpace reset to Lv 1 (capacity 8) but 17 creatures were kept. The HUD shows "Pen full" and the pen holds 17.
    - That matches "keep your pen", but over-cap pens may surprise players and should be a deliberate choice.
    - Also: with rares kept, income (3.1M/s) was above the next rebirth cost (3M) at once. That was caused by my forced rares, not by normal play.

15. **Observation: the Storm music never stops.** (Interface `Music.luau`)
    - `SplatMusic.musicStorm` stayed `IsPlaying = true` at volume about 0 long after I left Storm, alongside musicMeadow.
    - It's harmless to the ear, but stopped tracks should be paused after the crossfade.

16. **Observation: there are no gate labels in screenshots.** Each gate has a `BillboardGui` ("To Candy", "To Crystal", "To Storm") with AlwaysOnTop and infinite MaxDistance, but none showed in any capture. Either it renders and the capture tool drops it, or players get no sign above the arch. Check on a device.

## Per-island notes

- **Meadow:**
  - Dressed and the best-looking island: trees, flowers, mushrooms, stone clusters, the egg shop and pedestals, and a green arch with a glowing rune pad.
  - Live species: Puff Bun, Mudlet, Emberbrush, with Glimmerhorn in the pen. All in colour.
  - The gate at (48, 20) sends you to Candy's arrival point.
- **Candy (Sugar Shelf):**
  - Dressed: candy canes, lollipops (white sticks with swirl tops, not placeholders), cakes, sprinkles, floor tiles and a striped underside.
  - The flat pink plane noted in Test 1 now has sprinkle and tile detail.
  - Live species: Sherbet and Gumdrop. Sugarflick and Taffycat weren't spawning live, but render in colour from their templates. Taffycat also showed up in a flock.
  - The gate at (43, -150) leads to Crystal. The return gate at (-43, -150) leads home.
- **Crystal (Glassreach):**
  - Dressed: ice spires, crystal trees, an icy underside with hanging icicles, and twin arches.
  - Very bright. The floor is near-white and the creatures are pale blue, so contrast is low but readable.
  - Live species: Frostnip and Shardhorn. Glacier and Tundrabell weren't live, but are in colour from their templates.
  - The gate at (186, -60) leads to Storm.
- **Storm (Thunderhead):**
  - Dressed: slate flagstones, teal lamp posts, rock towers, a yellow-neon arch, a teal/slate underside, and lightning-rod beacons.
  - Live species: Voltstripe, Nimbusneck and Thunderpaw. Stormmane wasn't live; I saw it in a flock and tamed it, and it's in colour.
  - Only the return gate is here, as expected.
- **Home plot:**
  - Spawn pad (magenta splat), stands, gift chest, rebirth shrine, Sky Ladder beam and bridge are all fine. None float.
  - Problems: the Index board faces backwards (issue 3), the floor is bare (issue 9), the pen floor edge shows (issue 10), and the stand card is clipped (issue 5).
  - Other players' plots, seen from mine, are dressed the same way.

## How I tested (honest limits)

- **Another input source was active at the start.** For the first few minutes, `UserInputService:GetKeysPressed()` showed W and then E held down that I hadn't sent. The avatar walked on its own and bought PenSpace to Lv 12, PaintStrength 3 and BlasterRange 5, then it stopped.
  - Someone else (Cameron or another agent) was driving this Studio session. I carried on once it was quiet.
  - Nothing in my results depends on those upgrades.
- **Camera:** the MCP `execute_luau` tool resets `CameraType` after each call (it says so in the Output). So I set scripted views with a RenderStep binding and removed it afterwards. Views at "player height" are from just behind and above the avatar.
- **Travel:** used `Humanoid:MoveTo` onto each gate and onto the Sky Ladder pad. These are real touches and real teleports. I didn't hand-walk with the keyboard this time.
- **Tames:** client `FireShot` calls, as in Test 1. Wild creatures move faster than the tool's 1 to 4 s round trips. One real-mouse attempt missed.
- **Reveals:** I captured the Secret card by holding the call until the card was visible. It appears 5.0 to 5.8 s into the Mythic and Secret cinematics. Before that point I captured the sky takeover, the coin burst and the Skip button.
- **Species colour:**
  - I saw 10 of the 16 regular species live. Glimmerhorn I saw in the pen, and Taffycat and Stormmane in the flock.
  - For full coverage I cloned all 16 templates into a temporary client-only folder on Meadow, screenshotted them, then deleted it. All 16 are textured and coloured.
  - Epic and Legendary weights (4 and 0.8) make them rare in the wild, so seeing few live is expected.
- **Rebirth:** I used real mouse clicks on the side button and on the panel button. The panel button's instance path wouldn't resolve because of duplicate `Frame` names, so I clicked its screen coordinates.
- **Console:** no game errors. The only red lines are my own two typos in tool code (AssistantCommand). Also expected:
  - Commerce "robloxId 0" notices
  - the in-memory store notice
  - the `203785492` plugin noise
  - the 3 unknown asset IDs (issue 11)
- I stopped Play at the end and did not save the place.

## What to re-check on the 18th

1. Halo Ram in the pen and in the wild: head, horns, gold halo ring and drips, aura.
2. A flock member next to a normal one: does it read gold at 30 studs?
3. The Index board from the spawn pad, on all 8 plots.
4. The full stand card: is the price visible at every stand?
5. One Tempest Whale in the pen: does it stay inside the fence?
6. A Mythic reveal near the Egg Shop: is the camera clear of walls, and is the creature on screen?
7. On a phone: gate labels, the target bar position, and the reveal card legibility.
