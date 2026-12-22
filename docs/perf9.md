# Pass 9 performance audit (mobile first)

14 Dec 2026, branch `perf/mobile9`. Read from code and data only: no Studio play, no microprofiler. Every figure
below is an estimate from the code paths and the layout/kit data, so the tester's phone run (world spec 3.4: iPhone
14 class 55 fps, iPhone 11 class 30 fps, 1,200 MB, 1,500 draw calls) is still the judge.

How the numbers were taken:
- per-frame handlers: every `RenderStepped`, `Heartbeat`, `Stepped` and `BindToRenderStep` in `src/Client` (46 in 40
  files, now pinned by `tests/perf_budget.spec.luau`);
- world: `python3 tools/voxel/validate_layout.py` budget lines for all 80 stages and the hub, `assets/kit/entries`
  for triangles and texture sizes, `_island.json` for the shells;
- network: `Contracts/Remotes.luau`, `Server/Data/DataService.luau`, `Server/Creatures/CreatureService.luau`.

## Ranked costs

Impact: H = likely visible as frame drops, hitching or load time on a low-end phone; M = measurable; L = tidy-up.
"Fixed" items are on this branch; "Rec" items sit in another agent's active area or need Studio, so they are written
up for that owner.

| # | Cost | Where | Impact | Status |
| --- | --- | --- | --- | --- |
| 1 | PoseSmoother writes the root CFrame of every tracked creature every frame, moving or not, near or far | `Client/Blaster/PoseSmoother` | H | Rec (Blaster, feel/juice9) |
| 2 | About 600k LOD0 triangles of island shells are Persistent; from the hub 6 to 13 Meadow stages (160k to 340k) are streamed in too | `tools/studio/BuildStages`, kit, streaming | H | Rec (world, kit) |
| 3 | Server moved all live creatures at 20 Hz; each move is a replicated CFrame | `Server/Creatures/CreatureService` | H (network) | Fixed |
| 4 | Unique textures: 89 to 156 per island, 17 to 30 megapixels; 74 kit pieces carry a 1024 x 1024 texture | kit entries | M to H (memory, load) | Rec (kit, palette) |
| 5 | StatePatch went out once per frame while anything was dirty, rebuilding the whole client state each time | `Server/Data/DataService` | M | Fixed |
| 6 | Far LOD swap walked every descendant of an island and built a name path for each, in one frame | `Client/World/FarLodSwap` | M (hitch on travel) | Fixed |
| 7 | RingPulse rewrites the ring transparency of every live creature at 30 Hz, no distance gate | `Client/Blaster/RingPulse` | M | Rec (Blaster) |
| 8 | Licensed VoxelAnimalKit client animator runs on every tagged model: 192 pen copies, up to 120 wild, pets | `ReplicatedStorage.CatchingAnimalsPack` (not in git) | unknown, possibly H | Rec (Studio microprofiler) |
| 9 | Stands rewrote texts and prompt for up to 40 stands four times a second | `Client/UI/Stands` | L to M | Fixed |
| 10 | Guide beams rewrote 15 attachments and 14 beam transparencies per guide per frame, standing still or not | `Client/UI/Guide` | L to M | Fixed |
| 11 | Unique meshes per stage at the cap: Candy_01, Crystal_01, Meadow_14 at 50 / 50; Crystal_10 at 36.8k / 40k triangles | layouts | M (draw calls) | Rec (layout) |
| 12 | Pen copies: 24 per plot, 192 on the hub, all inside the streaming radius | `Server/Creatures/PenDisplay` | M (memory) | Rec |
| 13 | No automatic quality step: `lowEffects` defaults off, so every phone runs full effects until the player finds Settings | Settings, `Blaster/FxSettings` | M | Rec |
| 14 | Many small polls (1 Hz to 4 Hz) across UI and Retention | UI, Retention | L | OK as is |

What was already in good shape (checked, nothing to do): Motion's single RenderStepped loop with a visibility sweep
that pauses hidden loops; the HUD's 4 Hz refresh; PenController (8 full-rate creatures, 10 Hz for the rest, nothing
past 120 studs); PetController (render cap 12 / 20 / 32, 10 Hz for others' far pets); CreatureFx (120-stud gate, 6
auras, particle budgets); pooled projectiles, stickers and hit numbers; IslandLighting writes only while fading;
GateSigns refresh only near the player and on state change; per-stage spawning with a 120 server-wide cap.

## Details and recommendations

