# Pass 4 QA report (tester, 13 Dec 2026)

Build: main `19f80929`, synced to the Mac project and served by Rojo into Studio (place 131029268201094).
Run: one Studio play session, fresh profile (in-memory store), free player (Studio pass ownership stripped
from join by a temporary harness script, removed afterwards; place not saved, nothing published).
Timings are `workspace.DistributedGameTime` seconds from join. Tester-caused delays (tool round trips,
teleports, coin grants) are called out; they are not game pacing.

## 1. Sync

| Check | Result | Evidence |
| --- | --- | --- |
| src + default.project.json from 19f80929 on the Mac | PASS | `git archive` tar committed to `.sync/`, extracted with `tar --overwrite`. sha1 of all 393 repo files under `src/` match the Mac copies, 0 differences. |
| Old `src/Client/Fx/Fx.client.luau` deleted | NOT DONE | `rm` is not permitted in the connected folder, and the fallback move was blocked by auto mode. Cameron must delete it by hand. |
| Studio: `Client.Fx.FxMain` present, no Script named Fx | FAIL (env) | `FxMain` LocalScript is present, but so is the stale `Fx` LocalScript (Rojo still serves the old file). It did not error: `Fx.start()` is guarded, so the duplicate is harmless at runtime. |
| Other stale files on the Mac (not in main) | note | `src/Client/UI/Panels/MotionShim.luau` and `UiShim.luau` (deleted in a9f9bbc0) are still on disk and in Studio. `_WorldArt/` and `_WorldTools/` are git-ignored, so expected. |

## 2. Fresh player, free account

### Intro and onboarding timeline (real, from the client probe)

| t (s) | Event |
| --- | --- |
| 0.23 | HUD ScreenGuis and Kaizen intro created; `SplatIntroState=active` |
| 0.33 | `OnboardingStep 1 Welcome` (server, held by the client until the intro ends) |
| 5.32 | Kaizen intro gone; Splat and Tame title waits on "Click to play" |
| 13.2 to 13.85 | Title reveal, then `SplatIntroState=done`; HUD up and the Welcome card shows (qa4_onboarding_popup_hud.jpg) |
| 20.18 | Welcome card auto-closes after 6 s, so `Step 2 FirstShot`; guide ring and ground strip on the reserved Puff Bun 16 studs away (qa4_hud_firstshot.jpg) |
| 81.0 / 81.35 | 2 hits, then tame (tester delay before shooting); full first-catch reveal (`SplatCinematic`); `Step 3`, then `Step 4 PenIntro` |
| 91.85 | `Step 5 CrossBridge` (PenIntro card auto-closed after 9 s) |
| 138.85 | Entered Meadow_01: `LevelUp 2`, `Step 6 TameFive` |
| 212.73 | 6 tames reached: `Step 7 FirstUpgrade` |
| 265.52 | Fire Rate bought at the stand (ProximityPrompt): `Step 8 OpenGate` |
| 278.29 | Meadow_02 opened (coins granted by the tester): `Step 9 AwayEarnings`, `FeatureUnlocked` StandPaint, OfflineEarnings and Quests |
| 287.60 | `Step 10 QuestsIntro`; pointer on the Quests slot (qa4_hud_pointer_quests.jpg) |
| 334.00 | Quests panel opened: `Step 12 OpenGate3` (11 waits for level 3, as designed) |
| 413.98 | Meadow_03 opened: `Step 13 PetsIntro`, Pets card |
| 419.86 | Entered Meadow_03: `LevelUp 3`, `Step 11 SkillsIntro` pre-empts PetsIntro (design rule), Skills card |
| 491.88 | Node bought: `TreeState PaintDamage=0.04, points 1`; `Step 13 PetsIntro` again |
| 551.53 | Equip Best: `Step 14 PetHelps` |
| 570.62 | First `PetShotFx`: `Step 15 OpenGate4` |
| 632.53 | Meadow_04 opened: `Step 16 PetUpgradeIntro` (DailyGift unlock card shown first, then the pet card) |
| 760.69 | Pet level bought: `Step 17 GoalChip`, card "Fusion unlocks at Bramble Maze" |
| 770.08 | `Step 18 Done` |

### Checks

