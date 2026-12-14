# UI pass 7 (Paintbox): in-game QA against the mocks

Tester: Studio QA agent, 14 Dec 2026. Build: `main` a98582b9, synced into Studio by Rojo.
Proof sheets: `/mnt/user-data/outputs/s/ui7_proof_{hud,gate,skills,shop,pets,welcome}.png` (BEFORE | TARGET | IN-GAME).
Captures: `/mnt/user-data/outputs/s/ui7_game_*.jpg` (33 files).

## Verdict

Short answer to "prove this is the best the UI can look": **not yet.** Pass 7 is a big step up from Cameron's
14 Dec screenshots, and the skill tree and shop now look close to the mocks. But the build still has 6 blockers
that a player will notice in the first five minutes:
- the cursor is still hidden on every centre card;
- the gate moment is a 2.5 s flash with its unlocks sent out as toasts;
- the coin count shows "18...." once it passes 10K;
- text is clipped on cards, tabs and buttons;
- HUD pieces run off the screen edges;
- the whole HUD stays visible behind open panels.

Fix the 6 blockers and the 10 majors below, then re-run this pass.

## Setup and method

- **Sync.** `git archive a98582b9 src default.project.json` (tar sha1 `c2e0f91b083b211ff5bf66a10be6ad982d0a6c3d`) was committed to `SplatAndTame/.sync/`, then extracted with `tar --overwrite`. The extracted content hash matched the archive: `bd377e62...`.
- **Rojo applied.** Studio holds the same 410 scripts as the repo, with byte-identical source lengths. `ReplicatedStorage.Shared.Ui.Icons7` and `Client.UI.Theme7` are present.
- **Stale scripts.** None were found. `Onboarding/TapToClose` and the old HUD pieces are already gone from Studio, and the Mac `src` has no extra files (only `.gitkeep`). Nothing was destroyed, and nothing was moved to `.sync/stale7/`.
- **Profile.** Fresh profile from DevHooks `reset`. Studio has no DataStore access, so the store is in memory only.
- **Progression.**
  - Played through onboarding with the AutoTag pass for tames.
  - Gates 2 and 3 were opened with the real `UnlockStage` remote, invoked from the client. This is the same call the gate prompt makes. The prompt itself did not fire from synthetic key presses. The UI reacted through the server's `StageUnlocked` notify.
  - Used `offline 6120`, `unlock Candy_20`, `copies`, `passes all` and `forceRare`.
- **PC.** Viewport 1199 x 655 pt; captures are 1920 x 1048 px.
- **Phone.**
  - The device simulator (iPhone 14, 844 x 390) was set from the PlayClient. I captured the HUD and the Pets panel.
  - Mouse input is not mapped into the simulated viewport, so I could not open other panels on the phone. All other phone screens are **not checked**.
  - Portrait and iPad were **not checked**.
- **Studio state.** Play was stopped, and Studio is back in Edit mode with the simulator reset. Nothing was saved or published.

## Screen by screen against the mock

