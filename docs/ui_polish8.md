# Splat and Tame: UI polish pass 8, "make it feel premium"

Owner: design lead. Status: critique and plan for builders; no game code in this change.
Inputs: `docs/ui_brand.md` (Paintbox, pass 7), `src/Client/UI/Theme7.luau`, `Kit7.luau`, `UiKit.luau`; tester captures `ui7b_*`, `ui7c_*`, `ui7d_*` in `/mnt/user-data/outputs/s/`; Cameron's screenshots 2488475b (Pets, Fuse), 2dc9127d (PC HUD left column), 88c7826d (Quests), d6b451d1 (Index), f080eca9 (phone HUD).
New target mockups: `/mnt/user-data/outputs/s/ui8_mock_rebirth.png`, `/mnt/user-data/outputs/s/ui8_mock_map.png` (re-render with `tools/ui8/mock8.py`).

The benchmark is the top simulators and collectors on Roblox today (Pet Simulator 99, Bee Swarm, Grow a Garden, Anime Defenders): every tappable thing has depth and a reaction, each screen has one hero number or object, text is short and big, and nothing touches anything else. Paintbox already has the right parts. What is missing is discipline in how they are put together, plus a handful of bugs that make finished work look broken.

## 1. Diagnosis: the ten reasons it does not feel premium yet

1. **The main HUD rail looks disabled.** Every rail tile that started locked stays grey after it unlocks, because `buildSurface` never writes the `Variant` attribute. `Locks.luau` then stores `WasVariant = ""` and has no colour to restore (2dc9127d, ui7c 31.6K, ui7d spawn). The six most-used buttons read as "not for you".
2. **Grey means three things.** Grey marks locked tiles, incomplete Claim buttons (Goals), timers ("Next gift in 6:48:44"), unaffordable actions ("Need 10B more") and "Off" toggles. The player cannot tell "not yet" from "never" from "off", and a screen full of grey reads as dead.
3. **Rows are form rows, not game cards.** Quests, Goals, Settings and Fuse are full-width strips: a small icon, a line of text, then a bar or button stretched across 900 px. The 860 px green Claim slab in Quests and the 1280 px coin bar in Rebirth are the most obvious cases. Long flat bars dominate, and the reward, which is the point of the row, is a small chip at the edge.
4. **Too many outlines, nested too deep.** Quests has panel, well, row card, icon tile, bar and reward chip, each with a 3 px ink line: five nested outlines. On screen it looks like a wireframe, and nothing has more weight than anything else.
5. **Most text is the same size and weight.** Captions are 13 to 14 px Builder ExtraBold, and so are labels and half the values (Rebirth keep/reset labels, Index rewards, "Level 5 reward", Day labels, HUD captions). The `hero` face appears only on the coin plate. Screens have no number that makes you feel something.
6. **Stroke rule broken on cream.** The quest tracker (2dc9127d) and the pointer bubble ("Pick your first skill", ui7c) put white or gold text with an ink outline on cream paper. That combination is muddy, hard to read and looks amateur. Toasts do the opposite: ink text on an ink plate ("Not unlocked yet", ui7d toast). That is invisible.
7. **Elements touch and stack.** The tracker touches the objective plate and the rail. Rail tiles are 2 to 4 px apart. The HUD coin plate sits directly on each panel's top edge. The Golden Flock banner lies over the Settings panel. The phone toast slides under the coin plate and gets cut off ("Puff Bun colle..."). Nothing gets room to breathe.
8. **Moments do not land.** Level-up is a small dialog ("Level 5 / You reached level 5 / OK"). The gate card has no rays, and its sub-line is 16 px. Daily day 7 looks like day 2. Welcome back dropped the art tile from its mock. Goals claims have no reward flight (`GoalsPanel.luau` has no `flyFrom`). These are the dopamine screens, and they are the plainest.
9. **Panels under-fill and then scroll.** Daily leaves 70 px of empty paper. Shop's well is 40 px taller than its cards. Rebirth spreads 6 icons of 20 px across 1100 px. Yet Quests, Goals, Settings and Map cut their last row in half. Layout is not sized to content.
10. **HUD leftovers break the "one voice" rule.** The floating coin plate stays above Quests, Index, Skills, Goals, Settings, Map and Level-up, none of which spend coins. The onboarding edge pointer (the ink disc with the gold diamond) stays visible over the scrim beside every panel. The world gate billboard shows through behind the gate card at huge scale. All three compete with the screen the player opened.

## 2. Brand book amendments

Each item below is an amendment to `docs/ui_brand.md`. Builders apply it through `Theme7` and `Kit7` tokens; the screen work in section 4 depends on them. Numbers are design px, given as phone / tablet / PC.

