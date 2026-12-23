--!strict
-- Cross-role module APIs. Orchestrator-owned SPEC (this file holds no code). Each owner implements
-- the module at the path given, with exactly these function names and shapes. Callers may rely on
-- them from day 1 and stub them in tests. Changing a signature = request to the orchestrator.
--
-- Script layout (Rojo): each role folder has ONE entry script named <Role>.server.luau or
-- <Role>.client.luau, plus ModuleScripts. Entry scripts require each other's modules, never scripts.

local Services = {}

-------------------------------------------------------------------------- shared pure logic
-- src/Shared/Logic (owner: Economy and data). Pure, no requires: pass config tables in.
-- Required as ReplicatedStorage.Shared.Logic.<Name>. rng is a function returning [0, 1).
Services.Logic = {
	Rolls = {
		"pickSpawnRarity(rarities: {Rarity}, available: {RarityId}, luck: number, rng) -> RarityId",
		"pickSpecies(creatures: {Creature}, islandId: IslandId, rarity: RarityId, rng) -> CreatureId",
		"rollTameUpgrade(rarities: {Rarity}, luck: number, rng) -> RarityId? -- 'Mythic' | 'Secret' | nil",
		"pickRareSpecies(creatures: {Creature}, rarity: RarityId, rng) -> CreatureId -- Mythic/Secret pick",
		"rollFinish(finishes: {Finish}, luck: number, rng) -> FinishId",
		"oddsOneIn(rarities: {Rarity}, rarity: RarityId, available: {RarityId}, luck: number) -> number -- for the banner",
	},
	Luck = {
		"compute(sources: { vip: boolean, luckBoost: boolean, paintStorm: boolean, extra: number? }, economy) -> number -- capped",
	},
	Costs = {
		"upgradeValue(upgrade: Upgrade, level: number) -> number",
		"upgradeCost(upgrade: Upgrade, level: number) -> number -- cost to reach `level` from level-1",
		"rebirthCost(economy, rebirths: number) -> number",
		"rebirthMultiplier(economy, rebirths: number) -> number -- x2 per rebirth since 12 Dec (multiplierGrowth)",
		"perkBonus(perks, levels, perkId) -> number -- 12 Dec rebirth perks",
		"penCapacity(upgrade: Upgrade, level: number, biggerPenPass: boolean) -> number",
	},
	Income = {
		"creatureIncome(creature: Creature, finish: Finish) -> number",
		"total(pen: {OwnedCreature}, creatureById, finishById, multipliers: { rebirth: number, doubleCoins: boolean, invite: boolean, indexBoost: number }) -> number",
		"offline(incomePerSecond: number, secondsAway: number, economy) -> (coins: number, seconds: number)",
	},
	-- 12 Dec quests (additive). Config.Quests holds the pool; Logic/Quests draws, advances and prices quests.
	Quests = {
		"draw(cfg, ctx, rng, active, drawn) -> Quest? -- one quest from the eligible pool, scaled to the player's progress",
		"apply(quests, event, cfg) -> { changed: boolean, completed: { Quest } } -- advance matching quests (server events only)",
		"rewardCoins(quest, nextGate, minCoins) -> number -- tier fraction of the next gate (nextGate = Logic/Progress.nextGateCoins of the highest stage)",
		"secondsToRotation(now) -> number -- seconds to the next 00:00 UTC",
	},
	-- 12 Dec economy rework (additive)
	Progress = {
		"nextGateCoins(stages, order, economy) -> number -- the gate rewards are a fraction of",
		"firstEntryCoins(stage, reward, stages, economy, incomePerSecond?) -> number -- exact first-entry coins",
		"chestCoins(stage, stages, economy) -> number",
		"chestCounts(stages, chests) -> { [IslandId | 'all']: { found, opened, total } }",
		"nextRewards(stages, highestStage, limit?) -> { { stageId, order, stagesAway, kinds: { string } } } -- non-coin rewards ahead",
		"indexStatus(creatures, index, economy) -> { species, total, reached, nextAt?, nextReward? }",
		"milestoneList(creatures, index, economy) -> { { id, need, have, done, kind, reward } }",
		"indexRewardBase / firstCatchCoins / milestoneCoins / milestoneReward -- Index reward maths",
	},
	-- pass 4 (additive). The contract maths every pass 4 builder shares; Config tables are passed in.
	Design4 = {
		"bandOf(stageIndex) -> 1..4; bandFor(tables, islandId, stageIndex) -> Band?",
		"creatureHp(combat, rarity, toughness, isAlpha, isFlock) -> number",
		"petPower(cfg, variants, pet: { rarity, finish, petLevel, star, islandId, stageIndex }) -> number",
		"petBoosts(cfg, trait, power, star) -> { [PetTrait]: number } -- one pet, before caps; sumBoosts(cfg, list, petBoostStat) applies them",
		"petLevelCap(cfg, rarity, star) -> number; petUpgradeCost(cfg, rarity, level, incomeScale) -> number",
		"fuseCopies(cfg, action, rarity, star) -> number?; fuseCost(cfg, action, rarity, star, incomeScale) -> number",
		"xpToNext(progression, level) -> number; addXp(progression, level, xp, gain) -> (level, xp, levelsGained)",
		"pointsTotal(progression, level, rebirths, bonusPoints) -> number; pointsSpent(tree, ranks) -> number",
		"treeStats(tree, ranks) -> StatTotals; canBuyNode(tree, ranks, nodeId, level, highestStage, pointsLeft) -> (boolean, reason?)",
		"featureUnlocked(unlocks, featureId, highestStage, level, tames) -> boolean; nextLocked(unlocks, highestStage, level, tames) -> Feature?",
		"presentation(collect, rarity, finish, isNewSpecies, isNewVariant) -> 'Reveal' | 'Toast'",
		"offlineCoins(retention, income, secondsAway, treeRate, treeHours, streakHours) -> (coins, seconds, capSeconds, rate)",
		"streakTier(retention, streak) -> tier?",
	},
	Spawning = {
		"maxAlive(base, playersPresent, economy.spawn) -> number",
		"respawnSeconds(base, playersPresent, economy.spawn) -> number",
		"forStage(stage, playersPresent, economy.spawn) -> (maxAlive, respawnSeconds) -- Creatures: per-stage caps scaled by players present",
	},
	Pen = {
		"earningSet(pen, capacity, incomeOf) -> { [CreatureUid]: true } -- over capacity only the best `capacity` earn; the rest rest",
	},
	EggShop = {
		"podStageOrder(poolIsland, highestStage, offset, ranges) -> number",
		"applyProgress(slots, highestStage, offset, ranges, nextGate, shop) -- hub prices follow progress",
	},
	EggValue = {
		"expectedBase(rarities, creatures, finishes, poolIsland, minRank, luck) -> number -- mean base coins/s of one pod creature",
		"scaleIncome(base, stageOrder, scales, islandBonus, multiplier) -> number -- the same factors as Income.total",
		"paybackSeconds(price, incomeEach) / durationText(seconds) / classify(slots, currentIsland, order) / confirmReasons(row, coins, quickest) -- Eggs panel labels",
	},
}