| Screen | Result | Notes |
|---|---|---|
| HUD at spawn (PC) | PARTIAL | Same zones as the mock. Fails: locked tiles, clipped edges, the coin count, a stray Pen chip (bugs B3, B5, M1, M2). |
| HUD (phone) | PARTIAL | The 3 x 2 rail, the utility row and the thumbsticks are clear of each other. The Players tile is missing and the stray Pen chip shows at top-right (M2, m6). |
| Onboarding coach (tip pill, objective, edge arrow) | PARTIAL | Works. The edge-arrow disc sits under the tip pill, and the tip stays up during centre moments (M7). |
| Onboarding / unlock cards | FAIL | Titles are truncated ("Get stron...", "Map unloc..."), and the cursor is hidden (B1, B4). |
| Gate moment (gate 2 and gate 3) | FAIL vs spec, PASS on "no stacking" | One card, and no visual stack (4 captures, gate sheet). But there are no unlock beats, the card is up ~2.4 s, the gate 3 reward row is empty, the title is truncated, the badge covers the title, and the cursor is hidden (B1, B2, B4). |
| Welcome back | PARTIAL | Content and teal style match. It opens at panel size, not popup size, has a needless scroll bar, and Collect sits under that bar (M8). |
| Skill tree, Blaster | PASS (layout) / FAIL (text) | Nine nodes, tiers, connectors, gate chips and the detail card all match the mock. The branch tab names are truncated (B4). |
| Skill tree, Companion | PASS / FAIL | Same. Buying a node works (the node fills and its children become available). The active tab overlaps the detail card (m3). |
| Pets | FAIL | No team well, a 3-column grid with dead space, padlock over labels, and the panel is clipped on the phone (M5). |
| Pets, Fuse tab | FAIL | The Fuse action button is below the fold (M6). |
| Index | FAIL | The first decision (species cards) is below the fold, and the island tabs share one grey icon (M6, m4). |
| Quests | PARTIAL | Flat glyph icons, the reward chip overlaps the Claim button, "0/9 claimed" never updates (M9, m1). |
| Daily | PARTIAL | Seven tiles are right. The lower 40 percent of the panel is empty, and there is no streak chip. |
| Goals | PARTIAL | Different panel geometry from the rest, every row uses the same star icon, and the locked Claim buttons carry a padlock. |
| Shop, Passes / Boosts / Eggs / Owned | PARTIAL | Voxel art, gold Robux buttons and the Owned well all PASS. Price digits overflow the buttons, and all pods use one egg image (M3). |
| Map | PARTIAL | The progress bar is empty at 20/20; Home is grey and Continue is gold (wrong colour roles) (M10). |
| Rebirth | FAIL | The main button is clipped below the fold, and the level line overlaps the perk buttons (M6). |
| Settings | PARTIAL | Flat line glyphs, and the last row is clipped (m1). |
| Toast | PARTIAL | One row with no stacking. Flat tick / "i" / warning glyphs, two-line text, and toasts start while a panel is open (M4, M7). |
| Locked button bubble | PASS | Name, requirement and a progress bar. It overlaps the neighbouring column, which the mock also does. |
| Creature reveal (Mythic, Halo Ram) | PARTIAL | The letterbox cinematic plays. Afterwards the HUD comes back shifted: the rail is clipped at the left edge and the objective plate moves right (B5). |
| Level-up card | FAIL | Old style: green stroked text on paper, flat egg glyph, OK button overflows the card (M5). |
| Cursor over panels | PASS | `MouseIconEnabled = true` with a panel open. |
| Cursor over cards / gate moment | FAIL | `MouseIconEnabled = false`, and the crosshair is drawn over the card (B1). |
| Roblox top bar overlap | PARTIAL | No main HUD piece enters the 58 px row, except the Pen chip at y 53 (M2). |

Acceptance (`docs/ui7_plan.md` section 8):
1. **Gate walks through beats:** FAIL.
2. **No overlap at all sizes:** FAIL. Only PC and iPhone 14 landscape were checked.
3. **Coverage, first decision without scroll:** FAIL for Index, Fuse, Rebirth and Pets on the phone.
4. **Nine nodes, gates named:** PASS.
5. **No flat glyphs:** FAIL.
6. **Shop art, Owned tick, gold prices:** PASS, but the price text overflows.
7. **Side by side with the mocks:** PARTIAL (see the proof sheets).

## Bugs, ranked

### Blockers

- **B1. The cursor is hidden on every centre card.** Cameron's complaint still reproduces for the gate moment, onboarding cards, unlock cards and the level-up card.
  - Evidence: `UserInputService.MouseIconEnabled` stayed `false` for the whole gate card (sampled every 0.4 s) and on the Daily gift unlock card. The crosshair is drawn over the card.
  - Cause: `Cursor.hold` is only called by Panels, Notify.popup, Offers and GoalsPanel.
  - Owners:
    - `src/Client/Onboarding/Card.luau`;
    - `src/Client/UI/StageBanner.luau` / `GateMoment.luau`;
    - `src/Client/Onboarding/UnlockCards.luau`.
  - Fix: take a "centre" hold in `src/Client/UI/Present.luau` while any centre item shows. That one change fixes all of them.
- **B2. The gate moment does not follow the spec.** Neither gate showed an unlock beat.
  - Gate 2:
    - the card is up about 2.4 s (0.9 to 3.3 s in the log);
    - there are no unlock beats;
    - Paint Power, Quests, "New feature unlocked" and Away earnings arrive as 4 separate toasts over the next ~19 s.
  - Gate 3:
    - the reward row is empty (the gate gives a pet slot, and no tile is drawn for it);
    - the "Pets unlocked" toast was already raised 0.4 s before the card appeared.
  - The mock shows "Quests UNLOCKED" and "Away earnings UNLOCKED" tiles plus beat pips.
  - Owners: `src/Client/UI/StageBanner.luau`, `GateMoment.luau`, and `UI.client.luau` (the 0.5 s collect window for `StageBanner.addBeat`); `Onboarding/UnlockCards.luau`.
