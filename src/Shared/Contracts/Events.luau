--!strict
-- In-process event bus. Systems never call each other directly; they emit and listen here.
-- One bus on the server, one on each client (they do NOT cross the network; use Net for that).
-- Pure module: Lune-testable.
--
-- Server usage:
--   local Events = require(Shared.Contracts.Events)
--   Events.server:on(Events.Names.CreatureTamed, function(p) ... end)
--   Events.server:emit(Events.Names.CreatureTamed, { player = player, result = tameResult })

local Events = {}

-- Name -> who emits it. Payload shapes below. Adding a name = request to the orchestrator.
Events.Names = {
	-- server bus
	PlayerDataLoaded = "PlayerDataLoaded", -- Economy.  { player, data }
	PlayerDataReleasing = "PlayerDataReleasing", -- Economy.  { player, data } (before final save)
	CreatureTamed = "CreatureTamed", -- Creatures (tag, flock, lure) or Economy (egg). { player, result: TameResult }
	CoinsChanged = "CoinsChanged", -- Economy.  { player, coins, delta, reason: CoinReason }
	UpgradeBought = "UpgradeBought", -- Economy.  { player, upgradeId, newLevel, cost, count }
	IslandUnlocked = "IslandUnlocked", -- Economy.  { player, islandId, cost }
	Rebirth = "Rebirth", -- Economy.  { player, rebirths, multiplier }
	PenFull = "PenFull", -- Economy.  { player, capacity } (fires once each time the pen becomes full)
	EggBought = "EggBought", -- Economy.  { player, eggId, price }
	DailyGiftClaimed = "DailyGiftClaimed", -- Economy.  { player, day }
	OfflineEarningsClaimed = "OfflineEarningsClaimed", -- Economy.  { player, coins, seconds }
	IndexRewardClaimed = "IndexRewardClaimed", -- Economy.  { player, islandId }
	ShotFired = "ShotFired", -- Creatures. { player, hit: boolean, targetUid: string? }
	CreaturePainted = "CreaturePainted", -- Creatures. { player, uid, paint (0..1) } first hit only
	FlockWarning = "FlockWarning", -- Creatures. { startsAt }
	FlockStarted = "FlockStarted", -- Creatures. { endsAt, count }
	FlockEnded = "FlockEnded", -- Creatures. { tamedBy: { [userId]: number } }
	PurchaseGranted = "PurchaseGranted", -- Commerce.  { player, productId, robux, kind: "Pass" | "Product", source: string (robux12: the store door it came from, "roblox" = Roblox's own shop) }. Never for a free trial
	BoostStarted = "BoostStarted", -- Economy/Commerce. { player, boost: "Luck" | "DoubleCoins" | "Invite" | "Comeback" (pass 9), untilTime }
	LureRequested = "LureRequested", -- retired by robux12 (Lucky Lure is no longer sold): nobody emits it; Creatures still listens
	StageUnlocked = "StageUnlocked", -- Economy.  { player, stageId, order, cost }
	StageEntered = "StageEntered", -- World.    { player, stageId, first: boolean }
	ChestOpened = "ChestOpened", -- World.    { player, stageId, coins }
	PetEquipped = "PetEquipped", -- Pets.     { player, uid, equipped: boolean }
	PetLevelUp = "PetLevelUp", -- Pets.     { player, uid, level }
	AlphaSpawned = "AlphaSpawned", -- Creatures. { player, stageId, uid }
	AlphaTamed = "AlphaTamed", -- Economy (12 Dec). { player, stageId, first: boolean } first = the player's first Alpha ever
	QuestClaimed = "QuestClaimed", -- Economy (12 Dec). { player, questId, kind, coins, totalClaimed }

	-- pass 4, server bus (docs/pass4_design.md section 10 names the emitters)
	PlayerXpGained = "PlayerXpGained", -- Economy.  { player, amount, reason, level }
	PlayerLevelUp = "PlayerLevelUp", -- Economy.  { player, level, points }
	PetUpgraded = "PetUpgraded", -- Pets.     { player, uid, level, cost }
	PetFused = "PetFused", -- Pets.     { player, uid, action: FuseAction, star, finish }
	PetHit = "PetHit", -- Pets. { player, petUid, targetUid, paint, tamed } (a pet's attack landed: CombatService.applyDamage answered Ok or Tamed)
	NodeBought = "NodeBought", -- StatTree. { player, nodeId, rank }
	TreeRespec = "TreeRespec", -- StatTree. { player, cost }
	TreeStatsChanged = "TreeStatsChanged", -- StatTree. { player, stats: StatTotals } (every reader re-reads its stat)
	FeatureUnlocked = "FeatureUnlocked", -- Retention. { player, featureId }
	OnboardingAdvanced = "OnboardingAdvanced", -- Onboarding. { player, step, id, done: boolean }
	MilestoneClaimed = "MilestoneClaimed", -- Retention. { player, milestoneId }
	ServerEventChanged = "ServerEventChanged", -- Retention (pass 9). { id: string?, endsAt: number, luck, coins }
	StreakChanged = "StreakChanged", -- Economy.  { player, streak, grace: boolean }
	RushFinished = "RushFinished", -- Retention. { player, def, success: boolean }
	CopiesChanged = "CopiesChanged", -- Economy.  { player, creatureId, copies, delta }
	-- pass 9 Team Tame (R7). Emitted after the helpers' tames are granted, only when someone else had at least
	-- Combat.assist.share of the paint. helpers: { { player, share, creatureId, rarity } } (granted);
	-- denied: { { userId, share, reason: "Hits" | "Paint" | "Idle" | "Away" | "Cap" } } (turned down).
	TeamTame = "TeamTame", -- Creatures. { finisher, uid, creatureId, rarity, source, isFlock, helpers, denied }

	-- robux12, server bus
	StoreGranted = "StoreGranted", -- Economy. { player, result: { productId, kind, ... }, robux } a receipt was written into the save
	GiftReceived = "GiftReceived", -- Economy. { player, passId, giftId } a pass arrived as a gift

	-- pass 9, server bus
	StageStampEarned = "StageStampEarned", -- Economy (R5). { player, stageId, total, points, count, source: "Tame" | "Backfill" }: one per stamp on a tame (count 1); one for all the stamps a load claimed (Backfill: count stamps, points summed, stageId = the last)

	-- client bus
	CollectToast = "CollectToast", -- UI (pass 4). { creatureId, rarity, finish, copies } a tame shown as the small toast
	CelebrationQueued = "CelebrationQueued", -- UI (pass 4). { kind: "LevelUp" | "Unlock" | "Reveal" | "Milestone", id } one big moment at a time
	StateChanged = "StateChanged", -- client state store. { path: {string}, value }
	CinematicStarted = "CinematicStarted", -- UI/Blaster. { rarity, plan: string?, phases: { { name, t0, t1 } }? } (pass 9: plan id and phases so audio can land the jingle on the reveal)
	CinematicEnded = "CinematicEnded", -- UI/Blaster. { rarity, skipped: boolean }
	AimTargetChanged = "AimTargetChanged", -- Blaster. { uid: string? }
	PlaySound = "PlaySound", -- any client role (pass 9). { key: string (Config.Sounds.keys), volume: number?, pitch: number?, position: Vector3? } -> Client/Audio/SoundService.play
	-- pass 9, client bus (World VFX: cues for the audio layer; cosmetic, never a reward signal)
	RareSpawnSeen = "RareSpawnSeen", -- Fx. { uid, creatureId, rarity, position: Vector3, distance } first sight of a Rare+ wild creature
	GateFxBeat = "GateFxBeat", -- Fx. { stageId, beat: "shatter" | "path" | "confetti" } a beat of the gate-opening sequence
}

-- CoinReason values for CoinsChanged and analytics economy events.
Events.CoinReason = {
	PenIncome = "PenIncome",
	Offline = "Offline",
	DailyGift = "DailyGift",
	Release = "Release",
	Flock = "Flock",
	IndexReward = "IndexReward",
	Purchase = "Purchase",
	Upgrade = "Upgrade", -- sink
	Egg = "Egg", -- sink
	IslandUnlock = "IslandUnlock", -- sink
	Rebirth = "Rebirth", -- sink (coins reset)
	StageUnlock = "StageUnlock", -- sink (gate coins)
	StageReward = "StageReward", -- source (first-entry Coins reward)
	Chest = "Chest", -- source (Paint Chest)
	StageEgg = "StageEgg", -- sink (altar egg)
	Quest = "Quest", -- source (a claimed quest, 12 Dec); never counts toward an earn-coins quest
	PetUpgrade = "PetUpgrade", -- sink (pass 4)
	Fuse = "Fuse", -- sink (pass 4)
	Respec = "Respec", -- sink (pass 4)
	Milestone = "Milestone", -- source (pass 4: milestones, index set steps, weekly)
	Rush = "Rush", -- source (pass 4); never counts toward an earn-coins quest
	Gift = "Gift", -- source (pass 9: playtime gifts); never counts toward an earn-coins quest
	Spin = "Spin", -- source (pass 9: the daily spin wheel); never counts toward an earn-coins quest
	Combo = "Combo", -- source (pass 9): the tame combo bonus (Config.Combat.combo), paid by Feel/ComboService
	Code = "Code", -- source (pass 9: a redeemed code); never counts toward an earn-coins quest
	CoinHaul = "CoinHaul", -- source (robux12: bought coins); never counts toward an earn-coins quest
	OfflineDouble = "OfflineDouble", -- source (robux12: the welcome-back coins bought once more); never counts toward a quest
	Blaster = "Blaster", -- sink (pass 9: a paint blaster tier, Config.Blasters)
}

-- Announcement kinds for the Announcement remote: data shape per kind.
Events.Announcements = {
	RareTame = "RareTame", -- { userId, displayName, creatureId, rarity, finish, oddsOneIn, helpers: { { userId, displayName } }? } for Legendary+ (helpers: pass 9 Team Tame)
	SkyTakeover = "SkyTakeover", -- { userId, displayName, creatureId, palette: {number}, duration } for Secret
	FlockWarning = "FlockWarning", -- { startsAt }
	FlockStarted = "FlockStarted", -- { endsAt }
	PaintStorm = "PaintStorm", -- { endsAt, luckMultiplier } server luck event
}

------------------------------------------------------------------- bus implementation
local Bus = {}
Bus.__index = Bus

export type Bus = typeof(setmetatable({} :: { handlers: { [string]: { (any) -> () } } }, Bus))

function Bus.new(): Bus
	return setmetatable({ handlers = {} }, Bus)
end

local validNames: { [string]: boolean } = {}
for _, v in Events.Names do
	validNames[v] = true
end

-- Returns a disconnect function.
function Bus.on(self: Bus, name: string, fn: (any) -> ()): () -> ()
	assert(validNames[name], "Events: unknown event '" .. tostring(name) .. "'")
	local list = self.handlers[name]
	if not list then
		list = {}
		self.handlers[name] = list
	end
	table.insert(list, fn)
	return function()
		local l = self.handlers[name]
		if l then
			local i = table.find(l, fn)
			if i then
				table.remove(l, i)
			end
		end
	end
end

-- Handlers run synchronously in subscription order. One failing handler never blocks the rest.
function Bus.emit(self: Bus, name: string, payload: any)
	assert(validNames[name], "Events: unknown event '" .. tostring(name) .. "'")
	local list = self.handlers[name]
	if not list then
		return
	end
	for _, fn in table.clone(list) do
		local ok, err = pcall(fn, payload)
		if not ok then
			warn(string.format("Events: handler for %s failed: %s", name, tostring(err)))
		end
	end
end

Events.Bus = Bus
Events.server = Bus.new() -- only used on the server
Events.client = Bus.new() -- only used on the client
return Events
