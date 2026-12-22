--!strict
-- Upgrade stands (CollectionService "UpgradeStand", attribute UpgradeId): world billboard with name, level,
-- value, cost. 16 Dec: no ProximityPrompt any more. Walking up opens the BuyPanel (Buy 1 held repeats, Buy 10, Max);
-- every buy shows at once from the prediction (Costs.bulkBuy) and reconciles with BuyUpgrade(id, count)'s reply. A
-- run of buys ends in ONE toast ("Paint Power +10, now Lv 48") through BuyPanelModel's batch.
-- The stand the goal card points at gets a pulsing highlight. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local BuyPanel = require(script.Parent.BuyPanel)
local BuyPanelModel = require(script.Parent.BuyPanelModel)
local AnchorTrack = require(script.Parent.AnchorTrack)
local Anchoring = require(script.Parent.Anchoring)
local ClientState = require(script.Parent.ClientState)
local CinematicState = require(script.Parent.CinematicState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local StandBoard = require(script.Parent.StandBoard)
local StandInfo = require(script.Parent.StandInfo)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)
local Theme7 = require(script.Parent.Theme7)
local Locks = require(script.Parent.Locks)
local WalkUp = require(script.Parent.WalkUp)
local WorldArrow = require(script.Parent.WorldArrow)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))
local PaintLayout = require(Onboarding:WaitForChild("PaintLayout"))

local Stands = {}

local C = Theme.colours
local T7 = Theme7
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
	inflight: number, -- buys sent and not answered yet
	predicted: number, -- the level the panel shows while buys are in flight
	at: Vector3, -- the panel opens within `reach` of this point (the old prompt's rule, matching the server's)
	reach: number,
	lastKey: string,
	full: boolean,
	standHeight: number,
}

local entries: { [Instance]: Entry } = {}
local batch = BuyPanelModel.newBatch()
local onLevel: (() -> ())? = nil -- StandSigns.repaint, so the world board moves with the prediction
local panelEntry: Entry? = nil
local walkState = WalkUp.new()
local walkKeys: { [Instance]: string } = {}
local walkN = 0
local function walkKey(inst: Instance): string
	local k = walkKeys[inst]
	if not k then
		walkN += 1
		k = "stand:" .. walkN
		walkKeys[inst] = k
	end
	return k
end

