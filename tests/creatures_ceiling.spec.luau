--!strict
-- Pass 4c: "no super rares early". On Meadow_01 to Meadow_10 no Legendary, Mythic or Secret can SPAWN (stage
-- spawns, legacy island spawns, lure, pity, stage flock, Golden Flock) or be GRANTED (Economy's tame roll with
-- the stage order Creatures passes), whatever the source, luck or rng.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Rolls = require("../src/Shared/Logic/Rolls")
local SpawnLogic = require("../src/Server/Creatures/SpawnLogic")
local StageRolls = require("../src/Server/Creatures/StageRolls")
local TameLogic = require("../src/Server/Creatures/TameLogic")

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local Tables, Rarities, Stages = Config.RarityTables, Config.Rarities, Config.Stages
local FLOCK = Config.Economy.flock
local BANNED = { Legendary = true, Mythic = true, Secret = true }

local rank: { [string]: number } = {}
for _, r in Rarities do
	rank[r.id] = r.rank
end
local ready: { [string]: boolean } = {}
for _, c in Config.Creatures do
	ready[c.id] = true
end

local function early(): { any }
	local out = {}
	for _, st in Stages do
		if st.island == "Meadow" and st.index <= 10 then
			table.insert(out, st)
		end
	end
	return out
end

local function allowedAt(st: any): (string) -> boolean
	return function(r: string): boolean
		return Rolls.allowedAt(Rarities, Tables, st.island, st.index, r)
	end
end

local function seeded(n: number): () -> number
	local seed = n
	return function()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
end

t.test("ceiling: Meadow_01..10 bands never allow Legendary, Mythic or Secret", function()
	t.eq(#early(), 10)
	for _, st in early() do
		for r in BANNED do
			t.eq(Rolls.allowedAt(Rarities, Tables, st.island, st.index, r), false, st.id .. " " .. r)
		end
	end
end)

t.test("spawn paths: stage spawns, stage flock, lure, pity, Golden Flock and legacy island spawns stay under it", function()
	local everything = { Common = 1, Uncommon = 1, Rare = 1, Epic = 1, Legendary = 1, Mythic = 1, Secret = 1 }
	for _, st in early() do
		-- ordinary stage spawns (the stage's own band weights)
		for _, r in StageRolls.rarities(StageRolls.build(st, Config.CreatureById, ready, rank, nil)) do
			t.ok(not BANNED[r], st.id .. " stage spawn " .. r)
		end
		-- stage flock: FLOCK weights capped by the stage band (CreatureService.spawnStageFlock)
		for _, r in StageRolls.rarities(StageRolls.build(st, Config.CreatureById, ready, rank, SpawnLogic.capWeights(FLOCK.rarityWeights, allowedAt(st)))) do
			t.ok(not BANNED[r], st.id .. " stage flock " .. r)
		end
		-- lure (FLOCK weights), pity ({ Legendary = 1 }) and the hub Golden Flock (FLOCK weights, capped by the
		-- lowest band present): spawnReservedNear and spawnFlock cap with the player's band
		for name, w in { lure = FLOCK.rarityWeights, pity = { Legendary = 1 }, mythic = { Mythic = 1 }, all = everything } do
			local capped = SpawnLogic.capWeights(w, allowedAt(st))
			for _ = 1, 200 do
				local r = SpawnLogic.weightedPick(capped, math.random)
				t.ok(r == nil or not BANNED[r], st.id .. " " .. name .. " " .. tostring(r))
			end
		end
	end
	-- legacy island mode caps Meadow at its first band
	local first = early()[1]
	t.eq(first.index, 1)
	for r in BANNED do
		t.eq(Rolls.allowedAt(Rarities, Tables, first.island, first.index, r), false)
	end
end)

t.test("pity: Economy never makes a Legendary due on Meadow_01..10", function()
	for _, st in early() do
		local s = Env.newSession()
		Env.openStages(s, st.order)
		E.setCurrentStage(s, st.id)
		s.data.pity.sinceLegendary = 1e6
		t.eq(E.pityDue(s), nil, st.id)
	end
end)

t.test("grant: no Legendary, Mythic or Secret granted on Meadow_01..10 from any source, luck or creature", function()
	local sources = { "Tag", "Lure", "Pity", "Flock", "FirstTame", "Alpha" }
	local inputs = { { "Bloomtrunk", "Legendary" }, { "HaloRam", "Mythic" }, { "PuffBun", "Common" }, { "Emberbrush", "Rare" } }
	local n = 0
	for _, st in early() do
		local s = Env.newSession()
		s.data.level = Config.Progression.levelCap
		Env.openStages(s, st.order)
		for _, src in sources do
			for _, inp in inputs do
				for i = 1, 12 do
					n += 1
					-- a hub flock member drawn for a veteran (stage 60) is granted at the tamer's own stage
					local order = SpawnLogic.tameStageOrder(if src == "Flock" then 60 else st.order, st.order)
					local r = E.grantTame(s, Env.ctxAt(NOW + n, n), {
						creatureId = inp[1], rarity = inp[2], finish = "None", islandId = "Meadow", stageOrder = order,
						source = src, oddsOneIn = 2, luck = 1e6, rollBand = true,
					})
					t.ok(not BANNED[r.rarity], string.format("%s %s %s -> %s", st.id, src, inp[1], r.rarity))
				end
			end
		end
		t.eq(s.data.stats.mythics, 0)
		t.eq(s.data.stats.secrets, 0)
	end
end)

t.test("Creatures' own tame roll no longer upgrades (Economy rolls, so the odds are never doubled)", function()
	local deps = {
		rarities = Rarities, creatures = Config.Creatures, finishes = Config.Finishes,
		rollTameUpgrade = function() return "Mythic" end,
		pickRareSpecies = Rolls.pickRareSpecies, rollFinish = Rolls.rollFinish, oddsOneIn = Rolls.oddsOneIn,
	}
	local plan = TameLogic.resolve(deps :: any, { speciesId = "PuffBun", speciesRarity = "Common", available = { "Common" }, luck = 1e6,
		finishLuckMultiplier = 1, rng = seeded(1), noUpgrade = true })
	t.eq(plan.rarity, "Common")
	t.eq(plan.upgraded, false)
end)

t.test("tame stage order: never above the tamer's highest stage", function()
	t.eq(SpawnLogic.tameStageOrder(60, 3), 3)
	t.eq(SpawnLogic.tameStageOrder(2, 9), 2)
	t.eq(SpawnLogic.tameStageOrder(nil, 4), 4)
	t.eq(SpawnLogic.tameStageOrder(5, 0), 1)
end)

return t.finish()
