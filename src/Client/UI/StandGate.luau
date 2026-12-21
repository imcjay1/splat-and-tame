--!strict
-- Pass 11 W2 (docs/ftue11.md): upgrade, egg and rebirth stands for a feature the player has not unlocked are ABSENT
-- on this client: every part is fully transparent and cannot be touched or clicked, the board is off, and Stands never
-- opens the buy panel for it (attribute FgHidden). They appear (a pop of scale and a shine through the board) the
-- moment FeatureGate says the feature is open. Roblox runtime; the rule is Logic/FeatureGate (Lune-tested).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)

local BoardText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("BoardText")) :: any

local StandGate = {}

local watched: { [Instance]: string } = {}
local started = false

-- The feature behind a stand, or nil (always shown).
function StandGate.featureOf(inst: Instance): string?
	local tags = Deps.World.Tags
	if CollectionService:HasTag(inst, tags.UpgradeStand) then
		local id = inst:GetAttribute("UpgradeId")
		return if type(id) == "string" then BoardText.STAND_FEATURE[id] else nil
	elseif tags.EggStand and CollectionService:HasTag(inst, tags.EggStand) then
		return "EggShop"
	elseif tags.RebirthStand and CollectionService:HasTag(inst, tags.RebirthStand) then
		return "Rebirth"
	elseif CollectionService:HasTag(inst, "LuckStand") then
		return "luck_odds" -- W3's walk-up Luck stand opens the odds panel: absent until the odds unlock
	end
	return nil
end

local function setShown(inst: Instance, shown: boolean)
	local was = inst:GetAttribute("FgHidden") == true
	if was == not shown then
		return
	end
	inst:SetAttribute("FgHidden", not shown)
	local all = inst:GetDescendants()
	table.insert(all, inst) -- a stand may be a single part (W3's LuckStand)
	for _, d in all do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if shown then 0 else 1
			if not shown then
				if d:GetAttribute("FgCanQuery") == nil then
					d:SetAttribute("FgCanQuery", d.CanQuery)
					d:SetAttribute("FgCanTouch", d.CanTouch)
				end
				d.CanQuery, d.CanTouch = false, false
			elseif d:GetAttribute("FgCanQuery") ~= nil then
				d.CanQuery = d:GetAttribute("FgCanQuery") == true
				d.CanTouch = d:GetAttribute("FgCanTouch") == true
			end
		elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
			d.Enabled = shown
		elseif d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
			if d:IsA("ProximityPrompt") then
				d.Enabled = shown
			else
				d.MaxActivationDistance = if shown then 32 else 0
			end
		elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("PointLight") then
			d.Enabled = shown
		end
	end
end

local function check(inst: Instance)
	local id = watched[inst]
	if id then
		setShown(inst, FeatureGateClient.isUnlocked(id))
	end
end

local function watch(inst: Instance)
	if watched[inst] then
		return
	end
	local id = StandGate.featureOf(inst)
	if not id then
		return
	end
	watched[inst] = id
	check(inst)
	-- parts and the board stream in after the model: hide them as they arrive
	inst.DescendantAdded:Connect(function(d: Instance)
		if inst:GetAttribute("FgHidden") == true then
			inst:SetAttribute("FgHidden", false)
			task.defer(check, inst)
		end
		local _ = d
	end)
	inst.Destroying:Once(function()
		watched[inst] = nil
	end)
end

function StandGate.init()
	if started then
		return
	end
	started = true
	local tags = Deps.World.Tags
	for _, tag in { tags.UpgradeStand, tags.EggStand, tags.RebirthStand, "LuckStand" } do
		if tag then
			for _, inst in CollectionService:GetTagged(tag) do
				watch(inst)
			end
			CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
		end
	end
	FeatureGateClient.onChanged(function()
		for inst in watched do
			check(inst)
		end
	end)
end

return StandGate