### A1. Spacing scale (amends section 5)
- The base is 4 px. The tokens are 4, 8, 12, 16, 24, 32, 48 (`Theme7.space` adds `xxxl = 48`).
- **Measure gaps outline to outline, including the block edge.** An element's footprint is its outline plus its edge, so a tile with a 5 px edge is 5 px taller than its face. Most of the touching seen today comes from measuring face to face.
- Gaps: 8 inside a component (icon to label). 8 / 12 / 12 between siblings in a cluster (rail tiles, tab blocks, cards in a grid). 16 / 24 / 24 between clusters (objective to tracker to rail). Panel padding 12 / 16 / 20 (already in `Theme7.component.panel.padding`; Quests and Goals do not use it).
- **Nothing touches.** Two outlined edges are never closer than 8 px unless one is nested in the other. Any distance between 1 and 7 px is a bug (Lune check in A12).
- The HUD keeps 12 px from the screen's safe edges on PC and tablet, and 8 px on phone.

### A2. Type scale per device (amends section 3)
| Token | Phone | Tablet | PC | Face | Change |
|---|---|---|---|---|---|
| `mega` | 56 | 72 | 84 | hero | unchanged |
| `hero` | 40 | 48 | 56 | hero | unchanged; now **required** once per celebration and once per panel that has a headline number (Rebirth, Welcome back, Daily, level-up) |
| `title` | 28 | 32 | 36 | display | unchanged |
| `heading` | 20 | 22 | 24 | display | 2 px smaller, so card titles sit below panel titles |
| `button` | 20 | 22 | 24 | display | unchanged |
| `value` (new) | 20 | 22 | 24 | hero | numbers in chips, rewards and costs ("25", "10B", "1.9M") |
| `bodyL` | 16 | 17 | 18 | bodyBold | 2 px smaller: card support lines |
| `label` | 14 | 15 | 16 | bodyBold | unchanged |
| `micro` | 12 | 12 | 13 | bodyBold, upper | **badges and corner tags only**, never a sentence and never a HUD caption |
- HUD captions move from `micro` to `label`.
- **Three sizes per card at most.** A card uses one heading, one body or label, and one value. Two text styles of the same size and different weight in one card are not allowed.
- **Readable floor on screen** (after UIScale): 12 px on phone, 13 px on PC. The phone XP bar text (about 9 px in ui7c) and the phone HUD caption plates fail this today.
- Numbers are always `hero` or `value` and never Builder Sans. Rewards are written as an icon plus a number ("[coin] 25"), never "25 coins".

### A3. Stroke rules (amends 2.3 and 4.1)
- **One outline per element**, at 3 px. The exceptions: panel 5, chips and anything nested inside a card 2, and skill nodes as specified.
- **At most three nested outlined levels** (panel > card > chip). Below the third level, use a fill and no line: bars inside a card take a 2 px outline, wells inside a card take no outline and a `paperWell` fill.
- **Text strokes:** white text gets an ink stroke only when it sits on a colour face. Ink text never has a stroke. Coloured text (gold, green, rarity) on paper never has a stroke; use the colour's `onLight` tone. Text on an ink plate is white or `onDark` with no stroke. `Kit7` should refuse a stroke when `fill.label == ink` or the surface is paper or card.
- **Never ink on ink.** Toast and plate text colour comes from `Kit7.fill("plate").label` only.

### A4. Button anatomy (amends 4.4)
| Part | Large | Medium | Small |
|---|---|---|---|
| Height (face + edge) | 56 / 60 / 64 | 48 / 52 / 56 | 40 / 44 / 44 |
| Block edge | 7 | 6 | 4 |
| Radius | 16 | 14 | 12 |
| Outline | 3 | 3 | 2 |
| Bevel | white at 45 percent, 3 px inset, top 42 percent of the face | same | same |
| Width | at least the label plus 2 x 24, and never more than 360 PC / 280 phone except a popup's single primary button | at least label + 2 x 20, at most 240 | at least label + 2 x 16 |
- **Press:** the face drops by `edge - 2` px (large 5, medium 4, small 2), so 2 px of edge always shows. Scale 0.96 over `dur.instant` (0.06 s). Release springs back with 2 px of overshoot over `dur.base` (0.20 s). `MotionCurves.press.sink` (3) becomes per-size.
- **Hover (mouse only):** lift 2 px, top stop 8 percent lighter, cursor hand, and one shine sweep per hover entry (`dur.slow`, 0.40 s).
- **Idle shine:** only the screen's one primary claimable button. One sweep every 3.5 s.
- **States:** `primary` green, `secondary` blue, `premium` gold, `danger` red, `quiet` paper, and two new states:
  - `waiting`: paper face, ink label, clock icon, timer in `value`. For timers and "come back later". Never grey.
  - `progress`: grey face that fills with the owner ramp from the left as the requirement fills, padlock on the left, "3.1M / 10B coins" as the label. At 100 percent it becomes `primary` and plays a shine. This replaces "a long bar plus a dead button" everywhere (Rebirth, Goals, the next gate).
- `locked` (grey) stays only for a requirement that is not progress-based ("Level 12", "Stage 30").
- A button holds an icon and a label, or a label and a value. It never holds two lines.

