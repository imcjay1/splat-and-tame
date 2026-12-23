# Splat and Tame: rules for every agent

Plan: https://claude.ai/artifact/YZc6SSD12qwjCgyE8boGJp (Splat and Tame build plan). Read it before starting.

**Start with `docs/skills/splat-tame-build/SKILL.md`** (23 Dec 2026): how to build, test and ship here now, and the faults players keep finding. Where it and this file differ, it is newer.

## The game in one line
Tag sky creatures with a paint blaster, they live on your island and earn coins, upgrade to reach rarer ones, rebirth for multipliers. Single-player friendly, 8-player servers, mobile first.

## Ownership (write only inside your own folders)

| Role | Owns |
| --- | --- |
| Orchestrator | `src/Shared/Contracts`, `tools/studio/`, `default.project.json`, `AGENTS.md`, Studio, asset uploads, streaming settings, merges |
| Economy and data | `src/Server/Data`, `src/Shared/Config`, `src/Shared/Logic` (pure shared maths: rolls, luck, costs, income); world spec: `Config/Stages.luau`, `Config/Pets.luau`, the economy rebase, gate checks, `Logic/PetMath.luau`, save migration v2 in Data |
| Creatures and combat | `src/Server/Creatures`, `src/Client/Blaster`; world spec: per-stage spawning, activity rules, Alphas, toughness, flock per stage |
| Interface | `src/Client/UI`; world spec: stage banner, stage HUD strip, gate sign UI, travel map panel, Pets tab, Continue button |
| World VFX (overhaul builder D, Ambient) | `src/Client/Blaster` (shared with Creatures, coordinate via orchestrator), `src/Client/Ambient`; world spec: island lighting presets, stage tweaks, barrier splat-burst FX |
| Monetisation and analytics | `src/Server/Commerce`, `src/Server/Analytics`; world spec: Pet Slots pass, stage progression events, GateStuck offer |
| Art lead (creature art) | `assets/` except `assets/kit/` and `assets/world/` (kit and layout roles below); world spec: `assets/creatures/`, `assets/art-direction/`, the 17 new species recolours and turntables |
| World systems | `src/Server/World/`, `src/Client/World/`: StageZones, gates, client barriers, server enforcement, waypoints, travel, chests, bounce pads, glider, first-entry detection, CurrentStage |
| Pets | `src/Server/Pets/`, `src/Client/Pets/`: equip, follow rendering, XP, buff hand-off to Logic |
| Kit toolsmith | `tools/voxel/` (pipeline: build, voxkit, validators, preview, upload, layoutgen) except `tools/voxel/defs/<category>/` and `tools/voxel/palettes/` |
| Kit modeller: terrain | `tools/voxel/defs/terrain/`, `tools/voxel/defs/sky/`; outputs `assets/kit/*/T_*`, `assets/kit/*/K_*` |
| Kit modeller: nature | `tools/voxel/defs/nature/`; outputs `assets/kit/*/N_*` |
| Kit modeller: structures | `tools/voxel/defs/structures/`, `tools/voxel/defs/hub/` (gates, bridges, fences, outposts, interactables, hub and plot props); outputs `G_`, `B_`, `F_`, `O_`, `H_`, `P_` |
| Kit modeller: candy | `tools/voxel/defs/candy/`; outputs `C_` |
| Kit modeller: crystal | `tools/voxel/defs/crystal/`; outputs `X_` |
| Kit modeller: storm | `tools/voxel/defs/storm/`; outputs `St_` |
| Landmark modeller | `tools/voxel/defs/landmarks/`; outputs `L_` (4 landmarks and set-pieces listed as landmarks) |
| Palette and texture | `tools/voxel/palettes/`, `assets/world/palettes/`, `assets/kit/previews/palettes_*`, `docs/palettes.md` (A to E plus b variants per island, the hub, skybox briefs) |
| Layout builder: Puffmeadow | `assets/world/layouts/Meadow/`, `assets/world/layouts/Hub/` |
| Layout builder: Sugar Shelf | `assets/world/layouts/Candy/` |
| Layout builder: Glassreach | `assets/world/layouts/Crystal/` |
| Layout builder: Thunderhead | `assets/world/layouts/Storm/` |
| Independent tester | reads everything, writes only `qa/`; world spec: phone performance, walkthrough of every stage, visual checks against section 2.7 |

Kit modellers write built files into the shared `assets/kit/` folders (entries, meshes, textures, previews) only under their own KitId prefixes. `assets/kit/manifest.json` is merged output of `build.py`, not hand-edited.

Kit files in git (11 Dec 2026, kept small on purpose): commit sources only. That is your defs and helpers, `assets/kit/entries/*.json`, `assets/kit/assemblies/*.json` and the named review sheets in `assets/kit/previews/` (`contact_*`, `vignette_*`, `grove_*`, `palettes_*`, `landmarks_*`). Never commit `assets/kit/meshes/`, `assets/kit/textures/` or per-piece previews (`assets/kit/previews/<KitId>*.png`): `assets/kit/.gitignore` excludes them and `python3 tools/voxel/build.py --all` rebuilds them deterministically (the upload agent runs it before uploading). `manifest.json` (orchestrator) and `uploaded_ids.json` (upload agent) stay tracked. Workflow: `tools/voxel/MODELLERS.md`.

Anything you need outside your folders goes to the orchestrator as a written request. Never edit another role's files.

UI and VFX visual work follows `docs/ui_vfx_spec.md`; all UI motion goes through `src/Client/UI/Motion.luau`.

