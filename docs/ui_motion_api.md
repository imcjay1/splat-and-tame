# UI motion API (pass 4)

For builders making screens on the pass 4 motion system (pet inventory, stat tree, onboarding, retention). Everything is in `src/Client/UI`. Numbers live in the pure modules (`MotionCurves`, `CollectRule`, `LockModel`, `NotifyStack`), so the design pass can tune them without touching the runtime.

Rules that keep it consistent:
- All motion goes through `Motion`. Never call `TweenService` or add a `RenderStepped` connection in a screen.
- Build buttons with `Ui.button` and surfaces with `Ui.surface`. They get press, squash, hover and sound for free.
- Every `Motion` call returns a `Handle` at once (`:cancel()`, `:onDone(fn)`, `.finished`). Never `task.wait` on one.
- Do not read the settings yourself. `Motion` already respects them; for your own effects ask `Motion.effects()`.

## 1. Motion

```lua
local Motion = require(script.Parent.Motion) -- from a file in src/Client/UI
```

| Need | Call | Notes |
| --- | --- | --- |
| Spring | `Motion.spring(inst, prop, target, spec?, kick?)` | Number properties only. `spec` is a preset (`press`, `soft`, `wobble`, `panel`, `bouncy`, `gentle`), `{ stiffness, damping, mass? }` or `{ f, z }`. `kick` is a starting velocity. A new spring inherits the old one's velocity. |
| Tween | `Motion.tween(inst, dur, ease, goal, delay?)` | Eases: `snap standard decel exit back backIn elastic sine linear`. Durations: `Motion.dur`. |
| Pop-in with overshoot | `Motion.popIn(inst, { from?, delay?, spring? })` | Springs from 0.6 to full size; fades in a CanvasGroup. |
| Staggered entrance | `Motion.entrance(children, { step?, cap?, from?, delay? })` | Pop-in per child, 40 ms apart. For rows, grids, HUD blocks. |
| List stagger | `Motion.stagger(children)` | Softer (0.86 to 1). Panels use it through `Kit.enter(items, api)`; first render only. |
| Press, squash, hover | `Motion.press(btn, { face?, sound? })` | Already wired by `Ui.button`. Hover lift is mouse only. |
| One squash | `Motion.squash(face, amount?)` | A landing or a refused tap, on a UiKit face. |
| Punch / shake | `Motion.punch(inst, amount?)`, `Motion.shake(inst, { amplitude?, flash? })` | |
| Fly to a counter | `Motion.flyTo(screenPos, target, icon, count, { onArrive?, onDone?, size? })` | `icon` is an Assets key (`coin`, `pod`...) or an `rbxassetid://`. |
| Fly between elements | `Motion.flyFrom(fromGui, toGui, icon, count, opts?)` | Shared element: a reward tile to its counter, a pet card to a slot. |
| Fly from the world | `Motion.flyFromWorld(worldPos, toGui, icon, count, opts?)` | A coin or pet icon from the world to the HUD. Off screen starts at the nearest edge. Coins target: `Hud.coinsTarget()`. |
| Panel open / close | `Motion.open(frame, { backdrop?, blur? })`, `Motion.close(frame, cb?, opts?)` | Spring scale, dim and blur. Panels registered in `Panels/init.luau` get this already. |
| Connected swap | `Motion.swap(canvasGroup, dir, renderFn)` | Tab to tab or step to step: leaves one side, arrives from the other. `dir` -1 or 1. |
| Number tick-up | `Motion.countTo(label, from, to, dur?, format?)` | Punches on landing, harder for bigger gains. |
| Attention loops | `Motion.breathe`, `Motion.shine`, `Motion.badge`, `Motion.rays`, `Motion.confetti`, `Motion.floatText`, `Motion.flash` | Capped and pooled. |
| Clean up | `Motion.cancelAll(inst)` | Before you clear or rebuild content. |

Settings (both already in the Settings panel and saved):
- Reduce motion: no overshoot, squash, hover lift, slides, loops or confetti; panels fade. Counters still tick.
- Low effects: no blur (a darker dim instead), half the particles, no shine sweeps, fewer fly-to icons.
- `Motion.effects()` returns `{ blur, dim, overshoot, squash, hover, travel, particles, loops, shine }` for anything you add yourself.

Budget: at most 48 concurrent motions on a phone (64 tablet, 96 desktop). At the cap a new motion snaps to its end and loops are skipped, so keep entrances to what is on screen.

## 2. Locked features

```lua
local Locks = require(script.Parent.Locks)
Locks.bind(button, "PetFusion", { name = "Fusion" })      -- padlock, "Reach X to unlock", shake on tap, unlock celebration
local open = Locks.guard("PetFusion", function() ... end) -- wrap an action that has no bound button
```

- `Locks.bind(button, featureId, { name?, defaultLocked?, compact?, onLockedTap? })` returns `{ unbind, isLocked }`. A locked button never receives the tap.
- State, first match wins:
  1. player attribute `Unlock_<featureId>` set by the server: `true` (open), `false` (locked), `5` (until Level 5), `"Level:5"`, `"Rebirth:1"`, `"Tames:20"`, `"Stage:Meadow_05"`, `"Island:Candy"`, or any text;
  2. `Locks.set(featureId, locked, { kind, value } | { kind = "Text", label })`;
  3. `Locks.setResolver(function(featureId, state) return locked, requirement end)`, one function for the whole schedule;
  4. `defaultLocked`. With none given the feature is locked: the server pushes an attribute for every feature, so a missing one means "not pushed yet". Pass `defaultLocked = false` for a client-only feature.
