# UI pass 7: implementation plan (Paintbox)

Read `docs/ui_brand.md` first. Tokens: `src/Client/UI/Theme7.luau`. Icons: `assets/ui7/icons/` (keys in `manifest.json`). Targets: `/mnt/user-data/outputs/s/ui7_mock_<screen>_<pc|phone>.png`. Built on `main` at 86de5331 (ui/flow7 merged: `Present`, `PresentQueue`, `Leaderboard`, `Cursor`, `Layout.TOP_CLEAR`).

Standing rules are pass 4's (`/home/claude/briefs/pass4_master.md`): own worktree and branch from `main`, never `git stash`, gates green (lune TOTAL 0 failed, analyze 0 real), UK English, no emojis, mobile first, never touch Studio, never publish. All motion through `Motion`; every centre moment through `Present`.

## 1. How the work fits together

Five builders, two waves. Brief 1 lands a checkpoint first because everyone draws with `UiKit`.

| Wave | Brief | Branch | Starts |
|---|---|---|---|
| 0 | 1 Kit and panel shell (checkpoint K) | `ui7/kit` | now; checkpoint K handed to the orchestrator as soon as section 2 is done |
| 1 | 1 (continues) Pets, Index, Quests, Daily | `ui7/kit` | after K |
| 1 | 2 HUD and notification flow | `ui7/hud` | now, in own files; rebases on K |
| 1 | 3 Skill tree | `ui7/skills` | now; rebases on K |
| 1 | 4 Shop, store art and the remaining panels | `ui7/shop` | now; rebases on K |
| 1 | 5 Onboarding and world-facing visuals | `ui7/onboard` | now; rebases on K |

The `Ui.*` function names and arguments do not change, so wave 1 builders can write against today's `UiKit` and pick up the new look when K merges.

### Rules every builder follows

1. Read colours, sizes, radii and strokes from `Theme7` only. A hex literal or a bare pixel size in a screen file is a review failure. Do not read `Theme` in new code.
2. Text on paper, cards and wells is `Theme7.colours.ink` / `inkSoft` / `inkFaint` with no stroke. Text on colour or on a plate is white with `Theme7.strokeFor(size)`. Every `Theme.colours.white` / `muted` / `faint` in your files needs this decision made.
3. Icons come from `Ui.icon("<ui7 key>", size)`; nothing player-facing uses the old flat atlas glyphs.
4. One primary (green) button per screen. Locked things use the `locked` variant and name the requirement.
5. Player-facing strings: your own copy module where one exists (`PetsCopy`, `TreeCopy`, `RetentionCopy`, `OnboardingCopy`); otherwise add keys to `Copy.luau` inside one block at the end of the file headed `-- ui7: <brief name>` so merges do not collide. Do not reword existing keys you do not own.
6. Add or update Lune tests for every pure model you change; keep the old tests passing or update them with the reason in the commit.
7. Check your screens against the mocks at 844 x 390 and 1920 x 1080 and say in your report which you could not check without Studio.

## 2. Brief 1: kit, panel shell, and the Pets, Index, Quests and Daily panels

**Owns:** `src/Client/UI/UiKit.luau`, `Assets.luau`, `IconShapes.luau`, `Theme.luau` (compatibility only), `Panels/init.luau`, `Panels/Kit.luau`, `PanelModels.luau`, `PanelClose.luau`, `CardLayout.luau`, `Panels/Pets.luau`, `PetsUi/*` except `PetsHud.luau`, `PetView.luau`, `CreatureIcon.luau`, `Panels/Index.luau`, `Panels/Quests.luau`, `QuestModel.luau`, `QuestAdapter.luau`, `Panels/Daily.luau`, `RewardModel.luau`, `RewardAdapter.luau`. Tests: `ui_panels*`, `ui_pets4*`, `ui_icons`, `ui_theme` (keep green), new `ui_kit7.spec.luau`.