## How work flows
1. Each builder works on its own branch: `econ/...`, `creatures/...`, `ui/...`, `commerce/...`, `art/...`, `world/...`, `pets/...`, `kit/...`, `layout/...`.
2. Build only against `src/Shared/Contracts` (remotes, data shape, events, analytics names) and `src/Shared/Config`. If a contract is missing or wrong, ask the orchestrator; do not invent your own.
3. Pure logic (economy maths, rarity rolls, save migration) gets a Lune test in `tests/` in the same change.
4. The orchestrator merges to `main`, syncs `main` to the Mac folder, and Rojo pushes it into Studio. Builders never touch Studio.
5. Play-tests happen at milestones (Test 2 18 Dec, Test 3 22 Dec, Test 4 26 Dec, friends test 27 to 28 Dec; world spec 7.6), run by the orchestrator and the independent tester.

## Contracts (day 1, orchestrator-owned; change only by request)
- `src/Shared/Contracts/Types.luau`: shared type names (RarityId, TameResult, ActionResult...).
- `Remotes.luau`: every remote, its arguments, direction, rate limit and owner. `Net.luau` is the only way to send or handle one; it validates arguments and rate-limits per player for you.
- `PlayerData.luau`: versioned save shape, `default`, `migrate` (call on every load), `toClientState` (what the client sees; field names are the StatePatch paths).
- `Events.luau`: in-process bus (`Events.server`, `Events.client`), event names with payloads, coin reasons, announcement kinds.
- `Analytics.luau`: funnel steps, economy logging rules, custom event names and fields.
- `Services.luau`: the module APIs roles call on each other (DataService, CreatureService, AnalyticsService, ClientState, BlasterController, Cinematics, Shared/Logic) and the one-entry-script-per-role layout.
- `World.luau`: Workspace folder names, CollectionService tags, attributes on creatures and players; stage parts, tags and attributes, collision groups, streaming radii.
- `src/Shared/Config/*`: all tunable data; `Schema.luau` validates it (server start and tests). Economy and data owns tuning after day 1; new files or fields are contract changes. World spec additions: `Stages.luau` (80 stages), `Pets.luau`, `Badges.luau`, `Eggs.StageEggs`, `Creatures.petTrait`, `Islands` origin/bounds/lightingPreset.
- World spec section 8 (`docs/world_spec.md`) is the source for the 80-stage contracts; `tests/contracts_*.spec.luau` pin them.

## Code rules
- Pure logic modules never `require` other modules (Roblox and Lune resolve paths differently) and never touch Roblox globals, so Lune can load them by path. Put Roblox wiring in a thin runtime module next to them.
- Tests: `lune run tests/run.luau` from the repo root runs every `tests/*.spec.luau` (helper in `tests/lib/t.luau`). Name yours `tests/<role>_<thing>.spec.luau`. All tests must pass before you hand work back.
- Static analysis: `tools/analyze.sh` (luau-lsp with Roblox types over `src/`; downloads pinned tools into `tools/.cache/` on first run) fails only on real runtime errors: unknown globals, requires that do not resolve, unknown instance or module keys, wrong argument counts, server-only containers on the client. `--all` lists the strict-mode noise too; known false positives go in `tools/analyze.baseline`.
- Strings the player sees live in `src/Client/UI` copy tables; the server sends keys, never text.
- Server is authoritative for coins, paint, tames, rolls and purchases. Never trust a client value.
- Comment the why, not the what. `--!strict` at the top of every file.

## Branches and hand-back
- Builders work in their own git worktree on their own branch, commit there, and do not push or merge; the orchestrator reviews, merges to `main`, pushes, and syncs to the Mac.
- Hand back a short report: done, untested, broken, and any contract requests.

## Standing rules
- No emojis anywhere in the game. No player-facing "bot" wording.
- Never publish. Cameron publishes.
- Nothing paid (credits, assets, services) without Cameron's approval.
- Art: no blocky placeholder ships. Every creature gets a turntable render Cameron approves before it goes in. Free models only with a licence that allows commercial use (CC0 preferred), restyled so nothing looks like a stock or clone asset.
- Mobile first: every UI is checked at iPhone 14 and iPad sizes.
- Report honestly: what is done, what is untested, what is broken. Nothing is "ready" until the tester passes it.
- UK English in docs; game text in plain English.

## Studio testing: DevHooks
`ServerStorage.DevHooks.Call` (BindableFunction, Studio only) takes `(userId, action, arg)`; the same actions exist as chat commands where noted. Actions: `grant` (coins), `reset`, `unlock` (IslandId or StageId), `flock` (seconds), `forceRare` (CreatureId), `state`, and `passes`.
`passes` sets the player's game pass ownership to exactly the set in `arg`: `"none"` (free player), `"all"`, or a comma list such as `"AutoTag,VIP"` (ids from `Config.Products`). The Studio test account owns all 5 passes, which hides free-player problems (pen size, pet slots, Auto Tag, 2x coins); run `passes none` first for any balance or tutorial test. Chat: `/passes none`. It refuses outside Studio (`RunService:IsStudio()`), and it lasts for the session: the join-time pass check in Commerce runs again on the next join.

Store hooks (robux12, through the real grant path, no Robux): `store` (`"open"` shows and "sells" items with no Roblox id or model yet, `"closed"`), `receipt` (`"<itemId>"` or `"<itemId> <purchaseId>"`), `trial` (`"<passId> on"` or `"<passId> off"`), `policy` (`"restricted"` or `"open"`), `storereset`. All are chat commands too.