### A5. Card anatomy (new, section 4.8)
```
+--[3 px ink, radius 16, edge 5, white face, padding 14 / 12 / 10]-----------------------------+
| [icon tile 64/56/48]  Title (heading, 1 line)                  [value chip]  [action]  |
| [ icon 48 in tile ]   Support line (bodyL, 1 line)  or  bar (max 280 px)                 |
+-----------------------------------------------------------------------------------------+
```
- A row card is 84 / 92 / 100 tall. A grid card is square or 4:5.
- **Content limits per card:** 1 icon tile, 1 title of 24 characters or fewer, 1 support line of 40 characters or fewer on PC and 28 on phone (anything longer goes to a detail card), 1 meta element (a chip **or** a bar, not both), and 1 action.
- The icon tile is filled with the item's colour washed to 25 percent (for example coin gold `#FFF1C4`, luck green `#DDF7D0`, paint pink `#FFE0EF`), with a 2 px outline.
- **The reward is the hero of a quest-type card.** It sits right of centre as icon (32) plus `value` number, and moves into the Claim button when the card is claimable: "Claim [coin] 25".
- Completed cards drop to 60 percent opacity behind a green tick stamp and sort to the bottom. Claimable cards sort to the top.

### A6. Progress bar anatomy (amends 4.6)
- Heights: 20 / 22 / 24 standard and 12 / 14 / 14 compact (HUD tracker, cards). Outline 3 standard, 2 compact.
- **Maximum length:** 280 px phone and 320 px PC, or 45 percent of the container, whichever is less. The exceptions are the XP bar (A9) and a hero bar that is the only element of its card. A bar is never the widest thing in a panel.
- The label goes inside, centred, when the bar is 22 px or taller. Otherwise it goes right of the bar in `label`.
- The fill is never thinner than the bar is tall (a pill, not a sliver). A 0 percent bar shows an empty track, not a 2 px stub.
- A bar that leads to an action is the `progress` button (A4), not a bar plus a button.
- The 3 px ink cap on the fill's leading end and the stripes stay as in 4.6.

### A7. Icon sizes per context (amends section 6)
| Context | Tile | Icon |
|---|---|---|
| HUD rail tile | 60 / 68 / 76 | 72 percent (44 / 49 / 55), caption under it |
| HUD utility tile | 48 / 52 / 56 | 70 percent |
| Panel header | slab 46 / 60 / 68 | 40 / 52 / 60, breaking out of the slab top by 6 |
| Tab | 44 / 48 / 52 | 26 / 28 / 32 |
| Card icon tile | 48 / 56 / 64 | 36 / 42 / 48 |
| Reward tile (gate, level-up, daily) | 64 / 72 / 80 | 44 / 52 / 60 |
| Chip | 28 / 30 / 32 | 18 / 20 / 22 |
| Inline with text | n/a | 1.2 x the text size |
| Celebration hero | n/a | 128 / 144 / 160 |
- **Every icon in a row or grid is the same size.** Today the Rebirth keep row mixes 20 and 24, and the gate tiles mix a 48 coin with a 40 star.
- Icons never sit loose on paper at under 28 px. Below that they go in a chip or tile.

### A8. Motion timings (amends section 7; all values are `MotionCurves.dur` tokens)
| Moment | Token | Detail |
|---|---|---|
| Press down / release | `instant` 0.06 / `base` 0.20 | A4 |
| Hover | `xfast` 0.09 lift, `slow` 0.40 shine | mouse only |
| Panel open / close | `medium` 0.28 spring / `fast` 0.14 | from the HUD button rect |
| Content stagger | `stagger` 0.04, 8 items max | first open only |
| Tab swap | `base` 0.20, 24 px travel | direction of the tab |
| Toast in / hold / out | `base` 0.20 decel from -16 px / 2.4 s / `fast` 0.14 | |
| Popup in | `medium` 0.28 bouncy from scale 0.6 | rays start `slow` later |
| Number count-up | `slower` 0.60 under 1K, 1.2 s above, ease-out | every reward number that lands |
| Reward fly | 0.9 s total, 40 ms between coins | to the coin plate, then a 1.08 punch on the plate |
| Bar fill | `medium` 0.28 decel | then a shine at 100 percent |
| Badge appear | `base` 0.20 pop from 0 with 1.15 overshoot | |
| Breathe | 1.6 s period, scale 1.00 to 1.04 | one element per screen region |
| Claimed stamp | `fast` 0.14 slam from 1.4 scale plus a 3 px screen-space shake on the card | Daily, Quests, Goals |

### A9. HUD anatomy additions (amends section 11)
- **Objective plate, tracker and rail form one column** on PC: the objective plate (330 wide), 16 px gap, the tracker (330 wide, the same width, ink plate), 16 px gap, then the rail. The column edge is x = 12.
- **Quest tracker:** an ink plate (`hudPlate`), never cream. Each row has the title in white `label` 16 with no stroke, the value right-aligned in `onDark` `label`, and a 12 px compact bar in the quest's ramp under it, at most 3 rows. A claimable row shows a gold small button "Claim" (ink label) in place of its value, and nothing else changes colour.
- **Coin plate width follows its content:** coin 56, the number, then the rate chip, with a minimum of 220 and 12 px padding. The 0-coin spawn state is not a 340 px empty plate.
- **XP bar:** 400 PC / 280 phone, 16 / 12 tall, label at the readable floor or hidden on phone (the level badge carries the number).