| # | Check | Result | Evidence |
| --- | --- | --- | --- |
| 1 | Kaizen intro, HUD entrance, onboarding starts | PASS | Timeline above. The Welcome card shows right after the intro. |
| 2 | Step machine, Notify popups, guide | PASS (with bugs) | All 17 steps reached `Done` in order, and the wait-for-feature rule works (SkillsIntro at level 3). Ground guide strip and chevrons work for the first creature; the pink beam to the gates works (qa4_guide_beam_gate3.jpg); the HUD pointer and ring work. See B3, B6 and B8. |
| 3 | First tame inside 20 s | PASS (by design) | The reserved Puff Bun has `MaxHp=2`, and 2 shots tamed it in 0.35 s. Fastest route: the intro ends at about 13.9 s, then 6 s of Welcome card, so the first tame is possible about 20 to 21 s after join, or 7 s after "Click to play". Tapping "Let's go" makes it sooner. The real-time figure was spoiled by tool delay. |
| 4 | Hits to tame a Meadow_01 Common | PASS | Puff Bun `MaxHp=4`: 4 hits (one at 3 hits + crit/strength). Meadow_03 Common (Clovertoe) `MaxHp=6.44`, so the toughness ramp is live. |
| 5 | Collect rule: full reveal once, toast on repeats, stack | PASS | The first Puff Bun played the `SplatCinematic` reveal (`isNewToIndex=true`). Repeats: no cinematic, one toast row "Puff Bun collected. Copies 4/5", merged to x2 and x3 in place. New species (Clovertoe) `isNewToIndex=true`. Toasts are held while a panel is open. See B9. |
| 6 | Locks: `Unlock_*` attributes and padlocks | PASS | All 19 `Unlock_*` attributes are present with the design values (`Tames:1`, `Stage:Meadow_02`, `Level:3`, `Stage:Candy_20` for Rebirth = stage 40). Padlock images on the locked Quests, Pets, Skills, Index, Map, Daily and Rebirth slots (qa4_onboarding_popup_hud.jpg). Tapping a lock gives "Reach Level 3 to unlock" and "Reach Mushroom Hollow to unlock". `FeatureUnlocked` plus toast on each unlock. See B10. |
| 7 | XP, level, points, Skills badge, BuyNode | PASS (with bug) | FirstCatch +25 XP, Stage entry +40/+89/+141/+197, Tame +5. Levels 2, 3 and 4 each gave +1 point (`TreeState` points 1, then 2). Skills slot badge "2" and level badge (qa4_skills_badge.jpg). Learn on Heavy Paint gave server `PaintDamage=0.04`, points 2 to 1, and the "+4% Paint damage" pop. See B2. |
| 8 | Pets: equip, `EquippedPets` 6 fields, FollowerPet attributes, pet attacks | PASS | `EquipBestPets` ok, teamPower 100. `EquippedPets=PuffBun:Common:None:1:0:c_studio_1` (6 fields; after upgrade and fuse `...:2:1:...`). Follower `Workspace.PenCreatures.LocalPets.PuffBun` tagged FollowerPet, `PetVariant=None`, `Star=0`, `PetPower=100`. `PetShotFx` 3.2 s after the owner's hit; creature paint went 0.162 to 0.202 (+0.04 of 6.44 HP). Pets only attack while the owner is painting (by design); 12 PetShotFx over 2 min of play. |
| 9 | Upgrade and Fuse via remotes | PASS | `UpgradePet` gave `NotEnoughXp need 10 have 0`, then after 10 tames level 2 (cost 40, power 106). `FusePet Star` while locked gave `Locked`; after `unlock Meadow_08`, star 1 (cost 100 coins, power 138), next star `NotEnoughCopies need 10 have 7`. |
| 10 | Offline welcome-back card | PASS (simulated, with bug) | DevHooks has no offline action and the store is in-memory, so `OfflineSummary` was fired from the server (4321 coins, 3 h away, 2 h cap, capped). The card shows "Welcome back", "4.3K", body and Collect, and waits for Collect (qa4_welcome_back.jpg). See B7. |
| 11 | Puff Bridge flat and wide | PASS | 473 Heartbeat samples walking z -135 to -261: root Y 3.000 throughout (range 0.000), max \|vy\| 0, state Running only, so no bumps. Collision slab `Hub.Collision.Ground` is 20 x 96 studs with 2-stud rails at x=37/59; raycast floor width 19.5 studs (qa4_bridge.jpg). |
| 12 | Fusion Forge and Skill Shrine prompts | PASS | Shrine "Open / Skill Shrine" (18 studs, 0.15 s hold) opens Skills. Forge "Fuse pets / Fusion Forge" opens Pets on the Fuse tab (qa4_fuse_tab.jpg). Both are ignored while another panel is open (prompts are disabled while a panel is open, by design). |

## 3. Errors and warnings (whole session, deduplicated)

Game scripts: **0 errors and 0 warnings from game code on the client; 0 errors on the server.**

