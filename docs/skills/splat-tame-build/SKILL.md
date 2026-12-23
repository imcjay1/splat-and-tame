---
name: splat-tame-build
description: Build, fix, test or expand Splat and Tame (Kaizen Games, Roblox). Use for any game code, UI, map, pets, eggs, economy, ads or live-bug work on it, before touching the repo or Studio.
---

# Building Splat and Tame

Voxel creature collector: paint wild animals, they join your pen and earn coins, open 80 stages over 4 islands. Phones first.
Read this, then `AGENTS.md`, then the newest `docs/live*.md`. Making a new animal: use the `splat-voxel-creatures` skill.

## Hard rules

- **Never publish.** Cameron publishes. Nothing paid (Robux, credits, ads) without his yes. Accepting terms or changing Creator Hub settings needs his yes too.
- The GitHub repo is public. The licensed animal pack is git-ignored: never push it, share it, put it on the Creator Store or commit renders of it.
- No emojis in the game. No player-facing "bot" wording. Never ask him for screenshots or manual steps you can do.
- Save data only ever gains fields (`Contracts/PlayerData`: a default, and tolerate it missing).
- Never run `BuildStages.buildHub`, MapRing, MachinesBuild or SignsBuild on the live place: they put an old hub back.
- After adding or rebuilding an animal, run `ClipPack.run()` from `ServerStorage.WorldTools`.
- Other chats use the same Mac folder and Studio. Compare the Mac file with `main` before overwriting; merge, do not replace. Do not stop a Play you did not start.
- Work alone unless he asks for agents. Short reports, straight answer first, full paths.

## Where things are

| What | Where |
| --- | --- |
| Repo | `imcjay1/splat-and-tame`, branch `main`; work in a git worktree, never `git stash` |
| Mac mirror (Rojo syncs it into Studio) | `/Users/cam77/Documents/Roblox/SplatAndTame` |
| Place / universe | 131029268201094 / 10783905467. Check the Studio name first: Sky Splat may be open too, leave it alone |
| Tunable numbers | `src/Shared/Config/*` (PetPower, Combat, Economy, Eggs, Stages, Creatures, Progression) |
| Remotes, save, tags, events | `src/Shared/Contracts/*`: the only way to add a remote or a tag |
| Pure maths | `src/Shared/Logic`, and every `*Model.luau`, `*Logic.luau`: no `require` of others, no Roblox globals, so Lune can test it |
| Server | `src/Server/{Data,Creatures,Pets,World,Commerce,Retention,Onboarding}`; `Data/Engine` holds every change to a player |
| Screens | `src/Client/UI/Panels/*`; look `Theme7`, `Blocks7`; sizes `Layout`; words `Copy`, `PetsUi/PetsCopy`, `EarlyCopy` (first session, near wordless) |
| Loader | `src/Client/Intro` (`StudioLoader` + `SplashModel` are shared by all Kaizen games) |
| Pets in the world | `src/Client/Pets/PetController`, `PetChase`; damage `src/Server/Pets/PetAttackService` |
| Eggs | altar panel `Panels/StageEgg`, the hatch `Hatch` + `HatchModel`, seen from afar `EggBeacon` |
| Map tools (Edit mode) | `tools/studio/world/*` = `ServerStorage.WorldTools` |

## The loop

1. `git fetch`, new worktree and branch from `origin/main`.
2. Find the cause before changing anything. Reproduce it in Studio or in a Lune test.
3. Change the config or model first, the drawing second. Add a test that fails without the fix.
4. `lune run tests/run.luau` (about 2 minutes: run it in the background into a file) and `bash tools/analyze.sh` (must say `0 real`).
5. Sync: tar the changed files, copy to `<Mac>/.sync/`, `tar xzf --overwrite`, wait 8 s for Rojo.
6. Play, look at it on a computer **and** a phone, and use it as a player would. Then stop Play.
7. Save the place from Edit only. Commit, merge to `main` with the gates, push.
8. Report what was seen working, what was not checked, and what he must do.

