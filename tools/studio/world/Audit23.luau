--!strict
-- Looks over the whole place for the kinds of fault players found on 23 Dec, and says where each one is. Edit mode, changes
-- nothing. Run it after any map edit, new animal or new kit piece:
--   print(require(game.ServerStorage.WorldTools.Audit23).run())
-- Each check is one sentence a player would say:
--   size    "why is the sheep so big?"            a model that only looks right because Placement.fit shrinks it
--   turn    "the windmill is broken"              a turning piece whose parts are far from what it turns about
--   chest   "I can't open the chest"              a chest-shaped model that Server/World/Chests will not find
--   float   "that thing is hanging in the air"    a set piece with nothing under it

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local Audit = {}

local function find(root: Instance, name: string): any
	local m = root:FindFirstChild(name, true)
	assert(m and m:IsA("ModuleScript"), "Audit23: no module " .. name)
	return require(m:Clone()) :: any
end

function Audit.run(): string
	local out: { string } = {}
	local counts: { [string]: number } = {}
	local function say(kind: string, text: string)
		counts[kind] = (counts[kind] or 0) + 1
		table.insert(out, kind .. ": " .. text)
	end
	local Config = require(ReplicatedStorage.Shared.Config) :: any
	local Placement = find(ServerScriptService, "Placement")
	local Life = find(StarterPlayer, "WorldLifeLogic")
	local BonusChests = find(ReplicatedStorage, "BonusChests")

	for _, d in Config.Creatures do
		local m = ReplicatedStorage.CreatureModels:FindFirstChild(d.modelKey)
		if not m then
			say("size", d.id .. " has no model")
		elseif m:IsA("Model") then
			local _, s = m:GetBoundingBox()
			local k = Config.RarityById[d.rarity].scale
			local fit = Placement.fit(d.rarity, s.Y * k, math.max(s.X, s.Z) * k)
			if fit ~= 1 then
				say("size", string.format("%s (%s) is %.0f studs tall as made; the game shows it at %.1f", d.id, d.rarity, s.Y * k, s.Y * k * fit))
			end
		end
	end

	local params = RaycastParams.new()
	params.RespectCanCollide = false
	for _, p in CollectionService:GetTagged("KitPiece") do
		if p:IsA("Model") and p:IsDescendantOf(Workspace) then
			local id = p:GetAttribute("KitId")
			local kind = Life.kindOf(id)
			local cf, size = p:GetBoundingBox()
			if kind then
				local hub = Life.HUB[kind]
				local piv = p:GetPivot().Position
				local off = Vector2.new(cf.X - piv.X, cf.Z - piv.Z).Magnitude
				if hub == nil and off > math.max(size.X, size.Z) * 0.35 + 0.5 then
					say("turn", string.format("%s sways about a point %.1f studs from its middle", p:GetFullName(), off))
				end
			end
			if type(id) == "string" and string.find(string.lower(id), "chest", 1, true) and id ~= "P_GiftChest_A" and not BonusChests.isChest(id) and not p:FindFirstChildWhichIsA("ProximityPrompt", true)
				and not (p.Parent and p.Parent:FindFirstChildWhichIsA("ProximityPrompt", true)) then
				say("chest", p:GetFullName() .. " looks like a chest and has no prompt")
			end
			if p:GetAttribute("Role") == "setPiece" and not string.find(tostring(id), "SkyRock") and not string.find(tostring(id), "Waterfall") then
				params.FilterDescendantsInstances = { p }
				local foot = Vector3.new(cf.X, cf.Y - size.Y / 2 + 1, cf.Z)
				if not Workspace:Raycast(foot, Vector3.new(0, -6, 0), params) then
					say("float", p:GetFullName() .. " has nothing within 5 studs under it")
				end
			end
		end
	end

	local sums: { string } = {}
	for _, k in { "size", "turn", "chest", "float" } do
		table.insert(sums, k .. " " .. (counts[k] or 0))
	end
	return table.concat(sums, ", ") .. "\n" .. table.concat(out, "\n")
end

return Audit