### 1. PoseSmoother (Rec, Blaster: feel/juice9)
`step` ends every iteration with `root.CFrame = e.shown`, for every entry: wild creatures (tag LiveCreature, up to
120), every pen copy under `Workspace.PenCreatures` (24 per plot, 192 with 8 players) and the local pets (it tracks
`LocalPets` too, because they are Models under PenCreatures). That is about 300 anchored-assembly moves per frame on
the hub, most of them for creatures that have not moved (pen copies PenController skips beyond 120 studs) or that
are far away. Each write re-transforms every part in the model.

Suggested patch (behaviour-neutral):
```lua
local current = root.CFrame
if current ~= e.shown then ... end           -- unchanged
if e.shown ~= e.target then
	e.shown = e.shown:Lerp(e.target, a)
	if (e.shown.Position - e.target.Position).Magnitude < 0.01 then e.shown = e.target end -- settle
	root.CFrame = e.shown                     -- write only while easing
end
```
plus skip (snap) entries more than about 150 studs from the camera, checked at 4 Hz. Pen copies could leave the set
entirely: PenController already writes them locally and never reads them back.
Before / after: about 300 writes a frame on the hub to about 20 to 60 (the ones actually easing). Estimate 2 to 5 ms
a frame back on an iPhone 11 class phone.

### 2. Persistent shells and the hub view (Rec, world render, kit toolsmith, orchestrator for streaming)
- Shell pieces per island (LOD0 triangles): Meadow 245k, Candy 244k, Crystal 240k, Storm 215k (spec 3.4 caps a
  shell at 160k). Of these the rim (`bluff`) and `underside` are Persistent (`Shell.Rim`, `Shell.Underside`): Meadow
  150k, Candy 163k, Crystal 139k, Storm 156k, about 608k in all, loaded on every client from join and never streamed
  out. FarLodSwap keeps them drawn on purpose (13 Dec: hiding the rim left a band of sky).
- From the hub (where players spend most time) with `StreamingTargetRadius` 512: 9 Meadow stages within reach of the
  hub centre (240k), 13 from the Puff Bridge end (337k), 6 from a back plot (163k), plus the hub's 57k. Meadow's far
  mesh is never used from the hub (the hub is about 100 studs from Meadow's bounds, inside the 472 hide distance).
- Recommendations, cheapest first:
  1. Bake the rim and underside of an island into its far mesh too, and keep `Shell.Rim` and `Shell.Underside`
     Persistent only for the island the player is on (or make them Atomic with the far mesh as the stand-in). Saves
     up to about 450k triangles of resident geometry for the three islands the player is not on.
  2. Use `lite=True` and `n_masses = 2` on every shell (README "Budgets": the levers), to get back under 160k.
  3. Check in Studio whether Meadow's back row, beyond 512 from the hub, leaves a gap seen from the hub (the far mesh
     is per island and stays hidden while any of the island is near). If it does, a per-row far strip for Meadow, or
     a target radius that covers Meadow from the whole hub, is needed; the fallback in spec 3.4 (radius 352) would
     make it worse, not better.
  4. Pin `RenderFidelity = Performance` on underside and rim MeshParts (they are seen from far away or below), as
     already done for the sky clouds.

### 3. Server creature updates (Fixed)
`CreatureService.onHeartbeat` moved each live creature on every third frame (20 Hz). Each move is a root CFrame write
that replicates to every client with that creature streamed in, plus attribute writes on motion changes.
Now (`Server/Creatures/UpdateLod`, `Config.Perf.creatureLod`): full rate within 200 studs of any player (past the
longest blaster reach of 128 plus slack), one pass in 3 out to 520 studs (about 6.7 Hz), one in 10 beyond (2 Hz).
Golden Flock members on their sweep and any creature a player has painted stay at full rate. Movement is dt-based
(dt capped at 0.5 s, which the 2 Hz tier meets exactly), and every client eases poses through PoseSmoother.
Before / after: 120 creatures, 2,400 moves a second server-wide; with a third near players, a third at mid range and
a third out of sight about 1,200 (test pins at most half). In a busy server the creatures on other players' stages
(seen from 200 to 512 studs) arrive at a third of the rate: roughly 15 to 30 KB/s less downstream per phone.