-- The ONE level every stand display uses (board, panel, toast): the replicated ClientState level, or the prediction
-- while buys are in flight (never below the server's).
local function shownLevel(e: Entry): number
	local state = ClientState.get()
	local lv = (state and state.upgrades and state.upgrades[e.upgradeId]) or 1
	if e.inflight > 0 then
		return math.max(lv, e.predicted)
	end
	return lv
end

-- Coins left after the levels predicted but not yet confirmed (exact: the costs of those levels).
local function coinsLeft(e: Entry): number
	local state = ClientState.get()
	local lv = (state and state.upgrades and state.upgrades[e.upgradeId]) or 1
	local coins = ClientState.coinsNow()
	for l = lv + 1, shownLevel(e) do
		coins -= Deps.costs.upgradeCost(e.upgrade, l)
	end
	return coins
end
local goalUpgradeId: string? = nil

-- Paintbox stand board (brand section 6): an ink plate with the block edge, the stand's 3D icon breaking out of the
-- top-left corner, the name in white with the ink stroke, the level and the stat in light grey and white, and the
-- price in a gold chip (red on the plate when the player cannot pay it yet, a grey padlock chip while locked).
local STAND_ICON = { FireRate = "stat_firerate", PaintStrength = "stat_paint", BlasterRange = "stat_range", PenSpace = "pen" } :: { [string]: string }
local STAND_FEATURE = { FireRate = "StandFireRate", PaintStrength = "StandPaint", BlasterRange = "StandRange", PenSpace = "StandPen" } :: { [string]: string }

local function scaledText(parent: Instance, name: string, row: { number }, colour: number, stroked: boolean, token: string): TextLabel
	local l = Paint.text(parent, {
		text = "", name = name, token = token, onColour = stroked, colour = colour,
		size = UDim2.fromScale(0.92, row[2]), position = UDim2.fromScale(0.04, row[1]), zindex = 5, scaled = true,
	})
	-- world-scaled board: the text fills its row at any distance (no pixel cap)
	local cap = l:FindFirstChildOfClass("UITextSizeConstraint")
	if cap then
		cap:Destroy()
	end
	l.TextScaled = true
	return l
end

local function buildGui(anchor: Part, standHeight: number, upgradeId: string): (any, any)
	local gui = Ui.make("BillboardGui", {
		-- Size in studs (scale), not pixels: neighbouring stands are 9 studs apart and the board is narrower
		Name = "StandBoard", Adornee = anchor, Size = UDim2.fromScale(StandBoard.FULL.w, StandBoard.FULL.h),
		StudsOffsetWorldSpace = Vector3.new(0, StandBoard.centreOffset(standHeight, true), 0), AlwaysOnTop = false, Active = false,
		MaxDistance = StandBoard.MAX_DISTANCE, LightInfluence = 0, ResetOnSpawn = false,
	}, anchor)
	-- the holder takes punches (and Locks binds to it as "Card"), the face takes the shake
	local block = Paint.block(gui, {
		name = "Card", ramp = "plate", size = UDim2.fromScale(1, 1), position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5),
		radius = T7.component.hudPlate.radius, outline = T7.outline.thick, edge = T7.edge.hud, zindex = 2, bevel = false,
	})
	local holder, card = block.holder, block.face
	-- the ink outline lives on the kit's block frame ("Shadow"), not on the holder (QA ui7: 102 errors at refresh)
	local block7 = holder:FindFirstChild("Shadow")
	local stroke: UIStroke? = if block7 then block7:FindFirstChildOfClass("UIStroke") else nil
	local scale = Motion.scaleOf(holder)
	local rows = StandBoard.ROWS
	local icon = Paint.icon(gui, STAND_ICON[upgradeId] or "coin", 64, 9)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.26, 0.42)
	icon.Position = UDim2.fromScale(0.04, 0.04)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, icon)
	local refs: any = {
		scale = scale,
		holder = holder,
		card = card,
		block = block,
		stroke = stroke,
		icon = icon,
		featureId = STAND_FEATURE[upgradeId],
		name = scaledText(card, "Name", rows.name, T7.colours.white, true, "heading"),
		level = scaledText(card, "Level", rows.level, T7.accent.grey.top, false, "label"),
		value = scaledText(card, "Value", rows.stat, T7.colours.white, false, "bodyL"),
	}
	refs.levelScale = Ui.make("UIScale", { Scale = 1 }, refs.level)
	-- price: a chip block with the coin on the left; it breathes while the upgrade is affordable
	local chip = Paint.block(card, {
		name = "CostRow", ramp = "gold", size = UDim2.fromScale(0.92, rows.price[2]), position = UDim2.fromScale(0.5, rows.price[1]),
		anchor = Vector2.new(0.5, 0), radius = T7.radius.chip, outline = T7.outline.normal, edge = T7.edge.chip, zindex = 4, bevel = false,
	})
	local costRow = chip.holder
	local coin = Paint.icon(chip.face, "coin", 40, 6)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Size = UDim2.fromScale(0.2, 0.9)
	coin.Position = UDim2.fromScale(0.03, 0.5)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, coin)
	local cost = Paint.text(chip.face, { text = "", name = "Cost", token = "heading", colour = T7.colours.ink, align = Enum.TextXAlignment.Left, size = UDim2.fromScale(0.7, 0.9), position = UDim2.fromScale(0.27, 0.05), zindex = 6, scaled = true })
	local cap = cost:FindFirstChildOfClass("UITextSizeConstraint")
	if cap then
		cap:Destroy()
	end
	cost.TextScaled = true
	refs.coin, refs.cost, refs.costRow, refs.chip = coin, cost, costRow, chip
	-- goal marker: the gold guide arrow over the board (UI/WorldArrow, the same as every guide), only while the goal card
	-- points here
	-- built only while it shows (QA pass 9 m8: one hidden arrow per stand made 108 Arrow_Stand BillboardGuis)
	refs.arrowAt = anchor.Position + Vector3.new(0, StandBoard.centreOffset(standHeight, true) + StandBoard.FULL.h / 2 + 0.6, 0)
	refs.worldArrow = nil
	anchor.Destroying:Once(function()
		if refs.worldArrow then
			refs.worldArrow.destroy()
			refs.worldArrow = nil
		end
	end)
	return gui, refs
