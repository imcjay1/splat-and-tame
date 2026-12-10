# Splat and Tame: rules for every agent

Plan: https://claude.ai/artifact/YZc6SSD12qwjCgyE8boGJp (Splat and Tame build plan). Read it before starting.

## The game in one line
Tag sky creatures with a paint blaster, they live on your island and earn coins, upgrade to reach rarer ones, rebirth for multipliers. Single-player friendly, 8-player servers, mobile first.

## Ownership (write only inside your own folders)

| Role | Owns |
| --- | --- |
| Orchestrator | `src/Shared/Contracts`, `default.project.json`, `AGENTS.md`, Studio, asset uploads |
| Economy and data | `src/Server/Data`, `src/Shared/Config` |
| Creatures and combat | `src/Server/Creatures`, `src/Client/Blaster` |
| Interface | `src/Client/UI` |
| Monetisation and analytics | `src/Server/Commerce`, `src/Server/Analytics` |
| Art lead | `assets/` |
| Independent tester | reads everything, writes only `qa/` |

Anything you need outside your folders goes to the orchestrator as a written request. Never edit another role's files.

## How work flows
1. Each builder works on its own branch: `econ/...`, `creatures/...`, `ui/...`, `commerce/...`, `art/...`.
2. Build only against `src/Shared/Contracts` (remotes, data shape, events, analytics names) and `src/Shared/Config`. If a contract is missing or wrong, ask the orchestrator; do not invent your own.
3. Pure logic (economy maths, rarity rolls, save migration) gets a Lune test in `tests/` in the same change.
4. The orchestrator merges to `main`, syncs `main` to the Mac folder, and Rojo pushes it into Studio. Builders never touch Studio.
5. Play-tests happen at milestones (14, 18, 20 Dec), run by the orchestrator and the independent tester.

## Standing rules
- No emojis anywhere in the game. No player-facing "bot" wording.
- Never publish. Cameron publishes.
- Nothing paid (credits, assets, services) without Cameron's approval.
- Art: no blocky placeholder ships. Every creature gets a turntable render Cameron approves before it goes in. Free models only with a licence that allows commercial use (CC0 preferred), restyled so nothing looks like a stock or clone asset.
- Mobile first: every UI is checked at iPhone 14 and iPad sizes.
- Report honestly: what is done, what is untested, what is broken. Nothing is "ready" until the tester passes it.
- UK English in docs; game text in plain English.