### 4. Textures (Rec, kit toolsmith, palette)
Unique-texture pieces placed per island: Meadow 156 (16.7 MPx), Candy 142 (17.2), Crystal 89 (17.0), Storm 141
(30.0), hub 35 (7.1), each plus its 10 area atlases. 74 pieces are 1024 x 1024 (33 of them `any`, mostly
`T_Underside_Chunk_*`, `T_Massif_*`, `T_Ground_Flat_32_F`; 16 Storm). At about 1.33 bytes a pixel compressed with
mips, the unique textures of one island are 22 to 40 MB of GPU memory, 90 to 160 MB if a device ends up with
uncompressed RGBA.
Recommendations: move the 1024 underside and massif pieces onto the shared area atlas (rock2 already did this for
T_Rock); cap unique textures at 512 for anything whose nearest normal view is more than 64 studs away; Storm first
(30 MPx, nearly twice the others).

### 5. StatePatch batching (Fixed)
`DataService` sent a StatePatch on every Heartbeat in which anything was dirty, and `Engine.takePatches` rebuilds the
whole `toClientState` (pen list, index, pets) for each send. A tame touches pen, index, stats, xp, quests, copies and
income at once, and with Auto Tag plus pets several tames can land in consecutive frames, each sending the full pen
array again. Now: at most one send per player every `Config.Perf.statePatchMinInterval` (0.1 s). The first change
after a quiet spell still goes on the next frame (leading edge), so a purchase is as quick as before; a burst inside
the window is merged and sends the latest values once.
Before / after: worst case 60 sends and 60 state rebuilds a second per player, now 10; 3 tames landing within 100 ms
go from 3 full pen arrays to 2, a level-up frame cascade (XP, level, quests, pen) from several sends to 1 or 2.

### 6. Far LOD swap (Fixed)
`setDetail` ran `isl:GetDescendants()` (every part, attachment and weld of the island, tens of thousands) and built a
name path from the island root for each one, twice per crossing of the swap distance (hub to island, island to
island). Now it walks only the detail subtrees (`FarLodLogic.subtreeRule`, tested to agree with the per-part rule):
the Persistent rim and underside are never visited and no paths are built. Before / after: one long frame (estimate
20 to 60 ms on a phone) at each swap to a few milliseconds.

### 7. RingPulse (Rec, Blaster)
At 30 Hz it sets `Transparency` on the ring parts of every live creature (up to 120), however far away. Suggested:
skip models beyond 120 studs of the camera (as CreatureFx does) and write only when the quantised value changes.
Before / after: up to 3,600 property writes a second to about 300.

### 8. VoxelAnimalKit animator (Rec, Studio)
The licensed kit's client script animates every model with the `VoxelAnimal` tag; its code is not in git, so its
cost is unknown. Measure in the microprofiler on the hub with 8 full pens. If it is significant, stop the kit on pen
copies PenController marks `skip` (beyond 120 studs) through the kit's `stop(model)` and restart on return.

### 9 and 10. Stands and Guide (Fixed)
- Stands: the 4 Hz affordability pass now returns early when the board's key (level, affordability, cost, value,
  locked, flash, highlight, full or compact) is unchanged and no price is rolling. Purchases, upgrades and pen
  changes still force a full refresh. Before / after: up to 40 stands x (3 texts, 2 prompt strings, a stroke colour)
  four times a second to writes only on change.
- Guide: beam attachments are written only when the route point moved (more than 0.02 studs), the glow pulse in 0.02
  steps (about one write in four frames), `Enabled` only on change. Before / after per guide: 29 writes a frame to 0
  when the player stands still, about 4 a frame while walking.

### 11. Stages at the cap (Rec, layout builders)
Unique meshes 50 / 50 on Candy_01, Crystal_01 and Meadow_14; 48 to 49 on several more. Each unique mesh is at least
one draw call per material; the cap is the right one for phones. Keep new dressing to kit pieces the stage already
uses, and pull Crystal_10 (36.8k of 40k triangles) back before more props go in.

### 12. Pen copies on the hub (Rec, Creatures)
`PenDisplay.MAX_SHOWN` 24 per plot, so 192 creature models on the hub, all streamed in on every client. Options: 24
for the owner's view but 12 for other players' plots (the server cannot tell views apart, so this would be a client
hide of the lowest-value 12 on other plots), or 16 everywhere on phones. Each is a pen-feel decision for design.

### 13. Automatic quality step (Rec, Interface plus Blaster)
`settings.lowEffects` defaults to false. A small client governor could watch the frame time for the first minutes of
play and, on a sustained average under 40 fps, turn low effects on through the existing setting remote, with one
toast that says so and a way back (Settings). It needs a saved "chosen by player" flag so it never overrides a player
who turned effects back on: a PlayerData field and version bump, so it is a contract change for the orchestrator.

