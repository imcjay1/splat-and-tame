--!strict
-- Runtime glue: builds the PetsModel/FuseModel Deps from the live Config, Shared/Logic/Design4 and the player's tree
-- ranks, and holds the panel's small session state (sort, filter, selection, substitute). Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deps = require(script.Parent.Parent.Deps)
local LockModel = require(script.Parent.Parent.LockModel)
local Locks = require(script.Parent.Parent.Locks)
local PenRest = require(script.Parent.Parent.PenRest)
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

-- look12: what each pet earns. One rule with the server (Logic/Income), scaled so the earning pets add up to the coins a
-- second on the HUD whatever boosts are on.
local incomeScales: { number } = {}
for _, s in Config.Stages do
	incomeScales[s.order] = s.incomeScale
end
local function incomeOf(entry: any): number
	return Deps.Income.ownedIncome(entry, Config.CreatureById, Config.FinishById, nil, incomeScales)
end
local function incomeScale(state: any): number
	local rate = tonumber(state.incomePerSecond) or 0
	if rate <= 0 then
		return 1
	end
	local rest = PenRest.get(state).set
	local sum = 0
	for _, o in state.pen or {} do
		if not rest[o.uid] then
			sum += incomeOf(o)
		end
	end
	return if sum > 0 then rate / sum else 1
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
		incomeOf = incomeOf,
		incomeScale = incomeScale(state),
		tree = treeFor(state),
	}
end

-- Locked, read straight from the server's Unlock_<featureId> attribute. Locks.isLocked only knows features that
-- something has bound or evaluated, and reads "open" before that (QA pass 4, B9: copies on the toast at 3 min).
-- No attribute yet counts as locked here: the Pets surfaces must not show a feature early.
function PetsDeps.locked(featureId: string): boolean
	local player = Players.LocalPlayer
	local value = if player then player:GetAttribute(LockModel.attributeName(featureId)) else nil
	if value == nil then
		return true
	end
	local locked = LockModel.parse(value)
	if locked == nil then
		return Locks.isLocked(featureId)
	end
	return locked
end

PetsDeps.D4 = D4
PetsDeps.Models = { Pets = PetsModel, Fuse = FuseModel }

-- Panel session state: survives re-renders and re-opens for this session.
local MultiSelect = require(script.Parent.MultiSelect)
local ScrollKeep = require(script.Parent.ScrollKeep)

PetsDeps.session = {
	sel = MultiSelect.new(), -- pass 10: the multi-select state (mode on/off and the picked uids)
	gridScroll = ScrollKeep.new(), -- the grid's scroll, kept across redraws (the panel rebuilds its body on every patch)
	detailScroll = ScrollKeep.new(), -- the phone detail column's scroll
	sort = "Power",
	filter = "All",
	selected = nil :: string?,
	fuseUid = nil :: string?,
	fuseStep = nil :: string?, -- the fuse ladder step the player tapped ("Star" | "Shiny" | "Gold")
	substitute = false,
	busy = false,
}

return PetsDeps