end

-- Price chip state (PaintLayout.plate): gold and ink when affordable, the plate with red text when short, grey with
-- the padlock and the requirement while the stand is locked, green when maxed.
local function setChip(r: any, state: string)
	if r.chipState == state then
		return
	end
	r.chipState = state
	local look = PaintLayout.plate(state :: any)
	Paint.recolour(r.chip, look.chip)
	r.cost.TextColor3 = Paint.rgb(
		if look.chipText == "redOnDark" then PaintLayout.RED_ON_DARK elseif look.chipText == "ink" then T7.colours.ink else T7.colours.white
	)
	local iconKey = look.icon or "coin"
	if r.coinKey ~= iconKey then
		r.coinKey = iconKey
		local old = r.coin
		local ic = Paint.icon(r.chip.face, iconKey, 40, 6)
		ic.AnchorPoint, ic.Size, ic.Position = old.AnchorPoint, old.Size, old.Position
		Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, ic)
		old:Destroy()
		r.coin = ic
	end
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

-- lazy (the 4 Hz affordability pass): skip every write when nothing the board shows has changed (pass 9 perf: up to
-- 40 stands across 8 plots and the outposts each rewrote their texts and prompt four times a second).
local function refresh(e: Entry, lazy: boolean?)
	local state = ClientState.get()
	if not state then
		return
	end
	local level = shownLevel(e)
	local coins = coinsLeft(e)
	-- Bigger Pen pass slots stay on top of the PenSpace level value
	local extra = 0
	if e.upgradeId == "PenSpace" and state.penCapacity then
		extra = state.penCapacity - Deps.costs.upgradeValue(e.upgrade, level)
	end
	local v = StandInfo.compute(e.upgrade, level, coins, Deps.costs, extra)
	local key = table.concat({ v.level, v.canAfford and 1 or 0, v.cost or 0, v.valueNow }, "|")
	local r = e.refs
	local lockedNow = r.featureId ~= nil and Locks.isLocked(r.featureId)
	local flashing = r.flashingBad ~= nil and os.clock() < r.flashingBad
	key ..= "|" .. (if lockedNow then "L" else "") .. (if flashing then "F" else "") .. (if e.highlight then "H" else "") .. (if e.full then "W" else "")
	if lazy and key == e.lastKey and not (r.rolling ~= nil and not r.rolling.done) then
		return
	end
	r.plainName, r.plainLevel = v.name, Copy.render(Copy.stand.level, { level = v.level })
	applyNames(e)
	local costFmt = function(n: number): string
		return Copy.render(Copy.stand.cost, { cost = Format.coins(math.floor(n + 0.5)) })
	end
	local rolling = r.rolling ~= nil and not r.rolling.done
	if r.lastLevel and v.level > r.lastLevel then
		-- bought: the level stamps in (1.8 to 1, backIn) and the price rolls up to the next cost
		r.levelScale.Scale = 1.8
		Motion.tween(r.levelScale, 0.16, "backIn", { Scale = 1 })
		Motion.shine(r.card, { once = true })
		if v.cost and r.lastCost then
			if r.rolling then
				r.rolling:cancel(false)
			end
			r.rolling = Motion.countTo(r.cost, r.lastCost, v.cost, 0.5, costFmt)
			rolling = true
		end
	end
	local locked = r.featureId ~= nil and Locks.isLocked(r.featureId)
	if v.isMax then
		r.value.Text = Format.value(v.valueNow) .. " " .. v.unit
		setChip(r, "maxed")
		r.cost.Text = Copy.stand.max
		r.coin.Visible = true
	elseif locked then
		r.value.Text = Format.value(v.valueNow) .. " " .. v.unit
		setChip(r, "locked")
		r.cost.Text = Locks.text(r.featureId)
		r.coin.Visible = true
	else
		r.value.Text = Format.value(v.valueNow) .. " > " .. Format.value(v.valueNext :: number) .. " " .. v.unit
		if not rolling then
			r.cost.Text = costFmt(v.cost :: number)
		end
		r.coin.Visible = true
		-- the price sits in the gold chip (breathing) when you can buy, red on the plate when you cannot
		if not (r.flashingBad and os.clock() < r.flashingBad) then
			setChip(r, if v.canAfford then "ready" else "short")
		end
	end
	r.lastLevel, r.lastCost = v.level, v.cost
	-- affordability pulse: a slow breathe on the price pill (UIScale 1 to 1.04), off when unaffordable or maxed
	local wantPulse = v.canAfford and not v.isMax and not locked
	if wantPulse and not r.pulse then
		r.costRow.AnchorPoint = Vector2.new(0.5, 0.5)
		r.costRow.Position = UDim2.fromScale(0.5, StandBoard.ROWS.price[1] + StandBoard.ROWS.price[2] / 2)
		r.pulse = Motion.breathe(r.costRow, { peak = 1.04, period = 1.4 })
	elseif not wantPulse and r.pulse then
		r.pulse:cancel(false)
		r.pulse = nil
	end
	if r.stroke then
		r.stroke.Color = Paint.rgb(if e.highlight then T7.accent.gold.base else T7.colours.ink)
	end
	if panelEntry == e then
		BuyPanel.refresh()
	end
	e.lastKey = key
