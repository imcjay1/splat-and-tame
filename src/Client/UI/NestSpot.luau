--!strict
-- Paint Nest on the plot (pass 9, R9). Roblox runtime. Finds the nest pedestal (CollectionService tag
-- World.Tags.PaintNest, placed by the hub builder within about 20 studs of the plot spawn) inside the local player's
-- own plot, and draws on it, locally: a billboard with the nest's state ("Ready!" with the pod wobbling, or the time
-- left) and, once a pod is nested, an "Open nest" prompt that opens the Nest panel. A pedestal outside every plot (a shared hub one) shows
-- for everyone. Also says once, as a toast, when a nested pod becomes ready (and on join if one already is).
-- Everything here only reads the saved state; CollectNest on the server is the only gate.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Blocks7 = require(script.Parent.Blocks7)
local ClientState = require(script.Parent.ClientState)
local CueArbiter = require(script.Parent.CueArbiter)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local HatchCopy = require(script.Parent.HatchCopy)
local NestModel = require(script.Parent.NestModel)
local Motion = require(script.Parent.Motion)
local PromptUi = require(script.Parent.PromptUi)
local ShopModel = require(script.Parent.ShopModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)

local NestSpot = {}

local T = Theme7
local N = HatchCopy.nest
local TAG = Deps.World.Tags.PaintNest or "PaintNest"

export type Hooks = { open: () -> (), toast: (text: string, tone: string) -> () }
local hooks: Hooks? = nil

type Spot = { part: BasePart, gui: BillboardGui, line: TextLabel, sub: TextLabel, icon: ImageLabel, prompt: ProximityPrompt, wobbling: boolean,
	arrow: ImageLabel, tick: ImageLabel, dots: { Frame }, bobbing: boolean, cue: CueArbiter.Cue }
local RING_DOTS = 12
local spots: { [Instance]: Spot } = {}
local told: { [string]: boolean } = {} -- "slot:startedAt" already announced as ready