- **B3. The coin count is truncated to "18...." / "20...."** for amounts 10K and up.
  - The `Coins.Inner.Pill.Face.Amount` label is 104 x 44.8 pt, but "18.5K" in the hero font needs 46 pt of height. `TextFits = false` together with `TextTruncate.AtEnd` gives the dots. It is visible on every HUD capture after Collect.
  - Owner: `src/Client/UI/Hud.luau` (coin plate, line ~192). Fix: give the label a height of at least 48, or use `fitLine`.
- **B4. Clipped text on the new kit.** Owners: `src/Client/UI/UiKit.luau` (`Ui.header`, `Ui.tabs`), plus each screen file listed.

  | Where | What shows | Owner |
  |---|---|---|
  | Onboarding / unlock card titles | "Get stron...", "Map unloc..." | `Onboarding/Card.luau` |
  | Gate 3 title | "MUSHROOM..." for "Mushroom Hollow" | `StageBanner.luau` / `GateMoment.luau` |
  | Gate 2 title | The stage badge covers the "C" of "CLOVER STEPS", and the title overlaps the GATE OPEN chip | `StageBanner.luau` / `GateMoment.luau` |
  | Skill branch tabs | "Bla...", "Ta...", "For...", "Co..." where the mock shows the full names | `StatTree/TreeView.luau` |
  | Pets tabs and buttons | The padlock covers "Fuse" ("Fu") and "Level up" | `PetsUi/*`, `UiKit` locked variant |
  | Quest reward chip | "216 coins + Luck..." | `Panels/Quests.luau` |

- **B5. HUD pieces run off the screen.**
  - The utility row ends at y 613.6 against a 597 pt viewport, so it is cut at the bottom.
  - The stage strip ends at x 1212 against 1199, and long gate-chip text runs off the right edge.
  - After the reveal and the unlock burst, the main rail moved from x -16.6 to -36.5 and is clipped at the left edge. The objective plate moved 30 pt right. Both stayed that way for 30 s or more.
  - Owners: `src/Client/UI/Layout.luau`, `Hud.luau`, `StageStrip.luau`.
- **B6. The whole HUD stays visible behind every panel.** Rail, quest tracker, strip, utility row, XP bar and tip all show; the spec says only the coin plate stays. Owner: `src/Client/UI/Hud.luau` (panel-open hook).

### Major

- **M1. Locked HUD tiles break the locked rule.** They keep a dark feature colour with a large padlock over the icon. The spec and mock want a grey tile with the muted icon visible and a 24 px padlock on the corner. Owner: `src/Client/UI/UiKit.luau` (`Ui.lockTile`) / `Hud.luau`.
- **M2. A leftover Pen chip and Flock chip** sit at x 1175, y -5. A "Pen 2/18" fragment peeks out behind the stage strip, inside Roblox's top-bar row (PC and phone). The label size is negative (-53 x -10). Owner: `src/Client/UI/Hud.luau` lines ~248 and ~264 (`newBlock("Flock")`, `newBlock("Pen")`).
- **M3. Shop price digits are too large.** The hero numerals break out of the top of the gold buttons and touch the right edge. On Lucky Lure the second benefit line ("you.") collides with the button. Owner: `src/Client/UI/Panels/Shop.luau` / `ShopShelf.luau`.
- **M4. Flat glyph icons remain** (violates "no flat glyphs"):
  - toast tick, "i" and warning triangle;
  - quest tiles (tick, bird);
  - Settings rows (lightning, note, sparkle);
  - Rebirth keep/reset ticks and crosses;
  - the level-up egg outline.

  Owners: `Toasts.luau` / `Notify.luau`, `Panels/Quests.luau`, `Panels/Settings.luau`, `Panels/Rebirth.luau`, `Celebrations.luau`.
- **M5. Old-style or cramped popups.**
  - The level-up card uses green stroked text on paper, has no header slab, and its OK button overflows the right edge. Owner: `Celebrations.luau` / `Notify.luau` popup.
  - The Pets panel has no team well, a 3-column grid that leaves about 35 percent of the well empty, no stat labels, and no count chip. On the phone its bottom edge is cut off. Owner: `Panels/Pets.luau`, `PetsUi/PetCard.luau`, `PetsUi/DetailCard.luau`.
- **M6. The main action or first decision is below the fold.**
  - Index: species cards. Owner: `Panels/Index.luau`.
  - Fuse: the Fuse button. Owner: `PetsUi/FuseTab.luau`.
  - Rebirth: the "Need 10B more" button. Also, "Level 0/20. Next: +25% income" overlaps the perk buttons. Owner: `Panels/Rebirth.luau`.