end

-- One-shot world feedback at the stand: sparkles in the accent colour and a ground ring (spec 5.3). Cosmetic, client only.
local function worldPop(e: Entry, low: boolean)
	local anchor = e.gui.Parent :: Part?
	if not anchor then
		return
	end
	local base = anchor.Position - Vector3.new(0, e.standHeight / 2, 0)
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, -e.standHeight / 2 + 1, 0)
	att.Parent = anchor
	local em = Instance.new("ParticleEmitter")
	em.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	em.Color = ColorSequence.new(Ui.rgb(T7.accent.gold.top))
	em.LightEmission = 1
	em.Lifetime = NumberRange.new(0.5, 0.6)
	em.Speed = NumberRange.new(4, 8)
	em.SpreadAngle = Vector2.new(30, 30)
	em.EmissionDirection = Enum.NormalId.Top
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	em.Rate = 0
	em.Enabled = false
	em.Parent = att
	em:Emit(if low then 8 else 16)
	task.delay(1, function()
		att:Destroy()
	end)
	if not low then
		local ring = Instance.new("Part")
		ring.Name = "StandRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
		ring.Material = Enum.Material.Neon
		ring.Color = Ui.rgb(T7.accent.gold.top)
		ring.Transparency = 0.3
		ring.Size = Vector3.new(0.2, 2, 2)
		ring.CFrame = CFrame.new(base + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = workspace
		local tw = game:GetService("TweenService"):Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.2, 8, 8), Transparency = 1 })
		tw:Play()
		tw.Completed:Once(function()
			ring:Destroy()
		end)
	end
end

local function flushBatch(force: boolean?)
	local done = BuyPanelModel.due(batch, os.clock(), force)
	if done then
		Toasts.showText("UpgradeBought", BuyPanelModel.toastText(Copy.buyPanel.toast, done), "good")
	end
end

