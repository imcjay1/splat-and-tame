# Splat and Tame: brand and UI system, "Paintbox" (pass 7)

Owner: UI art director. Tokens: `src/Client/UI/Theme7.luau` (tested by `tests/ui_theme7.spec.luau`). Icons: `assets/ui7/icons/`. Build plan: `docs/ui7_plan.md`.
Target mockups (the builders match these): `/mnt/user-data/outputs/s/ui7_mock_*.png`. Re-render with `tools/ui7/mock/render.py`.

This replaces the visual language of `docs/ui_vfx_spec.md` sections 1, 3 and 4. The Motion API (`docs/ui_motion_api.md`) and the presentation queue (`Present`, `PresentQueue`) stay exactly as they are; this book says how to use them.

## 0. Why the old look read as cheap

Cameron's screenshots, 14 Dec: navy and purple glass panels over a bright pastel voxel world.

1. The UI is dark and cool; the world is bright and warm. The interface looks like it belongs to a different game.
2. Everything is the same purple. Skills, Shop and Quests are told apart by one header tint, so nothing has a place.
3. Flat line glyphs (a white padlock, a white star) next to a 3D voxel world. Icons carry no craft.
4. Panels use about 40 percent of the screen and then clip their own content (the skill tree shows four half nodes).
5. Soft gloss and blur stand in for structure. There is no edge, so nothing feels pressable.
6. Several things speak at once (gate card over unlock card over side notice over toast).

Paintbox answers each one: light paper surfaces, one colour per feature, 3D voxel icons, panels at 70 to 90 percent, a hard block edge on everything raised, and one voice at a time.

## 1. Principles

1. **Paper, ink, paint.** Surfaces are warm paper. Structure is one ink colour (`#1B1D42`): every outline and all dark text. Colour is paint, and paint always means something (section 2.3).
2. **Everything is a block.** A raised element is a face, an ink outline around it, and a darker block edge under it, like a voxel seen from the front. Pressing moves the face down into its edge. No blur, no glass, no soft glow used as a surface.
3. **One colour, one job.** Green is the main action. Gold is money. Red closes and destroys. Grey is locked and nothing else. A feature keeps its colour everywhere: its HUD button, its panel header, its toasts.
4. **The world stays visible.** HUD pieces hug the edges and the middle 60 percent of the screen is clear. HUD plates are the only dark surface, because they sit on a bright moving world.
5. **Big, then few.** Panels fill the screen (section 5) and show fewer, larger things. If it needs a scroll bar on a phone to show its first decision, the layout is wrong.
6. **One voice at a time.** One centre moment, one toast row, one tip. Everything else waits its turn (section 8).
7. **Locked is a promise.** A locked thing shows what it is and exactly how to open it. It is never hidden and never just dimmed.
8. **Icons are toys.** Every icon is a chunky 3D voxel object in full colour. No flat glyphs anywhere a player can see.
9. **Motion connects.** Things arrive from where they came from and leave to where they go: a reward flies to its counter, a tab swaps sideways, a panel grows out of its button.
10. **Phone first.** Every screen is designed at 844 x 390 first, then given room on tablet and PC. Nothing tappable is under 48 px on screen.

## 2. Palette

All values are in `Theme7`. Contrast is WCAG 2 (4.5:1 body text, 3:1 large text and outlines); the Lune test fails if any pair below drops under its bar.

### Core

| Token | Hex | Use | Contrast |
|---|---|---|---|
| `ink` | `#1B1D42` | outlines, text on light | 15.3:1 on paper, 16.1:1 on card, 13.2:1 on well |
| `inkSoft` | `#4A4F7A` | secondary text | 7.4:1 on paper, 7.8:1 on card, 6.4:1 on well |
| `inkFaint` | `#5F648C` | captions, tertiary | 5.4:1 on paper, 5.7:1 on card, 4.6:1 on well |
| `paper` | `#FFF8EA` | panel body | - |
| `paperWell` | `#F3E7CE` | wells, tracks, idle tabs | - |
| `paperEdge` | `#D9C7A3` | block edge under paper | - |
| `card` | `#FFFFFF` | raised cards | - |
| `cardEdge` | `#E2D3B5` | block edge under cards | - |
| `plate` | `#1B1D42` | HUD plates, toasts (bottom stop) | white 16.1:1 |
| `plateTop` | `#2A2D5E` | HUD plates (top stop) | white 12.8:1 |
| `scrim` | `#10122B` | modal dim at 45 percent | - |

