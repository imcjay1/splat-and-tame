--!strict
-- Upgrade stands (CollectionService "UpgradeStand", attribute UpgradeId): world billboard with name, level,
-- value, cost, plus a ProximityPrompt that buys through Net.invoke("BuyUpgrade"). No menu involved.
-- The stand the goal card points at gets a pulsing highlight. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local AnchorTrack = require(script.Parent.AnchorTrack)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Layout = require(script.Parent.Layout)
local StandInfo = require(script.Parent.StandInfo)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Stands = {}

local C = Theme.colours
local BOARD_W, BOARD_H = 234, 130 -- screen px at the reference distance; scaled by distance each frame
local Net = Deps.Net
local Config = Deps.Config

type Entry = {
	model: Instance,
	upgradeId: string,
	upgrade: any,
	gui: any,
	refs: any,
	prompt: any,
	highlight: any?,
	busy: boolean,
	lastKey: string,
}

local entries: { [Instance]: Entry } = {}
local goalUpgradeId: string? = nil

local function buildGui(anchor: Part, topOffset: number): (any, any)
	local gui = Ui.make("BillboardGui", {
		Name = "StandBoard", Adornee = anchor, Size = UDim2.fromOffset(BOARD_W, BOARD_H),
		StudsOffsetWorldSpace = Vector3.new(0, topOffset, 0), AlwaysOnTop = false,
		MaxDistance = 70, LightInfluence = 0, ResetOnSpawn = false,
	}, anchor)
	local card = Ui.frame({ Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.panel) }, gui)
	Ui.corner(card, 16)
	Ui.stroke(card, 4, C.ink)
	local scale = Ui.make("UIScale", { Scale = 1 }, card)
	local function label(name: string, y: number, h: number, colour: number): any
		local l = Ui.text({ text = "", Name = name, Size = UDim2.fromScale(0.92, h), Position = UDim2.fromScale(0.04, y), colour = colour, strokeThickness = 3 }, card)
		l.TextScaled = true
		return l
	end
	local refs: any = {
		scale = scale,
		card = card,
		name = label("Name", 0.04, 0.26, C.white),
		level = label("Level", 0.30, 0.18, C.muted),
		value = label("Value", 0.48, 0.18, C.white),
	}
	local costRow = Ui.make("Frame", { Name = "CostRow", BackgroundTransparency = 1, Size = UDim2.fromScale(0.92, 0.28), Position = UDim2.fromScale(0.04, 0.68) }, card)
	local coin = Ui.coin(40, costRow)
	coin.Size = UDim2.fromScale(0.2, 0.9)
	coin.Position = UDim2.fromScale(0.04, 0.05)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, coin)
	local cost = Ui.text({ text = "", Name = "Cost", Size = UDim2.fromScale(0.7, 1), Position = UDim2.fromScale(0.3, 0), align = Enum.TextXAlignment.Left, colour = C.good }, costRow)
	cost.TextScaled = true
	refs.coin, refs.cost = coin, cost
	return gui, refs
end

local function refresh(e: Entry)
	local state = ClientState.get()
	if not state then
		return
	end
	local level = (state.upgrades and state.upgrades[e.upgradeId]) or 1
	local coins = ClientState.coinsNow()
	-- Bigger Pen pass slots stay on top of the PenSpace level value
	local extra = 0
	if e.upgradeId == "PenSpace" and state.penCapacity then
		extra = state.penCapacity - Deps.costs.upgradeValue(e.upgrade, level)
	end
	local v = StandInfo.compute(e.upgrade, level, coins, Deps.costs, extra)
	local key = table.concat({ v.level, v.canAfford and 1 or 0, v.cost or 0, v.valueNow }, "|")
	local r = e.refs
	r.name.Text = v.name
	r.level.Text = Copy.render(Copy.stand.level, { level = v.level })
	if v.isMax then
		r.value.Text = Format.value(v.valueNow) .. " " .. v.unit
		r.cost.Text = Copy.stand.max
		r.cost.TextColor3 = Ui.rgb(C.coin)
		r.coin.Visible = false
	else
		r.value.Text = Format.value(v.valueNow) .. " > " .. Format.value(v.valueNext :: number) .. " " .. v.unit
		r.cost.Text = Format.coins(v.cost :: number)
		r.cost.TextColor3 = Ui.rgb(if v.canAfford then C.good else C.bad)
		r.coin.Visible = true
	end
	r.card.BackgroundColor3 = Ui.rgb(if v.canAfford then 0x2F6B3F else C.panel)
	e.prompt.Enabled = not v.isMax
	e.prompt.ObjectText = v.name .. (if v.cost then "  " .. Format.coins(v.cost) else "")
	e.lastKey = key
