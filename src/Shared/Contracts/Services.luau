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
		"rebirthMultiplier(economy, rebirths: number) -> number",
		"penCapacity(upgrade: Upgrade, level: number, biggerPenPass: boolean) -> number",
	},
	Income = {
		"creatureIncome(creature: Creature, finish: Finish) -> number",
		"total(pen: {OwnedCreature}, creatureById, finishById, multipliers: { rebirth: number, doubleCoins: boolean, invite: boolean, indexBoost: number }) -> number",
		"offline(incomePerSecond: number, secondsAway: number, economy) -> (coins: number, seconds: number)",
	},
}

-------------------------------------------------------------------------- server modules
-- ServerScriptService.Server.Data.DataService (owner: Economy and data)
Services.DataService = {
	"waitForData(player: Player) -> Data? -- yields until loaded; nil if the player left",
	"get(player: Player) -> Data? -- READ ONLY for other roles; never mutate the returned table",
	"getLuck(player: Player, extra: number?) -> number -- all luck sources, capped",
	"getUpgradeValue(player: Player, upgradeId: UpgradeId) -> number",
	"isIslandUnlocked(player: Player, islandId: IslandId) -> boolean",
	"grantTame(player: Player, input: { uid: CreatureUid?, creatureId: CreatureId, rarity: RarityId, finish: FinishId, islandId: IslandId, stageOrder: number?, source: string, oddsOneIn: number, luck: number }) -> TameResult",
	"   -- stageOrder (v2): Stage.order of the stage it was tamed on (the creature's StageId attribute). nil = the player's highestStage minus Economy.stage.hubEggStageOffset, min 1 (hub eggs)",
	"   -- adds to pen (penFullPolicy), index, pity, stats; fires StatePatch; emits Events CreatureTamed; returns the full TameResult",
	"   -- caller (Creatures) then sends TameResult to the client and Announcement if Legendary+",
	"addCoins(player: Player, amount: number, reason: CoinReason)",
	"addBoost(player: Player, boost: 'Luck' | 'DoubleCoins' | 'Invite', seconds: number)",
	"recordShot(player: Player, hit: boolean) -- stats only",
	"setPass(player: Player, productId: string, owned: boolean) -- Commerce tells Economy which passes are owned",
	"hasPass(player: Player, productId: string) -> boolean",
	"markReceipt(player: Player, purchaseId: string) -> boolean -- false if already processed",
	"saveNow(player: Player) -> boolean -- forced save; max one per player per 6 s; throttled calls return false and queue one trailing save",
	"addRobuxSpent(player: Player, robux: number) -- stats.robuxSpent; ignores non-positive and non-finite",
	"setFunnelStep(player: Player, step: number) -> boolean -- true if it moved forward",
	"getIslandStatus(player: Player, islandId: IslandId) -> { unlocked: boolean, requirementsMet: boolean, coins: number? }",
	"setPaintStorm(active: boolean) -- server-wide luck event switch",
	"snapshot(player: Player) -> ClientState?",
	"-- Islands unlock strictly in order. grantTame generates a uid when none is given.",
}

-- ServerScriptService.Server.Creatures.CreatureService (owner: Creatures and combat)
Services.CreatureService = {
	"spawnReservedNear(player: Player, rarityWeights: { [RarityId]: number }, source: 'Lure' | 'Pity' | 'FirstTame')",
	"getFlockState() -> { phase: string, phaseEndsAt: number, nextFlockAt: number }",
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