### A10. Lock, wait and off are three looks (amends section 6)
- **Locked:** grey face, muted icon, padlock on the corner, and the requirement in words.
- **Waiting:** paper face, clock icon, timer.
- **Off:** a toggle switch (64 x 36 track; knob 28; off track `paperWell` with an ink outline; on track green; knob white with a 3 px edge). Never an "Off" button.
- **Not yet complete:** no button at all. The progress button (A4) or the bar is enough.

### A11. Centre-moment staging (amends section 8)
Every centre moment, including gate, level-up, unlock, daily reward and welcome back, gets the same stage:
- the `scrim` at 45 percent (blur when effects allow), plus a slow `burst.png` turning behind the card at 35 percent;
- the card's top slab in the moment's colour;
- one `mega` or `hero` line, one `bodyL` line, and a row of reward tiles (A7) that pop in 60 ms apart;
- one primary button (or tap to continue).

The HUD hides except for the coin plate. Onboarding pointers hide.

### A12. Enforcement
`tests/ui_theme7.spec.luau` gains:
- the new tokens (`space.xxxl`, `value`, the button sizes, the bar maximums);
- a pure checker `Kit7.overlaps(rects)` that fails on any two outlined rectangles 1 to 7 px apart;
- `Kit7.strokeAllowed(textColour, surfaceKey)`, which returns false for ink text, for any text on paper or card, and for ink on plate.

Builders call the checker from their DevChecks pass.

## 3. In-flight work: is the direction right?

- **One-page Pets (rebuild under way): right direction, with two conditions.**
  - Do not rebuild Fuse as stacked rows (2488475b shows four strips with 1000 px bars). Fuse belongs in the selected pet's detail card as a three-step ladder (Star, Shiny, Gold): each step is a 56 px icon tile with a `progress` button ("7 / 5 copies" goes green "Fuse [coin] 100").
  - "Substitutes" is a toggle switch (A10) with one line of copy, not a switch floating in the corner of a header row.
  - The team strip stays above the grid, never scrolls away, and shows empty slots as dashed `slot` tiles.
- **HUD spacing system (8 pt grid, 12 pt gaps): right idea, wrong name and one gap.**
  - The book's grid is 4 px. Keep 12 as the in-cluster gap on PC and tablet, but use 8 on phone: the 3 x 2 rail has 54 px tiles on an 844 px screen, and 12 px gaps push it into the thumbstick zone.
  - Use 16 to 24 between clusters, not 12. Twelve everywhere makes the column read as one blob.
  - Measure outline to outline including the 5 px edge (A1). The current captures show 2 to 4 px gaps because the edge is not counted.
- **Quest tracker restyle: wrong if it stays cream.** 2dc9127d shows white and gold outlined text on a cream card.
  - The HUD rule is that plates on the moving world are ink. Paper floating over the world is exactly the "different game" problem pass 7 fixed.
  - Make it an ink plate per A9, with white unstroked text and gold only on the Claim button.
- **Sprint and auto-run buttons:**
  - On PC, neither should be an on-screen button. Use Shift for sprint and a key toggle for auto-run, with a key-hint chip ("Shift") in the utility row at most.
  - On touch, they are 56 px HUD blocks (ink plate, 3 px outline, 5 px edge, radius 16, 3D icon). They go stacked above the jump keep-out (180 x 180), never inside it, with 12 px between them and the jump button.
  - The "on" state uses the orange ramp face with a 2 s `breathe` and no other effect.
  - Do not use the round translucent ink disc style of the fire button or the onboarding edge pointer: circles break "everything is a block".

## 4. Per-screen upgrade list

Each change lists the file to change and a one-line acceptance test (`AT`). "Capture" means a fresh PC 1920 x 1080 and iPhone 14 capture by the tester.

### HUD, PC
1. **Fix the grey rail.** In `UiKit.luau` `buildSurface`, write `face:SetAttribute("Variant", fill.key)`. In `Locks.luau` `buildOverlay`, fall back to `Theme7.feature[featureId]` when `WasVariant` is empty. AT: unlock Quests, Pets, Skills and Index with DevHooks `unlock`; each tile shows its feature ramp (orange, pink, violet, blue) and no tile is grey unless it shows a padlock.
2. **Build one left column with real gaps.** Apply A1 and A9 in `Hud.luau` and `HudSlots.luau`: objective 330, a 16 gap, the tracker 330, a 16 gap, then the rail with 12 gaps. AT: on a PC capture, no two outlined edges in the left column are less than 12 px apart, and the tracker is exactly as wide as the objective.
3. **Turn the tracker into an ink plate.** `QuestChip.luau`: white unstroked `label` 16, compact 12 px bars, a gold small Claim button. AT: no text in the tracker has a UIStroke, and contrast is at least 7:1 on every row.
4. **Give the rail captions room and size.** `HudSlots.luau`: captions in `label` (16 PC), icon at 72 percent, caption inside the face's lower 28 percent. AT: caption height is 16 px or more on screen, and no caption overlaps its icon.
5. **Make the coin plate hug its content.** In `Hud.luau`, the coin plate width comes from the text bounds (A9). AT: at 0 coins the plate is at most 240 px wide; at 252K the rate chip sits 8 px from the number.
6. **Make the utility row readable.** In `HudSlots.luau`, the locked Daily and Rebirth tiles keep a faint feature tint (grey face with the feature-colour edge) so the row is not three identical grey squares. AT: the capture shows four distinguishable tiles even when three are locked.