-------------------------------------------------------------------------- server modules
-- ServerScriptService.Server.Data.DataService (owner: Economy and data)
Services.DataService = {
	"waitForData(player: Player) -> Data? -- yields until loaded; nil if the player left",
	"get(player: Player) -> Data? -- READ ONLY for other roles; never mutate the returned table",
	"getLuck(player: Player, extra: number?) -> number -- all luck sources, capped",
	"setBonusSource(player: Player, name: string, coins: number, luck: number) -- pass 9: a standing bonus from another server service (transient, never saved). coins adds into the income bonus bracket, luck multiplies in as (1 + sum of luck). Names in use: 'Friends' (Social/FriendsService), 'Group' (Social/GroupService). 0, 0 removes it.",
	"getUpgradeValue(player: Player, upgradeId: UpgradeId) -> number",
	"isIslandUnlocked(player: Player, islandId: IslandId) -> boolean",
	"grantTame(player: Player, input: { uid: CreatureUid?, creatureId: CreatureId, rarity: RarityId, finish: FinishId, islandId: IslandId, stageOrder: number?, source: string, oddsOneIn: number, luck: number, assist: boolean? }) -> TameResult",
	"   -- stageOrder (v2): Stage.order of the stage it was tamed on (the creature's StageId attribute). nil = the player's highestStage minus Economy.stage.hubEggStageOffset, min 1 (hub eggs)",
	"   -- adds to pen (penFullPolicy), index, pity, stats; fires StatePatch; emits Events CreatureTamed; returns the full TameResult",
	"   -- caller (Creatures) then sends TameResult to the client and Announcement if Legendary+",
	"addCoins(player: Player, amount: number, reason: CoinReason)",
	"addBoost(player: Player, boost: 'Luck' | 'DoubleCoins' | 'Invite', seconds: number)",
	"recordShot(player: Player, hit: boolean) -- stats only",
	"setPass(player: Player, productId: string, owned: boolean) -- Commerce tells Economy which passes are owned",
	"hasPass(player: Player, productId: string) -> boolean",
	-- robux12, for Commerce (rules: Data/StoreRules, docs/robux12.md E)
	"setPassState(player, passId, owned: boolean, active: boolean, unsure: boolean?) -- what Roblox said; active without owned = a free trial",
	"setPassesChecked(player) -- every pass has been asked about; a returning load waits for this (at most 4 s)",
	"ownsPass(player, passId) -> boolean -- bought or gifted; a free trial is false",
	"storeGrant(player, productId, { purchaseId, robux, fixedOrder }) -> { ok, code: 'Ok' | 'Already' | 'NotReady' | 'Invalid', data } -- writes the grant and the purchase id in one step",
	"saveConfirmed(player, seconds) -> boolean -- yields until a DataStore write that holds every grant so far has succeeded",
	"setStoreCoins(multiplier: number) -- pen income multiplier of a bought Coin Rush for this server; 1 = none",
	"addBeforeClose(fn) -- runs before the final saves when the server closes",
	"markReceipt(player: Player, purchaseId: string) -> boolean -- false if already processed",
	"saveNow(player: Player) -> boolean -- forced save; max one per player per 6 s; throttled calls return false and queue one trailing save",
	"addRobuxSpent(player: Player, robux: number) -- stats.robuxSpent; ignores non-positive and non-finite",
	"setFunnelStep(player: Player, step: number) -> boolean -- true if it moved forward",
	"getIslandStatus(player: Player, islandId: IslandId) -> { unlocked: boolean, requirementsMet: boolean, coins: number? }",
	"setPaintStorm(active: boolean) -- server-wide luck event switch",
	"snapshot(player: Player) -> ClientState?",
	"-- Islands unlock strictly in order. grantTame generates a uid when none is given.",
	-- v2 stages and pets (world spec 8). Economy owns the data; World and Pets call these, never mutate Data.
	"getStageStatus(player: Player, stageId: StageId) -> { unlocked: boolean, visited: boolean, requirementsMet: boolean, coinCost: number, missing: { GateRequirement } }",
	"unlockStage(player: Player, stageId: StageId) -> ActionResult -- same rules as the UnlockStage remote minus the distance check (World enforces distance)",
	"markStageVisited(player: Player, stageId: StageId) -> { firstVisit: boolean, reward: { coins: number?, egg: string? }? } -- World calls on first entry; Economy grants Config.Stages first-visit reward once",
	"setCurrentStage(player: Player, stageId: StageId?) -- World calls on zone change; Economy uses it for stage-scaled income of tames and GateStuck checks",
	"claimChest(player: Player, stageId: StageId) -> ActionResult -- once per stage per rebirth cycle as Config says",
	"claimBonusChest(player: Player, stageId: StageId, key: string) -> ActionResult -- 23 Dec: an extra chest on a stage, once",
	"setPetEquipped(player: Player, uids: { CreatureUid }) -> ActionResult -- Pets validates slots first; Economy persists",
	"addPetXp(player: Player, amount: number) -- Pets calls on each tame with the rarity rank; EVERY equipped pet gains the full amount (spec 5.1, not split); Economy levels them (Logic/PetMath)",
	"setPetBuffs(player: Player, buffs: { [PetTrait]: number }) -- Pets hands the summed buffs over; Economy applies Coins/Luck/Paint in income, getLuck and paint regen",
	"getPetBuffs(player: Player) -> { [PetTrait]: number } -- Speed and Reach are read by World (walk speed) and Blaster server checks (range)",
	"markAlphaTamed(player: Player, stageId: StageId) -- persists data.alphasTamed[stageId] = true (PlayerData v2 field, default {}); Creatures stops re-offering that Alpha",
	"isAlphaTamed(player: Player, stageId: StageId) -> boolean",
	-- 12 Dec economy rework
	"getProgress(player: Player) -> { chests: { [IslandId | 'all']: { found, opened, total } }, index: { species, total, reached, nextAt?, nextReward? }, milestones: { { id, need, have, done, kind, reward } }, nextRewards: { { stageId, order, stagesAway, kinds } }, resting: { CreatureUid } }? -- the same numbers the client gets from Shared/Logic/Progress",
	"getRebirthInfo(player: Player) -> { rebirths, cost, open, multiplier, nextMultiplier, perks: { { id, level, maxLevel, perLevel } }, defaultPerk, keepUpgrades }?",
	"stageRewardCoins(stageId: StageId) -> { firstEntry: number, chest: number } -- exact coin rewards (fractions of the next gate)",
	-- 12 Dec quests and analytics firsts (additive)
	"claimQuest(player: Player, questId: string) -> ActionResult -- same rules as the ClaimQuest remote",
	"getQuests(player: Player) -> QuestState? -- read only",
	"markFirst(player: Player, key: string) -> boolean -- true the first time ever for this key (PlayerData.firsts); AnalyticsService uses it to log each retention-funnel step once",
	-- pass 9 (additive)
	"stampHint(player: Player, stageId: StageId) -> { stageId, need, have, total, missing: { CreatureId }, stamped }? -- Stage Stamps (Logic/StageStamps.hint); the client twin is UI/StageStamps.nextHint",
	"pityDue(player: Player) -> 'Legendary'? -- the Legendary pity is due where the player stands; the client shows the meter from ClientState.pity.sinceLegendary and Logic/Rolls.pityThreshold",
}