### Accents

Face gradient runs `top` to `bottom`; `edge` is the block edge and the pressed colour; `onLight` is the hue as text on paper.

| Ramp | top | base | bottom | edge | onLight | onLight on paper / well | Label | Label contrast |
|---|---|---|---|---|---|---|---|---|
| `green` | `#8BEF5A` | `#4FD136` | `#35B52A` | `#1E7A22` | `#17701B` | 5.9:1 / 5.1:1 | white | white on ink stroke 16.1:1 (ink outline on face 8.1:1) |
| `blue` | `#62C0FF` | `#2F9BFF` | `#1E7BEA` | `#1450A8` | `#1459C4` | 6.1:1 / 5.3:1 | white | white on ink stroke 16.1:1 (ink outline on face 5.6:1) |
| `pink` | `#FF8CC6` | `#FF4FA3` | `#EE2E8B` | `#A81660` | `#C2186F` | 5.4:1 / 4.7:1 | white | white on ink stroke 16.1:1 (ink outline on face 5.3:1) |
| `gold` | `#FFE76A` | `#FFC928` | `#FFA800` | `#B86E00` | `#8A5200` | 6.0:1 / 5.2:1 | ink | ink 10.5:1 on base |
| `orange` | `#FFB45C` | `#FF8A1F` | `#F06A00` | `#A84300` | `#A84300` | 5.7:1 / 4.9:1 | white | white on ink stroke 16.1:1 (ink outline on face 6.8:1) |
| `red` | `#FF8A8F` | `#FF4D5E` | `#E52B44` | `#9C1730` | `#C21F3A` | 5.6:1 / 4.8:1 | white | white on ink stroke 16.1:1 (ink outline on face 5.0:1) |
| `violet` | `#B79BFF` | `#8B5CF6` | `#7C4FEE` | `#4322A0` | `#5B2FCB` | 7.3:1 / 6.3:1 | white | white on ink stroke 16.1:1 (ink outline on face 3.8:1) |
| `teal` | `#5FE8D6` | `#19C7B5` | `#0FA596` | `#0A6B63` | `#0B6B63` | 6.0:1 / 5.2:1 | white | white on ink stroke 16.1:1 (ink outline on face 7.6:1) |
| `grey` | `#C7CBDD` | `#A3A8C2` | `#8489A8` | `#555A7A` | `#555A7A` | 6.3:1 / 5.5:1 | white | white on ink stroke 16.1:1 (ink outline on face 6.9:1) |

### Islands

| Island | primary | top | secondary | deep | onLight | onLight on paper | Label on slab |
|---|---|---|---|---|---|---|---|
| Hub | `#2F9BFF` | `#62C0FF` | `#FF8FC7` | `#1450A8` | `#1459C4` | 6.1:1 | white + ink stroke |
| Puffmeadow (greens and cream) | `#5CC24A` | `#8EE06C` | `#FFF1C4` | `#2F8F35` | `#1C6C24` | 6.2:1 | white + ink stroke |
| Sugar Shelf (pinks and caramel) | `#FF7EB8` | `#FFA9D2` | `#D9975A` | `#C2407F` | `#B82A72` | 5.5:1 | white + ink stroke |
| Glassreach (icy blue and violet) | `#6FD6FF` | `#A5E8FF` | `#9B8CFF` | `#3C8FE0` | `#1F64B8` | 5.6:1 | ink 9.8:1 |
| Thunderhead (slate and electric yellow) | `#6C79A8` | `#8E9AC6` | `#FFE23A` | `#2B3252` | `#333B5E` | 10.3:1 | white + ink stroke |

### Rarity

`base` is `Config.Rarities` (pinned by test). On paper the tier word uses `onLight`; on a HUD plate or toast it uses `onDark`.