-- want: 1, 10 or 0 (Max). Predicts at once, sends the exact count, reconciles on the reply.
local function buy(e: Entry, want: number)
	WalkUp.touch(walkState, os.clock()) -- approach11: a tap on Buy (even a refused one) keeps the panel open
	local locked = e.refs.featureId ~= nil and Locks.isLocked(e.refs.featureId)
	if locked then
		BuyPanel.deny()
		Toasts.showCode("Locked")
		return
	end
	local level = shownLevel(e)
	local n, cost = BuyPanelModel.predict(Deps.costs, e.upgrade, level, coinsLeft(e), want)
	if n < 1 then
		BuyPanel.deny()
		Motion.shake(e.refs.card, { amplitude = 6, flash = false })
		e.refs.flashingBad = os.clock() + 0.4
		e.refs.chipState = nil
		setChip(e.refs, "short")
		Toasts.showCode(if level >= e.upgrade.maxLevel then "MaxLevel" else "NotEnoughCoins")
		return
	end
	e.inflight += 1
	e.predicted = level + n
	refresh(e)
	if onLevel then
		onLevel()
	end
	BuyPanel.pop()
	Audio.play("upgradeBuy", 0.6)
	task.spawn(function()
		local res = Net.invoke("BuyUpgrade", e.upgradeId, n)
		e.inflight -= 1
		if res.ok then
			local data = res.data or {}
			local late = BuyPanelModel.add(batch, e.upgradeId, e.upgrade.displayName, data.count or n, data.newLevel or (level + n), os.clock())
			if late then
				Toasts.showText("UpgradeBought", BuyPanelModel.toastText(Copy.buyPanel.toast, late), "good")
			end
			if e.inflight == 0 then
				worldPop(e, true)
			end
		else
			-- the server said no (coins moved, or too far): drop the prediction and say why
			e.predicted = 0
			BuyPanel.deny()
			Toasts.showCode(res.code)
		end
		refresh(e)
		if onLevel then
			onLevel()
		end
	end)
	if cost > 0 then
		local cam = workspace.CurrentCamera
		local anchor = e.gui.Parent :: Part?
		if cam and anchor then
			local v, on = cam:WorldToViewportPoint(anchor.Position + e.gui.StudsOffsetWorldSpace)
			if on then
				Motion.floatText(Vector2.new(v.X, v.Y), "-" .. Format.coins(cost), T7.accent.red.top)
			end
		end
	end
end

local function panelSpec(e: Entry): BuyPanel.Spec
	return {
		key = e.upgradeId .. "@" .. tostring(e.model),
		view = function(): BuyPanel.View
			local state = ClientState.get()
			local level = shownLevel(e)
			local extra = 0
			if e.upgradeId == "PenSpace" and state and state.penCapacity then
				local base = (state.upgrades and state.upgrades.PenSpace) or 1
				extra = state.penCapacity - Deps.costs.upgradeValue(e.upgrade, base)
			end
			local v = StandInfo.compute(e.upgrade, level, coinsLeft(e), Deps.costs, extra)
			local stat = if v.isMax then Format.value(v.valueNow) .. " " .. v.unit
				else Format.value(v.valueNow) .. " > " .. Format.value(v.valueNext :: number) .. " " .. v.unit
			local of = BuyPanelModel.offers(Deps.costs, e.upgrade, level, coinsLeft(e), Copy.buyPanel.max)
			local function face(o: BuyPanelModel.Offer): BuyPanel.Face
				return { label = o.label, price = Format.coins(o.cost), ok = o.ok }
			end
			return {
				icon = STAND_ICON[e.upgradeId] or "coin",
				title = v.name .. " " .. Copy.render(Copy.stand.level, { level = v.level }),
				stat = stat,
				one = face(of.one), ten = face(of.ten), max = face(of.max),
				isMax = v.isMax,
			}
		end,
		buy = function(count: number)
			buy(e, count)
		end,
	}
end

local function updateHighlight(e: Entry, on: boolean)
	on = on and e.model:GetAttribute("FgHidden") ~= true -- clean11: never glow a stand the player cannot see
	if on and not e.highlight then
		local h = Ui.make("Highlight", {
			Name = "GoalGlow", Adornee = e.model, FillColor = Paint.rgb(T7.accent.gold.base), OutlineColor = Paint.rgb(T7.colours.white),
			FillTransparency = 0.6, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded,
		}, e.model)
		e.highlight = h
		if not e.refs.worldArrow then
			e.refs.worldArrow = WorldArrow.new("Stand")
			e.refs.worldArrow.setAt(e.refs.arrowAt)
		end
		e.refs.worldArrow.setVisible(true)
	elseif not on and e.highlight then
		e.highlight:Destroy()
		e.highlight = nil
		if e.refs.worldArrow then
			e.refs.worldArrow.destroy()
			e.refs.worldArrow = nil
		end
	end
	if e.refs.stroke then
		e.refs.stroke.Color = Paint.rgb(if on then T7.accent.gold.base else T7.colours.ink)
	end
