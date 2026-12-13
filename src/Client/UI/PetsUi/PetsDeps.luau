--!strict
-- Runtime glue: builds the PetsModel/FuseModel Deps from the live Config, Shared/Logic/Design4 and the player's tree
-- ranks, and holds the panel's small session state (sort, filter, selection, substitute). Roblox runtime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deps = require(script.Parent.Parent.Deps)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)

local PetsDeps = {}

local Config = Deps.Config
local D4: any = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Design4"))

local stageByOrder: { [number]: any } = {}
for _, s in Config.Stages do
	stageByOrder[s.order] = s
end

local cachedRanksKey = ""
local cachedTree: { [string]: number } = {}

local function treeFor(state: any): { [string]: number }
	local ranks = (state.tree and state.tree.ranks) or {}
	local parts = {}
	for id, r in ranks do
		table.insert(parts, id .. "=" .. tostring(r))
	end
	table.sort(parts)
	local key = table.concat(parts, ",")
	if key ~= cachedRanksKey and Config.StatTree then
		cachedRanksKey = key
		local ok, stats = pcall(D4.treeStats, Config.StatTree, ranks)
		cachedTree = if ok then stats else {}
	end
	return cachedTree
end

function PetsDeps.get(state: any): PetsModel.Deps
	local rt = Config.RarityTables
	return {
		D4 = D4,
		power = Config.PetPower,
		variants = rt.variants,
		shinyFinishId = rt.shinyFinishId,
		goldFinishId = rt.goldFinishId,
		creatureById = Config.CreatureById,
		rarityById = Config.RarityById,
		stageByOrder = stageByOrder,
		xpBase = Config.Pets.xpBase,
		xpStep = Config.Pets.xpStep,
		tree = treeFor(state),
	}
end

PetsDeps.D4 = D4
PetsDeps.Models = { Pets = PetsModel, Fuse = FuseModel }

-- Panel session state: survives re-renders and re-opens for this session.
PetsDeps.session = {
	sort = "Power",
	filter = "All",
	selected = nil :: string?,
	fuseUid = nil :: string?,
	substitute = false,
	busy = false,
}

return PetsDeps
