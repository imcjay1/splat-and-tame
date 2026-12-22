# Ring12: the maps round the main island (22 Dec 2026)

Owner: "Disperse the maps properly around the main island rather than clumping them together align them all properly too and build bridges over to them with portals central".

| Map | Side | Origin (north-west corner) | Turn |
| --- | --- | --- | --- |
| Puffmeadow | north | -368, 0, -1040 | 0 |
| Sugar Shelf | east | 400, 0, -298 | 1 |
| Glassreach | south | -320, 0, 400 | 2 |
| Thunderhead | west | -1040, 0, -298 | 3 |

- Clockwise in travel order, so a glider or a summit portal goes to the neighbour. All at the hub's height, 256 studs from its edge; less and the corners of two maps touch.
- `Config.Islands` holds origin, turn and bridge. A stage's cell stays as it was drawn; `StageZoneLogic.turnCell` turns it. Puffmeadow sits 48 studs west of its arm because its first gate is 48 studs off its own middle: the gates line up, not the squares.
- Each arm: a 72-stud landing (lawn on a floating rock), the map's portal in the middle of it, 24 studs free either side, then six bridge spans to the map's own first gate. Walk into an open portal to hop; walk round it to cross.
- On a bridge players move 1.5 times faster (`Movement.bridgeMultiplier`, `Server/World/BridgeLogic`), capped at 45.
- The Pod Shop, forge, shrine and boards moved to the north terrace: they stood where the bridges go.
- A locked map's first gate can be walked up to now. Its barrier holds; anyone who gets past goes back to the hub.
- Far meshes show beyond 240 studs of a map (was 522): 1,024 draws at the fountain became 419.

Studio: `tools/studio/world/MapRing.luau` moved the live place (once; no undo, version 273 is the place before it). SignsBuild, MachinesBuild and Centrepieces have the new positions. `BuildStages.buildHub` and `tools/voxel/compose/islands/hub.py` still describe the OLD hub: do not run buildHub.

## After the models went in (22 Dec, 16:00)
Set by hand in the place, not by a tool: the south-east fountain lantern (30, 0, 40) and its collider moved to (38, 0, 39),
clear of the store podium. Finger posts stand at `PropSpec.postScale` 0.55. Desktop Play draws (scene, not shadows): fountain
north 700 to 830, worst seen 921 from (0, 30, 100); the guide in perf9 is 1,500.