end

local watching: { [Instance]: boolean } = {}

local function build(inst: Instance, id: string, upgrade: any, cf: CFrame, size: Vector3)
	local anchor = Ui.anchor(inst, cf.Position, "StandAnchor")
	local gui, refs = buildGui(anchor, size.Y, id)
	local e: Entry = { model = inst, upgradeId = id, upgrade = upgrade, gui = gui, refs = refs, prompt = nil, highlight = nil, busy = false,
		inflight = 0, predicted = 0, at = Vector3.zero, reach = 0, lastKey = "", full = true, standHeight = size.Y }
	local at, reach = Anchoring.promptSpec(cf.Position, size, Deps.World.StandBuyRadius)
	e.at, e.reach = Vector3.new(at.x, at.y, at.z), reach
	entries[inst] = e
	refresh(e)
	updateHighlight(e, goalUpgradeId ~= nil and goalUpgradeId == e.upgradeId)
	inst:GetAttributeChangedSignal("FgHidden"):Connect(function()
		updateHighlight(e, goalUpgradeId ~= nil and goalUpgradeId == e.upgradeId)
	end)
	inst.Destroying:Once(function()
		entries[inst] = nil
		watching[inst] = nil
		walkKeys[inst] = nil
		if panelEntry == e then
			panelEntry = nil
			BuyPanel.hide()
		end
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
				local at, reach = Anchoring.promptSpec(cf.Position, size, Deps.World.StandBuyRadius)
				e.at, e.reach = Vector3.new(at.x, at.y, at.z), reach
				e.standHeight = size.Y
				e.gui.StudsOffsetWorldSpace = Vector3.new(0, StandBoard.centreOffset(size.Y, e.full), 0)
				e.refs.arrowAt = cf.Position + Vector3.new(0, StandBoard.centreOffset(size.Y, true) + StandBoard.FULL.h / 2 + 0.6, 0)
				if e.refs.worldArrow then
					e.refs.worldArrow.setAt(e.refs.arrowAt)
				end
			end
		end
	end)
end

function Stands.getModel(upgradeId: string): Instance?
	-- the nearest: the hub's shared set or an island's outpost
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local from = if root and root:IsA("BasePart") then root.Position else Vector3.zero
	local best: Instance?, bestD = nil, math.huge
	for _, e in entries do
		if e.upgradeId == upgradeId then
			local d = (e.at - from).Magnitude
			if d < bestD then
				best, bestD = e.model, d
			end
		end
	end
	return best
end

-- Stands for one upgrade the player could walk to: their own plot's, and every outpost stand. Other players'
-- plots are left out. Position is the stand's anchor.
function Stands.candidates(upgradeId: string, plotIndex: any): { any }
	local out: { any } = {}
	local plots = Deps.World.Folders.Plots
	for inst, e in entries do
		if e.upgradeId == upgradeId then
			local anchor = e.gui.Parent :: BasePart?
			if anchor then
				local plot = inst:FindFirstAncestor(plots)
				local outpost = plot == nil
				local mine = true
				if plot ~= nil and type(plotIndex) == "number" then
					local owner = inst
					while owner.Parent ~= nil and owner.Parent ~= plot do
						owner = owner.Parent :: Instance
					end
					mine = owner.Name == "Plot" .. tostring(plotIndex)
				end
				if mine then
					table.insert(out, { key = inst, x = anchor.Position.X, z = anchor.Position.Z, outpost = outpost })
				end
			end
		end
	end
	return out
end

function Stands.onLevel(fn: () -> ())
	onLevel = fn
end

function Stands.setGoalStand(upgradeId: string?)
	goalUpgradeId = upgradeId
	for _, e in entries do
		updateHighlight(e, upgradeId ~= nil and e.upgradeId == upgradeId)
	end
end

-- HUD rects (viewport px) a board must never sit on: the coin plate (UI.client wires Hud.plateRects in).
local avoidFn: (() -> { StandBoard.Rect })? = nil
function Stands.setAvoid(fn: (() -> { StandBoard.Rect })?)
	avoidFn = fn
end