### HUD, phone
1. Apply the grey-rail fix (PC item 1). AT: the phone capture's rail shows feature colours.
2. **Name the stage pill in full or shorten it deliberately.** `StageStrip.luau`: names over 12 characters use `fitLine` down to 14 px, then a short name from Copy, never an ellipsis ("Mushro..." in ui7c). AT: all 80 stage names render without "..." at 844 x 390.
3. **Keep toasts off the coin plate.** `Toasts.luau` and `NotifyStack.luau`: on phone the toast lane is y = coin plate bottom + 8, and its width is at most 62 percent. Text fits with `fitLine` down to 14 px, then drops the sub-text. AT: ui7d's "Puff Bun collected x3" case shows whole, with nothing under the coin plate.
4. **Label or remove the unexplained buttons.** `Hud.luau`: the green "+" next to the stage pill and the gold trophy left of the coin plate either get a caption chip on first appearance or move to the utility row. AT: a new tester can name what each top-row button does from the capture alone.
5. **Bring the XP bar up to the floor.** `StatTree/XpBar.luau`: phone label at 12 px on screen or hidden, with the level badge 32 px. AT: no XP text under 12 px on screen on the iPhone 14 capture.

### Quests
1. **Rebuild rows to the card anatomy (A5).** In `Panels/Quests.luau` and `Panels/Kit.luau` (`Kit.card`, `Kit.action`), each row is:
   - a 64 icon tile and the title;
   - a bar of at most 320 px;
   - the reward as icon plus `value`;
   - a medium Claim button of at most 200 px that absorbs the reward ("Claim [coin] 25").

   AT: no element in a quest row is wider than 45 percent of the row.
2. **Make the reward look like a reward, not a button.** The reward is a gold-tinted paper chip with no edge, or it sits inside Claim. A gold block with an edge is reserved for real-money prices. AT: no non-tappable element in Quests has a block edge.
3. **One shine, one breathe, claimables first.** Sort claimable rows to the top, then in progress, then done (60 percent opacity, tick stamp). Only the first Claim breathes and shines. AT: with two claimables, exactly one element breathes.
4. **Reduce outline depth to three.** The tick tile and the bar inside a row go to a 2 px outline or none (A3). AT: the deepest outlined element in a row is at nesting level 3.
5. **Make the claim land.** `Panels/Quests.luau`: coins fly from the button to the header coin plate, the plate punches, and the stamp slams (A8). AT: a capture sequence shows the coins in flight and the count-up.
6. **Show the locked tabs with their requirement.** Rush and Weekly read "Rush, Lv 5" in `inkFaint` with the corner padlock, not a padlock beside the label. AT: each locked tab names its requirement.

### Index
1. **Undiscovered is not locked.** In `Panels/Index.luau` `buildCell`, drop the padlock from undiscovered species. Show the silhouette in ink at 80 percent on `paperWell` with a "?" number chip. The padlock stays only for species in a locked island. AT: the Puffmeadow grid shows 0 padlocks when the island is open.
2. **Add a collection header that tells you why to collect.** Above the grid, add a card with "2 / 23 found", a 280 px bar, and the next reward as icon plus value ("Find 5: [coin] 380"), plus "+10% income" as a goal chip. Put it in `setCard`/`rewardsCard`. AT: the header is visible without scrolling on PC and phone.
3. **Add a rarity cue on every cell.** Each cell carries a 6 px bottom band in its rarity ramp (known species) or `paperEdge` (unknown), and found cells get the rarity frame width from Theme7 (3 to 5 px). AT: a Legendary cell is distinguishable from a Common one in a greyscale capture.
4. **Fill the Rares layout.** Rares uses the same 9-column grid as the islands, with "Mythic and Secret 0 / 3" as a section header above, not a card below. Reward chips use `value` numbers and 20 px icons. AT: no empty area larger than 2 cells wide on the Rares tab.
5. **Fix the tab icons.** Island tabs use `island_*` icons at 28 px and locked islands show the padlock corner; Rares uses `rare`. AT: icon size is equal across all five tabs.

### Skills
Skills is closest to target; keep the structure.
1. **Detail card copy and hierarchy.** In `StatTree/TreeView.luau`:
   - the name goes in `heading`, and "Rank 0 of 5" becomes a violet chip, not orange small caps;
   - the description is one line, 40 characters or fewer;
   - the now-to-next values use `value`.

   AT: the detail card has at most 3 text sizes.
