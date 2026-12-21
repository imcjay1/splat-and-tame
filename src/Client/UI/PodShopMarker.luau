--!strict
-- The Pod Shop in the world (pass 10). Roblox runtime, client only.
--   * (approach11: the floating "Pod Shop" sign moved to LandmarkLabels, a compact pill that fades in as you walk up)
--   * PodShopMarker.target(): the anchor the guide arrow points at (Targets key "PodShop");
--   * PodShopMarker.point(seconds): "walk to the pod shop" hints call this to show the gold guide arrow and path for a
--     while (GuidePath), until they arrive or the time is up.
-- The anchor sits at the centre of every EggStand seen so far (stands can stream in one by one); a hub part tagged
-- OnboardingTarget with GuideKey "PodShop" wins when the orchestrator places one.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Deps = require(script.Parent.Deps)

local PodShopMarker = {}

local RISE = 15 -- studs above the stands: clear of the shop prop
local seen: { [Instance]: Vector3 } = {}
local anchor: Part? = nil
local started = false
local pointToken = 0

local function posOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function ensureAnchor(): Part
	local a = anchor
	if a and a.Parent then
		return a
	end
	local part = Instance.new("Part")
	part.Name = "PodShopMarker"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Parent = Workspace
	-- approach11: no sign of its own any more. The big white "Pod Shop" pill took a fifth of an iPad screen; the
	-- compact LandmarkLabels pill over the pod stands replaces it. This part is only the guide arrow's target.
	anchor = part
	return part
end

local function refresh()
	local sum, n = Vector3.zero, 0
	local top = -math.huge
	for _, p in seen do
		sum += p
		n += 1
		top = math.max(top, p.Y)
	end
	if n == 0 then
		return
	end
	local c = sum / n
	ensureAnchor().Position = Vector3.new(c.X, top + RISE, c.Z)
end

local function add(inst: Instance)
	local p = posOf(inst)
	if p and inst:IsDescendantOf(Workspace) then
		seen[inst] = p
		refresh()
	end
end

function PodShopMarker.init()
	if started then
		return
	end
	started = true
	local tag = Deps.World.Tags.EggStand
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
		task.defer(add, inst) -- a model's pivot is right once it is parented
	end)
end

-- What the guide arrow points at: a hub part the orchestrator placed, else the marker's anchor, else nil (no stands
-- have streamed in yet).
function PodShopMarker.target(): Instance?
	for _, inst in CollectionService:GetTagged(Deps.World.Tags.OnboardingTarget) do
		if inst:GetAttribute("GuideKey") == "PodShop" and inst:IsDescendantOf(Workspace) then
			return inst
		end
	end
	local a = anchor
	return if a and a.Parent then a else nil
end

-- Show the gold arrow and path to the pod shop for `seconds` (it also fades out by itself as the player arrives).
function PodShopMarker.point(seconds: number?)
	local target = PodShopMarker.target()
	if not target then
		return
	end
	local ok, GuidePath = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("GuidePath"))
	end)
	if not ok then
		return
	end
	pointToken += 1
	local my = pointToken
	local gp: any = GuidePath
	gp.point(target, { hideWithin = 14, kind = "podGuide" })
	task.delay(seconds or 12, function()
		if pointToken == my and gp.current() == target then
			gp.clear()
		end
	end)
end

function PodShopMarker.clear()
	pointToken += 1
	local ok, GuidePath = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("GuidePath"))
	end)
	if ok then
		local gp: any = GuidePath
		if gp.current() == PodShopMarker.target() then
			gp.clear()
		end
	end
end

return PodShopMarker
