--!strict
-- Pass 4 save migration (PlayerData v2 -> v3): old saves keep everything and gain the new fields.
local t = require("./lib/t")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Rebalance = require("../src/Shared/Config/Rebalance") :: any
local Pets = require("../src/Shared/Config/Pets") :: any
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local PetMath = require("../src/Shared/Logic/PetMath")

local NOW = 1765650000

-- A realistic v2 save: mid Candy, pets with XP, an index with duplicates, quests, a streak.
local function v2Save(): any
	return {
		version = 2,
		coins = 987654321.5,
		lifetimeCoins = 5e9,
		rebirths = 0,
		upgrades = { BlasterRange = 6, FireRate = 9, PaintStrength = 22, PenSpace = 7 },
		islands = { Home = true, Meadow = true, Candy = true },
		indexRewards = { Meadow = true },
		stages = { Meadow_01 = true, Meadow_20 = true, Candy_01 = true, Candy_08 = true },
		stageVisited = { Meadow_03 = true, Meadow_08 = true },
		chests = { Meadow_04 = true },
		alphasTamed = { Meadow_10 = true },
		highestStage = 28,
		lastStage = "Candy_08",
		pets = { equipped = { "c_a_2", "c_a_3" }, slots = 4 },
		rebirthPerks = {},
		indexMilestone = 3,
		quests = { day = 20000, claimedToday = 2, totalClaimed = 14, counter = 20, active = {}, drawn = {} },
		firsts = { FirstChest = true },
		pen = {
			{ uid = "c_a_1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 1, islandId = "Meadow", stageOrder = 1, petXp = 1344 },
			{ uid = "c_a_2", creatureId = "Taffycat", rarity = "Epic", finish = "WetPaint", tamedAt = 2, islandId = "Candy", stageOrder = 24, petXp = 100 },
			{ uid = "c_a_3", creatureId = "Sugarsphinx", rarity = "Legendary", finish = "Prism", tamedAt = 3, islandId = "Candy", stageOrder = 27, petXp = 0 },
		},
		index = {
			PuffBun = { count = 412, firstAt = 1, finishes = { None = true, WetPaint = true } },
			Taffycat = { count = 3, firstAt = 2, finishes = { WetPaint = true } },
			Sugarsphinx = { count = 1, firstAt = 3, finishes = { Prism = true } },
		},
		pity = { sinceLegendary = 41 },
		daily = { streak = 5, lastClaimDay = 20000 },
		boosts = { luckUntil = 0, doubleCoinsUntil = 0, inviteUntil = 0 },
		eggShop = { restockId = 1, bought = {} },
		offline = { pendingCoins = 1200, pendingSeconds = 600 },
		lastOnlineAt = NOW - 5000,
		receipts = { abc = NOW - 9 },
		funnelStep = 12,
		firstOfferAt = 0,
		stats = { tames = 640, shots = 9000, hits = 7000, playSeconds = 20000, sessions = 9, firstJoinAt = 1, mythics = 0, secrets = 0, robuxSpent = 249 },
		settings = { lowEffects = true, music = false, sfx = true, skipCinematics = false, reducedMotion = false },
	}
end

t.test("v2 -> v3: nothing the player owns changes", function()
	local m = PlayerData.migrate(v2Save(), NOW) :: any
	t.eq(m.version, PlayerData.VERSION)
	t.eq(m.coins, 987654321.5); t.eq(m.lifetimeCoins, 5e9); t.eq(m.highestStage, 28); t.eq(m.lastStage, "Candy_08")
	t.eq(m.upgrades.PaintStrength, 22); t.eq(m.pets.slots, 4); t.eq(#m.pets.equipped, 2)
	t.eq(#m.pen, 3); t.eq(m.pen[2].finish, "WetPaint", "Shiny keeps its saved finish id"); t.eq(m.pen[3].finish, "Prism", "Gold keeps its saved finish id")
	t.eq(m.pen[1].petXp, 1344, "banked pet XP is kept"); t.eq(m.index.PuffBun.count, 412)
	t.eq(m.daily.streak, 5); t.eq(m.offline.pendingCoins, 1200); t.eq(m.lastOnlineAt, NOW - 5000)
	t.eq(m.stats.tames, 640); t.eq(m.stats.robuxSpent, 249); t.eq(m.settings.lowEffects, true); t.eq(m.quests.totalClaimed, 14)
	t.ok(m.stages.Candy_08 and m.indexRewards.Meadow and m.alphasTamed.Meadow_10 and m.receipts.abc)
end)

t.test("v2 -> v3: pets keep the level their XP earned, capped by rarity; stars start at 0", function()
	local m = PlayerData.migrate(v2Save(), NOW) :: any
	t.eq(PetMath.levelOf(1344, Pets), 25, "the old level of the Common")
	t.eq(m.pen[1].petLevel, PetPower.levelCap.Common, "a Common is capped at its new cap (XP stays banked)")
	t.eq(m.pen[2].petLevel, PetMath.levelOf(100, Pets), "under the cap the level is the old one")
	t.eq(m.pen[3].petLevel, 1)
	for _, owned in m.pen do
		t.eq(owned.star, 0)
	end
end)

t.test("v2 -> v3: old duplicates become copies", function()
	local m = PlayerData.migrate(v2Save(), NOW) :: any
	t.eq(m.copies.PuffBun, 411); t.eq(m.copies.Taffycat, 2); t.eq(m.copies.Sugarsphinx, nil)
end)

t.test("v2 -> v3: the seeded level clears every level gate the save is already past", function()
	local m = PlayerData.migrate(v2Save(), NOW) :: any
	t.eq(m.level, PlayerData.seedLevel(28)); t.eq(m.xp, 0)
	t.ok(m.level <= Progression.levelCap)
	for _, g in Rebalance.gates do
		if g.playerLevel ~= nil then
			-- a save whose highest stage is this gate's stage (or any later one) must hold the level it asks for
			for highest = g.order, 80 do
				if PlayerData.seedLevel(highest) < g.playerLevel then
					error(string.format("%s needs level %d but a save at stage %d is seeded %d", g.stageId, g.playerLevel, highest, PlayerData.seedLevel(highest)))
				end
			end
		end
	end
end)

t.test("v2 -> v3: no onboarding and no unlock popups for a player who is past them; new systems start empty", function()
	local m = PlayerData.migrate(v2Save(), NOW) :: any
	t.eq(m.onboarding.done, true)
	t.eq(m.unlockBaseline.stage, 28); t.eq(m.unlockBaseline.level, m.level); t.eq(m.unlockBaseline.tames, 640)
	t.eq(next(m.tree.ranks), nil); t.eq(m.tree.respecs, 0); t.eq(m.bonusPoints, 0)
	t.eq(next(m.milestones), nil); t.eq(m.rush.def, ""); t.eq(m.weekly.week, 0)
	t.eq(m.daily.best, 5, "best streak starts at the current one"); t.eq(m.daily.graceDay, 0)
	t.eq(m.pods.shiny, 0)
	local early = v2Save(); early.highestStage = 1; early.stats.tames = 0
	t.eq((PlayerData.migrate(early, NOW) :: any).onboarding.done, false, "a save still on Meadow_01 gets the flow")
end)

t.test("v1 and unversioned saves reach v3 through both steps", function()
	local m = PlayerData.migrate({ version = 1, coins = 50, islands = { Home = true, Meadow = true, Candy = true },
		pen = { { uid = "c_1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 1, islandId = "Meadow" } },
		index = { PuffBun = { count = 7, firstAt = 1, finishes = {} } } }, NOW) :: any
	t.eq(m.version, PlayerData.VERSION); t.eq(m.coins, 50); t.ok(m.stages.Candy_01); t.eq(m.highestStage, 21)
	t.eq(m.pen[1].petLevel, 1); t.eq(m.pen[1].star, 0); t.eq(m.copies.PuffBun, 6); t.eq(m.level, PlayerData.seedLevel(21))
	local bare = PlayerData.migrate({ coins = 7 }, NOW) :: any
	t.eq(bare.version, PlayerData.VERSION); t.eq(bare.coins, 7); t.eq(bare.level, 1); t.eq(bare.onboarding.done, false)
end)

t.test("new player defaults and a v3 round trip", function()
	local d = PlayerData.default(NOW) :: any
	t.eq(d.version, PlayerData.VERSION); t.eq(d.level, 1); t.eq(d.xp, 0); t.eq(d.onboarding.step, 1); t.eq(d.onboarding.done, false)
	t.eq(d.unlockBaseline.stage, 0)
	local once = PlayerData.migrate(v2Save(), NOW) :: any
	once.tree.ranks.HeavyPaint = 3; once.copies.Taffycat = 9; once.pen[2].petLevel = 12; once.pen[2].star = 2; once.xp = 55.5; once.milestones["tames:100"] = true
	local twice = PlayerData.migrate(once, NOW + 60) :: any
	t.eq(twice.tree.ranks.HeavyPaint, 3); t.eq(twice.copies.Taffycat, 9); t.eq(twice.pen[2].petLevel, 12); t.eq(twice.pen[2].star, 2)
	t.eq(twice.xp, 55.5); t.eq(twice.milestones["tames:100"], true); t.eq(twice.level, once.level)
end)

t.test("corrupt pass 4 fields are repaired, never fatal", function()
	local s = PlayerData.migrate(v2Save(), NOW) :: any
	s.level = 0 / 0; s.xp = -5; s.tree = "x"; s.copies = { PuffBun = -3, Taffycat = 1e12, [5] = 2 }; s.milestones = { a = "yes", b = true }
	s.pen[1].petLevel = 900; s.pen[1].star = 99; s.pen[2].petLevel = nil; s.rush = nil; s.weekly = 4; s.onboarding = { step = "2" }; s.pods = { shiny = -1 }
	s.unlockSeen = { Fusion = true, Bad = 1 }; s.bonusPoints = 2.9
	local m = PlayerData.migrate(s, NOW) :: any
	t.eq(m.level, 1); t.eq(m.xp, 0); t.eq(next(m.tree.ranks), nil)
	t.eq(m.copies.PuffBun, nil); t.eq(m.copies.Taffycat, PlayerData.COPIES_CAP); t.eq(m.milestones.a, nil); t.eq(m.milestones.b, true)
	t.eq(m.pen[1].star, 0, "a star count out of range is dropped"); t.eq(m.pen[1].petLevel, PetPower.levelCap.Common); t.eq(m.pen[2].petLevel, 1)
	t.eq(m.rush.def, ""); t.eq(m.weekly.week, 0); t.eq(m.onboarding.step, 1); t.eq(m.pods.shiny, 0)
	t.eq(m.unlockSeen.Fusion, true); t.eq(m.unlockSeen.Bad, nil); t.eq(m.bonusPoints, 2)
end)

t.test("the client sees the pass 4 state; rebirth keeps it", function()
	local m = PlayerData.migrate(v2Save(), NOW)
	m.tree.ranks.CoinSense = 2
	local cs = PlayerData.toClientState(m, 10, 8, {}) :: any
	t.eq(cs.level, m.level); t.eq(cs.tree.ranks.CoinSense, 2); t.eq(cs.copies.PuffBun, 411); t.eq(cs.onboarding.done, true)
	t.eq(cs.pen[2].petLevel, m.pen[2].petLevel); t.eq(cs.lastOnlineAt, NOW - 5000)
	cs.tree.ranks.CoinSense = 5
	t.eq(m.tree.ranks.CoinSense, 2, "the client copy is a copy")
	local level = m.level
	PlayerData.resetForRebirth(m, 0)
	t.eq(m.level, level); t.eq(m.tree.ranks.CoinSense, 2); t.eq(m.copies.PuffBun, 411); t.eq(m.pen[2].star, 0); t.eq(m.coins, 0)
end)

return t.finish()