Server, environment or tester-caused (verbatim, with counts):
- 1x `DataStoreService: StudioAccessToApisNotAllowed: Studio access to APIs is not allowed. API: GetAsync, Data Store: PlayerData_v1`
- 1x `DataStoreService: StudioAccessToApisNotAllowed: Studio access to APIs is not allowed. API: GetSortedAsync, Data Store: HighestStage_v1`
- 1x `StoreAdapter: IN-MEMORY STORE IN USE. Progress will NOT persist after this session.` (plus its 3 explanatory lines)
- 1x `Social: leaderboard offline in Studio, no DataStore access (502: ... Studio access to APIs is not allowed.)`
- 1x `World: itscamXD7745 (442654982) fell below Meadow_01, rescuing (Edge, strike 1)` (tester teleports)
- 1x `World: itscamXD7745 (442654982) inside locked Meadow_02, pushed back (Edge, strike 1)` (tester teleport into the gate)
- 1x `World: itscamXD7745 (442654982) inside locked Meadow_03, pushed back (Edge, strike 1)` (same)
- Studio noise, not game code: many `ContentId ... Asset content representation is being generated`, `Failed to upload TexturePack ... Referenced Asset 8 is NOT found` and the Assistant plugin version warning.

## 4. Performance (client, Studio play)

| Place | ParticleEmitters (enabled / total, rate) | Beams (on / total) | Trails (on / total) | Enabled by folder |
| --- | --- | --- | --- | --- |
| Hub (0,4,0) | 19 / 43, 9 per s | 4 / 8 | 1 / 3 | ClientFx 9, PenBurst 6, SplatGuide 4, PenCreatures 2, AmbientBox 1, CoinGlints 1, PenSparkles 1 |
| Meadow_01 | 22 / 43, 30 per s | 4 / 8 | 1 / 3 | as above, AmbientBox 4 |

- `Fx.stats()` was not readable: tool code gets its own module copy (same limit as DevHooks notes), so the FxKit budget counters cannot be read from outside. Suggest Fx publish `stats()` as attributes on a client folder for QA.
- Stats: total memory 7.77 GB (the Studio process with client, server and plugins, so not a device figure), LuaHeap 1332 MB, GraphicsTexture 383 MB, GraphicsParticles 16 MB, InstanceCount about 216 k, physics 60 fps at the hub and 51 fps on Meadow_01 with 8 creatures.

## 5. Captures (/mnt/user-data/outputs/s/)

qa4_title, qa4_onboarding_popup_hud (Welcome card and HUD padlocks), qa4_hud_firstshot, qa4_bridge,
qa4_onboarding_card_awayearnings, qa4_hud_pointer_quests, qa4_guide_beam_gate3, qa4_skills_badge,
qa4_skills_tree, qa4_skills_node_bug, qa4_skills_tree_bought, qa4_pets_panel, qa4_fuse_tab,
qa4_unlock_card_fusion, qa4_welcome_back. Toasts are verified by text only: they are held while a panel
is open, and no capture landed in their 1.6 s window.

## 6. Bugs, ranked

No P0 found.

### P1

**B1. A paid product shows in the Pets panel during onboarding.** "+2 Pet Slots, 249 Robux" is the bottom card of
the Pets panel at the PetsIntro step (about 8 min, free account) (qa4_pets_panel.jpg). Design 7 says "Nothing paid is
shown in this flow". The Shop slot is also unlocked and visible from 0:00.
Repro: fresh free profile, reach Meadow_03, open Pets. Owner: pets4-ui (`src/Client/UI/Panels/Pets.luau`); the
offers gate is monetisation/orchestrator.

**B2. A skill node blows up to fill the tree when selected.** Clicking Heavy Paint turns the node into a red square
about 306 x 577 px covering the graph. `Node_HeavyPaint.Size` becomes `{1.06,0},{0.943,0}` (scale, not offset); it
stays until the panel re-renders (qa4_skills_node_bug.jpg).
Repro: open Skills, click any node. Owner: stattree4 (`src/Client/StatTree/TreeView.luau`, the node select or pop
tween on `nodeHolder` Size).

**B3. Onboarding card titles are unreadable.** On "info"-accent cards (Welcome, Earn while you are away, and likely
every onboarding card except GoalChip) the title is a dark outline on the purple card. Unlock cards (green title) are
fine (compare qa4_onboarding_popup_hud.jpg and qa4_onboarding_card_awayearnings.jpg with qa4_unlock_card_fusion.jpg).
Repro: fresh profile, Welcome card. Owner: ui/motion4 (`src/Client/UI/Notify.luau` buildCard title colour for
`accent = "info"`), or onboarding4 if it should pass another accent.