## Studio facts that cost hours

- `require` in `execute_luau` gives a separate copy with no live state. Drive the server with `game.ServerStorage.DevHooks.Call:Invoke(userId, action, arg)`: `passes "none"` (first, always, for balance), `tutorial_done`, `unlock "Meadow_17"`, `setlevel 30`, `grant 5000000`, `copies "Id 20"`, `tamen 3`, `fillpen 12`, `petxp 3000`.
- Open a screen: LocalPlayer attribute `PanelPreview` = `"pets|1"`, `"skills"`, `""` to close.
- **Click coordinates are viewport pixels, not screenshot pixels.** Read `AbsolutePosition` and `ViewportSize`; screenshots are often 1.6 times bigger. On a phone preset add the left inset (47). A "dead" button is usually this: check with `UserInputService:GetMouseLocation()` before blaming the game.
- Phone preview: `StudioDeviceSimulatorService:SetDeviceAsync("iphone_13")` from the client; `"default"` afterwards.
- Attributes on a service set in Edit do not reach the client. Use a value object.
- Captures do not show AlwaysOnTop billboards.
- An advert before the game: NumberValue `PrerollSeconds` in ReplicatedFirst; delete it after.
- Edit-mode check of the whole map: `print(require(game.ServerStorage.WorldTools.Audit23).run())`.

## Faults players keep finding: check these on every change

1. **Looks usable, is not.** Every chest, stand, door and egg either works or does not look like one. Every button does something or says why.
2. **Two things in one place.** Cards docked at the same spot, a pop-up over an open screen, a world card behind a panel. Ask what else can be up at that moment. Only `UI.client`'s 0.25 s loop decides `BuyPanel` and `PortalPanel` visibility: hide them there, or it turns them back on.
3. **Many presses for one wish.** If a player wants "all", give one press that does all, no confirm unless something is lost.
4. **Numbers with no words.** "8/8", "lv up 615". Say what it is, in a few words.
5. **Cut text.** Look at the smallest window and a phone. `TextFits` false, or an ellipsis, is a fault.
6. **Size.** Models come in at any size. `Placement.fit` caps the shown size; a normal animal is never bigger than a boss.
7. **Turning parts** turn about their own middle (`WorldLifeLogic.HUB`), not the model's pivot.
8. **On join, wait.** Anything that starts on join (sound, camera, pop-up, tutorial) waits for `IntroSignal.waitDone(30)`. That covers the loader and Roblox's pre-roll adverts (`Player.Presence`).
9. **Not seen from afar.** Anything worth walking to needs a mark that shows from across the area.
10. **A moment needs a build-up.** A reward screen clears the rest of the screen first, builds, then shows the result.
11. **Scaling from a corner** inside a clipping frame cuts the edge: scale from the middle and leave room.

## Adding things

- **Animal:** `Config/Creatures`, model, icon, `ClipPack.run()`, then `Audit23`. Odds stay inside the rarity's total.
- **Stage or island:** `Config/Stages` and a layout; the pacing tests (`contracts_stages`, `robux12_pacing`) must still pass. The whole climb is about 24.5 h of play.
- **Balance:** change config, run the pacing tests, write the old and new hours in the doc. Stronger pets shorten the game.
- **Remote:** contract entry with argument types and a rate limit; the server checks everything again.
- **Per-frame work:** register it in `tests/perf_budget.spec.luau`. Low-end phones are the target.
- **Screen:** a pure layout model with a test over phone portrait, phone landscape, tablet and computer; then the view.
- **Robux items:** ids in config, honest odds shown, receipts through `Commerce` only.

## Adverts

- Pre-roll: automatic, no switch, handled by the loader.
- Rewarded video: opt-in in Creator Hub. Needs the game public, the content questionnaire done and 2,000 visitors a month. Not built into the game yet; check Roblox's current docs first.

## Done means

Tests and analyze clean, seen working in Studio on both sizes, Mac equal to `main`, place saved, doc and test written, test leftovers removed, and an honest list of what was not checked.