local function partOf(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	elseif inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- The pedestal is ours by its own PlotIndex, else when it sits in our plot (Plots.Plot<PlotIndex>), else (no plot at
-- all) it is a shared one (NestModel.spotIsMine, Lune-tested).
local function isMine(inst: Instance): boolean
	local attr = Deps.World.PlayerAttributes.PlotIndex
	local idx = Players.LocalPlayer:GetAttribute(attr)
	local plots = Workspace:FindFirstChild(Deps.World.Folders.Plots)
	local inPlots = plots ~= nil and inst:IsDescendantOf(plots)
	local mine = if plots and type(idx) == "number" then plots:FindFirstChild("Plot" .. idx) else nil
	local own = inst:GetAttribute(attr)
	if own == nil and inst.Parent and inst.Parent:IsA("Model") then
		own = inst.Parent:GetAttribute(attr)
	end
	return NestModel.spotIsMine(own, inPlots, mine ~= nil and inst:IsDescendantOf(mine), idx)
end

local function cfg(): any
	return Deps.Config.Retention and Deps.Config.Retention.nest
end

local function slotsNow(): { NestModel.Slot }
	local st = ClientState.get()
	local c = cfg()
	if not st or not c then
		return {}
	end
	return NestModel.slots(st.nest, c, st.highestStage or 1, os.time())
end

local function build(inst: Instance)
	if spots[inst] or not isMine(inst) then
		return
	end
	local part = partOf(inst)
	if not part then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "NestBoard"
	gui.Size = UDim2.fromOffset(280, 110)
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 3.2, 0)
	gui.MaxDistance = 40 -- clean11: BillboardRules "nest" (was 70)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = part
	local icon = Instance.new("ImageLabel")
	icon.Name = "Pod"
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromOffset(44, 44)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 8)
	icon.Image = ""
	icon.Parent = gui
	-- pass 11 QA1: wordless sign. A ring of dots round the pod fills as it hatches; an arrow points down at the
	-- empty nest; a tick shows when a pod is ready.
	local dots: { Frame } = {}
	for i = 1, RING_DOTS do
		local a = (i - 1) / RING_DOTS * math.pi * 2 - math.pi / 2
		local d = Instance.new("Frame")
		d.Name = "RingDot" .. i
		d.Size = UDim2.fromOffset(8, 8)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.new(0.5, math.cos(a) * 28, 0, 30 + math.sin(a) * 28)
		d.BackgroundColor3 = Ui.rgb(T.colours.ink)
		d.BorderSizePixel = 0
		d.Visible = false
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = d
		d.Parent = gui
		table.insert(dots, d)
	end
	local arrow = Instance.new("ImageLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromOffset(40, 40)
	arrow.AnchorPoint = Vector2.new(0.5, 0)
	arrow.Position = UDim2.fromOffset(140, 64)
	arrow.Rotation = 90 -- arrow_right turned to point down at the nest
	arrow.Image = Blocks7.Icons7.get("arrow_right")
	arrow.Visible = false
	arrow.Parent = gui
	local tickIcon = Instance.new("ImageLabel")
	tickIcon.Name = "Tick"
	tickIcon.BackgroundTransparency = 1
	tickIcon.Size = UDim2.fromOffset(30, 30)
	tickIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	tickIcon.Position = UDim2.new(0.5, 26, 0, 46)
	tickIcon.Image = Blocks7.Icons7.get("check")
	tickIcon.Visible = false
	tickIcon.Parent = gui
	local line = Instance.new("TextLabel")
	line.Name = "Line"
	line.BackgroundTransparency = 1
	line.Size = UDim2.new(1, 0, 0, 30)
	line.Position = UDim2.fromOffset(0, 66)
	line.FontFace = Blocks7.font(T.typeFont("heading"))
	line.TextSize = 20
	line.TextScaled = true -- the hatch clock, "3:12" (pass 11: digits only)
	line.TextColor3 = Color3.new(1, 1, 1)
	line.Text = ""
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Ui.rgb(T.colours.ink)
	stroke.Parent = line
	line.Parent = gui
	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.new(1, 0, 0, 24)
	sub.Position = UDim2.fromOffset(0, 80)
	sub.FontFace = Blocks7.font(T.typeFont("label"))
	sub.TextSize = 16
	sub.TextScaled = true
	sub.TextColor3 = Color3.new(1, 1, 1)
	sub.Text = ""
	local subStroke = Instance.new("UIStroke")
	subStroke.Thickness = 2
	subStroke.Color = Ui.rgb(T.colours.ink)
	subStroke.Parent = sub
	sub.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NestPrompt"
	prompt.ActionText = N.prompt
	prompt.ObjectText = N.title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false -- on once a pod is nested (tick, NestModel.promptOn)
	prompt.Parent = part
	PromptUi.style(prompt, "PaintNest") -- the shared Paintbox prompt card, like every other prompt
	prompt.Triggered:Connect(function()
		if hooks then
			hooks.open()
		end
	end)
	spots[inst] = { part = part, gui = gui, line = line, sub = sub, icon = icon :: ImageLabel, prompt = prompt, wobbling = false,
		arrow = arrow, tick = tickIcon, dots = dots, bobbing = false,
		-- clean11: the nest's arrow is a guidance cue like any other: it draws only while CueArbiter grants it
		cue = CueArbiter.cue("nest:" .. inst:GetFullName(), "nest", function(on: boolean)
			arrow.Visible = on
		end) }
end

local function drop(inst: Instance)
	local s = spots[inst]
	if s then
		spots[inst] = nil
		s.cue.drop()
		s.gui:Destroy()
		s.prompt:Destroy()
	end
end

-- One pass: every pedestal's line, and the ready toast once per nested pod.
local function tick()
	local list = slotsNow()
	local _, ready = NestModel.counts(list)
	local soon = NestModel.soonest(list)
	local podFor: string? = nil
	for _, s in list do
		if s.status == "ready" or (soon and s.index == soon.index) then
			podFor = podFor or s.eggId
		end
		if s.status == "ready" and s.readyAt then
			local key = s.index .. ":" .. s.readyAt
			if not told[key] then
				told[key] = true
				if hooks then
					hooks.toast(N.readyToast, "good")
				end
			end
		end
	end
	local glyph = NestModel.glyph(list)
	local lit = NestModel.litDots(glyph.progress or 0, RING_DOTS)
	local promptOn = NestModel.promptOn(list) and FeatureGateClient.promptVisible("PaintNest")
	for _, spot in spots do
		spot.line.Text = glyph.time or ""
		spot.sub.Text = ""
		for i, d in spot.dots do
			d.Visible = glyph.mode == "growing"
			d.BackgroundColor3 = Ui.rgb(if i <= lit then T.accent.gold.base else T.colours.ink)
		end
		spot.tick.Visible = glyph.mode == "ready"
		local wantArrow = glyph.mode == "empty"
		spot.cue.want(wantArrow)
		if wantArrow ~= spot.bobbing then
			spot.bobbing = wantArrow
			Motion.cancelAll(spot.arrow)
			spot.arrow.Position = UDim2.fromOffset(140, 64)
			if wantArrow and not Motion.isReduced() then
				Motion.loop(spot.arrow, 0.5, "sine", { Position = UDim2.fromOffset(140, 74) }, true)
			end
		end
		if spot.prompt.Enabled ~= promptOn then
			spot.prompt.Enabled = promptOn
		end
		spot.icon.Image = if podFor then Blocks7.Icons7.get(ShopModel.eggArt(podFor, Blocks7.Icons7)) else Blocks7.Icons7.get("egg")
		local want = ready > 0 and not Motion.isReduced()
		if want ~= spot.wobbling then
			spot.wobbling = want
			Motion.cancelAll(spot.icon)
			spot.icon.Rotation = if want then -8 else 0
			if want then
				Motion.loop(spot.icon, 0.3, "sine", { Rotation = 8 }, true)
			end
		end
	end
end

function NestSpot.init(h: Hooks)
	hooks = h
	for _, inst in CollectionService:GetTagged(TAG) do
		build(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(build)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(drop)
	-- the plot index arrives after join: look again then
	Players.LocalPlayer:GetAttributeChangedSignal(Deps.World.PlayerAttributes.PlotIndex):Connect(function()
		for inst in spots do
			drop(inst)
		end
		for _, inst in CollectionService:GetTagged(TAG) do
			build(inst)
		end
	end)
	task.spawn(function()
		ClientState.waitForReady()
		while true do
			pcall(tick)
			task.wait(1)
		end
	end)
end

return NestSpot
