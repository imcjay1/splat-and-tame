# Set 3 pets, pen life and unlock moments: handoff (21 Dec 2026)

Branch `art/rares2`: a copy of the Mac's `src` at 22:35 (what Studio runs), so it also holds the orchestrator's own
isle5c files (PetStage, PlotStage, PlotSigns, HubSigns and so on), which were not on main yet. Place saved as version 224
before isle5c; not published.

## In it
- 20 new pets (Config Creatures, Stages, Icons), summit-only odds (`Stage.rareOdds`), Logic Rolls and PodOdds,
  Engine, DataService, CreatureService, TameLogic. 14 rigs and the Studio builder in `tools/studio/world/Set3`.
- Unlock moments for all seven ranks: `src/Client/UI/Cinematic*.luau`, `CineFrame`, `StandIn`, `RevealPreview`,
  `src/Client/Fx/RareSet*`. Timings in `docs/unlock_moments.md`. Celebration, CinematicFx and SkipPlace are gone.
- Pen life: `PenFlight`, `PenWander`, `PenBudget`, `PenController`, already merged with the isle5c stage of steps.

## Not done
- Lune tests and `tools/analyze.sh` have NOT been run on any of this. Run both before merging to main.
- Cherrynip: built 22 Dec from Acornip_static. Roblox blanks the name of its images (####), so search by exact # length. A missing
  model never spawns.
- Phones, Shiny and Gold skins and most clips in motion are untested. The isle5c pen has not been checked by this chat.
- Art files (models, textures) are not in this branch: the repo is public and they are large. They are on the Mac.