| Tier | base | top | bottom | edge | onLight (on paper) | onDark (on plate) | Chip label | Frame |
|---|---|---|---|---|---|---|---|---|
| Common | `#C9CED6` | `#EEF1F5` | `#A9B1BE` | `#6E7686` | `#556070` 6.0:1 | `#E6E9EE` 10.6:1 | ink 7.5:1 | 3 px |
| Uncommon | `#5BD46B` | `#93F29F` | `#35B548` | `#1E7A2C` | `#196D27` 6.1:1 | `#86EE92` 9.0:1 | ink 6.0:1 | 3 px |
| Rare | `#3DA5FF` | `#86CCFF` | `#1C7BEA` | `#124FA6` | `#1362C6` 5.5:1 | `#7CC6FF` 7.0:1 | white + ink stroke | 4 px |
| Epic | `#B45CFF` | `#D9A3FF` | `#8B32E6` | `#541AA0` | `#7A2BD6` 6.3:1 | `#D49BFF` 6.1:1 | white + ink stroke | 4 px |
| Legendary | `#FFB31A` | `#FFE36B` | `#FF9200` | `#B36000` | `#8F5000` 6.0:1 | `#FFD84D` 9.3:1 | ink 7.2:1 | 5 px |
| Mythic | `#FF4FA3` | `#FF9AD5` | `#E52A85` | `#9C1458` | `#C2186F` 5.4:1 | `#FF8FD0` 6.2:1 | white + ink stroke | 5 px |
| Secret | `#1B1B2F` | `#3B2A8C` | `#1B1B2F` | `#0B0A1C` | `#3B2A8C` 10.5:1 | `#E6DCFF` 9.8:1 | white + ink stroke | 5 px |

### 2.3 What each colour means

| Role | Ramp | Used for |
|---|---|---|
| primary | green | the one main action on a screen: Claim, Collect, Equip, Upgrade, Got it |
| secondary | blue | other positive actions, selection rings, links, Index |
| premium | gold | Robux prices, the coin, VIP, rewards, Shop |
| danger | red | Release, Reset with a cost, close buttons, the alert badge, Daily |
| special | pink | pets and taming, Mythic moments |
| skill | violet | skill points, XP, level, the Skills panel |
| calm | teal | Goals, offline earnings, Rebirth, Companion branch |
| warn | orange | timers, Golden Flock, Quests, Blaster branch |
| locked | grey | locked and disabled only |

Rules:
- White text on colour always carries an ink `UIStroke` (2 px to 18 px text, 3 px to 28, 4 px to 44, 5 px above). Ink text never has a stroke. `Theme7.strokeFor(size, label)` gives the number.
- Gold, Common, Uncommon, Legendary and the Glassreach slab are light enough that their label is ink, not white.
- Never put `rarity.base` behind text for Secret (near black). Use its frame gradient (`aurora`) and `onLight` / `onDark`.
- Island colour is used for the stage strip badge, the gate moment card, stage chips and map tiles of that island. It never recolours panels.

## 3. Typography

Three faces, all shipped with Roblox (`Font.new`), nothing uploaded.

| Token | Face | Family id | Job |
|---|---|---|---|
| `hero` | Luckiest Guy | `rbxasset://fonts/families/LuckiestGuy.json` | moments and numbers: GATE OPEN titles, the coin count, level digits, reveal titles. Upper case. |
| `display` | Fredoka One | `rbxasset://fonts/families/FredokaOne.json` | panel titles, card titles, button labels, tabs |
| `bodyBold` | Builder Sans ExtraBold | `rbxasset://fonts/families/BuilderSans.json` | chips, stats, captions, toasts |
| `body` | Builder Sans Bold | same family | descriptions, popup copy |

Bangers and Gotham were tried and dropped: Bangers is italic and fights the square voxel shapes; Gotham is neutral and adds nothing Builder Sans lacks. Fredoka One stays because it is already the game's voice; Luckiest Guy is new and is what makes the big moments feel like a toy box rather than a form.

| Token | Phone | Tablet | PC | Face | Case | Use |
|---|---|---|---|---|---|---|
| `mega` | 56 | 72 | 84 | hero | upper | stage name in the gate moment, rarity reveal |
| `hero` | 40 | 48 | 56 | hero | upper | popup amounts, the coin count |
| `title` | 28 | 32 | 36 | display | title | panel titles |
| `heading` | 22 | 24 | 26 | display | title | card titles, section heads |
| `button` | 20 | 22 | 24 | display | title | button labels |
| `bodyL` | 18 | 19 | 20 | bodyBold | sentence | popup body |
| `body` | 16 | 17 | 18 | body | sentence | descriptions |
| `label` | 14 | 15 | 16 | bodyBold | sentence | chips, stats, tabs |
| `micro` | 12 | 13 | 14 | bodyBold | upper | badges, corner tags, HUD captions |

