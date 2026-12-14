# UI7 icon audit (pass 2, 14 Dec 2026, main 913d16fc)

Every player-visible icon or glyph that does not resolve to a ui7 Runway icon (assets/ui7/icons). Format:
`file:line | current | needed key` (keys marked NEW are generated in pass 2; the rest already exist in the ui7 set).

How the flat look happens: `Ui.icon(key)` (UiKit.luau:467) only draws ui7 art when `key` is in `Assets.UI7_KEYS`
(Assets.luau:158). Any other key (paint, heart, flock, crown, trophy, lightning, sparkle, luck, pod, plus, note, info,
warning, robux, arrow_right, coin_outline, coin_stack, chest_daily...) falls back to the old white atlas glyph or the
`IconShapes` frame silhouette: the flat white shape on a coloured tile the owner flagged ("Tame 2 in the Golden Flock"
= `flock`, a white bird drawn from four Frames).

## Quests
src/Client/UI/QuestModel.luau:28 | Tame = "paint" (atlas glyph) | tame (NEW)
src/Client/UI/QuestModel.luau:28 | Chest = "chest_daily" (old flat chest image) | chest
src/Client/UI/QuestModel.luau:28 | EquipPet = "heart" (glyph) | pets
src/Client/UI/QuestModel.luau:28 | EarnCoins = "coin_stack" (old image) | stat_coins
src/Client/UI/QuestModel.luau:28 | PetLevel = "star" | pet_level (NEW)
src/Client/UI/QuestModel.luau:28 | Alpha = "star" | alpha (NEW)
src/Client/UI/QuestModel.luau:30 | JoinFlock = "flock" (IconShapes bird) | flock (NEW)
src/Client/UI/QuestModel.luau:30 | TameRare, TameEpic = "star" | rare (NEW)
src/Client/UI/QuestModel.luau:34 | default "star" | quests
src/Client/UI/Panels/Quests.luau:149 | tab icons: rush "clock", weekly "star" | rush (NEW), weekly (NEW)
src/Client/UI/QuestChip.luau:41 | "star" tinted coin | quests

## HUD
src/Client/UI/Hud.luau:250 | Golden Flock chip "flock" (IconShapes bird) | flock (NEW)
src/Client/UI/Hud.luau:355 | players tile "crown" (atlas glyph) | leaderboard (NEW)
src/Client/UI/Hud.luau:1043 | pen chip stays "pen" when the pen is full | pen_full (NEW)
src/Client/UI/BuffChip.luau:19 | pet buff chip "heart" (glyph) | stat_petpower
src/Client/UI/StageStrip.luau:99 | next-gate chip "lock" | gate (NEW)
src/Client/UI/HudModel.luau:228 | goal FirstTame "paint" | tame (NEW)
src/Client/UI/HudModel.luau:229 | goal Tame3 "paint" | tame (NEW)
src/Client/UI/HudModel.luau:231 | goal EquipPet "heart" | pets
src/Client/UI/HudModel.luau:232 | goal BuyUpgrade "plus" | upgrade (NEW)
src/Client/UI/HudModel.luau:234 | goal TamesFor "paint" | tame (NEW)
src/Client/UI/HudModel.luau:235 | goal UpgradeFor "blaster" | upgrade (NEW)
src/Client/UI/HudModel.luau:239 | goal SaveFor "coin_outline" | stat_coins
src/Client/UI/HudModel.luau:243 | goal Claim "trophy" | goals
src/Client/Retention/Retention.client.luau:86 | goals HUD slot "trophy" (resolved by HudModel.slotIcon, legacy fallback) | goals

## Toasts and notifications
src/Client/UI/Toasts.luau:24 | tone info "info" (glyph) | info (NEW)
src/Client/UI/Toasts.luau:24 | tone warn "warning" (glyph) | warning (NEW)
src/Client/UI/Notify.luau:363 | level up popup "star" | level_up (NEW)
src/Client/UI/Notify.luau:372 | level up side toast "star" | level_up (NEW)
src/Client/UI/UI.client.luau:283 | pen full nudge banner, text only | pen_full (NEW)
src/Client/Retention/Retention.client.luau:171 | level reward row "pod" (glyph) | egg
src/Client/Retention/Retention.client.luau:173 | level reward row "luck" (glyph) | stat_luck
src/Client/Retention/Retention.client.luau:207 | rush popup "lightning" (glyph) | rush (NEW)
src/Client/Retention/Retention.client.luau:239 | rush done popup "trophy" (glyph) | medal (NEW)
src/Client/Retention/Retention.client.luau:253 | rush side toast "lightning" | rush (NEW)
src/Client/Retention/Retention.client.luau:278 | milestone ready toast "trophy" | medal (NEW)
src/Client/UI/Locks.luau:208 | locked feature toast, tone info | info (NEW, via Toasts)

