--!strict
-- Pass 11 W2 (docs/ftue11.md): upgrade, egg and rebirth stands for a feature the player has not unlocked are ABSENT
-- on this client: nothing under it draws (WorldHide: parts, decals, highlights, guis, lights, effects), nothing can be
-- touched or clicked, the board is off, and Stands never
-- opens the buy panel for it (attribute FgHidden). They appear (a pop of scale and a shine through the board) the
-- moment FeatureGate says the feature is open. Roblox runtime; the rule is Logic/FeatureGate (Lune-tested).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local WorldHide = require(script.Parent.WorldHide)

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
	-- clean11: every drawn thing, not just the parts (a Highlight or a decal on a hidden stand was a "ghost block")
	WorldHide.set(inst, not shown)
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
			-- clean11: hide just the newcomer (flipping FgHidden off to re-run check could strand a stand hidden
			-- when the feature had opened in between)
			task.defer(function()
				if inst:GetAttribute("FgHidden") == true and d.Parent then
					WorldHide.set(d, true)
				end
			end)
		end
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
