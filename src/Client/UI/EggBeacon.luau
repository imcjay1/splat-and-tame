--!strict
-- Eggs you can see from across an area (Cameron, 23 Dec: "from afar you wouldn't even notice the egg was there, there's no
-- UI to show for it"). Every altar you have unlocked stands in a soft column of its own pod's light, and the nearest one
-- wears a floating badge: the egg, its price and how far off it is. Walk up and the badge hands over to the altar's own
-- small label (LandmarkLabels). Roblox runtime, client only; the rules are EggBeaconModel.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Blocks7 = require(script.Parent.Blocks7)
local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local FindThings = require(script.Parent.FindThings)
local Format = require(script.Parent.Format)
local Model = require(script.Parent.EggBeaconModel)
local Motion = require(script.Parent.Motion)
local ShopModel = require(script.Parent.ShopModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local EggBeacon = {}

local T = Theme7
local TICK = 0.2
local World = Deps.World

type Column = { part: Part, beam: Beam }
local columns: { [Instance]: Column } = {}
local blocked: () -> boolean = function()
	return false
end
local started = false

-- A panel, a hatch or a cinematic has the screen: no badge over it.
function EggBeacon.setBlocked(fn: () -> boolean)
	blocked = fn
end

local function glowOf(eggId: string): Color3
	local ok, spec = pcall(function()
		return require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Eggs"):WaitForChild("EggSpec")) :: any
	end)
	local pod = ok and spec.PODS[eggId]
	return Ui.rgb(if pod then pod.paint else T.accent.gold.base)
end

local function column(inst: Instance, at: Vector3, eggId: string): Column
	local p = Instance.new("Part")
	p.Name = "EggColumn"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(at)
	local low, high = Instance.new("Attachment"), Instance.new("Attachment")
	low.CFrame = CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	high.CFrame = CFrame.new(0, Model.COLUMN, 0) * CFrame.Angles(0, 0, math.rad(90))
	low.Parent, high.Parent = p, p
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = low, high
	b.FaceCamera = true
	b.Segments = 1
	b.Width0, b.Width1 = 7, 4
	b.LightEmission, b.LightInfluence = 0.7, 0
	b.Color = ColorSequence.new(glowOf(eggId), Color3.new(1, 1, 1))
	b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.35, 0.72), NumberSequenceKeypoint.new(1, 1) })
	b.Parent = p
	p.Parent = Workspace
	inst.Destroying:Once(function()
		local c = columns[inst]
		columns[inst] = nil
		if c then
			c.part:Destroy()
		end
	end)
	return { part = p, beam = b }
end

------------------------------------------------------------------------ the badge
type Badge = { anchor: Part, gui: BillboardGui, scale: UIScale, art: Frame, price: TextLabel, away: TextLabel, egg: string }
local badge: Badge? = nil

local function text(parent: Instance, name: string, y: number, h: number, size: number, colour: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.FontFace = Blocks7.font(T.typeFont("heading"))
	l.TextSize = size
	l.TextColor3 = Ui.rgb(colour)
	l.Position = UDim2.fromOffset(0, y)
	l.Size = UDim2.new(1, 0, 0, h)
	l.ZIndex = 3
	l.Parent = parent
	Ui.stroke(l, 2.5, T.colours.ink)
	return l
end

local function build(): Badge
	local anchor = Instance.new("Part")
	anchor.Name = "EggBadgeAnchor"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Parent = Workspace
	local g = Instance.new("BillboardGui")
	g.Name = "EggBadge"
	g.AlwaysOnTop = true
	g.LightInfluence = 0
	g.MaxDistance = Model.FAR + 20
	g.ResetOnSpawn = false
	g.Enabled = false
	g.Size = UDim2.fromOffset(96, 112)
	g.Adornee = anchor
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local root = Ui.frame({ Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, g)
	local sc = Instance.new("UIScale")
	sc.Parent = root
	local disc = Ui.frame({ Name = "Disc", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(62, 62),
		BackgroundColor3 = Ui.rgb(T.colours.white), BorderSizePixel = 0, ZIndex = 1 }, root)
	Ui.corner(disc, 999)
	Ui.stroke(disc, 4, T.colours.ink)
	local price = text(root, "Price", 66, 22, 19, T.colours.white)
	local away = text(root, "Away", 88, 16, 13, T.colours.white)
	return { anchor = anchor, gui = g, scale = sc, art = disc, price = price, away = away, egg = "" }
end

local function setEgg(b: Badge, eggId: string)
	if b.egg == eggId then
		return
	end
	b.egg = eggId
	for _, c in b.art:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local ic = Blocks7.icon(ShopModel.eggArt(eggId, Blocks7.Icons7), 54, b.art)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 2
end

local function tick(t: number)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local open = FeatureGateClient.isUnlocked("EggShop")
	local best: { inst: Instance, at: Vector3, d: number, eggId: string }? = nil
	local seen: { [Instance]: boolean } = {}
	if open and root and root:IsA("BasePart") then
		for _, c in FindThings.candidates("altar") do
			local inst = c.key :: Instance
			local id = inst:GetAttribute(World.StageAttributes.StageId)
			local stage = if type(id) == "string" then Deps.stages.byId[id] else nil
			if stage and stage.eggId and inst:IsA("Model") then
				seen[inst] = true
				local at = inst:GetPivot().Position
				if not columns[inst] then
					columns[inst] = column(inst, at, stage.eggId)
				end
				local d = (at - root.Position).Magnitude
				columns[inst].beam.Enabled = d > Model.NEAR * 0.5 and d < Model.FAR * 1.4
				if d < (if best then best.d else math.huge) then
					best = { inst = inst, at = at, d = d, eggId = stage.eggId }
				end
			end
		end
	end
	for inst, c in columns do
		if not seen[inst] then
			c.part:Destroy()
			columns[inst] = nil
		end
	end
	local show = best ~= nil and Model.shows(best.d) and not blocked()
	if not show then
		if badge then
			badge.gui.Enabled = false
		end
		return
	end
	local b = badge or build()
	badge = b
	local near = best :: any
	setEgg(b, near.eggId)
	b.anchor.Position = near.at + Vector3.new(0, 9, 0)
	local price = FindThings.priceOf(near.inst)
	local pays = price ~= nil and ClientState.coinsNow() >= price
	b.price.Text = if price then Format.coins(price) else ""
	b.price.TextColor3 = Ui.rgb(if pays then T.accent.green.top else T.colours.white)
	b.away.Text = math.floor(near.d / 5 + 0.5) * 5 .. "m"
	b.scale.Scale = Model.scale(near.d) * (if pays and not Motion.isReduced() then 1 + 0.05 * math.sin(t * 5) else 1)
	b.gui.Enabled = true
end

function EggBeacon.init()
	if started then
		return
	end
	started = true
	task.spawn(function()
		ClientState.waitForReady()
		while true do
			local ok, err = pcall(tick, os.clock())
			if not ok then
				warn("EggBeacon: " .. tostring(err))
				task.wait(5)
			end
			task.wait(TICK)
		end
	end)
end

return EggBeacon