Sizes are design px; `Theme7.type(token, form, scale)` never returns less than 12 px on screen. One line wherever possible: use `Ui.fitLine` rather than wrapping a title. Sentence case for copy, never all caps outside `hero`, `mega` and `micro`.

## 4. Anatomy

Every measure is in `Theme7.component` as `{ phone, tablet, desktop }`.

### 4.1 The block

```
 ink outline (UIStroke)  ->  +--------------------+
 bevel: white 45%, 3 px  ->  |====================|   face: UIGradient top -> bottom
 inside the top edge         |       LABEL        |
                             +--------------------+
 block edge (ramp.edge)  ->  |####################|   3 to 8 px; pressing moves the face down into it
                             +--------------------+
 flat shadow (panels only):  ink at 72% transparency, 6 px straight down, no blur
```

Roblox build: a holder `Frame` coloured `ramp.edge` with `UICorner` and one ink `UIStroke`; inside it a face `Frame` (holder height minus the edge) with its own `UICorner`, a `UIGradient` and the bevel `Frame`. Press = tween the face `Position.Y` by `pressDepth` (`Motion.press` already does this on `Ui.button`). One stroke per element, never stroke the face as well.

| Element | Radius | Outline | Edge | Press |
|---|---|---|---|---|
| Panel | 24 | 5 | 8 | none |
| Card | 16 | 3 | 5 | 3 (if tappable) |
| Well (sunk) | 16 | 3 | 0, inner top shade | none |
| Button | 14 | 3 | 6 | 4 |
| HUD button, HUD plate | 16 | 3 | 5 | 3 |
| Chip | 8 | 2 | 3 | 2 |
| Skill node | 16 | 4 (capstone 5) | 5 | 3 |
| Shop card | 16 | 4 | 6 | 3 |

### 4.2 Panel