-- The board's on-screen rect: its centre and two corners projected (billboards face the camera).
local function boardRect(cam: Camera, e: Entry): StandBoard.Rect?
	local anchor = e.gui.Parent :: Part?
	if not anchor then
		return nil
	end
	local size = StandBoard.size(e.full)
	local c = anchor.Position + e.gui.StudsOffsetWorldSpace
	local half = cam.CFrame.RightVector * (size.w / 2) + cam.CFrame.UpVector * (size.h / 2)
	local a, onA = cam:WorldToViewportPoint(c - half)
	local b, onB = cam:WorldToViewportPoint(c + half)
	if not onA and not onB then
		return nil
	end
	local x0, x1 = math.min(a.X, b.X), math.max(a.X, b.X)
	local y0, y1 = math.min(a.Y, b.Y), math.max(a.Y, b.Y)
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- The level my stand shows for upgradeId (prediction aware): StandSigns draws the world board from it.
function Stands.levelFor(upgradeId: string): number
	for _, e in entries do
		if e.upgradeId == upgradeId and e.inflight > 0 then
			return shownLevel(e)
		end
	end
	local state = ClientState.get()
	return (state and state.upgrades and state.upgrades[upgradeId]) or 1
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
		-- the buy panel: the nearest stand in reach opens it, walking away closes it. approach11: through the WalkUp
		-- rule (open at the reach, close only 6 studs further out after 0.4 s and not while buying), so a player on the
		-- edge of the reach no longer sees it blink open and shut every 0.15 s.
		if root and root:IsA("BasePart") then
			local targets: { [string]: WalkUp.Target } = {}
			local byKey: { [string]: Entry } = {}
			for inst, e in entries do
				-- pass 11: a stand for a feature the player has not unlocked is absent (StandGate hides it)
				if e.model:GetAttribute("FgHidden") ~= true then
					local key = walkKey(inst)
					targets[key] = { d = (e.at - root.Position).Magnitude, r = e.reach }
					byKey[key] = e
				end
			end
			local act = WalkUp.step(walkState, os.clock(), targets, true, false)
			if act then
				local near = if act.kind == "close" then nil else byKey[act.key]
				if near ~= panelEntry then
					if panelEntry then
						flushBatch(true)
					end
					panelEntry = near
					if near then
						BuyPanel.show(panelSpec(near))
					else
						BuyPanel.hide()
					end
				end
			elseif walkState.current == nil and panelEntry then
				-- the stand went away (hidden or streamed out) while its panel was open
				flushBatch(true)
				panelEntry = nil
				BuyPanel.hide()
			end
		end
		local focus = StandBoard.pickFocus(dists)
		local cam = workspace.CurrentCamera
		for _, e in entries do
			setMode(e, e == focus)
			local d = dists[e]
			if d then
				local nx: number? = nil
				if cam and not e.full then
					local v, on = cam:WorldToViewportPoint((e.gui.Parent :: Part).Position + e.gui.StudsOffsetWorldSpace)
					if on and cam.ViewportSize.X > 0 then
						nx = v.X / cam.ViewportSize.X
					end
				end
				-- clean11: a hidden stand (StandGate) never brings its board back, and the stand whose buy card is
				-- open shows none (the card says the same; up close the board rose into the top HUD)
				local on = StandBoard.shown(d, e.full, nx) and e.model:GetAttribute("FgHidden") ~= true and e ~= panelEntry and not CinematicState.stage()
				if on and cam then
					-- QA3: never clipped by the screen edge (it read as a stray dark board at the spawn view)
					local r0 = boardRect(cam, e)
					if r0 == nil or not StandBoard.inView(r0, cam.ViewportSize.X, cam.ViewportSize.Y) then
						on = false
					end
				end
				if on and cam and avoidFn then
					local rect = boardRect(cam, e)
					local avoid = avoidFn()
					if rect and avoid and #avoid > 0 then
						on = StandBoard.clearOfHud(rect, avoid, StandBoard.HUD_GAP)
					end
				end
				e.gui.Enabled = on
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
		flushBatch(false)
		for _, e in entries do
			refresh(e, true) -- affordability follows the interpolated coins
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