2. **Locked node chips name the gate.** Chips say "Lv 8" or "Stage 30". "Tier 1" on a node that needs the tier 1 node bought becomes "Needs Heavy Paint" in the detail card, and the chip shows a small arrow icon. AT: no locked chip says "Tier N".
3. **Tab counters.** The square "0" boxes become a points-spent chip only when the count is above 0. The green dots get a meaning ("has an affordable node") or go. AT: an untouched branch tab shows icon and name only.
4. **Reset.** "Reset skills (free)" becomes a `quiet` small button under the card. It is not an empty full-width card. AT: the reset control is 44 px tall and has an edge.
5. **Buy feedback.** Light the connector parent to child over `dur.base`, pop the node, and fill a pip (already in book 7; verify). AT: a capture sequence shows the connector colouring after Upgrade.

### Shop
Near target; these are finish items.
1. **Size the well to the cards.** In `Panels/Shop.luau`, the well height equals card height plus 2 x 12. AT: the band under the cards is 12 px, not 40.
2. **Add burst and breakout to the art tiles.** Each art tile gets `Ui.burst` at 35 percent, and the art breaks out of the tile top by 12 to 18 px (book 10 rule 1, not yet built). AT: every pass card shows the burst and the art crossing the tile edge.
3. **Keep tags off the art.** MOST POPULAR and BEST VALUE sit on the card's top-right corner at -4 degrees, overlapping the card outline, not the art. AT: no tag covers more than 10 percent of an art object.
4. **One line of benefit.** "Double every coin you earn, for good." becomes "Double coins, forever" (24 characters or fewer on PC; shorter copy on phone). Edit in `Copy.luau`. AT: every benefit fits one line at `bodyL`.
5. **Purchase feedback.** On a successful purchase, the button turns into the Owned well with a stamp slam and a confetti burst (`Celebration.luau`). AT: a capture of a test purchase shows the Owned state within 0.3 s of the receipt.

### Rebirth (mock: `ui8_mock_rebirth.png`)
1. **Make the deal the hero.** In `Panels/Rebirth.luau` and `RebirthFit.luau`, the left card is a teal burst tile with "x1 -> x2" in `hero` 96 PC. Under it are the cost and two now-to-after rows (income per second, perk level). AT: the multiplier is the largest text on the panel.
2. **One progress button replaces the coin bar and the "Need 10B more" button.** Use the `progress` button (A4): grey face that fills teal with "3.1M / 10B coins". At 100 percent it becomes green "Hold to rebirth" with the existing 1.2 s hold ring. AT: no bar in the panel is wider than 320 px, and there is no grey button whose only job is to say "not yet".
3. **Perks are a 2 x 2 choice grid with a clear selection.** Each card has a 64 icon tile with a colour wash, the name, the effect in green `onLight`, and the level in `label`. The selection is the blue ring plus a check badge (already coded; keep it). AT: the effect copy fits one line ("+10% paint", not "+10% paint per hit").
4. **Keep and Resets become tile rows.** 58 px tiles with 40 px icons and 14 px labels under them, in two wells, all icons the same size. AT: icon sizes in the keep and reset rows are all equal and at least 40.
5. **Dock the coins in the header.** The header right shows the coin plate (the panel spends coins); the floating HUD coin plate hides. AT: only one coin count is visible while Rebirth is open.

### Daily
1. **Mark today and make day 7 a prize.** In `Panels/Daily.luau`:
   - Today's card is raised (edge 6), breathes and carries a "Today" tag.
   - Claimed days are paper with a green tick stamp. They are not gold: gold is money and premium.
   - Day 7 is 1.4 x wide, with a gold face, a `burst` and the chest at 96 px.

   AT: in a capture, a new player can point at today and at the best day without reading.
2. **Value text.** Day labels in `label` 16 and reward amounts in `value`; icons are 60 px in every card. AT: no text on the cards is under 16 px on PC.
3. **The timer is a waiting button.** "Next gift in 6:48:44" uses the `waiting` state (paper face, clock, ink) at medium width, not a grey slab. AT: there are no grey faces on the Daily panel after claiming.
4. **The streak card earns its row.** Show a flame icon, "Streak 1", 3 pips toward the next bonus, and "+5% coins at 3 days". Remove the empty space under it by sizing the panel to content. AT: no empty band over 24 px inside the panel.
5. **Claim moment.** The reward flies to the coin plate and the stamp slams (A8). AT: the capture sequence shows the flight.

### Goals
1. **No locked Claim on unfinished goals.** In `Retention/GoalsPanel.luau`, an unfinished row shows its bar and reward only; the Claim button appears when complete (A10). AT: zero grey Claim buttons in the Milestones tab.
2. **Rows to A5.** Use a 64 icon tile; a bar of 320 px or less with the label inside; the reward as icons plus `value` ("[coin] 360 [xp] 100") instead of "360 coins and 100 XP". AT: no reward text contains the word "and".
3. **Claim feedback.** Add `flyFrom` for coins and XP (none today), plus the stamp. AT: the capture shows coins flying to the plate after a claim.
4. **Sort.** Claimable first, then nearest to done. AT: with a 7/10 and a 0/1 goal, the 7/10 row is above.