**Checkpoint K (do this first, hand it over, then carry on):**
- `Assets.luau`: one entry per icon in `assets/ui7/icons/manifest.json` under the same key (`quests`, `stat_luck`, `node_splatcrit`, `shop_vip`...), `colour = true`, `id = ""` until the orchestrator fills them; plus `ui7_teeth`, `ui7_dots`, `ui7_burst` for `assets/ui7/tiles/`. Where an old glyph name and a ui7 key collide (`shop`, `lock`, `star`, `settings`...), the ui7 art wins once its id is set and the old glyph stays as the fallback while it is empty.
- `UiKit.luau` draws the block (brand book 4.1): `Ui.surface`, `Ui.button`, `Ui.chip`, `Ui.progress`, `Ui.tabs`, `Ui.badge`, `Ui.closeButton`, `Ui.toggle`, `Ui.text`, `Ui.fontFace` read `Theme7`. Old variant keys keep working through one map: `button` -> blue, `good` -> green, `gold` and `coin` -> gold, `bad` -> red, `warn` and `flock` -> orange, `buttonAlt` -> teal, `pink` -> pink, `neutral` and `disabled` -> grey, `surface` -> paper, `card` -> card, `sunk` -> well, `coinsPill` -> plate, `rarity:<Id>` -> `Theme7.rarity`. New keys: `green blue pink gold orange red violet teal grey paper plate`, `feature:<id>`, `island:<Id>`.
- New helpers (signatures fixed here so other briefs can call them): `Ui.well(props, parent)`, `Ui.tag(parent, text, variant)`, `Ui.header(parent, featureId, title, iconKey)` returning `{ frame, right }` (`right` is the holder for a context plate), `Ui.plate(props, parent)` (the HUD surface), `Ui.lockTile(face, iconKey)` (muted icon plus corner padlock), `Ui.burst(parent)`, `Ui.robux(parent, size)`.
- `Panels/init.luau` and `Panels/Kit.luau`: the shell. Size from `Theme7.panelSize`; phones anchor under the top bar row, tablet and PC centre; header slab by `Theme7.feature[name]` with teeth and the feature's 3D icon; close button inside the header; `Motion.open` scale origin at the HUD button that opened the panel (`Hud.sideRects()`); tabs per brand book 4.3 (a `tabs` spec may now give `{ label, icon }` rows and `rail = true` for the phone rail).
- `tests/ui_kit7.spec.luau`: the variant map covers every key the code base passes today (grep-driven list), label colour per ramp, panel size and anchor per form.

**Then the panels** (mocks: `ui7_mock_pets_*`):
- Pets: tabs All pets / Fuse / Eggs; PC has the Team well (equipped slots, empty dashed slot, locked slot with its level, team boost), phones show equipped pets first in the grid with a tick and a "Team 3 / 4" chip; pet cards are rarity blocks (frame width by `Theme7.rarity[id].frame`, burst behind the pet, level chip top-left, name stroked at the foot); the detail card never scrolls: Equip (primary), Level up with its coin cost (secondary), Release (danger, smallest). Fuse tab and the fuse ceremony use the same cards and slots.
- Index: species cards as rarity blocks; undiscovered ones are grey lock tiles with "?"; island tabs use `Theme7.island` colours; set completion as a striped bar per island.
- Quests: one card per quest: icon tile, title, striped bar, reward chip; a finished quest turns its bar into a green Claim button in place; Rush and Weekly are tabs that show locked with their stage requirement until open.
- Daily: seven day tiles in one row (phone: scroll-free 7 x 1 at 90 percent width); claimed = tick on a flat well, today = raised gold tile breathing with Claim, future = paper tile with the day number; streak chip in the header plate.

## 3. Brief 2: HUD and notification flow

