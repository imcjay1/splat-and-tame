# Splat and Tame: rules for every agent

Plan: https://claude.ai/artifact/YZc6SSD12qwjCgyE8boGJp (Splat and Tame build plan). Read it before starting.

## The game in one line
Tag sky creatures with a paint blaster, they live on your island and earn coins, upgrade to reach rarer ones, rebirth for multipliers. Single-player friendly, 8-player servers, mobile first.

## Ownership (write only inside your own folders)

| Role | Owns |
| --- | --- |
| Orchestrator | `src/Shared/Contracts`, `default.project.json`, `AGENTS.md`, Studio, asset uploads |
| Economy and data | `src/Server/Data`, `src/Shared/Config`, `src/Shared/Logic` (pure shared maths: rolls, luck, costs, income) |
| Creatures and combat | `src/Server/Creatures`, `src/Client/Blaster` |
| Interface | `src/Client/UI` |
| World VFX (overhaul builder D) | `src/Client/Blaster` (shared with Creatures, coordinate via orchestrator), `src/Client/Ambient` |
| Monetisation and analytics | `src/Server/Commerce`, `src/Server/Analytics` |
| Art lead | `assets/` |
| Independent tester | reads everything, writes only `qa/` |

Anything you need outside your folders goes to the orchestrator as a written request. Never edit another role's files.

UI and VFX visual work follows `docs/ui_vfx_spec.md`; all UI motion goes through `src/Client/UI/Motion.luau`.

## How work flows
1. Each builder works on its own branch: `econ/...`, `creatures/...`, `ui/...`, `commerce/...`, `art/...`.
2. Build only against `src/Shared/Contracts` (remotes, data shape, events, analytics names) and `src/Shared/Config`. If a contract is missing or wrong, ask the orchestrator; do not invent your own.
3. Pure logic (economy maths, rarity rolls, save migration) gets a Lune test in `tests/` in the same change.
4. The orchestrator merges to `main`, syncs `main` to the Mac folder, and Rojo pushes it into Studio. Builders never touch Studio.
5. Play-tests happen at milestones (14, 18, 20 Dec), run by the orchestrator and the independent tester.

## Contracts (day 1, orchestrator-owned; change only by request)
- `src/Shared/Contracts/Types.luau`: shared type names (RarityId, TameResult, ActionResult...).
- `Remotes.luau`: every remote, its arguments, direction, rate limit and owner. `Net.luau` is the only way to send or handle one; it validates arguments and rate-limits per player for you.
- `PlayerData.luau`: versioned save shape, `default`, `migrate` (call on every load), `toClientState` (what the client sees; field names are the StatePatch paths).
- `Events.luau`: in-process bus (`Events.server`, `Events.client`), event names with payloads, coin reasons, announcement kinds.
- `Analytics.luau`: funnel steps, economy logging rules, custom event names and fields.
- `Services.luau`: the module APIs roles call on each other (DataService, CreatureService, AnalyticsService, ClientState, BlasterController, Cinematics, Shared/Logic) and the one-entry-script-per-role layout.
- `World.luau`: Workspace folder names, CollectionService tags, attributes on creatures and players.
- `src/Shared/Config/*`: all tunable data; `Schema.luau` validates it (server start and tests). Economy and data owns tuning after day 1; new files or fields are contract changes.

## Code rules
- Pure logic modules never `require` other modules (Roblox and Lune resolve paths differently) and never touch Roblox globals, so Lune can load them by path. Put Roblox wiring in a thin runtime module next to them.
- Tests: `lune run tests/run.luau` from the repo root runs every `tests/*.spec.luau` (helper in `tests/lib/t.luau`). Name yours `tests/<role>_<thing>.spec.luau`. All tests must pass before you hand work back.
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