-- ServerScriptService.Server.World.WorldService (owner: World systems)
Services.WorldService = {
	"getCurrentStage(player: Player) -> StageId? -- nil at the hub",
	"getStageSpawnZones(stageId: StageId) -> { BasePart } -- Creatures spawns inside these (tag World.Tags.SpawnZone, attribute StageId)",
	"teleportToStage(player: Player, stageId: StageId) -> boolean -- also used by the TravelToStage remote",
	"-- Emits Events StageEntered { player, stageId, first } (see Events.luau). Builds nothing: geometry comes from tools/studio BuildStages.",
}

-- ServerScriptService.Server.Pets.PetService (owner: Pets)
Services.PetService = {
	"getEquipped(player: Player) -> { CreatureUid }",
	"recompute(player: Player) -- re-sums buffs (after equip, level-up, pass change) and calls DataService.setPetBuffs",
}

-- ServerScriptService.Server.Creatures.CreatureService (owner: Creatures and combat)
Services.CreatureService = {
	"spawnReservedNear(player: Player, rarityWeights: { [RarityId]: number }, source: 'Lure' | 'Pity' | 'FirstTame')",
	"getFlockState() -> { phase: string, phaseEndsAt: number, nextFlockAt: number }",
}

-- pass 4. ServerScriptService.Server.Creatures.CombatService (owner: Creatures and combat, merged from combat/feel4).
-- The one path for every source of damage on a wild creature.
Services.CombatService = {
	"applyDamage(source: Player, creature: Model | CreatureUid, amount: number, kind: 'pet' | 'blaster' | 'other'?, opts: { fromPos: Vector3?, crit: boolean?, canDodge: boolean? }?) -> { ok: boolean, code: string, drops: number?, paint: number?, tamed: boolean? } -- codes Ok | Tamed | NoCreature | NotAllowed | TooFar | RateLimited | Invalid | NotReady. Pet hits: Config.Combat.pets limits",
	"getStats(player: Player) -> { damage, fireRate, range, critChance, critMultiplier } -- upgrades + providers, clamped to Config.Combat.blaster.caps",
	"registerStatProvider(name: string, fn: (player) -> { [stat]: { flat: number?, percent: number? } }?) -- stat = (base + flat) x (1 + percent); percents from all providers add. Names in use: 'StatTree' (stat tree builder), 'Pets' (pets server), 'Perks' (econ4: rebirth Paint perk)",
	"onDamaged(fn: (info: { player, uid, creatureId, rarity, kind, damage, crit, paint, tamed }) -> ()) -> disconnect -- quests, pet XP, the pet target (kind 'blaster' = the owner's own hit), onboarding PetHit (kind 'pet')",
}