**Owns:** `Hud.luau`, `HudModel.luau`, `HudSlots.luau`, `HudFrame.luau`, `Layout.luau`, `Anchoring.luau`, `StageStrip.luau`, `StageBanner.luau`, `StageActions.luau`, `QuestChip.luau`, `BuffChip.luau`, `BuffModel.luau`, `PetsUi/PetsHud.luau`, `Goals.luau`, `Toasts.luau`, `ToastQueue.luau`, `Notify.luau`, `NotifyStack.luau`, `NotifyPrep.luau`, `NoticeThrottle.luau`, `Banners.luau`, `Celebrations.luau`, `Celebration.luau`, `Present.luau`, `PresentQueue.luau`, `Leaderboard.luau`, `LeaderboardModel.luau`, `Locks.luau`, `LockModel.luau`, `Copy.luau` (file owner), `UI.client.luau` (wiring). Tests: `ui_hud`, `ui_layout`, `ui_devices`, `ui_notify`, `ui_flow7`, `retain_hudslots`, new `ui_hud7.spec.luau`.

Mocks: `ui7_mock_hud_*`, `ui7_mock_hud_zones_*`, `ui7_mock_toast_*`, `ui7_mock_stage_*`, `ui7_mock_locked_*`.

- **Layout** (brand book 11): `Layout.hud` gives the new rects per form. Main rail of six (Quests, Pets, Skills, Index, Map, Shop): phone 3 x 2 top-left above the thumbstick keep-out, tablet and PC 2 x 3 on the left edge. Utility row of four (Daily, Goals, Rebirth, Settings): phone under the gate chip and above the jump keep-out, PC bottom-right. `HudSlots` gets a `group = "main" | "utility"` field; unknown slots default to utility. Keep-outs from `Theme7.keepOut`; a Lune test proves no HUD rect overlaps a keep-out, another HUD rect or the centre box (x 25 to 75 percent, y 30 to 80 percent) at 844 x 390, 390 x 844, 1180 x 820 and 1280 x 720.
- **Pieces:** coin plate (plate, coin icon overlapping its left end, count in `hero` gold, +n/s green chip); objective plate; quest tracker plate (PC and tablet only; phone uses the Quests badge); stage strip (island badge by `Theme7.island`, 20-step track, gold next-gate chip); HUD buttons as feature-coloured blocks with 3D icons and captions (no captions in the utility row on phones); locked buttons via `Ui.lockTile` plus the bubble in `ui7_mock_locked_*` (name, requirement, progress bar), replacing the old locked toast.
- **Players button** (touch only): last tile of the utility row; opens `Leaderboard` under the stage strip. Not shown when a keyboard is present.
- **Toasts:** one row (`Theme7.flow.toastRows`), plate style, top centre under the objective; merged repeats punch the count chip. `Notify.side` stays as an API but renders as a toast.
- **Gate moment** (brand book 8): `StageBanner` enqueues ONE `Present` item `gate:<stageId>` at `urgent` whose `show` runs the beats (stage, up to two unlock beats, summary) with `Motion.swap` inside one card. Unlock cards raised by the same gate are passed in instead of being enqueued separately: expose `StageBanner.addBeat(stageId, spec)` and have `UI.client.luau` collect unlocks that arrive within 0.5 s of the gate (brief 5 calls it from `UnlockCards`). An unlock with no gate still uses `Notify.popup`. Numbers in `Theme7.flow.gateMoment`. Pure sequencing goes in a model with tests: beat order, cap, auto-advance, tap guard, worst-case duration.
- While the centre is busy the HUD hides all but the coin plate (`Present.onBusyChanged`).

## 4. Brief 3: skill tree

**Owns:** `src/Client/StatTree/*` (`TreeView`, `TreeModel`, `TreeCopy`, `TreeController`, `XpBar`, `XpModel`, `Shrine`, `StatTree.client`), `Panels/Skills.luau`. Tests: the stat tree specs, new `tree_layout7.spec.luau`.

Mock: `ui7_mock_skills_*`. Brand book section 9 is the spec.

