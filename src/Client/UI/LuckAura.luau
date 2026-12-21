--!strict
-- Pass 11 luck tiers (W3): the tier aura on the player's own Gold, Rainbow and Cosmic creatures (following pets and
-- pen creatures). The finish keeps the body look; the tier is a glow plus drifting sparkles around it, in the tier
-- colour (Rainbow and Cosmic cycle colours). Event-driven: dressed on arrival, on an upgrade and when the
-- pen changes. Own creatures only. The look itself is Pets/TierFx and Pets/PetDress.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.ClientState)
local Pets = script.Parent.Parent:WaitForChild("Pets")
local PetDress = require(Pets:WaitForChild("PetDress")) :: any
local TierFx = require(Pets:WaitForChild("TierFx")) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local LuckAura = {}

-- PenUid: pen display copies (Server PenDisplay) carry PenUid, not PetUid; without it the pen never got its aura
local UID_ATTRS = { "PetUid", "PenUid", World.CreatureAttributes.Uid }
local TIER_ATTR: string = World.CreatureAttributes.LuckTier or "LuckTier"

local function tierByUid(): { [string]: string }
	local out: { [string]: string } = {}
	local s = ClientState.get()
	for _, o in (if s and type(s.pen) == "table" then s.pen else {}) do
		if type(o) == "table" and type(o.uid) == "string" and type(o.tier) == "string" and o.tier ~= "Normal" then
			out[o.uid] = o.tier
		end
	end
	return out
end

local function uidOf(model: Instance): string?
	for _, a in UID_ATTRS do
		local v = model:GetAttribute(a)
		if type(v) == "string" and v ~= "" then
			return v
		end
	end
	return nil
end

-- The tier for a model: its own LuckTier attribute (pen copies, pass 11 QA1), else the pen entry with its uid.
function LuckAura.tierFor(attrTier: any, uid: string?, tiers: { [string]: string }): string?
	if type(attrTier) == "string" and attrTier ~= "" and attrTier ~= "Normal" then
		return attrTier
	end
	return if uid then tiers[uid] else nil
end

-- look12: the tier is the whole animal, not a few sparkles: the body (PetDress: gold skin, crown and wings from its
-- stars) and the glow (TierFx). A follower's size and add-ons stay with PetController; only its body is redone here.
local function dress(model: Model, tiers: { [string]: string })
	local uid = uidOf(model)
	local tier = LuckAura.tierFor(model:GetAttribute(TIER_ATTR), uid, tiers)
	local follower = model:GetAttribute("PetClone") == true
	if follower then
		model:SetAttribute(TIER_ATTR, tier)
	end
	local creatureId = model:GetAttribute("PenCreatureId")
	local star = model:GetAttribute("Star")
	local finish = model:GetAttribute("Finish")
	local base = string.format("%s|%s|%s|%s", tostring(tier), tostring(finish), tostring(star), tostring(model:GetAttribute("PenScale")))
	if type(creatureId) == "string" and not follower then
		if model:GetAttribute("Dressed") ~= base then
			model:SetAttribute("Dressed", base)
			local def = Config.CreatureById[creatureId]
			local ok, err = pcall(PetDress.still, model, creatureId, if def then def.island or "Meadow" else "Meadow",
				if type(finish) == "string" then finish else nil, if type(star) == "number" then star else 0)
			if not ok then
				warn("LuckAura: " .. tostring(err))
			end
		end
	elseif follower and model:GetAttribute("Dressed") ~= base then
		pcall(PetDress.reskin, model)
		model:SetAttribute("Dressed", base)
	end
	TierFx.set(model, tier)
end

local function scan(root: Instance?)
	if root == nil then
		return
	end
	local tiers = tierByUid()
	for _, d in root:GetDescendants() do
		if d:IsA("Model") and (uidOf(d) ~= nil or d:GetAttribute(TIER_ATTR) ~= nil) then
			dress(d, tiers)
		end
	end
end

local function watch(m: Instance)
	if not m:IsA("Model") then
		return
	end
	for _, a in { "PetUid", "PenUid", World.CreatureAttributes.Uid, TIER_ATTR, "Finish", "Star", "PenScale" } do
		m:GetAttributeChangedSignal(a):Connect(function()
			dress(m :: Model, tierByUid())
		end)
	end
	-- a moment later: the parts of a new pen copy can land after the model itself
	task.delay(0.2, function()
		if m.Parent and (uidOf(m) or m:GetAttribute(TIER_ATTR) ~= nil) then
			dress(m, tierByUid())
		end
	end)
end

function LuckAura.start()
	local pens = Workspace:WaitForChild(World.Folders.PenCreatures, 30)
	local function ownRoots(): { Instance }
		local out: { Instance } = {}
		local local_ = Workspace:FindFirstChild("LocalPets", true)
		if local_ then
			table.insert(out, local_)
		end
		local mine = if pens then pens:FindFirstChild(tostring(Players.LocalPlayer.UserId)) else nil
		if mine then
			table.insert(out, mine)
		end
		return out
	end
	if pens then
		pens.DescendantAdded:Connect(function(d: Instance)
			-- only our own: LocalPets (our followers) and PenCreatures.<our userId>
			local owner = d:FindFirstAncestor("LocalPets") or d:FindFirstAncestor(tostring(Players.LocalPlayer.UserId))
			if owner then
				watch(d)
			end
		end)
	end
	ClientState.onChanged("pen", function()
		for _, r in ownRoots() do
			scan(r)
		end
	end)
	for _, r in ownRoots() do
		for _, d in r:GetDescendants() do
			watch(d)
		end
	end
end

return LuckAura
