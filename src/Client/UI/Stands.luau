--!strict
-- Upgrade stands (CollectionService "UpgradeStand", attribute UpgradeId): world billboard with name, level,
-- value, cost, plus a ProximityPrompt that buys through Net.invoke("BuyUpgrade"). No menu involved.
-- The stand the goal card points at gets a pulsing highlight. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local AnchorTrack = require(script.Parent.AnchorTrack)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local StandBoard = require(script.Parent.StandBoard)
local StandInfo = require(script.Parent.StandInfo)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Stands = {}

local C = Theme.colours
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
	full: boolean,
	standHeight: number,
}

local entries: { [Instance]: Entry } = {}
local goalUpgradeId: string? = nil

local function buildGui(anchor: Part, standHeight: number): (any, any)
	local gui = Ui.make("BillboardGui", {
		-- Size in studs (scale), not pixels: neighbouring stands are 9 studs apart and the board is narrower
		Name = "StandBoard", Adornee = anchor, Size = UDim2.fromScale(StandBoard.FULL.w, StandBoard.FULL.h),
		StudsOffsetWorldSpace = Vector3.new(0, StandBoard.centreOffset(standHeight, true), 0), AlwaysOnTop = false, Active = false,
		MaxDistance = StandBoard.MAX_DISTANCE, LightInfluence = 0, ResetOnSpawn = false,
	}, anchor)
	local card = Ui.frame({ Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.panel) }, gui)
	Ui.corner(card, 16)
	Ui.stroke(card, 4, C.ink)
	local scale = Ui.make("UIScale", { Scale = 1 }, card)
	local rows = StandBoard.ROWS
	local function label(name: string, row: { number }, colour: number): any
		local l = Ui.text({ text = "", Name = name, Size = UDim2.fromScale(0.92, row[2]), Position = UDim2.fromScale(0.04, row[1]), colour = colour, strokeThickness = 3 }, card)
		l.TextScaled = true
		return l
	end
	local refs: any = {
		scale = scale,
		card = card,
		name = label("Name", rows.name, C.white),
		level = label("Level", rows.level, C.muted),
		value = label("Value", rows.stat, C.white),
	}
	local costRow = Ui.make("Frame", { Name = "CostRow", BackgroundTransparency = 1, Size = UDim2.fromScale(0.92, rows.price[2]), Position = UDim2.fromScale(0.04, rows.price[1]) }, card)
	local coin = Ui.coin(40, costRow)
	coin.Size = UDim2.fromScale(0.2, 0.9)
	coin.Position = UDim2.fromScale(0.04, 0.05)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, coin)
	local cost = Ui.text({ text = "", Name = "Cost", Size = UDim2.fromScale(0.7, 1), Position = UDim2.fromScale(0.3, 0), align = Enum.TextXAlignment.Left, colour = C.good }, costRow)
	cost.TextScaled = true
	refs.coin, refs.cost, refs.costRow = coin, cost, costRow
	return gui, refs
end

-- Compact board: name and level share one line ("Pen Space Lv 1") so nothing needs a second line to fit.
local function applyNames(e: Entry)
	local r = e.refs
	local name: string, level: string = r.plainName or "", r.plainLevel or ""
	r.name.Text = if e.full then name else (name .. " " .. level)
	r.level.Text = level
end

-- Full board for the stand the player is nearest to; a compact one-line name and level for the rest.
local function setMode(e: Entry, full: boolean)
	if e.full == full and e.gui.Size.X.Scale > 0 then
		return
	end
	e.full = full
	local sz = StandBoard.size(full)
	e.gui.Size = UDim2.fromScale(sz.w, sz.h)
	e.gui.StudsOffsetWorldSpace = Vector3.new(0, StandBoard.centreOffset(e.standHeight, full), 0)
	local r = e.refs
	r.value.Visible = full
	r.costRow.Visible = full
	r.level.Visible = full
	r.name.Position = UDim2.fromScale(0.04, if full then StandBoard.ROWS.name[1] else 0.1)
	r.name.Size = UDim2.fromScale(0.92, if full then StandBoard.ROWS.name[2] else 0.8)
	applyNames(e)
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
	r.plainName, r.plainLevel = v.name, Copy.render(Copy.stand.level, { level = v.level })
	applyNames(e)
	if v.isMax then
		r.value.Text = Format.value(v.valueNow) .. " " .. v.unit
		r.cost.Text = Copy.stand.max
		r.cost.TextColor3 = Ui.rgb(C.coin)
		r.coin.Visible = false
	else
		r.value.Text = Format.value(v.valueNow) .. " > " .. Format.value(v.valueNext :: number) .. " " .. v.unit
		r.cost.Text = Copy.render(Copy.stand.cost, { cost = Format.coins(v.cost :: number) })
		r.cost.TextColor3 = Ui.rgb(if v.canAfford then C.good else C.bad)
		r.coin.Visible = true
	end
	r.card.BackgroundColor3 = Ui.rgb(if v.canAfford then 0x2F6B3F else C.panel)
	e.prompt.Enabled = not v.isMax
	e.prompt.ActionText = Copy.prompts.stand.action
	e.prompt.ObjectText = Copy.render(Copy.prompts.stand.object, { upgrade = v.name, level = v.level })
		.. (if v.cost then " - " .. Copy.render(Copy.stand.cost, { cost = Format.coins(v.cost) }) else "")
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
	local gui, refs = buildGui(anchor, size.Y)
	local prompt = Ui.prompt(anchor, { action = Copy.stand.prompt, object = upgrade.displayName .. " Lv 1", distance = 12, hold = 0.15 })
	local e: Entry = { model = inst, upgradeId = id, upgrade = upgrade, gui = gui, refs = refs, prompt = prompt, highlight = nil, busy = false, lastKey = "", full = true, standHeight = size.Y }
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
				e.standHeight = size.Y
				e.gui.StudsOffsetWorldSpace = Vector3.new(0, StandBoard.centreOffset(size.Y, e.full), 0)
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
	-- Focus: the stand nearest the player gets the full board; boards are world-sized so nothing needs per-frame
	-- scaling. Pure rules in StandBoard (Lune-tested).
	local lp = Players.LocalPlayer
	local focusAcc = 0
	RunService.Heartbeat:Connect(function(dt)
		focusAcc += dt
		if focusAcc < 0.15 then
			return
		end
		focusAcc = 0
		local char = lp and lp.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local from: Vector3? = if root and root:IsA("BasePart") then root.Position else nil
		if not from and workspace.CurrentCamera then
			from = workspace.CurrentCamera.CFrame.Position
		end
		if not from then
			return
		end
		local dists: { [Entry]: number } = {}
		for _, e in entries do
			local anchor = e.gui.Parent :: Part?
			if anchor then
				dists[e] = (anchor.Position - from).Magnitude
			end
		end
		local focus = StandBoard.pickFocus(dists)
		for _, e in entries do
			setMode(e, e == focus)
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
