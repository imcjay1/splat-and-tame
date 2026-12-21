--!strict
-- Pass 11 luck tiers (W3): the tier aura on the player's own Gold, Rainbow and Cosmic creatures (following pets and
-- pen creatures). The finish keeps the body look; the tier is a glow plus drifting sparkles around it, in the tier
-- colour (Rainbow and Cosmic cycle colours). Event-driven: models are dressed when they appear or get their uid
-- attribute, and again when the pen changes. Own creatures only (other players' tiers are not on the wire, and the
-- Highlight budget is tight); one ParticleEmitter and one PointLight per creature.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.ClientState)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Luck = require(Shared:WaitForChild("Logic"):WaitForChild("Luck")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local LuckAura = {}

local AURA = "LuckAura"
-- PenUid: pen display copies (Server PenDisplay) carry PenUid, not PetUid; without it the pen never got its aura
local UID_ATTRS = { "PetUid", "PenUid", World.CreatureAttributes.Uid }
local TIER_ATTR: string = World.CreatureAttributes.LuckTier or "LuckTier"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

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

local function dress(model: Model, tiers: { [string]: string })
	local uid = uidOf(model)
	local tier = LuckAura.tierFor(model:GetAttribute(TIER_ATTR), uid, tiers)
	local old = model:FindFirstChild(AURA, true)
	if tier == nil then
		if old then
			old:Destroy()
		end
		return
	end
	if old and old:GetAttribute("Tier") == tier then
		return
	end
	if old then
		old:Destroy()
	end
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not root then
		return
	end
	local c = Luck.tierOf(tier, Config.LuckTiers)
	local colour = Color3.fromHex(string.format("%06x", c.colour))
	local att = Instance.new("Attachment")
	att.Name = AURA
	att:SetAttribute("Tier", tier)
	local p = Instance.new("ParticleEmitter")
	p.Texture = SPARKLE
	p.LightEmission = 1
	p.Rate = if tier == "Cosmic" then 14 elseif tier == "Rainbow" then 10 else 6
	p.Lifetime = NumberRange.new(0.8, 1.4)
	p.Speed = NumberRange.new(0.6, 1.6)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	if tier == "Gold" then
		p.Color = ColorSequence.new(colour)
	else
		p.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("ff4d4d")), ColorSequenceKeypoint.new(0.33, Color3.fromHex("ffe84d")),
			ColorSequenceKeypoint.new(0.66, Color3.fromHex("4db8ff")), ColorSequenceKeypoint.new(1, colour),
		})
	end
	p.Parent = att
	local light = Instance.new("PointLight")
	light.Color = colour
	light.Range = if tier == "Gold" then 6 else 9
	light.Brightness = if tier == "Cosmic" then 2.5 else 1.5
	light.Shadows = false
	light.Parent = att
	att.Parent = root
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
	for _, a in { "PetUid", "PenUid", World.CreatureAttributes.Uid, TIER_ATTR } do
		m:GetAttributeChangedSignal(a):Connect(function()
			dress(m :: Model, tierByUid())
		end)
	end
	if uidOf(m) or m:GetAttribute(TIER_ATTR) ~= nil then
		dress(m, tierByUid())
	end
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