### Welcome back
1. **Restore the art tile from the mock.** In `Panels/Offline.luau`, add the pen scene tile (creatures, pen, coin stack) at 680 x 200 PC with a teal wash and `burst`. AT: the capture matches `ui7_mock_welcome_pc.png` composition.
2. **Count up the number.** `countTo` from 0 over 1.2 s, then a punch at 1.08. Format above 1M with commas but fit with `fitLine` (the ui7d number touches the chips row). AT: 2,192,471 fits with 12 px clear on each side.
3. **Collect flies the coins.** Coins arc to the HUD coin plate before the popup leaves. AT: the plate count rises after the popup closes, not before it opens.
4. **Tighten the bottom.** Bottom padding equals side padding (20 PC). AT: no paper band over 24 px under Collect.

### Gate moment
1. **Stage it per A11.** In `GateMoment.luau` and `StageBanner.luau`: scrim at 45 percent (the ui7d capture has none), with rays inside the card (as in the mock). AT: the world gate billboard is not readable behind the card.
2. **Promote the sub-line.** "Puffmeadow, Stage 2 of 20" goes in `bodyL` 20 PC with white text and an ink stroke, 12 px under the title. The 40 px empty band goes. AT: the title-to-sub-line gap is 12 px.
3. **Equal reward tiles.** Tiles are 72 tall with 52 px icons (A7), the value in `value`, and the caption in `label`. AT: every tile icon in the row is the same size.
4. **Beat pips readable.** Pips sit on a small ink plate (contrast on the bright world) and are 10 px. AT: the pips meet 3:1 against the capture background.
5. **Hide the onboarding pointer during the moment.** `Onboarding/Route.luau` or `Paint.luau` (edge pointer) checks `Present.isBusy()` (and `Present.onBusyChanged`). AT: no pointer visible in any gate capture.

### Level-up
1. **Make it a celebration, not a dialog.** In `Notify.luau` (the level-up card) and `Celebrations.luau`:
   - a violet stage per A11;
   - a 128 px violet level badge with the number in `mega`;
   - "LEVEL UP" in `hero`;
   - the rewards as reward tiles (skill point, pod);
   - a primary "Nice!" button of medium width, not full width.

   AT: the level number is the largest element on screen.
2. **Remove redundant copy.** Remove "You reached level 5" when the title already says it, and remove the "Level 5 reward" caption. AT: the card has at most 3 text sizes.
3. **Rewards land.** The skill point token flies to the Skills rail tile and that tile gets its badge pop. AT: the Skills badge count rises after the card closes.
4. **The HUD coin plate is not half-transparent.** It is fully shown or hidden (ui7d shows it at about 50 percent). AT: the HUD coin plate's transparency is 0 or 1 during the moment.

### Toasts
1. **Fix ink on ink.** In `Toasts.luau`, text colour is always `Kit7.fill("plate").label` (white). The red X icon becomes the 3D `close` or `warning` icon at 32. AT: "Not unlocked yet" passes 7:1.
2. **Hug the content.** Width is the icon plus the text plus 2 x 16, from a minimum of 220 to the maximum in `Theme7.component.toast.maxWidth`. AT: a three-word toast is no wider than 320 px PC.
3. **One toast style.** Route the Golden Flock banner (`Banners.luau`) through the same toast plate with the orange keyword. It waits while a panel is open (book 8). AT: no banner draws over an open panel.
4. **Keep it clear of the coin plate.** It sits at the coin plate's bottom + 8 px on every form (see phone item 3). AT: zero overlap between toast and coin plate rectangles in a 10-minute session log.

### Settings
1. **Use toggle switches.** In `Panels/Settings.luau` and `UiKit.luau` `Ui.toggle`, the switch follows A10, and the On and Off states differ by colour and knob side. AT: no "Off" button exists, and no grey face on the panel.
2. **Use a two-column tile grid on PC and tablet.** Each tile is 96 tall with a 44 px icon tile, the name in `heading`, and the switch on the right. Phone uses one column. AT: all settings are visible without scrolling on PC.
3. **Give Invite its own hero card.** It spans the full width at the top, with a green primary button and no stray glow (the ui7d capture shows a green halo leaking past the button). AT: no glow extends beyond a button's outline.
4. **Icon sizes.** Use 44 px icon tiles, not 24 px loose icons. AT: every row icon is equal size and at least 40.

### Map (mock: `ui8_mock_map.png`)
1. **Draw the path, not a numbered grid.** In `Panels/Map.luau` (the snake from `StageModel.mapGrid`), draw:
   - right-angled connectors, 8 px wide with a 3 px ink outline, in the island colour where reached and `#C9BFA6` ahead (the same language as the skill tree);
   - all 20 nodes on screen with no scroll.

   AT: reading order 1 to 20 is unambiguous in the capture (no "12, 11" confusion).
