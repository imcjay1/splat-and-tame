# live23: 23 Dec 2026, Cameron's play-test list

| He said | Why it happened | What changed |
| --- | --- | --- |
| Loader must look 100x better | a flat K with a hairline | `Intro/StudioLoader` + `SplashModel`: a 3D K cut into blades that unwind into place, ripples while it waits, winds up to leave. Parts and frames only, no downloads, names no game (copy both files into Sky Splat) |
| Sounds and things going on behind the loader | every system starts at once | `Intro/Hush` and `Audio/SoundService`: silent and still until the loader lifts, then sound fades in over 0.8 s |
| New ads | Roblox pre-roll ads | section below |
| Broken windmill | sails turned about the model's pivot, which is on the ground | `WorldLifeLogic.HUB`: anything that turns right round turns about its middle |
| Chests that will not open | 19 extra chest models were only scenery | `World/Chests` finds every `O_PaintChest*` on a stage and gives it a prompt (10 studs) and 20% of the stage chest, once (`bonusChests` in the save) |
| Fuse all, Level all | one step per pet per press, each confirmed | `BatchPets` ops `FuseAll` and `LevelAll` (`PetSweep`): one press, whole pen, as far as copies, XP and coins go |
| Giant sheep | Puffram and seven Legendaries were modelled 20 to 110 studs tall | `Placement.fit`: a body over its rarity's limit is brought to the usual size, whatever the model |
| Pets weak, bunched, far | 50% hits every 2 s from 70 studs, 3 studs apart | 80% every 1.8 s from 110 studs; 7 and 5 stud spacing; `PetChase`: they run to the animal, stand round it, fire from there and come home |
| Egg screen | panel stayed up behind it, burst after 0.6 s | the egg has the screen to itself; the pod's animals circle it as shapes, then its light climbs the rarities and stops on the real one (`HatchModel` `suspense`). Auto open is unchanged |
| Egg not noticed from afar | label only within 30 studs | `UI/EggBeacon`: a column of light on every open altar, a badge with egg, price and distance on the nearest |
| Skill tree hover | a strip at the bottom, no cost | a card beside the node: what it does, now and next, cost, what is missing. Tap on touch |
| (seen in his shots) quest card cut off | scaled from its corner inside a clipping block | `QuestChip` scales from its middle, more room round it |
| (seen in Studio) egg panel buttons cut off on a computer | the popup was 0.36 of the screen | desktop popups are 0.44 |

Found while checking, not on the list: the Skills button did nothing at any upgrade stand; the egg prompt covered the
stand's price card where both are in reach (Meadow 15); a stand's card stayed up behind panels and hatching eggs; the
unlock card and pet pop-ups landed on open screens; "8/8" was the whole pen-full message; the pet card cut "400/s" to
"400..." in a small window; the loader's 8 s cap counted advert time.

## Pre-roll ads

A short advert Roblox may show in front of a free game while it loads, on phones first, since 15 December 2026. Nothing to
switch on and no opt-out. `Player.Presence` is `Loading` until it ends, then `Connected`.

- `IntroSignal.present()` is the only reader. The loader stays up behind the advert, starts its animation again when it
  ends, and the advert does not count towards the 8 s cap (240 s safety limit).
- Music, sounds, tutorial, HUD entrance and arrival already wait for `IntroSignal`, and `waitDone` does not count advert time.
- **A new system that starts something on join must wait for `IntroSignal.waitDone(30)`.**
- Test: a NumberValue `PrerollSeconds` in ReplicatedFirst (Studio only; an attribute does not reach the client), or Player Emulator, "Show Preroll Ad". Delete it after.

Rewarded video is a different, opt-in format. On 23 Dec the game was not eligible: it was not public, its content rating
questionnaire was not finished, and it needs 2,000 visitors a month. Nothing in the code uses it yet.

## Checks that catch these again

- `tests/live23_world.spec`: full-turn pieces need a HUB, chest names, body sizes, save field.
- `tests/pets_sweep`, `pets_chase`, `ui_splash`, `eggs_altar`, `tree_radial11`.
- `tools/studio/world/Audit23.luau`: `print(require(game.ServerStorage.WorldTools.Audit23).run())` in Edit after any map
  edit or new animal. Expected today: size 8 (shown at the right size), turn 0, chest 0, float 0.