## Daily, offline, rebirth, settings
src/Client/UI/Panels/Daily.luau:153 | day 7 opened chest "chest_daily_open" (old flat image) | chest_open (NEW)
src/Client/UI/Panels/Daily.luau:163 | fly-to icon "luck" (glyph) | stat_luck
src/Client/UI/Panels/Daily.luau:225 | streak chip "star" | streak (NEW)
src/Client/UI/Panels/Offline.luau:43 | Welcome back header "clock" | clock (ok, ui7)
src/Client/UI/Panels/Rebirth.luau:144 | before/after arrow "arrow_right" (glyph) | arrow_right (NEW)
src/Client/UI/Panels/Settings.luau:59 | lowEffects "lightning" (glyph) | lightning (NEW)
src/Client/UI/Panels/Settings.luau:59 | music "note" (glyph) | music (NEW)
src/Client/UI/Panels/Settings.luau:59 | sfx "sparkle" (glyph) | sound (NEW)
src/Client/UI/Panels/Settings.luau:59 | skipCinematics "arrowRight" (glyph) | skip (NEW)
src/Client/UI/Panels/Map.luau:86 | travel button "arrow_right" (glyph) | arrow_right (NEW)

## Pets, Fuse, Shiny and Gold
src/Client/UI/Panels/Pets.luau:76 | empty slot "plus" (glyph) | plus (NEW)
src/Client/UI/Panels/Pets.luau:203 | Pet Slots pass card "heart" (glyph) | shop_petslots
src/Client/UI/Panels/Pets.luau:215 | buy button "robux" (glyph) | robux (NEW)
src/Client/UI/Panels/Pets.luau:458 | legacy panel icon "heart" (icon7 = pets wins) | pets
src/Client/UI/PetView.luau:177 | traits paint/coin_outline/luck/lightning/blaster (glyphs) | stat_paint, stat_coins, stat_luck, stat_speed, stat_range
src/Client/UI/PetsUi/PetCard.luau:27 | traits paint/coin_outline/luck/lightning/blaster (glyphs) | stat_paint, stat_coins, stat_luck, stat_speed, stat_range
src/Client/UI/PetsUi/PetCard.luau:69 | Shiny/Gold badge "sparkle" (glyph) | shiny (NEW), golden (NEW)
src/Client/UI/PetsUi/FuseTab.luau:95 | Fuse actions star/"sparkle"/"crown" (glyphs) | star, shiny (NEW), golden (NEW)
src/Client/UI/PetsUi/PetsHud.luau:56 | Pets slot "heart" (resolved by HudModel.slotIcon, legacy fallback) | pets

## Onboarding, gate moment, unlock cards
src/Client/Onboarding/PaintLayout.luau:143 | Fusion unlock card "star" | fuse (NEW)
src/Client/Onboarding/PaintLayout.luau:145 | MakeShiny unlock card "star" | shiny (NEW)
src/Client/Onboarding/PaintLayout.luau:146 | MakeGold unlock card "star" | golden (NEW)
src/Client/Onboarding/UnlockCards.luau:54 | default "star" | unlock (NEW)
src/Client/Onboarding/Director.luau:371 | default "star" | star (ok)
src/Client/UI/StageBanner.luau:239 | unlock beat tile default "star" | unlock (NEW)
src/Client/UI/StageBanner.luau:253 | unlock beat icon default "star" | unlock (NEW)

## Skill tree
src/Client/StatTree/TreeView.luau:514 | maxed node crown "crown" (glyph) | crown (NEW)
src/Client/StatTree/TreeView.luau:753 | detail arrow "arrowRight" (glyph, 12 px) | arrow_right (NEW)
src/Client/StatTree/TreeCopy.luau:50-85 | node fallbacks paint/lightning/blaster/sparkle/flock/crown/heart/trophy/luck/coin_stack/note/pod (used only if Icons7 misses) | Icons7.node map (all present)
src/Client/StatTree/TreeCopy.luau:90 | branchFallback blaster/rebirth/coin/heart | branch_* (all present)

## Robux
src/Client/UI/UiKit.luau:1426 | Ui.robux "robux" (atlas glyph) | robux (NEW)
src/Client/UI/Blocks7.luau:333 | price buttons utf8.char(0xE002) (font glyph) | robux (NEW)

## Fallback machinery (removed from player view once the keys above are wired)
src/Client/UI/Assets.luau:26 | 32 white atlas glyphs (ui_icons_atlas) | ui7 keys above
src/Client/UI/IconShapes.luau:25 | Frame silhouettes (flock bird, heart, crown...) | ui7 keys above

## Checked, no change needed
- Index milestones and chests (Panels/Index.luau:124 "chest", :285 star/island tabs), stands (Stands.luau:57 stat_* and pen), gate signs (GateSigns.luau coin/check), stage strip island badge, onboarding coach (PaintLayout.hintIcon), utility row (settings, goals, lock padlocks), Shop tabs: all ui7 keys.
- Rarity badges are text chips on rarity colours (no glyph).
- rbxasset://textures/particles/sparkles_main (FeedbackFx.luau:29, ChestHint.luau:58, Stands.luau:279) and sparkle_4pt are particle textures, not icons.

## Status after wiring (merge of main 20207f26)
Every line above now resolves to a ui7 key. Kept on purpose: the pen full nudge banner (UI.client.luau:283) stays
text only; the pen chip itself swaps to `pen_full` while the pen is full (Hud.luau refreshPen). Guard:
tests/ui7_no_flat_glyphs.spec.luau fails on any icon key in src/Client that is not in the manifest, on private-use
font glyphs (utf8.char 0xE0xx) and on rbxasset://textures other than particles/.
