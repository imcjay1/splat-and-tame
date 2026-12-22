--!strict
-- Config entry point (Roblox only). Lune tests require the individual files directly.
-- Ownership: written by the orchestrator on day 1; Economy and data owns tuning from then on.
-- Any new FILE or new FIELD here is a contract change: ask the orchestrator.

local RunService = game:GetService("RunService")

local EggsModule = require(script.Eggs)

local Config = {
	Rarities = require(script.Rarities),
	Finishes = require(script.Finishes),
	Creatures = require(script.Creatures),
	Islands = require(script.Islands),
	Upgrades = require(script.Upgrades),
	Eggs = EggsModule,
	Economy = require(script.Economy),
	Products = require(script.Products),
	Icons = require(script.Icons),
	Stages = require(script.Stages),
	Pets = require(script.Pets),
	Badges = require(script.Badges),
	Quests = require(script.Quests),
	-- pass 4 (docs/pass4_design.md)
	Combat = require(script.Combat),
	RarityTables = require(script.RarityTables),
	PetPower = require(script.PetPower),
	Progression = require(script.Progression),
	StatTree = require(script.StatTree),
	Retention = require(script.Retention),
	Unlocks = require(script.Unlocks),
	Onboarding = require(script.Onboarding),
	Rebalance = require(script.Rebalance),
	-- 14 Dec movement: walk speed, sprint, auto-run (src/Server/World/WalkSpeed, src/Client/Movement)
	Movement = require(script.Movement),
	-- pass 9 audio: every sound key, group, mix and moment table (src/Client/Audio)
	Sounds = require(script.Sounds),
	-- pass 9 hub: plot decoration tiers and the pen sign refresh (src/Server/World/PlotDecor)
	PlotDecor = require(script.PlotDecor),
	-- pass 9 session retention: playtime gifts, the daily spin, server events (src/Server/Retention/SessionService)
	Sessions = require(script.Sessions),
	-- pass 9 reward budget: what new reward sources may pay (Logic/EconBudget, docs/economy9.md)
	EconBudget = require(script.EconBudget),
	-- pass 9 retention boosts: friends together, group perk, favourite prompt, welcome-back boost, codes
	Boosts = require(script.Boosts),
	Codes = require(script.Codes),
	-- 14 Dec pass 9: achievements, titles and the hub leaderboards (src/Server/Social, Logic/Achievements)
	Achievements = require(script.Achievements),
	-- pass 9 performance budgets (docs/perf9.md): patch batching, creature update rate by distance
	Perf = require(script.Perf),
	-- pass 9 blasters: the six paint blaster tiers (Logic/BlasterTiers, src/Server/Creatures/BlasterTierService)
	Blasters = require(script.Blasters),
	-- pass 10 first session: arrival, sparkle first tame, starter nest, tomorrow preview (docs/first_session10.md)
	FirstSession = require(script.FirstSession),
	-- pass 10 empty servers: busier-server offer, life signs from other servers, global board tops (Logic/Alone)
	Alone = require(script.Alone),
	LuckTiers = require(script.LuckTiers), -- pass 11 luck tiers (W3)
	-- robux12 (docs/robux12.md): the Robux store and its exclusive animals
	Store = require(script.Store),
	StoreAnimals = require(script.StoreAnimals),
}

-- Lookups by id (built once)
local function byId(list: { any }): { [string]: any }
	local map = {}
	for _, item in list do
		map[item.id] = item
	end
	return map
end

Config.RarityById = byId(Config.Rarities)
Config.FinishById = byId(Config.Finishes)
Config.CreatureById = byId(Config.Creatures)
-- robux12: exclusive animals resolve by id (names, models, pet boosts) but never join Config.Creatures, the list every
-- spawn, pod, Index page and gate counts from.
for _, animal in Config.StoreAnimals do
	Config.CreatureById[animal.id] = animal
end
Config.IslandById = byId(Config.Islands)
Config.UpgradeById = byId(Config.Upgrades)
Config.EggById = byId(EggsModule.Eggs)
Config.StageEggById = byId(EggsModule.StageEggs)
Config.ProductById = byId(Config.Products)
Config.StageById = byId(Config.Stages)
Config.BadgeById = byId(Config.Badges)
Config.NodeById = byId(Config.StatTree.nodes)
Config.UnlockById = byId(Config.Unlocks)
Config.BlasterById = byId(Config.Blasters.tiers)
-- Config.Stages[order] is the stage with that order (Schema checks the list is sorted).
-- First stage of each island, e.g. IslandFirstStage.Candy = Candy_01's Stage.
Config.IslandFirstStage = {} :: { [string]: any }
for _, stage in Config.Stages do
	if stage.index == 1 then
		Config.IslandFirstStage[stage.island] = stage
	end
end

if RunService:IsServer() then
	local errors = require(script.Schema).validate(Config :: any)
	if #errors > 0 then
		local msg = "Config invalid:\n" .. table.concat(errors, "\n")
		if RunService:IsStudio() then
			error(msg)
		else
			warn(msg)
		end
	end
end

return table.freeze(Config)
