--!strict
-- The Pod Shop in the world (pass 10). Roblox runtime, client only.
--   * a floating "Pod Shop" sign with a bouncing pod over the hub's pod stands, drawn over the world and readable from
--     far away, so a kid always knows where to go;
--   * PodShopMarker.target(): the anchor the guide arrow points at (Targets key "PodShop");
--   * PodShopMarker.point(seconds): "walk to the pod shop" hints call this to show the gold guide arrow and path for a
--     while (GuidePath), until they arrive or the time is up.
-- The anchor sits at the centre of every EggStand seen so far (stands can stream in one by one); a hub part tagged
-- OnboardingTarget with GuideKey "PodShop" wins when the orchestrator places one.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Blocks7 = require(script.Parent.Blocks7)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local HatchCopy = require(script.Parent.HatchCopy)
local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local PodShopMarker = {}

local T = Theme7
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
	local gui = Instance.new("BillboardGui")
	gui.Name = "PodShopSign"
	gui.Size = UDim2.fromOffset(210, 96)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 160 -- clean11: the hub plaza, not the whole map
	-- clean11: absent until the pod shop is open (one less billboard over a fresh player's spawn)
	gui.Enabled = FeatureGateClient.isUnlocked("EggShop")
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = part
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.AnchorPoint = Vector2.new(0.5, 1)
	plate.Position = UDim2.fromScale(0.5, 1)
	plate.Size = UDim2.fromOffset(190, 40)
	plate.BackgroundColor3 = Ui.rgb(T.colours.white)
	plate.BorderSizePixel = 0
	plate.Parent = gui
	Ui.corner(plate, 20)
	Ui.stroke(plate, 3, T.colours.ink)
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -16, 1, 0)
	label.Position = UDim2.fromOffset(8, 0)
	label.FontFace = Blocks7.font(T.typeFont("heading"))
	label.TextSize = 22
	label.TextColor3 = Ui.rgb(T.colours.ink)
	label.Text = HatchCopy.pod.shopMarker
	label.Parent = plate
	local icon = Blocks7.icon("egg", 52, gui)
	icon.Name = "Pod"
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 0)
	if not Motion.isReduced() then
		-- a slow bob: a looping tween, not per-frame code
		Motion.loop(icon, 0.9, "sine", { Position = UDim2.new(0.5, 0, 0, 6) }, true)
	end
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
	FeatureGateClient.onChanged(function()
		local a = anchor
		local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
		local sign = gui and gui:FindFirstChild("PodShopSign")
		if a and sign and sign:IsA("BillboardGui") then
			sign.Enabled = FeatureGateClient.isUnlocked("EggShop")
		end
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