## Budgets now pinned by tests (`tests/perf_budget.spec.luau`)
- `Config.Perf.statePatchMinInterval` at least 0.1 s (10 sends a second per player at most); the schema refuses more
  than 0.25 s so purchases never feel late.
- `Config.Perf.creatureLod`: farStuds at least 1.25 x the longest blaster reach; the slowest tier's gap within the
  0.5 s dt cap; 120 creatures at 2 of 3 out of reach cost at most half the old 2,400 moves a second.
- Client per-frame handlers: every `RenderStepped`, `Heartbeat`, `Stepped`, `PreRender`/`PreSimulation`/
  `PostSimulation`/`PreAnimation` and `BindToRenderStep` connection in `src/Client` must be in the registry with a
  reason, at no more than its registered count per file, and the total at most `Config.Perf.maxFrameHandlers` (52;
  46 today). A new one fails the test until it is registered: prefer an accumulator, an event or Motion's loop.
- The far LOD subtree walk agrees with the per-part rule.

## Untested (needs Studio or a phone)
All of it in play: the creature slow tiers seen from another stage, StatePatch timing on purchase, the far LOD swap
when travelling, stand boards after a purchase, guide beams while walking. None of the before / after figures are
measured.

## worlds12 (22 Dec 2026): centrepieces, living props

- `maxFrameHandlers` 52 to 53 for `World/WorldLife.luau`, the one loop behind the centrepiece shows, the swaying
  props and the balloons. Measured in Studio on the Mac: 0.8 ms to pose all four centrepieces at full detail, which
  never happens in play (only the near one runs every frame).
- Each centrepiece is 50 to 110 parts and 15,000 to 25,000 triangles; the kit landmark plus far mesh it replaces was
  about 30,000. Moving pieces are merged (UnionOperation), so one piece is one draw.
- Islands stay outside the 512-stud streaming radius of the hub on purpose: any closer and a phone streams all four.
- Shadows are off on island undersides, rims, flat tiles and knee-high props (`tools/studio/world/Finish.luau`).
- After any BuildStages rebuild run `Finish.run()`, or the old landmarks come back.

## lowend (22 Dec 2026): what a phone downloads, and slow phones

ReplicatedStorage is never streamed: every player receives all of it before playing. Measured in Studio on the Mac,
new save, 12 s after joining (instances on the client):

| | Before | After |
| --- | --- | --- |
| Whole client | 174,333 | 35,993 |
| ReplicatedStorage | 140,442 | 5,752 |
| One wild Puff Bun / Acornip | 289 / 1,456 | about 30 |

- **Clips** (`Shared/Clips/ClipCodec`, `ClipLib`; tool `tools/studio/world/ClipPack.luau`): 443 KeyframeSequences became
  1.1 MB of strings in `ReplicatedStorage.CreatureClips`, shared by every copy of an animal. Checked key by key against
  the originals: within 0.15% of the animal's height. The masters are in `ServerStorage.CreatureClipSource`.
  **Run `ClipPack.run()` after adding or rebuilding any animal, or after a new version of the licensed pack.**
- **Licensed pack**: now in ServerStorage (default.project.json too); clients get only `ReplicatedStorage.CreatureKit`, built by
  ClipPack. `Creatures.server` moves the pack out again if a sync puts it back.
- **Animals** move less often far away or behind the camera (`World/SlowLogic.detail`, per device). The kit looked for an
  animal's joints once, on arrival, so one whose joints came late stood frozen for good: it now looks again for 16 s.
- Items 1 and 7 above are done: PoseSmoother writes only creatures that are easing, RingPulse only near rings on change.
- Item 13 is done without a saved field: `World/DeviceTuning` turns Low effects on for the visit when the device holds under
  27 fps for four 2 s windows. The player's own switch wins. Low effects now also turns shadows off. Its frame
  counter is transient (`maxFrameHandlers` 53 to 54). Tested by choking the client to 16 fps: it switched after 9 s.
- Render CPU, full effects then Low effects: Crystal_08 19.0 to 13.6 ms, Meadow_01 14.0 to 5.3 ms (Mac, noisy).

Not tested: a real phone, phone screen size in Studio, join time over a mobile network, memory on a phone.

## premium12 (22 Dec 2026)

- `maxFrameHandlers` 54 to 55 for `World/ShowLoop.luau`. Every new animated prop adds a show to it instead of a handler.