- Body: paper. Outline 5 px ink. Edge 8 px `paperEdge`. Flat shadow under it. Backdrop: `scrim` at 45 percent plus the existing blur (a darker dim with low effects).
- Header slab: the feature's ramp (`Theme7.feature`), height 46 / 60 / 68, a 4 px ink line under it, and a row of square "voxel teeth" (24 px tile, 8 px tall, `ramp.edge` at 55 percent) along its lower edge. This replaces the tiled header pattern image.
- Header content, left to right: the feature's 3D icon (it overlaps the top of the slab by 4 to 6 px), the title (`title`, white with ink stroke), a spacer, an optional context plate (skill points, coins), the close button.
- Close button: red, 42 / 48 / 52 px, INSIDE the header at the right. It never hangs off the corner (the old one sat on top of Roblox's player list).
- Body padding 9 / 16 / 16. Gap 8 / 12 / 12.
- A panel has at most one scrolling well. The detail card and the action buttons never scroll away.

### 4.3 Tabs

- A row of blocks, height 36 to 44 phone, 48 PC. The active tab is raised (5 px edge) in the feature ramp with a white stroked label; idle tabs are flat `paperWell` with `inkSoft` labels and sit 5 px lower. Every tab has its icon.
- Tabs sit left-aligned at their natural width; they do not stretch across the panel. The right end of the tab row is for context chips (count, sort).
- Switching uses `Motion.swap(group, dir, render)` with the direction of travel.
- Phones with four or more tabs (Skills): the tabs become a vertical rail of icon tiles on the left edge.

### 4.4 Buttons

| Variant | Ramp | Label | Use |
|---|---|---|---|
| primary | green | white, stroked | one per screen |
| secondary | blue | white, stroked | everything else positive |
| premium | gold | ink, with the Robux glyph before the price | real-money prices only |
| danger | red | white, stroked | destructive; always the smallest button in its row |
| quiet | paper | ink | low-stakes (Reset when free, Sort) |
| locked | grey | white, stroked, padlock icon before the label | says the requirement ("Level 3"), 0 press depth, shakes on tap |

Heights: large 52 / 56 / 60, medium 44 / 48 / 52, small 36 / 40 / 40. A coin cost goes inside the button after the label (coin icon plus number). A button never changes width when its label changes.

### 4.5 Chips, badges, tags

- Chip: 28 / 30 / 32 tall, radius 8, 2 px outline, 3 px edge. Paper chips for neutral facts (Lv 7, 12 / 60), ramp chips for state (rarity, +14/s, cost).
- Badge: a red dot with a white count, 3 px ink outline, on the top-right corner of a HUD button or tab. "!" when something is claimable.
- Tag: a small rotated (-4 degrees) ribbon on a card corner: MOST POPULAR (red), BEST VALUE (green), NEW (blue). One per card, two per screen at most.

### 4.6 Progress bars

Pill, 3 px ink outline, `paperWell` track (ink on HUD plates), fill in the owning ramp with diagonal light stripes that scroll (0.8 s per tile; off with reduced motion), a 3 px ink cap on the fill's leading end, the value centred in `label` ink. Height 20 / 22 / 24. Filling uses `Motion.tween(fill, 0.35, "decel")`; reaching 100 percent plays one `Motion.shine`.

### 4.7 Toasts

An ink plate (the HUD surface), 44 / 48 / 52 tall, radius 14, 4 px edge: a 3D icon, one line of white text with the key word in its colour (rarity `onDark`, gold for coins, orange for timers), and a gold count chip when repeats merge. One row, top centre, under the objective. Section 8 has the rules.

## 5. Grid and coverage

- 4 px grid. Spacing tokens: 4, 8, 12, 16, 24, 32.
- **Panels:** phone 90 percent of the width and 82 percent of the height, starting right under Roblox's top bar row and running to the bottom margin (756 x 316 on an 844 x 390 phone). Tablet 80 x 80 percent, centred. PC 70 x 72 percent, centred (1344 x 774 at 1920 x 1080). `Theme7.panelSize(form, w, h)`.
- **Popups** (welcome back, level up, unlock cards): phone 62 x 78 percent, tablet 50 x 55, PC 36 x 50, grown as needed to fit content, never larger than a panel.
- **Touch targets:** 48 px on screen at the very least (`Theme7.touchSize(scale)`), 56 px for anything used in play, 64 px for the HUD rail on tablet and PC. 8 px between neighbouring targets.
- **Keep-outs:** Roblox's top bar row (58 px, every device); on touch the thumbstick zone (bottom-left 220 x 200) and the jump button (bottom-right 180 x 180). `Theme7.keepOut`.

## 6. Iconography

- Style: chunky voxel-pixel 3D toy objects, soft bevels, matte clay plastic, light from the top-left, a dark outline around the silhouette, three-quarter view, saturated candy colours. 512 px, transparent. The set was generated as sheets with the HUD sheet as the style reference for every later sheet (`assets/ui7/icons/manifest.json` records the sheets).
- 75 icons: 10 HUD buttons, coin, lock, star, tick, cross, clock, skill point, alert, egg, pen, island, chest, 9 stats, 4 branches, 32 skill nodes, 8 shop items. Contact sheet: `/mnt/user-data/outputs/s/ui7_icons.png`.
- Full colour, never tinted. `Assets` entries carry `colour = true`.
- Sizes: an icon fills 66 to 74 percent of its tile. Never smaller than 20 px on screen; under 24 px use only the simple shapes (coin, lock, star, tick, clock).
- Locked state: the same icon with `ImageColor3 = (128, 132, 160)` and 0.15 transparency on a grey tile, plus the gold padlock (24 to 28 px) on the tile's top-right corner. Never a padlock alone: the player must see what is behind the lock.
- The Robux glyph is Roblox's own (`utf8.char(0xE002)` in a `TextLabel`), in ink, on gold buttons only.
- Old flat atlas glyphs (`ui_icons_atlas`) are retired from every player-facing surface once the ui7 ids are in.

## 7. Motion language

Everything goes through `Motion`. Durations are `Motion.dur`; nothing below invents a number that module does not already own, except where a value is given.

| Moment | Call | Feel |
|---|---|---|
| Panel opens | `Motion.open(frame, { backdrop, blur })`, with the scale origin at the HUD button that opened it | grows out of its button, spring `panel`, lands with one small overshoot |
| Panel closes | `Motion.close` | shrinks back toward the same button, 60 percent of the open time |
| Panel content | `Kit.enter(items, api)` (`Motion.stagger`) | header first, then tabs, then cards, 40 ms apart; first render only |
| Tab change | `Motion.swap(group, dir, render)` | old content leaves toward the old tab's side, new arrives from the new tab's side |
| Button press | `Motion.press` (built into `Ui.button`) | face drops `pressDepth` into its edge, squashes 4 percent, springs back |
| Refused tap (locked, cannot afford) | `Motion.shake(inst)` plus `Motion.squash` | two quick shakes, the price or lock flashes red once |
| Popup arrives | `Motion.popIn(card, { spring = "bouncy" })` | from 0.6 scale; rays behind it turn slowly (`Motion.rays`) |
| Popup leaves | `Motion.tween(card, dur.fast, "backIn", ...)` | shrinks slightly and drops 12 px; its reward flies out first |
| Reward lands | `Motion.flyFrom(tile, Hud.coinsTarget(), "coin", n)` then `Motion.countTo` | coins arc to the plate, the number ticks up and punches |
| Unlock | `Locks` celebration | the grey tile's colour floods in from the bottom (`Ui.setVariant` with a fade), padlock pops off upward, one shine sweep |
| Skill bought | spring the node, fill one pip, colour the connector from parent to child over 0.25 s | the tree lights up along the path the player chose |
| Toast | slides down 16 px and fades in (`decel`), holds 2.4 s, slides up and out | a merged repeat punches the count chip instead of re-entering |
| Attention | `Motion.breathe` on the ONE thing to do next (a claimable badge, an affordable node, the objective) | never more than one breathing element per screen region |

Reduced motion keeps position and colour changes, drops overshoot, squash, stripes, rays and shine. Low effects swaps blur for a darker dim. Budgets are `Motion`'s (48 concurrent motions on a phone).

## 8. Notification and flow rules

Built on `Present` / `PresentQueue` (ui/flow7). `Theme7.flow` holds the design numbers and a test pins `minRead` and `gap` to the queue's own.

**The four lanes. Each holds one thing.**

| Lane | Where | Holds | Through |
|---|---|---|---|
| Centre | middle of the screen | one moment: a reveal, a gate moment, a level-up, a reward card, an unlock card | `Present.enqueue` / `Present.hold` |
| Toast | top centre, under the objective | one row | `Notify.toast` / `Notify.text` |
| Tip | bottom centre, above the XP bar | one pill | the goal / coach system |
| Objective | top (left on PC, centre on phones) | the one standing instruction | `Hud.setGoalOverride` |

The right-edge side notices are retired (`Theme7.flow.sideRows = 0`): whatever used `Notify.side` becomes a toast.

**Priority** (maps to `PresentQueue.priority`; within a priority, first come first shown):

1. Reveal (`Present.hold`): tame cinematics. Owns the screen.
2. Gate moment (`urgent`).
3. Level-up and reward cards (`high`): level up, offline earnings, daily reward.
4. Feature unlocks that did not come from a gate, onboarding cards (`normal`).
5. Offers (`low`). Never during the first 10 minutes of a first session.

**Never stack:**
- While the centre is busy, toasts and the tip wait (the queue already does this) and the HUD hides everything except the coin plate.
- While a panel is open, nothing new starts; it plays when the panel closes.
- A toast never appears over a centre moment. If the moment already says it ("+191 coins"), the toast is dropped, not delayed.
- Each centre item is on screen at least 2.5 s unless the player dismisses it, with 0.35 s of nothing between two items.

**The gate moment** (decision on the coordinator's question a: yes, merge). Opening a gate is ONE queue item, id `gate:<stageId>`, with beats that swap inside one card frame (`Motion.swap`):

1. *Stage beat*, 2.6 s or a tap: island-coloured card, the stage number badge, GATE OPEN, the stage name in `mega`, "Puffmeadow, Stage 2 of 20", then a row of reward tiles: the coin reward first, then one tile per thing this gate unlocked. Beat pips and "Tap to continue. Next: Quests" sit under the card.
2. *Unlock beats*, at most two: the same frame swaps to the feature's own colour: its 3D icon large, its name, one line on what it does, a "Show me" primary button when there is somewhere to point (then `HudPointer` takes over after the moment) or "Got it". Each waits for a tap and moves on by itself after 6 s.
3. *Summary beat*, only when a gate unlocks more than two things: "Also unlocked" with the rest as a list.

As the stage beat leaves, the coins fly to the coin plate (`Motion.flyFrom`, 0.9 s) and the count ticks. Taps in the first 0.6 s of a beat are ignored so a firing thumb cannot skip it. Tips that the old flow raised at the same time ("Buy Fire Rate at the stand") are NOT part of the moment: they go to the tip lane when it ends. Worst case with no taps is 20.6 s, inside the queue's 30 s limit (tested).

Mock: `ui7_mock_stage_pc.png`, `ui7_mock_stage_phone.png`. Before: `ui7_mock_beforeafter_gate.png`.

## 9. Skill tree

Mock: `ui7_mock_skills_*.png`. Before and after: `ui7_mock_beforeafter_skills.png`.

- **The tree runs left to right** on every device: `Config.StatTree` `row` 1 to 6 becomes six columns (tiers), `col` 1 to 3 becomes three lanes. All nine nodes of a branch are on screen at once with no panning and no zoom. This is the answer to the half-visible nodes in the old panel, and the reason it reads on a phone.
- **Board:** a `paperWell` well with a 16 px dot grid in `paperEdge`, the branch colour washed over it at 12 percent from the left, the branch's icon as a faint (10 percent) rotated watermark in the lower right, a tier ruler along the top (TIER 1 to TIER 5, CAPSTONE) with dashed column lines. It is a workbench, not a void.
- **Branch colours and icons:** Blaster orange (toy blaster), Taming pink (lasso), Fortune gold (treasure chest), Companion teal (heart with paw). `Theme7.branch`.
- **Nodes** are rounded square blocks, 48 / 68 / 76 px, capstone 60 / 84 / 96 with a 5 px outline and a crown above it:

| State | Look |
|---|---|
| Owned (rank 1 or more) | face in the branch ramp, icon in full colour, rank pips under it (filled in the branch colour) |
| Maxed | face gold, pips gold, a gold star on the top-right corner |
| Available (can buy now) | white face with a 3 px inner ring in the branch's light tone, full-colour icon, a green "+" badge, breathing |
| Locked | grey face, icon muted, a paper chip under it with a padlock and the exact gate: "Lv 12", "Stage 30" |
| Selected | a 4 px blue ring with a white gap around the node |

- **Connectors:** right-angled (never diagonal: the world is voxels), 8 px wide with a 3 px ink outline. Bought paths are the branch colour with a 2 px highlight; unbought paths are `#C9BFA6`. A lane 1 or lane 3 node that feeds the capstone enters it from above or below, never through its neighbour.
- **Detail card** (right, 206 phone / 256 PC, never scrolls): the node's icon tile, name, "Rank 0 of 5", one sentence, a now-to-next row ("Crit chance 0% -> +3%", next in green), "At max rank" on PC, the cost as a violet chip with the skill point token, and one button: Upgrade (green), or locked (grey, "Level 12"), or "Maxed" (flat). "Reset skills" is a quiet button under the card on PC; on phones it sits at the foot of the branch rail as a fifth, smaller tile.
- **Header:** violet, with a dark plate on the right showing the skill point token and the number available.
- **Branch tabs:** PC and tablet, a row of four with icon, name and points spent. Phone, a vertical rail of four icon tiles down the left edge (62 px wide).
- **Phone sizes:** rail 62, board 436 x 226, nodes 48 with 8 px pips, detail 206. Everything a thumb needs is 48 px or more.

## 10. Shop

Mock: `ui7_mock_shop_*.png`. Before and after: `ui7_mock_beforeafter_shop.png`.

- Header gold with the player's coins in a dark plate. Tabs: Passes, Boosts, Eggs.
- **Card** (white card, 4 px outline, 6 px edge), top to bottom:
  1. an art tile in the item's own colour (gradient plus a soft conic burst), 46 percent of the card (36 on phones), with the item's 3D art larger than the tile so it breaks out of the top edge by 12 to 18 px and casts a flat shadow;
  2. the name (`heading`), centred;
  3. one benefit line, two lines at most (one on phones, with its own shorter copy);
  4. the price button, full width.
- **Item art direction:** one hero object per item, same voxel toy style as the icons but richer, with a few sparkles. 2x Coins: two paint-splat coins (gold tile). Auto Tag: a small hovering drone with a blaster (teal). Bigger Pen: a fenced pen with a flag and a hedge (green). VIP: a jewelled crown on a velvet cushion (violet). +2 Pet Slots: two pet beds and a plus (pink). Lucky Lure: a golden clover on a hook (green). Luck Boost: a green potion (teal). These replace the low-resolution renders in `assets/store/` and `assets/ui/shop_*.png`.
- **Price button:** gold, the Robux glyph then the number in ink, `hero` face. Nothing else on the button. Coin-priced things use a green button with the coin icon.
- **Owned:** the price button is replaced by a flat well (no edge, so it does not look pressable) with the green tick and "Owned" in green `onLight`. The art stays in full colour: owning something should look good, not greyed out.
- **Tags:** MOST POPULAR and BEST VALUE as corner ribbons. Two at most.
- **Layout:** PC and tablet, one row of five (Passes) inside a well, no scrolling. Phone, a horizontal carousel of 158 px cards with the next card peeking in and a scroll track underneath.
- Never: countdown pressure on permanent items, a price in any colour but gold, more than one line of small print.

## 11. HUD

Mock: `ui7_mock_hud_*.png`; zones: `ui7_mock_hud_zones_*.png`. The overlap in screenshot b53f03df (our chips under Roblox's player list) is gone twice over: ui/flow7 turned the Roblox list off, and nothing of ours depends on that corner being free at a fixed size.

| Element | Phone landscape (844 x 390) | Tablet | PC (1280 x 720 design) |
|---|---|---|---|
| Coin plate (coin, count in `hero`, +n/s chip) | top centre, y 62 | top centre | top centre, y 72 |
| Objective (one line and a sub-line) | centred under the coin plate, 300 wide | top-left | top-left, 330 wide |
| Quest tracker | hidden; the Quests button carries a badge | under the objective | under the objective, 250 wide |
| Stage strip (island badge, stage name, 20-step track) and the next-gate chip under it | top-right, 232 wide | top-right | top-right, 300 wide |
| Main rail: Quests, Pets, Skills, Index, Map, Shop | top-left, 3 x 2, 54 px tiles, above the thumbstick zone | left edge, 2 x 3, 68 px | left edge under the quest tracker, 2 x 3, 68 px, with captions |
| Utility row: Daily, Goals, Rebirth, Settings | under the gate chip, right-aligned, 44 px, no captions, above the jump zone | bottom-right, 52 px | bottom-right, 52 px |
| Players button (touch only) | last tile of the utility row | last tile of the utility row | none: Tab opens the list |
| Our player list | opens under the stage strip | same | same (Tab) |
| Toast | top centre under the objective | under the coin plate | under the coin plate |
| Tip pill | bottom centre, above the XP bar | same | same |
| XP bar with the level badge | bottom centre, 280 wide | bottom centre | bottom centre, 400 wide |

- The ten old side buttons become six plus four: the six a player opens all session get colour, captions and size; the four low-frequency ones are smaller. Rebirth stays in the utility row, grey and locked, until stage 40.
- **Players button** (coordinator's question b): not a main-rail button. Touch players get a small blue tile at the end of the utility row that opens the same compact list `Leaderboard` shows on Tab; keyboard players get no button at all.
- Every HUD button is a block in its feature colour with its 3D icon. Locked ones are grey with the muted icon and the padlock on the corner; tapping one shows a bubble next to it with what it is, the requirement and progress toward it (`ui7_mock_locked_*.png`).
- HUD plates are ink with white text (the only dark surface). The coin count is gold `hero` with a dark stroke.
- During a centre moment only the coin plate stays. During a panel the whole HUD hides except the coin plate when the panel spends coins.
- The middle of the screen (x 25 to 75 percent, y 30 to 80 percent) is never covered by standing HUD.

## 12. Screen checklist for builders

A screen is done when: every colour, size and radius comes from `Theme7`; no flat glyph is visible; the panel hits its coverage; nothing tappable is under 48 px; one green button at most; locked things name their requirement; it matches its mock at 844 x 390 and 1920 x 1080; and nothing can appear on top of it that this book does not allow.