- `Locks.isLocked(id)` reads that state fresh on every call, whether or not anything is bound.
- Also: `Locks.onChanged(id, fn)`, `Locks.text(id)`, `Locks.refresh()`.
- The unlock celebration (shine sweep, bounce, chime, toast) plays once per feature, only when the lock was on screen first. It never plays on join.
- The lock is presentation. The server must still refuse the action.

## 3. Notifications

```lua
local Notify = require(script.Parent.Notify)
```

| Lane | Call | Behaviour |
| --- | --- | --- |
| Top toasts | `Notify.toast(copyKey, params?)`, `Notify.text(id, text, tone?, seconds?)` | Merge repeats into "x3", capped rows, held while a panel or big reveal is up. |
| Centre popups | `Notify.popup(spec)` | One at a time, by priority, never over a cinematic or an open panel. Same `id` replaces the waiting one. |
| Side notices | `Notify.side({ key, text, tone?, icon?, seconds? })` | Right edge, three rows, merged by key, never takes taps. |

Popup spec: `{ id, priority?, title?, body?, icon?, accent?, amount? = { value, from?, icon?, format?, flyTo? }, rows? = { { icon?, text } }, button? = { text?, variant?, onClick? }, secondary?, autoClose?, sound?, confetti?, onShow?, onClose? }`, or `{ id, panel = "offline", panelArgs? }` to queue an existing panel. Priorities: `Notify.priority.low | normal | high | urgent`.

Ready-made for retention:
- `Notify.offlineEarnings()` queues the existing Offline panel (reads the pending amount from state). `Notify.offlineEarnings({ coins, body?, onClaim })` shows a card whose amount ticks up and flies to the coin counter.
- `Notify.levelUp({ level, name?, big?, rows?, onClose? })`: `big` is a centre popup with reward rows; otherwise a side notice ("Puff Bun reached level 3").
- "Offline earnings are on" notifier: `Notify.side({ key = "offlineOn", text = Copy.notify.offlineOn, icon = "clock" })`.

Player-facing text goes in `Copy.luau` (`Copy.locks`, `Copy.notify`, `Copy.toasts`).

## 4. Collecting a pet

`CollectRule` decides; `UI.client.luau` applies it to every `TameResult`:
- first time for a species (`isNewToIndex`) or a variant (`isNewFinish`): the reveal plays, scaled to rarity (`short` Common and Uncommon, `build` Rare to Legendary, `full` Mythic and Secret);
- every later catch: `Toasts.showCollect`, one small row "<Pet name> collected", tinted by rarity, merging repeats.

If the design pass adds a `variant` field (Shiny, Gold) to `TameResult`, send `isNewVariant` with it; `CollectRule` already reads both. Thresholds are in `CollectRule.config`.

## 5. Presentation queue and cursor (pass 7)

Nothing in the centre of the screen may overlap anything else. Everything centre-screen goes through `Present` (`src/Client/UI/Present.luau`; rules in `PresentQueue.luau`): one item at a time, highest priority first, at least 2.5 s of read time unless the player dismisses it, a short gap, then the next.

- `Notify.popup`, `Notify.levelUp` and `Notify.offlineEarnings` already go through it. Use them for cards and you need nothing else.
- Anything custom: `Present.enqueue({ id, priority?, ttl?, show = function(done) ... end, hide? })`. Call `done()` when it has left the screen. `ttl` drops an item that would be stale by its turn.
- A reveal with its own timeline: `Present.hold(name)` (yields until the centre is free) then `Present.release(name)`.
- While the centre is busy the top toasts and side notices wait, then show merged. `Present.isBusy()` and `Present.onBusyChanged(fn)` are there if you need them.
- Nothing new starts while a panel is open.

Modal UI must free the pointer on PC: `Cursor.hold("name")` when it opens and `Cursor.release("name")` when it closes (`Panels`, Notify cards and the Goals panel already do). It turns the blaster and its crosshair off and keeps the mouse unlocked and visible.

Roblox's PlayerList is switched off; `Leaderboard` shows a compact list on Tab under the stage strip.

## 6. Paintbox kit (UI pass 7)

`UiKit` draws the brand book's block from `Theme7` through the pure rules in `Kit7.luau`. Function names and arguments are unchanged.

- Variant keys: `green blue pink gold orange red violet teal grey paper plate card well`, `feature:<id>`, `island:<Id>`, `rarity:<Id>`. Old keys (`good`, `button`, `sunk`...) still map (`Kit7.LEGACY`).
- Text: `Ui.text({ ink = true | "soft" | "faint" })` for ink on paper (no outline); the default is white with the ink outline. In panels, `Kit.label` and `Kit.fit` default to ink.
- New pieces: `Ui.well`, `Ui.plate`, `Ui.tag`, `Ui.header`, `Ui.lockTile`, `Ui.burst`, `Ui.robux`; `Ui.tabs(parent, rows, onSelect, { accent, rail })` with rows as a string or `{ label, icon, accent }`.
- Panel modules: `feature` (header colour), `icon7` (3D icon), `rail` (phone tab rail), `noClose`, `fixed` (a body that does not scroll; `true` or `function(tab)`), `side = function(tab, fullW, form)` (width of a right-hand column that never scrolls: `api.side`, `api.sideW`, `api.sideH`). Also `api.headerRight`, `api.tabsRight`, `api.shell`, `api.gap`, `api.padding`.
- A creature anywhere is `PetCard.block(parent, api, spec)` (the rarity block; `found = false` gives the lock tile).
- Icons: `Ui.icon("<ui7 key>", size)`; ids come from `Shared.Ui.Icons7` into `Assets.ui7`.