- Pure layout in `TreeModel`: tiers left to right (`row` -> column, `col` -> lane), node and capstone sizes from `Theme7.component.treeNode`, connector polylines (right-angled; lane 1 and 3 into the capstone from above or below). Test: all nine nodes of every branch fit the board at 844 x 390 and 1280 x 720 with no overlap and 48 px or more per node on screen; every `requires` pair has a connector.
- No drag, no pinch, no zoom: delete that code and its hint text.
- Node states (owned, maxed, available, locked, selected) and the detail card exactly as the table in section 9. Icons by `manifest.json` `node` map. Locked chips show the real gate from `Config.StatTree` (`level`, `stage`).
- Buying: spring the node, fill the pip, tween the connector colour parent to child, tick the header's point plate down; `Motion.shake` and a red flash on the cost chip when the player cannot afford it.
- Branch tabs: row on PC and tablet, icon rail on phones (`rail = true` from brief 1), colours and icons from `Theme7.branch`.
- `XpBar`: violet striped bar on an ink track with the level badge block (brand book 11); a badge shows unspent points.

## 5. Brief 4: shop, store art and the remaining panels

**Owns:** `Panels/Shop.luau`, `Offers.luau`, `Panels/Eggs.luau`, `Panels/StageEgg.luau`, `Panels/Map.luau`, `IslandPick.luau`, `Panels/Rebirth.luau`, `Panels/Settings.luau`, `Panels/Offline.luau`, `Panels/Unlock.luau`, `assets/store/` (with the art lead's agreement: the ui7 files are already there), `tools/ui7/`. Tests: shop and monetisation UI specs, `ui_panels_overhaul` parts for these panels.

Mocks: `ui7_mock_shop_*`, `ui7_mock_welcome_*`.

- Shop cards per brand book 10: art tile in the item's colour with `Ui.burst`, art breaking out of the top, name, benefit line (phones use the short copy), gold price button with `Ui.robux`, Owned as a flat well with a tick. Product-to-art map is `manifest.json` `product`. PC and tablet: one row of five; phone: carousel with the next card peeking in. Tags from data (`MOST POPULAR` on 2x Coins, `BEST VALUE` on VIP).
- Store art: `assets/store/ui7_<ProductId>.png` (512 px, art on its colour tile) are the new game pass and product icons; the old `pass_*.png` and `assets/ui/shop_*.png` are retired once ids are in.
- Welcome back (`Panels/Offline.luau`): teal header, pen scene in a well, amount in `hero` gold ticking up (`Motion.countTo`), "Away 1h 42m" and "Earns for up to 2h" chips, one Collect button; on Collect the coins fly to the coin plate. No close button: Collect is the only way out.
- Map: island tiles in `Theme7.island` colours with stage progress bars; locked islands are lock tiles naming the gate. Rebirth: teal; shows what is kept and what the multiplier becomes as a now-to-next row. Settings: grey header, toggles as blocks (green on, grey off). Eggs and StageEgg: pink; egg art from `egg` / `shop_egg`; odds as rarity chips.

## 6. Brief 5: onboarding and world-facing visuals

**Owns:** `src/Client/Onboarding/*` (`Coach`, `UnlockCards`, `HudPointer`, `Layers`, `TapToClose`, `Director`, copy and models), `src/Client/Retention/*` (`GoalsPanel`, `Retention.client`, `RetentionCopy`), `src/Client/Intro/IntroView.luau`, `Guide.luau`, `GuideModel.luau`, `Stands.luau`, `StandBoard.luau`, `StandInfo.luau`, `GateSigns.luau`, `ChestHint.luau`, `Interact.luau`, `PromptUi.luau`, `Cinematics.luau` text and frames only (`CinematicStyle.luau`, `TierStyle.luau`, `TierWord.luau`, `RevealPolicy.luau`), `FeedbackFx.luau`. Tests: `onboard_*`, `intro_*`, `ui_cinematic*`, `ui_tierstyle`, `ui_standboard`.

- Unlock cards: the unlock beat of the gate moment (brand book 8): the feature's colour, its 3D icon large, name, one line, "Show me" (then `HudPointer` points at the HUD button, which plays the `Locks` unlock: colour floods in, padlock pops off) or "Got it". Hand beats to brief 2's `StageBanner.addBeat` when a gate raised them; otherwise `Notify.popup`.
- Coach bubbles and the objective copy: white card bubbles with an ink outline and a pointer, never the dark plate; one at a time; they use the tip lane or point at a thing, they never take the centre.
- `HudPointer`: a bouncing gold arrow block plus a white ring with an ink outline around the target (the ring in `ui7_mock_locked_*`).
- Goals panel: teal; goal cards like quest cards (icon tile, striped bar, reward chip, Claim in place).
- Stands, gate signs, chest hints and prompts (world billboards): ink plates with white text and 3D icons so they read against the world; price in a gold chip; a stand the player cannot afford shows the price in red `onDark`; a locked stand shows the padlock and its requirement.
- Reveals: tier word in `mega` with the rarity gradient and ink stroke; frame and rays by `Theme7.rarity`; the collected-pet card that ends a reveal is the Pets rarity block.
- Intro: Paintbox title card (paper, ink, hero face) so the first screen a player sees already carries the brand.

## 7. Orchestrator: assets to upload and wiring

Upload as Decals/Images (never publish the place), then fill `assetId` in `assets/ui7/icons/manifest.json` and the matching `id` in `Assets.luau` (brief 1 adds the empty entries at checkpoint K).

| Priority | Files | Count | Needed by |
|---|---|---|---|
| 1 | `assets/ui7/icons/`: `quests goals pets skills index map daily shop settings rebirth coin lock star check close clock skillpoint alert` | 18 | every brief |
| 1 | `assets/ui7/tiles/`: `header_teeth dot_grid burst` | 3 | brief 1 (shell), 3, 4 |
| 2 | `assets/ui7/icons/`: `stat_*` (9), `branch_*` (4), `egg pen island chest` | 17 | briefs 1, 3, 4 |
| 2 | `assets/ui7/icons/`: `node_*` | 32 | brief 3 |
| 2 | `assets/ui7/icons/`: `shop_*` | 8 | brief 4 |
| 3 | `assets/store/ui7_<ProductId>.png` as the game pass and developer product icons (DoubleCoins, AutoTag, BiggerPen, VIP, PetSlots, LuckyLure, LuckBoost30) | 7 | store pages |

Total 78 images in the place plus 7 store icons. All are our own generated art (Runway, 6 generations), safe in the public repo.

Also for the orchestrator:
- Merge order: `ui7/kit` checkpoint K, then `ui7/hud`, `ui7/skills`, `ui7/shop`, `ui7/onboard`, then `ui7/kit` final. `Copy.luau` and `UI.client.luau` belong to brief 2; other briefs touch them only in their marked blocks.
- `assets/` belongs to the art lead: this pass adds `assets/ui7/` and `assets/store/ui7_*.png` only and changes nothing that exists.
- Mockups use Fredoka 700 and Nunito 900 as stand-ins for Fredoka One and Builder Sans (not on Google Fonts); Luckiest Guy is the real face. Expect small metric differences in Studio; the tokens are authoritative, not the pixels of the mock text.
- Pet renders in the mockups come from the licensed pack's icon set and live only in `/mnt/user-data/outputs/s/`; none is in the repo.

## 8. Acceptance (tester)

1. Opening a gate shows one card that walks through its beats; nothing else appears until it ends; coins fly to the plate.
2. No HUD element overlaps Roblox's top bar, the touch controls or another HUD element at iPhone 14 landscape and portrait, iPad and 1920 x 1080.
3. Every panel covers 80 to 90 percent of a phone screen and 65 to 75 percent of a PC screen and shows its first decision without scrolling.
4. The skill tree shows all nine nodes of a branch at once on a phone; every locked node names its gate.
5. No flat glyph icons remain on the HUD, panels, toasts or popups.
6. Shop: art is the new voxel set; Owned items show the tick well; prices are gold with the Robux glyph.
7. Side-by-side with each mock at 844 x 390 and 1920 x 1080: same layout, colours and hierarchy.
