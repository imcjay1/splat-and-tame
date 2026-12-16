--!strict
-- PlayerData version 2 (world spec 8.5): migration from v1 (and unversioned saves), round trips through
-- the DataStore's JSON, rebirth keeping stages, and the v2 client state.
local serde = require("@lune/serde")
local t = require("./lib/t")
local PlayerData = require("../src/Shared/Contracts/PlayerData")

local NOW = 1_800_000_000

-- A realistic pre-launch v1 save: three islands, a mixed pen, index, upgrades, a rebirth, receipts.
local function v1Save(): any
	return {
		version = 1,
		coins = 123456.5,
		lifetimeCoins = 999999,
		rebirths = 1,
		upgrades = { BlasterRange = 5, FireRate = 4, PaintStrength = 7, PenSpace = 3 },
		islands = { Home = true, Meadow = true, Candy = true, Crystal = true },
		indexRewards = { Meadow = true },
		pen = {
			{ uid = "c_a_1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 100, islandId = "Meadow" },
			{ uid = "c_a_2", creatureId = "Taffycat", rarity = "Epic", finish = "Prism", tamedAt = 200, islandId = "Candy" },
			{ uid = "c_a_3", creatureId = "Glacier", rarity = "Epic", finish = "WetPaint", tamedAt = 300, islandId = "Crystal" },
			{ uid = "c_a_4", creatureId = "HaloRam", rarity = "Mythic", finish = "None", tamedAt = 400, islandId = "Home" },
		},
		index = {
			PuffBun = { count = 12, firstAt = 100, finishes = { None = true } },
			Taffycat = { count = 1, firstAt = 200, finishes = { Prism = true } },
		},
		pity = { sinceLegendary = 42 },
		daily = { streak = 3, lastClaimDay = 20000 },
		boosts = { luckUntil = 0, doubleCoinsUntil = 0, inviteUntil = 0 },
		eggShop = { restockId = 5, bought = { ["1"] = 2 } },
		offline = { pendingCoins = 10, pendingSeconds = 60 },
		lastOnlineAt = 1_700_000_000,
		receipts = { p1 = 1 },
		funnelStep = 9,
		firstOfferAt = 0,
		stats = { tames = 80, shots = 500, hits = 300, playSeconds = 4000, sessions = 6, firstJoinAt = 50, mythics = 1,
			secrets = 0, robuxSpent = 0 },
		settings = { lowEffects = true, music = false, sfx = true, skipCinematics = false, reducedMotion = false },
	}
end

local function deepEq(a: any, b: any, path: string)
	if type(a) ~= "table" or type(b) ~= "table" then
		t.eq(a, b, path)
		return
	end
	for k, v in a do
		deepEq(v, b[k], path .. "." .. tostring(k))
	end
	for k in b do
		t.ok(a[k] ~= nil, path .. "." .. tostring(k) .. " appeared")
	end
end

t.test("version 2 fields and the new defaults (the version itself is 3 since pass 4)", function()
	t.ok(PlayerData.VERSION >= 3) -- v4 (14 Dec) adds the movement settings
	local d = PlayerData.default(NOW)
	t.eq(d.version, PlayerData.VERSION)
	t.ok(d.stages.Meadow_01 == true)
	t.eq(d.highestStage, 1); t.eq(d.lastStage, "Meadow_01")
	t.ok(next(d.stageVisited) == nil and next(d.chests) == nil)
	t.eq(d.pets.slots, 0); t.eq(#d.pets.equipped, 0)
	t.eq(PlayerData.DATASTORE_NAME, "PlayerData_v1", "same store: profiles migrate in place")
end)

t.test("v1 -> v2 keeps coins, creatures, pens and everything else", function()
	local before = v1Save()
	local m = PlayerData.migrate(v1Save(), NOW) :: any
	t.eq(m.version, PlayerData.VERSION)
	t.eq(m.coins, before.coins); t.eq(m.lifetimeCoins, before.lifetimeCoins); t.eq(m.rebirths, 1)
	-- pet reach (17 Dec): the two new stands start at level 1 on an old save
	t.eq(m.upgrades.PetRange, 1); t.eq(m.upgrades.PetPower, 1)
	m.upgrades.PetRange = nil; m.upgrades.PetPower = nil
	deepEq(m.upgrades, before.upgrades, "upgrades")
	deepEq(m.islands, before.islands, "islands")
	deepEq(m.index, before.index, "index")
	for k, v in before.stats do -- pass 9 adds bestCombo beside them (additive, no version bump)
		t.eq(m.stats[k], v, "stats." .. k)
	end
	t.eq(m.stats.bestCombo, 0, "an old save gains bestCombo")
	deepEq(m.receipts, before.receipts, "receipts")
	for k, v in before.settings do -- v4 adds alwaysSprint and autoRun beside them
		t.eq(m.settings[k], v, "settings." .. k)
	end
	t.eq(#m.pen, #before.pen, "pen size")
	for i, owned in before.pen do
		for k, v in owned do
			t.eq(m.pen[i][k], v, "pen[" .. i .. "]." .. k)
		end
		t.eq(m.pen[i].petXp, 0)
	end
end)

t.test("v1 -> v2 maps islands to their first stage and pen to stage orders", function()
	local m = PlayerData.migrate(v1Save(), NOW) :: any
	t.ok(m.stages.Meadow_01 and m.stages.Candy_01 and m.stages.Crystal_01)
	t.eq(m.stages.Storm_01, nil)
	t.eq(m.stages.Meadow_02, nil, "nothing beyond island gates is granted")
	t.eq(m.highestStage, 41, "Crystal_01")
	t.eq(m.lastStage, "Meadow_01")
	t.eq(m.pen[1].stageOrder, 1); t.eq(m.pen[2].stageOrder, 21); t.eq(m.pen[3].stageOrder, 41)
	t.eq(m.pen[4].stageOrder, 1, "Home (Mythic from anywhere) counts as stage 1")
	t.ok(next(m.stageVisited) == nil and next(m.chests) == nil)
	t.eq(m.pets.slots, 0); t.eq(#m.pets.equipped, 0)
end)

t.test("an unversioned save is treated as v1 (there was never a v0)", function()
	local s = v1Save()
	s.version = nil
	local m = PlayerData.migrate(s, NOW) :: any
	t.eq(m.version, PlayerData.VERSION); t.eq(m.coins, 123456.5); t.eq(#m.pen, 4); t.ok(m.stages.Candy_01)
	local bare = PlayerData.migrate({ coins = 7 }, NOW) :: any
	t.eq(bare.version, PlayerData.VERSION); t.eq(bare.coins, 7); t.ok(bare.stages.Meadow_01); t.eq(bare.highestStage, 1)
end)

t.test("JSON round trip: migrate, save, load, migrate again changes nothing", function()
	local m = PlayerData.migrate(v1Save(), NOW)
	local json = serde.encode("json", m)
	local loaded = PlayerData.migrate(serde.decode("json", json), NOW + 60)
	deepEq(loaded, serde.decode("json", json), "data")
	-- and a fresh profile survives too
	local fresh = PlayerData.default(NOW)
	local again = PlayerData.migrate(serde.decode("json", serde.encode("json", fresh)), NOW)
	deepEq(again, fresh, "fresh")
end)

t.test("v2 progress survives a reload untouched", function()
	local d = PlayerData.default(NOW) :: any
	d.stages.Meadow_02 = true; d.stages.Meadow_03 = true
	d.stageVisited.Meadow_02 = true; d.chests.Meadow_02 = true
	d.highestStage = 3; d.lastStage = "Meadow_03"
	table.insert(d.pen, { uid = "u1", creatureId = "Mudlet", rarity = "Uncommon", finish = "None", tamedAt = 1, islandId = "Meadow",
		stageOrder = 2, petXp = 57 })
	d.pets = { equipped = { "u1" }, slots = 1 }
	local back = PlayerData.migrate(serde.decode("json", serde.encode("json", d)), NOW) :: any
	t.ok(back.stages.Meadow_03 and back.stageVisited.Meadow_02 and back.chests.Meadow_02)
	t.eq(back.highestStage, 3); t.eq(back.lastStage, "Meadow_03")
	t.eq(back.pen[1].stageOrder, 2); t.eq(back.pen[1].petXp, 57)
	t.eq(back.pets.equipped[1], "u1"); t.eq(back.pets.slots, 1)
end)

t.test("load repairs: Meadow_01 always open, equipped pets must be in the pen once", function()
	local d = PlayerData.default(NOW) :: any
	d.stages = {}
	table.insert(d.pen, { uid = "u1", creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 1, islandId = "Meadow" })
	d.pets = { equipped = { "u1", "gone", "u1" }, slots = 2 }
	local m = PlayerData.migrate(d, NOW) :: any
	t.ok(m.stages.Meadow_01)
	t.eq(#m.pets.equipped, 1); t.eq(m.pets.equipped[1], "u1")
	t.eq(m.pen[1].stageOrder, 1, "missing stageOrder filled"); t.eq(m.pen[1].petXp, 0)
	t.ok(not pcall(PlayerData.migrate, { version = PlayerData.VERSION + 1 }, NOW), "newer version still errors")
end)

t.test("rebirth resets coins and upgrades only; stages, pets and pen stay", function()
	local d = PlayerData.migrate(v1Save(), NOW) :: any
	d.stages.Candy_05 = true; d.stageVisited.Candy_05 = true; d.chests.Candy_05 = true
	d.highestStage = 41; d.lastStage = "Candy_05"
	d.pets = { equipped = { "c_a_2" }, slots = 3 }
	d.pen[2].petXp = 300
	local paths = PlayerData.resetForRebirth(d, 0)
	t.eq(table.concat(paths, ","), "coins,upgrades")
	t.eq(d.coins, 0)
	for _, lvl in d.upgrades do
		t.eq(lvl, 1)
	end
	t.ok(d.islands.Crystal and d.stages.Crystal_01 and d.stages.Candy_05, "islands and stages kept")
	t.ok(d.stageVisited.Candy_05 and d.chests.Candy_05)
	t.eq(d.highestStage, 41); t.eq(d.lastStage, "Candy_05")
	t.eq(d.pets.slots, 3); t.eq(d.pets.equipped[1], "c_a_2"); t.eq(d.pen[2].petXp, 300)
	t.eq(#d.pen, 4); t.eq(d.index.PuffBun.count, 12); t.eq(d.rebirths, 1, "the caller increments rebirths")
end)

t.test("client state v2: new fields are copies, receipts stay hidden", function()
	local d = PlayerData.migrate(v1Save(), NOW) :: any
	d.pets = { equipped = { "c_a_1" }, slots = 1 }
	d.stageVisited.Meadow_01 = true
	local cs = PlayerData.toClientState(d, 5, 14, { PetSlots = true }, { Coins = 0.15 }) :: any
	t.ok(cs.stages.Candy_01); t.ok(cs.stageVisited.Meadow_01); t.eq(cs.highestStage, 41); t.eq(cs.lastStage, "Meadow_01")
	t.eq(cs.pets.equipped[1], "c_a_1"); t.eq(cs.pets.slots, 1); t.eq(cs.petBuffs.Coins, 0.15)
	t.ok(cs.chests ~= nil)
	cs.stages.Storm_01 = true
	table.insert(cs.pets.equipped, "x")
	t.eq(d.stages.Storm_01, nil, "client copy is not the save")
	t.eq(#d.pets.equipped, 1)
	t.eq(cs.receipts, nil); t.eq(cs.lifetimeCoins, nil)
	t.eq(cs.passes.PetSlots, true)
end)

t.test("v2: alphasTamed defaults empty, survives load and drops junk", function()
	local fresh = PlayerData.migrate(nil, NOW) :: any
	t.eq(next(fresh.alphasTamed), nil)
	local fromV1 = PlayerData.migrate(v1Save(), NOW) :: any
	t.eq(type(fromV1.alphasTamed), "table")
	local d = PlayerData.migrate(nil, NOW) :: any
	d.alphasTamed = { Meadow_10 = true, Meadow_20 = false, Candy_10 = "yes" }
	local loaded = PlayerData.migrate(serde.decode("json", serde.encode("json", d)), NOW) :: any
	local numeric = PlayerData.migrate(nil, NOW) :: any
	numeric.alphasTamed = { [5] = true }
	t.eq(next(PlayerData.migrate(numeric, NOW).alphasTamed), nil, "non-string keys dropped")
	t.eq(loaded.alphasTamed.Meadow_10, true)
	t.eq(loaded.alphasTamed.Meadow_20, nil); t.eq(loaded.alphasTamed.Candy_10, nil)
	local bad = PlayerData.migrate(nil, NOW) :: any
	bad.alphasTamed = "corrupt"
	t.eq(type(PlayerData.migrate(bad, NOW).alphasTamed), "table")
end)

return t.finish()