- **M7. New things start while a panel or centre moment is up.**
  - "Pen full" and "Rebirth unlocked" toasts appear while a panel is open. They are drawn bottom-centre over the XP bar.
  - The coach tip and the edge arrow stay up during the gate moment and cards.
  - The edge-arrow disc renders under the tip pill.
  - Owners: `Notify.luau` / `ToastQueue.luau`, `Onboarding/Coach.luau` / `HudPointer.luau`.
- **M8. Welcome back is sized like a panel.**
  - It opens at panel size (70 x 74 percent) where the mock is a popup (36 x 50) under the coin plate.
  - The content canvas is 369 pt in a 367.5 pt well, which makes a scroll bar appear.
  - Collect runs under that bar.
  - The scene shows paw, pen and coin icons, not creatures.

  Owner: `Panels/Offline.luau`, `Panels/init.luau`.
- **M9. Quests overlaps and stale counters.**
  - The reward chip overlaps the right end of the Claim button (a green streak runs under the chip).
  - "0/9 claimed" stays at 0 after two claims.

  Owner: `Panels/Quests.luau`, `QuestModel.luau`.
- **M10. Wrong colour roles and an empty bar.**
  - Map Home is grey, which is reserved for locked.
  - Map Continue and Settings "Invite friends" are gold, which is reserved for money.
  - The Map progress bar is empty at "20 / 20 stages".

  Owners: `Panels/Map.luau`, `Panels/Settings.luau`.

### Minor

- **m1.** Goals, Settings and Quests rows reuse one icon per row type. Goals sits at a different y and header height from the other panels. "Own 1 Shiny pets" has a grammar error. Owner: `Retention/GoalsPanel.luau`.
- **m2.** HUD badges (Daily, Goals, Skills) show as an empty red dot with no count, overlapping the neighbouring tile. Owner: `UiKit` (`Ui.badge`) / `Hud.luau`.
- **m3.** The active skill tab overlaps the left edge of the detail card. Owner: `StatTree/TreeView.luau`.
- **m4.** Index and Map island tabs use one generic island icon, and idle tabs are paper rather than island colours. Owners: `Panels/Index.luau`, `Panels/Map.luau`.
- **m5.** All four egg offers use the same egg art (Prism Pod and Meadow Pod look identical), and three identical Meadow Pods are listed. Owner: `Panels/Shop.luau` (Eggs) / `assets/store`.
- **m6.** There is no Players tile on touch (brand book section 11). The objective plate text wraps over its own progress bar ("Find 7 Candy species for ..."). Owner: `Hud.luau`.
- **m7.** Daily has about 40 percent empty space and no streak chip in the header. Owner: `Panels/Daily.luau`.

## LogService (verbatim, deduplicated)

Client:
- `102x [MessageError] Players.itscamXD7745.PlayerScripts.Client.UI.Stands:256: attempt to index nil with 'Color'`
  - Stands rows look up `holder:FindFirstChildOfClass("UIStroke")`, which is nil for `Paint.block` holders. Every refresh stops at line 256, so the stand prompt text after it is never set. Owner: `src/Client/UI/Stands.luau` (line 87 lookup, line 256 use). **Rank: Blocker for the stands** (the errors fire every refresh).

Server (environment, not UI):
- `DataStoreService: StudioAccessToApisNotAllowed ... PlayerData_v1` / `HighestStage_v1` (Studio has no API access)
- `6x Failed to upload TexturePack (Reason: PublishService AssetUpload failed. Info: Referenced Asset 8 is NOT found. ErrorCode: InvalidArgument). PBR textures may not be visible in game.`
- `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`
- `ContentId: rbxassetid://77801446067331 failed due to: Asset content representation is being generated`

## What passes and is worth keeping

- **Skill tree.** Left-to-right tiers, nine nodes at once, named gates ("Lv 8", "Stage 30"), a now-to-next detail card, branch colours and the purchase flow.
- **Shop.** The new voxel art, gold Robux price buttons, corner ribbons and the Owned tick wells.
- **Panel shell.** The header slab with teeth, the 3D icon breaking out and the close button inside the header. Panels sit at about 70 x 74 percent on PC.
- **Locked bubble.** Name, requirement and progress bar, matching the mock.
- **Toasts.** One row, never stacked on each other.
- **Welcome back.** The amount, the chips and a single Collect action, and Collect pays.
