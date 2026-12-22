# hub13: the main island, one place for each thing (22 December)

Cameron's brief: a real pen for every player and nothing else on the plot, far fewer signs, one area for stats, one for
buying, one for machines, a small portal area away from the bridges, easy to find your way from front to back, and a seven
year old straight into the action.

## The plan (Config/HubLayout.luau is the only place with numbers)

| Where | What |
| --- | --- |
| West avenue, orange UPGRADES gate | the six stat stands and the luck stand, one shared set (each shows your own level) |
| East avenue, blue PORTALS gate | the four island portals (front two 0.7 size, back two 0.9) with their name signs, in a horseshoe on the landing at its end, all facing the avenue |
| North west, pink SHOP | pod shop and pods, paint nest, daily gift, store podiums |
| North east, purple MACHINES | Index, Fusion Forge, Rebirth, Skill Shrine |
| South landing | Top Players boards, podium, group board |
| Both sides of the street | eight pens. Pad on the street, first animals between pad and gate, pen behind |

- Each area has painted ground in its colour and one sign (tag BigSign). Finger posts, the paw trail, the plot frames, the
  showcase, the Pet Pods, Fuse and Skills signs and the island name plates on the portals are gone.
- All four bridges are open: the east landing has the portals round its edge, with the way to the bridge clear through the middle. The Catch Pets arch stays on Puffmeadow's bridge.
- Every island has a HOME portal beside its first pad (IslandGate, IslandId Home). It brings the player out of that
  island's own portal on the hub, walking (Travel.walkOut, IslandPortal.EXIT).

## The pen (Logic/PetStage, Server/World/PlotStage, Client/World/PlotSigns)

A fenced lawn 44 wide with one gate and the owner's name and coins a second over it. Two rows (24 studs) at the start, a row
(12 studs) more as Pen Space, Bigger Pen or rebirths add room, five at most. The next row lies behind as a pale patch only
the owner sees. The fence follows the plot tier: timber, picket, marble, gold, crystal. Pets roam the whole lawn, the best
one stands at the back on the plot's colour. Free plots have a grey sign. Pets in pens cast no real shadow (they were 800
of 1,000 shadow draws); the blob under each stays.

## The first minutes

Pad, first animal and pen in one view; the arrow to Fire Rate (about 70 studs from plots 1 and 2); then to Puffmeadow's
portal past the fountain (about 205 studs, on the east landing), which lands beside the first animals. HubRoute sends any arrow that points at an
island into that island's portal while the player is on the hub. ArriveView puts the camera behind the player after a
portal or map jump, turned aside if a waypoint post would block it. A player steps out facing the island's first gate.

## Rebuilding

`tools/studio/world/Hub13.luau` moved the live place once (`run` refuses twice). Safe to run again after changing
HubLayout: `pens()`, `portals()`, `signs()`, `homes()`; `check()` lists what stands where. Taken-away pieces are in
ServerStorage.RetiredHub13 with their tags in an attribute; delete it once nobody wants the old hub back.

Never run on this place again: BuildStages.buildHub, MapRing, MachinesBuild and SignsBuild for the hub (gates and altars on
the islands are fine). They put things back where they were. assets/world/layouts/Hub/hub.json describes the old hub.

## Checks

tests/hub13.spec.luau (nothing on a pen, nothing in anything, open bridges, areas, walks), isle5, ftue11_spawn, penview11,
world_plotdecor, qa11c_layout pass with the small runner. qa11b_fixes, clean11_hud and pen_life need Lune itself: they were
changed for the new layout and only syntax-checked here.

## Loading and upright phones (22 Dec, Cameron on an iPhone 13)

- Streaming radius 384 (was 512: the islands' detail streamed in behind their far meshes from the hub). Stages'
  Functional models are PersistentPerPlayer; Server/World/StagePersist gives each player their own few
  (Logic/StageWindow). At the spawn: 6,956 to 2,397 MeshParts, 658 to 240 textures.
- One loading screen, the Kaizen Games loader (Client/Intro/StudioLoader and SplashModel: no game's name in them, copy
  both files to use it in another game). It waits for the art round the player (Client/Intro/NearArt),
  gone by 8 s (FadeModel.MAX_WAIT).
- A phone held upright has its own HUD (Layout.hudUpright). Panels take the full height; five tabs show as pictures.
- Phones: "Equip best" is the first tile in Pets.
- Roblox's camera ignores a CFrame written while it runs: hand it over with CameraLease (World/ArriveView.setView).

## first10 (22 Dec): a new player with no passes, played from second one

- The first animals stand to the player's right (`HubLayout.zoneSide`), clear of their own body in the starting view.
- While the first gate is still too dear, the arrow leads to the next animal as long as the pen has room.
- HUD buttons arrive at most two a gate: Quests and Skills, Pets and Index, Shop and Daily, Map and Goals, Medals.
  No Robux offer card before the Shop opens (stage 4).
- For the first six stages the unlock panel holds only the new stage, new buttons, a blaster or a rare animal.
- The open quest list stays away until stage 4; the Quests button is there from the first gate.
- Held by `tests/first10.spec.luau`.
