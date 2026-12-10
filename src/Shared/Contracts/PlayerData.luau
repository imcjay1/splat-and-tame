--!strict
-- Saved player profile: the versioned shape every role agrees on. Orchestrator-owned.
-- Economy and data owns saving/loading (src/Server/Data) and must call PlayerData.migrate
-- on every load. Any new field = bump VERSION + add a migration step here (ask the orchestrator).
-- Pure module: Lune-testable.

-- Pure modules never require each other (Roblox and Lune resolve paths differently).
-- Mirror of Types.OwnedCreature; keep the two identical.
export type OwnedCreature = {
	uid: string,
	creatureId: string,
	rarity: string,
	finish: string,
	tamedAt: number,
	islandId: string,
}

local PlayerData = {}

PlayerData.VERSION = 1
PlayerData.DATASTORE_NAME = "PlayerData_v1" -- Economy: one key per player, "u_<userId>"

export type IndexEntry = {
	count: number, -- lifetime tames of this creature
	firstAt: number, -- os.time() of first tame
	finishes: { [string]: boolean }, -- FinishId -> seen
}

export type Data = {
	version: number,

	-- currency
	coins: number,
	lifetimeCoins: number, -- total ever earned, never decreases (analytics, leaderboards)

	-- progression
	rebirths: number,
	upgrades: { [string]: number }, -- UpgradeId -> level, starts at 1
	islands: { [string]: boolean }, -- IslandId -> unlocked
	indexRewards: { [string]: boolean }, -- IslandId -> set reward claimed

	-- creatures
	pen: { OwnedCreature },
	index: { [string]: IndexEntry }, -- CreatureId -> entry
	pity: { sinceLegendary: number }, -- tames since last Legendary or better

	-- time-based
	daily: { streak: number, lastClaimDay: number }, -- lastClaimDay = floor(os.time()/86400) UTC
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number }, -- os.time()
	eggShop: { restockId: number, bought: { [string]: number } }, -- slot index (as string) -> bought count
	offline: { pendingCoins: number, pendingSeconds: number },
	lastOnlineAt: number, -- os.time() at last save while online; 0 = never

	-- commerce (receipt de-duplication; Commerce owns writes)
	receipts: { [string]: number }, -- PurchaseId -> os.time(), keep newest 100

	-- onboarding and analytics
	funnelStep: number, -- highest Analytics.Funnel step logged
	firstOfferAt: number, -- os.time() an offer was first shown, 0 = never
	stats: {
		tames: number,
		shots: number,
		hits: number,
		playSeconds: number,
		sessions: number,
		firstJoinAt: number,
		mythics: number,
		secrets: number,
		robuxSpent: number,
	},

	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean },
}

function PlayerData.default(now: number): Data
	return {
		version = PlayerData.VERSION,
		coins = 0,
		lifetimeCoins = 0,
		rebirths = 0,
		upgrades = { BlasterRange = 1, FireRate = 1, PaintStrength = 1, PenSpace = 1 },
		islands = { Home = true, Meadow = true },
		indexRewards = {},
		pen = {},
		index = {},
		pity = { sinceLegendary = 0 },
		daily = { streak = 0, lastClaimDay = 0 },
		boosts = { luckUntil = 0, doubleCoinsUntil = 0, inviteUntil = 0 },
		eggShop = { restockId = 0, bought = {} },
		offline = { pendingCoins = 0, pendingSeconds = 0 },
		lastOnlineAt = 0,
		receipts = {},
		funnelStep = 0,
		firstOfferAt = 0,
		stats = {
			tames = 0,
			shots = 0,
			hits = 0,
			playSeconds = 0,
			sessions = 0,
			firstJoinAt = now,
			mythics = 0,
			secrets = 0,
			robuxSpent = 0,
		},
		settings = { lowEffects = false, music = true, sfx = true, skipCinematics = false, reducedMotion = false },
	}
end

-- Fill any missing fields from defaults (deep, tables only). Never overwrites existing values.
local function fillMissing(target: { [any]: any }, defaults: { [any]: any })
	for k, v in defaults do
		if target[k] == nil then
			target[k] = if type(v) == "table" then table.clone(v) else v
		elseif type(v) == "table" and type(target[k]) == "table" and next(v) ~= nil and #v == 0 then
			fillMissing(target[k], v)
		end
	end
end

-- Migration steps: MIGRATIONS[n] upgrades a version-n profile to version n+1.
local MIGRATIONS: { [number]: (any, number) -> () } = {
	-- [1] = function(data, now) ... data.version = 2 end,
}

-- Accepts nil (new player), an older version or the current version. Returns a valid Data.
-- Errors if the stored version is NEWER than this code (never downgrade-save; Data must not save it).
function PlayerData.migrate(stored: any, now: number): Data
	if type(stored) ~= "table" then
		return PlayerData.default(now)
	end
	local data = stored
	local v = tonumber(data.version) or 1
	if v > PlayerData.VERSION then
		error(string.format("PlayerData: stored version %d is newer than code version %d", v, PlayerData.VERSION))
	end
	while v < PlayerData.VERSION do
		local step = MIGRATIONS[v]
		assert(step, "PlayerData: missing migration from version " .. v)
		step(data, now)
		v += 1
		data.version = v
	end
	fillMissing(data, PlayerData.default(now))
	return data :: Data
end

-- What the client is allowed to see. Field names here are the StatePatch paths.
export type ClientState = {
	coins: number,
	rebirths: number,
	upgrades: { [string]: number },
	islands: { [string]: boolean },
	indexRewards: { [string]: boolean },
	pen: { OwnedCreature },
	index: { [string]: IndexEntry },
	pity: { sinceLegendary: number },
	daily: { streak: number, lastClaimDay: number },
	boosts: { luckUntil: number, doubleCoinsUntil: number, inviteUntil: number },
	offline: { pendingCoins: number, pendingSeconds: number },
	stats: { tames: number, mythics: number, secrets: number },
	settings: { lowEffects: boolean, music: boolean, sfx: boolean, skipCinematics: boolean, reducedMotion: boolean },
	-- derived by Economy, not saved:
	incomePerSecond: number,
	penCapacity: number,
	passes: { [string]: boolean }, -- ProductId -> owned (game passes only), filled by Commerce
}

function PlayerData.toClientState(d: Data, incomePerSecond: number, penCapacity: number, passes: { [string]: boolean }): ClientState
	return {
		coins = d.coins,
		rebirths = d.rebirths,
		upgrades = table.clone(d.upgrades),
		islands = table.clone(d.islands),
		indexRewards = table.clone(d.indexRewards),
		pen = table.clone(d.pen),
		index = table.clone(d.index),
		pity = table.clone(d.pity),
		daily = table.clone(d.daily),
		boosts = table.clone(d.boosts),
		offline = table.clone(d.offline),
		stats = { tames = d.stats.tames, mythics = d.stats.mythics, secrets = d.stats.secrets },
		settings = table.clone(d.settings),
		incomePerSecond = incomePerSecond,
		penCapacity = penCapacity,
		passes = table.clone(passes),
	}
end

return PlayerData