end

local function buy(e: Entry)
	if e.busy then
		return
	end
	e.busy = true
	task.spawn(function()
		local res = Net.invoke("BuyUpgrade", e.upgradeId)
		e.busy = false
		if res.ok then
			local data = res.data or {}
			Toasts.show("UpgradeBought", { upgrade = e.upgrade.displayName, level = data.newLevel or "" })
			Audio.play("upgradeBuy", 0.9)
			Ui.tween(e.refs.scale, 0.1, { Scale = 1.18 }).Completed:Once(function()
				Ui.tween(e.refs.scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			end)
		else
			Toasts.showCode(res.code)
		end
		refresh(e)
	end)
end

local function updateHighlight(e: Entry, on: boolean)
	if on and not e.highlight then
		local h = Ui.make("Highlight", {
			Name = "GoalGlow", Adornee = e.model, FillColor = Ui.rgb(C.coin), OutlineColor = Ui.rgb(C.white),
			FillTransparency = 0.6, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded,
		}, e.model)
		e.highlight = h
	elseif not on and e.highlight then
		e.highlight:Destroy()
		e.highlight = nil
	end
end

local watching: { [Instance]: boolean } = {}

local function build(inst: Instance, id: string, upgrade: any, cf: CFrame, size: Vector3)
	local anchor = Ui.anchor(inst, cf.Position, "StandAnchor")
	local gui, refs = buildGui(anchor, size.Y / 2 + 3.5)
	local prompt = Ui.prompt(anchor, { action = Copy.stand.prompt, object = upgrade.displayName, distance = 12, hold = 0.15 })
	local e: Entry = { model = inst, upgradeId = id, upgrade = upgrade, gui = gui, refs = refs, prompt = prompt, highlight = nil, busy = false, lastKey = "" }
	entries[inst] = e
	prompt.Triggered:Connect(function()
		buy(e)
	end)
	refresh(e)
	updateHighlight(e, goalUpgradeId ~= nil and goalUpgradeId == e.upgradeId)
	inst.Destroying:Once(function()
		entries[inst] = nil
		watching[inst] = nil
	end)
end

-- The anchor is only placed once the model's parts have streamed in (never at the origin), and moves if more
-- parts arrive later. Base and Sign are the stand's known parts; invisible ones count too.
local function attach(inst: Instance)
	if watching[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) then
		return
	end
	local id = inst:GetAttribute("UpgradeId")
	local upgrade = if type(id) == "string" then Config.UpgradeById[id] else nil
	if not upgrade then
		warn("Stands: UpgradeStand without a valid UpgradeId attribute: " .. inst:GetFullName())
		return
	end
	watching[inst] = true
	AnchorTrack.watch(inst, if inst:IsA("Model") then { "Base", "Sign" } else nil, function(cf, size, first)
		local e = entries[inst]
		if first or not e then
			build(inst, id :: string, upgrade, cf, size)
		else
			local anchor = e.gui.Parent :: Part?
			if anchor then
				anchor.Position = cf.Position
				e.gui.StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + 3.5, 0)
			end
		end
	end)
end

function Stands.getModel(upgradeId: string): Instance?
	for _, e in entries do
		if e.upgradeId == upgradeId then
			return e.model
		end
	end
	return nil
end

function Stands.setGoalStand(upgradeId: string?)
	goalUpgradeId = upgradeId
	for _, e in entries do
		updateHighlight(e, upgradeId ~= nil and e.upgradeId == upgradeId)
	end
end

function Stands.init()
	local tag = Deps.World.Tags.UpgradeStand
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(attach)

	ClientState.onChanged("upgrades", function()
		for _, e in entries do
			refresh(e)
		end
	end)
	ClientState.onChanged("penCapacity", function()
		for _, e in entries do
			refresh(e)
		end
	end)
	-- distance scaling keeps boards readable at 30 studs on a phone (Layout.standBoardScale, Lune-tested)
	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local touch = UserInputService.TouchEnabled
		for _, e in entries do
			local anchor = e.gui.Parent
			if anchor then
				local f = Layout.standBoardScale((cam.CFrame.Position - anchor.Position).Magnitude, touch)
				e.gui.Size = UDim2.fromOffset(math.floor(BOARD_W * f), math.floor(BOARD_H * f))
			end
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		local t = os.clock()
		for _, e in entries do
			refresh(e) -- affordability follows the interpolated coins
			if e.highlight then
				e.highlight.FillTransparency = 0.55 + 0.25 * math.sin(t * 4)
			end
		end
	end)
	task.spawn(function()
		ClientState.waitForReady()
		for _, e in entries do
			refresh(e)
		end
	end)
end

return Stands
