# pets12: the six store animals (22 Dec 2026)

Original work, built from code in `assets/creatures/ours12/gen` (nothing from the licensed pack is opened, measured or
copied). Ideas and prices: `docs/robux12.md` sections B and F. **None goes on sale before Cameron has approved its turntable.**

| Animal | In one sentence | Studs | Parts | Triangles | Reveal |
| --- | --- | --- | --- | --- | --- |
| Dribbles | A pup whose ears are two loaded paintbrushes, and he paints with them | 4.3 | 16 | 3,166 | 4.0 s |
| Rollodillo | An armadillo whose shell is a paint roller's sleeve and whose tail is its handle | 5.3 | 16 | 2,664 | 4.4 s |
| Astrotter | An otter astronaut who lies back and juggles a ringed planet | 6.7 | 14 | 7,746 | 4.8 s |
| Sledgehog | A hedgehog with icicle spines who never gets off his sledge | 5.2 | 14 | 4,836 | 4.0 s |
| Blendle | A chameleon who melts into the paint, all but his eyes and grin | 5.0 | 14 | 3,718 | 4.0 s |
| Swatchtail | A peacock whose tail is a fan deck of seven colour cards | 6.0 | 16 | 2,306 | 4.6 s |

Heights are the finished size. **Do not also scale them by `Rarities.scale`.**

## Files
- `assets/creatures/ours12/`: `<Id>_static.fbx` (1 unit = 1 stud), `_Base`, `_Shiny`, `_Gold`, `_Icon` (512, ink outline); for
  Blendle also eight `Blendle_Coat<Name>.png`, in the order and colours of `Config.Economy.paintColours`.
- `tools/studio/world/Store12/`: `<Id>.json` (joints and eight baked clips), `meta.json`, `BuildStore12.luau`, `apply_ids.py`.
- `src/Client/Fx/RevealData/Store12.luau`: the unlock rows. `tests/pets12_rigs.spec.luau`.
- Pictures: `/home/claude/shared/out/pets12/` (turntable, trick, reveal, clips per animal, and `group.png`).

## Putting them in (Edit mode)
1. Upload the PNGs (base, shiny, gold, icon; Blendle's coats). Import each `<Id>_static.fbx` with Import 3D, one Model each,
   named `<Id>_static`, in Workspace or ServerStorage. Import scale: studs, no re-orientation (as for set 3).
2. Sync, then in the command bar:
   `print(loadstring(game.ServerStorage.WorldTools.Store12.BuildStore12.Source)().run({ Dribbles = { base = 1 }, Blendle = { base = 2, coats = { Red = 3, Blue = 4, Green = 5, Gold = 6, Violet = 7, Aqua = 8, Pink = 9, Orange = 10 } } }))`
   Every line should read `missing=[]`. Astrotter also says `glass=1`, Swatchtail `turned=7`.
3. `.check()` from the same module: every animal `ok`.
4. `loadstring(game.ServerStorage.WorldTools.ClipPack.Source)().run()`. The six add about 252 KB of clip text.
5. `python3 -I tools/studio/world/Store12/apply_ids.py ids.json` for icons and skins (same shape of file as set 3).
6. Delete the imported `_static` models. `.undo()` takes the animals out again.

## What code can use
- Clips: Idle, Walk, Run, Eat, Celebrate, Spawn, **Trick** (3.6 to 4.4 s, starts and ends in Idle's first pose), **Reveal** (ends in
  a held pose facing the player). Attributes on each model: `StoreAnimal`, `Trick`, `TrickSeconds`.
- Loose pieces (drops, stripes, snow) live inside the body and come out in a clip. They hang from the Root, so a clip that is
  cut short puts them back by itself with the next clip's fade.
- Tricks travel up to 25 voxels (4 studs) from the middle. Give them room on the store podium.

### Blendle's coat and veil (needs a few lines of client code; the clips read well without it)
- **Coat**: `Coat_Red` to `Coat_Orange` on the model are texture ids. To take a colour, set that id as `TextureID` on every MeshPart
  that has a texture. Nearest of the eight to the ground he stands on; the player's own `PaintColour` after a Trick.
- **Veil**: `RevealData/Store12.Blendle.veil`. While Trick or Reveal plays, part `i` of `order` (from 0) has transparency
  `gone * (1 - ease(t, fadeIn[1] + i * stagger, fadeIn[2] + i * stagger))`, where `gone` is 1 in Reveal and in Trick
  `ease(t, fadeOut[1] + (n - 1 - i) * stagger, fadeOut[2] + (n - 1 - i) * stagger)`; `ease(t, a, b)` is smoothstep. Swap the coat at `newCoat`.
  Never touch the eyes, lids and grin. Put every part back to 0 when the clip stops for any reason.

## Changing an animal
`cd assets/creatures/ours12/gen`, then `python3 look.py dribbles static Trick:0:3.6:18 check size` for quick sheets in `/tmp/p12` (about a
second), and `python3 make.py dribbles` for every file and picture (minutes). Needs bpy, numpy, OpenCV, Pillow and gcc.
`vox12.py` holds the voxels, the springs that make ears and scarves lag, the baking (it thins keys the way ClipPack does) and
`check`: loop seams, jumps and parts under the floor.