2. **Five node states.** Reached (island ramp), you (gold, 60 px, "YOU" plate), next gate (white with the `gate` icon), locked (grey with a corner padlock), summit (crown, 64 px). Pod altars get an egg badge. AT: every state appears in a capture of a mid-island save.
3. **Add a detail card on the right that never scrolls.** It has an island art tile with the stage badge, the name in `heading`, "Puffmeadow, stage 12 of 20", state chips, a next-gate progress bar, and one primary "Travel here". AT: tapping a node updates the card without moving the board.
4. **Make Home a quiet header action.** Remove the half-width blue Home slab and the full-width island progress card. Home is a paper button in the header, and island progress is a chip at the right of the tab row. AT: there is exactly one green button on the panel.
5. **Locked islands are grey tabs with their requirement** (the corner padlock and, on hover or tap, "Open at stage 20"). AT: locked tabs are visually distinct from the active tab without colour alone (padlock present).

## 5. Ranked top 15 (impact on "feels premium" per unit of effort)

| # | Change | Screen | Effort | Why it ranks here |
|---|---|---|---|---|
| 1 | Write the `Variant` attribute in `buildSurface` and the Locks fallback (HUD PC 1) | HUD all forms | 30 min | The six biggest buttons in the game go from dead grey to full colour. |
| 2 | Toast text colour from the plate fill; one toast style; Flock banner waits for panels (Toasts 1, 3) | Toasts | 1 h | Invisible text and a banner over a panel are the most "broken" looks left. |
| 3 | Hide the floating coin plate and the onboarding pointer while panels and moments are up (Rebirth 5, Gate 5, Level-up 4) | All panels | 1 h | Removes clutter on eight screens and stops the coin plate touching every panel edge. |
| 4 | Quest tracker as an ink plate with unstroked text (HUD PC 3) | HUD | 2 h | Fixes the muddiest text in the game, on screen 100 percent of play. |
| 5 | Left-column gaps measured outline to outline (HUD PC 2, A1) | HUD | 2 h | Ends the touching that Cameron keeps pointing at. |
| 6 | `progress` and `waiting` button states (A4), used in Rebirth, Daily and Goals | Rebirth, Daily, Goals | 4 h | Kills every grey "not yet" slab and every runaway bar in one component. |
| 7 | Quest row rebuild to card anatomy, reward inside Claim (Quests 1 to 3) | Quests | 4 h | The most-opened panel stops looking like a form. |
| 8 | Level-up as a staged celebration (Level-up 1 to 3) | Level-up | 4 h | The most frequent reward moment becomes a moment. |
| 9 | Settings toggles and tile grid (Settings 1, 2) | Settings | 3 h | The "Off" grey buttons are the clearest amateur tell. |
| 10 | Gate moment scrim, rays and sub-line (Gate 1 to 3) | Gate | 2 h | Closes the gap to the approved mock. |
| 11 | Daily: today marked, day 7 prize, claimed not gold (Daily 1 to 3) | Daily | 3 h | A retention screen that currently shows no anticipation. |
| 12 | Index: no padlocks on undiscovered, rarity bands, collection header (Index 1 to 3) | Index | 4 h | 23 padlocks become 23 "?" tiles that invite collecting. |
| 13 | Map path, node states and detail card (Map 1 to 4) | Map | 1 day | The weakest panel becomes a navigation screen with a "YOU" marker. |
| 14 | Rebirth hero and perk grid (Rebirth 1, 3, 4) | Rebirth | 1 day | The prestige screen becomes the deal it is meant to sell. |
| 15 | Button hover shine, per-size press depth, idle shine on the one primary (A4, A8) | Kit-wide | 3 h | Adds the "juice" layer to every button at once. |

## 6. Mockups

- `/mnt/user-data/outputs/s/ui8_mock_rebirth.png` (PC, 1280 x 720 design). Target for Rebirth items 1 to 5: the teal deal card with "x1 -> x2" in `hero` 96; the progress button filling teal; the 2 x 2 perk grid with Income picked; keep and reset tile rows; coins docked in the header; no floating HUD.
- `/mnt/user-data/outputs/s/ui8_mock_map.png` (PC). Target for Map items 1 to 5: the snake path with right-angled connectors; the five node states (reached, YOU at 6, selected 12 with the blue ring, the next gate at 13, locked, the crown summit); egg badges on altar stages; the detail card with one green "Travel here"; Home as a quiet header button; island progress as a chip.

Both use the brand palette, Luckiest Guy and Fredoka (Builder Sans is stood in by Nunito), and the real icons from `assets/ui7/icons` and `assets/ui7/tiles`. Phone versions follow the same anatomy:
- Map: the board takes 62 percent of the width, the detail card collapses to a 64 px bar under the board with Travel on the right, and nodes are 48 px.
- Rebirth: the deal card stacks over the perk grid and the keep/reset rows become a single scroll row.