-- pass 4. ServerScriptService.Server.StatTree.StatTreeService (owner: stat tree builder)
Services.StatTreeService = {
	"getStats(player: Player) -> StatTotals -- summed Config.StatTree effects; every stat present, 0 when nothing feeds it",
	"getStat(player: Player, stat: string) -> number",
	"getLuck(player: Player) -> number",
	"-- emits Events.server TreeStatsChanged; Economy, Creatures and Pets read stats through these two calls only",
}

-- pass 4. ServerScriptService.Server.Retention.UnlockService (owner: retention builder)
Services.UnlockService = {
	"isUnlocked(player: Player, featureId: string) -> boolean -- Logic/Design4.featureUnlocked on the live profile; every pass 4 remote handler calls it first",
}

-- pass 4. ServerScriptService.Server.Pets.PetService additions (owner: pets server builder)
Services.PetService = {
	"teamPower(player: Player) -> number -- summed Logic/Design4.petPower of the equipped pets",
	"getBoosts(player: Player) -> PetBuffs -- replaces the trait buffs hand-off; Config.PetPower caps applied, tree PetBoost included",
}

-- ServerScriptService.Server.Analytics.AnalyticsService (owner: Monetisation and analytics)
Services.AnalyticsService = {
	"funnel(player: Player, stepName: string)",
	"custom(player: Player, name: string, value: number, fields: { string }?)",
	-- economy is logged by AnalyticsService from the CoinsChanged bus event; no direct call
	"-- Until day 5 this module may not exist: callers must require it inside pcall and no-op if missing.",
}

-------------------------------------------------------------------------- client modules
-- StarterPlayerScripts.Client.UI.ClientState (owner: Interface)
Services.ClientState = {
	"get() -> ClientState? -- latest copy, nil until the first snapshot",
	"waitForReady() -> ClientState",
	"coinsNow() -> number -- interpolated between CoinsSync messages",
	"onChanged(path: string, fn: (value) -> ()) -> () -> () -- path like 'upgrades.FireRate'; returns disconnect",
	"-- also emits Events.client StateChanged",
}

-- StarterPlayerScripts.Client.Blaster.BlasterController (owner: Creatures and combat)
Services.BlasterController = {
	"setEnabled(enabled: boolean) -- UI disables firing while menus are open",
	"getAimTarget() -> Model? -- for the UI paint meter",
}

-- StarterPlayerScripts.Client.UI.Cinematics (owner: Interface; camera work may call Blaster helpers)
Services.Cinematics = {
	"play(result: TameResult) -- queues; one cinematic at a time; skippable after 1 s on repeats",
	"isPlaying() -> boolean",
}

return Services