**B4. The panel close X did not respond (unconfirmed, needs a real mouse).** In 4 tries on Quests, Skills and Pets
(Fuse), a click on `Window.Face.Face.Close.Face` did nothing (`GroupTransparency` stayed 0). Escape closed every
time, and the same click method worked on HUD slots, Skill nodes and the popup Collect button.
`GetGuiObjectsAtPosition` shows `Close.Face` as the first Active object, with a non-Active `Overlay` (ZIndex 30)
above it. Owner: orchestrator (`src/Client/UI/Panels/init.luau`) / ui/motion4 (`UiKit.closeButton`). Cameron:
please click the X once by hand to confirm.

### P2

**B5. Locked features still notify or show early.** `Notify DailyGiftReady` arrives at 0.40 s, with a red badge on the
locked Daily slot (unlocks at Meadow_04). `Notify QuestComplete` arrives at 81 s and 211 s, and the "Claim reward"
quest panel is on screen from about 3 min while Quests is locked until Meadow_02. The "Earns 2h while away" chip shows
before OfflineEarnings opens.
Owners: econ4 (`src/Server/Data/QuestFlow.luau`, Daily notify in Data), retention4 (`Goals.luau`, `Panels/Daily.luau`,
the away chip in `HudFrame`).

**B6. The onboarding edge arrow sits on the HUD rail.** `SplatOnboardingEdge.EdgeArrow` is drawn at x=28 over the Daily
and Quests buttons whenever the target is off-screen (qa4_guide_beam_gate3.jpg). Owner: onboarding4
(`src/Client/Onboarding/HudPointer.luau` / Layers; inset the edge by the rail width).

**B7. The welcome-back body is clipped.** The second line ends "Night Shift and your", and "streak make it longer." is
cut (qa4_welcome_back.jpg). Owner: retention4 (`src/Client/Retention/`, `Notify.offlineEarnings` body height).

**B8. The FirstUpgrade card ("Get stronger") was not seen.** 2.5 s after `Step 7` began, no popup was in
`SplatPopups` and the coach line already showed "Buy Fire Rate at the stand". PenIntro and QuestsIntro could not be
checked (the text watcher was added at 369 s); every card from 414 s on was seen.
Repro: fresh profile, tame 6, watch for the card. Owner: onboarding4 (`Director.luau` showCard / render).

**B9. The collect toast shows copies before Fusion opens, and over the need.** "Puff Bun collected. Copies 6/5" at
about 3 min, while design 8 says the copies count appears only with Fusion unlocked (Meadow_08). Owner: pets4-ui
(`src/Client/UI/PetsUi/CollectCopies.luau`).

**B10. The Fuse tab padlock covers the "Fuse" label.** While Fusion is locked the tab reads "F[lock]e"
(qa4_pets_panel.jpg). Owner: pets4-ui (FuseTab), or ui/motion4 `Locks.bind` placement on tabs.

**B11. One Fuse picker card is blank.** The 5th pet card (likely Clovertoe) shows no icon (qa4_fuse_tab.jpg). Owner:
pets4-ui (`PetCard` / `CreatureIcon`) or art (missing icon id).

### P3

- B12. Copy: "Fire Rate unlocks after 1 tames" (goal chip), "1 new pet slots" (PetSlotGained toast), and "Reach Level 3
  to unlock" (design: "level"). "Upgrade unlocked" for PetUpgrade is ambiguous; should be "Pet upgrades unlocked".
  Owners: retention4 (`RetentionCopy`), ui `Copy.luau` (orchestrator), `LockModel`.
- B13. Skills tree: design 7 step 11 says Heavy Paint, Firm Grip and Coin Sense glow; only the Blaster root glows. Once,
  after buying a node, the Skills badge showed an empty red dot with 1 point left. Owner: stattree4.
- B14. Toast and card burst on Meadow_03 entry: 7 toasts and 2 cards in 6 s ("Mushroom Hollow unlocked", Pets, Range,
  "1 new pet slots", Skills, LEVEL 3, Pets card replaced by the Skills card). Readable, but busy. Owner: ui/motion4
  celebration queue.
- B15. Stale files on the Mac: `src/Client/Fx/Fx.client.luau` (duplicate "Fx" LocalScript in Studio) and
  `Panels/MotionShim.luau` and `UiShim.luau`. Harmless today; delete by hand.
- B16. Tooling: DevHooks has no `offline` or `copies` action, and `reset` does not clear OnboardingService's in-session
  `seen` events. After a mid-session reset the flow skipped FirstShot and FirstTame (old CreaturePainted and
  CreatureTamed events counted). Studio test accounts own AutoTag, which tames the reserved Puff Bun within 6 s of
  join, behind the title screen, so `passes none` must run before load. Owners: econ4 (`DevCommands`), onboarding4.

## 7. Not covered

Real offline gap (no persistent store in Studio), Shiny and Gold fuse actions (locked until Meadow_12 and Candy_01),
v2 to v3 save migration, mobile layout, true unassisted pacing (coins were granted to reach gates).
