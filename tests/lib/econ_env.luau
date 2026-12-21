--!strict
-- Shared test environment for Economy: the real Config tables with their lookups, the real Logic modules
-- and an Engine built from them (what DataService builds at runtime, minus Roblox).
local Engine = require("../../src/Server/Data/Engine")
local PlayerData = require("../../src/Shared/Contracts/PlayerData")
local Prng = require("../../src/Shared/Logic/Prng")

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do
		m[v.id] = v
	end
	return m
end

local EggsCfg = require("../../src/Shared/Config/Eggs") :: any
local Config: any = {
	Rarities = require("../../src/Shared/Config/Rarities"),
	Finishes = require("../../src/Shared/Config/Finishes"),
	Creatures = require("../../src/Shared/Config/Creatures"),
	Islands = require("../../src/Shared/Config/Islands"),
	Upgrades = require("../../src/Shared/Config/Upgrades"),
	Eggs = EggsCfg,
	Economy = require("../../src/Shared/Config/Economy"),
	Products = require("../../src/Shared/Config/Products"),
	Stages = require("../../src/Shared/Config/Stages"),
	Pets = require("../../src/Shared/Config/Pets"),
	Badges = require("../../src/Shared/Config/Badges"),
	Quests = require("../../src/Shared/Config/Quests"),
	-- pass 4
	Combat = require("../../src/Shared/Config/Combat"),
	RarityTables = require("../../src/Shared/Config/RarityTables"),
	PetPower = require("../../src/Shared/Config/PetPower"),
	Progression = require("../../src/Shared/Config/Progression"),
	StatTree = require("../../src/Shared/Config/StatTree"),
	Retention = require("../../src/Shared/Config/Retention"),
	Unlocks = require("../../src/Shared/Config/Unlocks"),
	EconBudget = require("../../src/Shared/Config/EconBudget"),
	FirstSession = require("../../src/Shared/Config/FirstSession"), -- pass 10 (the first tame variant)
}
Config.RarityById = byId(Config.Rarities)
Config.FinishById = byId(Config.Finishes)
Config.CreatureById = byId(Config.Creatures)
Config.IslandById = byId(Config.Islands)
Config.UpgradeById = byId(Config.Upgrades)
Config.EggById = byId(EggsCfg.Eggs)
Config.StageEggById = byId(EggsCfg.StageEggs)
Config.ProductById = byId(Config.Products)
Config.StageById = byId(Config.Stages)
Config.BadgeById = byId(Config.Badges)

local Logic: any = {
	Rolls = require("../../src/Shared/Logic/Rolls"),
	Luck = require("../../src/Shared/Logic/Luck"),
	Costs = require("../../src/Shared/Logic/Costs"),
	Income = require("../../src/Shared/Logic/Income"),
	Pen = require("../../src/Shared/Logic/Pen"),
	Daily = require("../../src/Shared/Logic/Daily"),
	IndexSets = require("../../src/Shared/Logic/IndexSets"),
	EggShop = require("../../src/Shared/Logic/EggShop"),
	EggValue = require("../../src/Shared/Logic/EggValue"),
	EconBudget = require("../../src/Shared/Logic/EconBudget"),
	PodOdds = require("../../src/Shared/Logic/PodOdds"),
	Prng = Prng,
	Gates = require("../../src/Shared/Logic/Gates"),
	PetMath = require("../../src/Shared/Logic/PetMath"),
	Progress = require("../../src/Shared/Logic/Progress"),
	Quests = require("../../src/Shared/Logic/Quests"),
	Design4 = require("../../src/Shared/Logic/Design4"),
	StageStamps = require("../../src/Shared/Logic/StageStamps"),
}

local Env = {}
Env.Config = Config
Env.Logic = Logic
Env.Engine = Engine
Env.E = Engine.create({ Config = Config, Logic = Logic, PlayerData = PlayerData, QuestFlow = require("../../src/Server/Data/QuestFlow"),
	Pass4 = require("../../src/Server/Data/Pass4") })
Env.NOW = 1_800_000_000

local counter = 0
function Env.newSession(now: number?, userId: number?): any
	return Engine.newSession(PlayerData.default(now or Env.NOW) :: any, userId or 1001)
end
function Env.ctxAt(now: number, seed: number?): any
	local rng = Prng.new(seed or 1)
	return { now = now, rng = rng, paintStorm = false, nextUid = function() counter += 1; return "c_t_" .. counter end }
end
-- Tames `id` (Common..Secret) into the pen; extra overrides input fields (stageOrder, source...).
function Env.tame(s: any, ctx: any, id: string, finish: string?, extra: { [string]: any }?): any
	local c = Config.CreatureById[id]
	local input: { [string]: any } = { creatureId = id, rarity = c.rarity, finish = finish or "None", islandId = c.island or "Meadow",
		source = "Tag", oddsOneIn = 2, luck = 1 }
	for k, v in extra or {} do
		input[k] = v
	end
	return Env.E.grantTame(s, ctx, input)
end
-- Opens every stage up to `order` the way a player would not: straight into the save.
function Env.openStages(s: any, order: number)
	for _, st in Config.Stages do
		if st.order <= order then
			s.data.stages[st.id] = true
		end
	end
	s.data.highestStage = math.max(s.data.highestStage, order)
end
-- Pass 11: the first tames may overflow the pen (FirstSession.penOverflow). Tests of the hard capacity rules wrap in this.
function Env.hardPen(fn: () -> ()): () -> ()
	return function()
		local fs = (Config :: any).FirstSession
		local saved = fs.penOverflow
		fs.penOverflow = nil
		local ok, e = pcall(fn)
		fs.penOverflow = saved
		if not ok then
			error(e, 0)
		end
	end
end

return Env
