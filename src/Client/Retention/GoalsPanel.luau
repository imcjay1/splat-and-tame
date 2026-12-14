--!strict
-- The Goals panel (pass 4 retention): Milestones, Weekly and Index Sets tabs, each row with progress and a Claim
-- button. A claim punches the row, bursts confetti, flies coins to the counter and ticks the reward up. Own
-- ScreenGui (DisplayOrder 21: above the panels at 20, under the popups at 22) so it needs no Panels registration.
-- Roblox runtime; the numbers come from Logic/Retention4 on the same state the server checks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Copy = require(UI:WaitForChild("Copy"))
local Deps = require(UI:WaitForChild("Deps"))
local Format = require(UI:WaitForChild("Format"))
local Hud = require(UI:WaitForChild("Hud"))
local Locks = require(UI:WaitForChild("Locks"))
local Motion = require(UI:WaitForChild("Motion"))
local Cursor = require(UI:WaitForChild("Cursor")) -- pass 7: the pointer is free and visible while this is open
local Theme = require(UI:WaitForChild("Theme"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Kit7 = require(UI:WaitForChild("Kit7"))
local Toasts = require(UI:WaitForChild("Toasts"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local R = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
local RC = require(script.Parent.RetentionCopy)

local GoalsPanel = {}

local C = Theme.colours :: any
local T7 = Theme7
local Config = Deps.Config
local Net = Deps.Net
local Ret = Config.Retention
local SHINY = Config.RarityTables.shinyFinishId or "WetPaint"
local GOLD = Config.RarityTables.goldFinishId or "Prism"
GoalsPanel.shinyOrBetter = { [SHINY] = true, [GOLD] = true, Aurora = true, Stormglass = true }

local gui: ScreenGui? = nil
local backdrop: any = nil
local window: any = nil
local body: any = nil
local tabs: any = nil
local tab = 1
local isOpen = false
local busy: { [string]: boolean } = {}
local disconnects: { () -> () } = {}

------------------------------------------------------------------------ models
-- Every claimable thing the panel knows about, counted (for the HUD badge and the goal chip).
function GoalsPanel.counts(state: any): { milestones: number, weekly: number, sets: number }
	local list = R.milestones(Ret, R.milestoneCounts(state, GoalsPanel.shinyOrBetter), state.milestones or {})
	local weekly = 0
	if not Locks.isLocked("WeeklyQuests") and type(state.weekly) == "table" then
		local w = R.weeklyNormalise(state.weekly, os.time())
		for _, row in R.weeklyRows(Ret, w) do
			if row.ready then
				weekly += 1
			end
		end
		if R.weeklyChestReady(Ret, w) then
			weekly += 1
		end
	end
	local sets = 0
	if GoalsPanel.setsOpen and not Locks.isLocked("Index") then
		for _, isl in Config.Islands do
			for _, s in R.indexSetSteps(Ret, Config.Creatures, isl.id, state.index or {}, state.indexRewards or {}, SHINY, GOLD) do
				if s.ready then
					sets += 1
				end
			end
		end
	end
	return { milestones = R.readyMilestones(list), weekly = weekly, sets = sets }
end
-- Index set claims stay closed on the server until Data's income maths knows the step keys; the client learns that
-- from the first NotReady { reason = "Pending" } and stops badging them.
GoalsPanel.setsOpen = true

------------------------------------------------------------------------ rows
local function fmt(_: string, v: any): string
	if type(v) == "number" then
		return Format.coins(v)
	end
	return tostring(v)
end

local function celebrateClaim(btn: GuiObject, row: GuiObject, coins: number?, xp: number?)
	Audio.play("goalDone", 0.7)
	local centre = btn.AbsolutePosition + btn.AbsoluteSize / 2
	Motion.punch(row, 0.08)
	Motion.confetti(centre, 22, { T7.accent.gold.top, T7.accent.green.top, C.white })
	if coins and coins > 0 then
		Audio.play("coinBurst", 0.8)
		local target = Hud.coinsTarget()
		if target then
			Motion.flyFrom(btn, target, "coin", 10)
		end
		Motion.floatText(centre, "+" .. Format.coins(coins), T7.accent.gold.top, { size = 30 })
	end
	if xp and xp > 0 then
		task.delay(0.25, function()
			Motion.floatText(centre + Vector2.new(0, 34), "+" .. tostring(xp) .. " XP", T7.accent.green.top, { size = 22 })
		end)
	end
end

-- One goal card, like a quest card (brand section 6, Goals is teal): a white card with the tab's 3D icon in a teal
-- tile, the goal in ink, a striped teal bar with the count, the reward in a gold chip, and Claim in place (the one
-- green button when ready; a flat "Done" well once claimed; the locked grey block when it cannot be reached yet).
local TAB_ICON = { "star", "quests", "index" }
local function makeRow(parent: Instance, order: number, spec: { title: string, have: number, need: number, reward: string, ready: boolean, claimed: boolean, locked: boolean?, onClaim: ((btn: GuiObject, row: GuiObject) -> ())? }): GuiObject
	local form = Ui.form()
	local h = if form == "phone" then 76 else 88
	local holder, face = Ui.surface({ Name = "Row" .. order, Size = UDim2.new(1, -8, 0, h), radius = T7.radius.card, elevation = 2, fill = "card", stroke = T7.outline.normal, LayoutOrder = order }, parent)
	-- icon tile
	local tileSize = h - 20
	local _, tile = Ui.surface({ Name = "Tile", Size = UDim2.fromOffset(tileSize, tileSize), Position = UDim2.fromOffset(10, 8), radius = T7.radius.button, elevation = 1, fill = if spec.claimed then "well" else "teal", ZIndex = 4 }, face)
	local ic = Ui.icon(TAB_ICON[tab] or "goals", math.floor(tileSize * 0.72), nil, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 6
	local textX = tileSize + 22
	local btnW = if form == "phone" then 104 else 124
	Ui.text({ Name = "Title", text = spec.title, type = "heading", ink = true, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -(textX + btnW + 24), 0, 26), Position = UDim2.fromOffset(textX, 6), fit = true, ZIndex = 5 }, face)
	-- striped teal bar, the count centred in it
	local bar = Ui.progress(face, { height = T7.pick(T7.component.progress.height, form), variant = if spec.claimed then "gold" else "teal", stripes = not spec.claimed, ratio = 0 })
	bar.frame.Position = UDim2.fromOffset(textX, 36)
	bar.frame.Size = UDim2.new(1, -(textX + btnW + 24 + 96), 0, T7.pick(T7.component.progress.height, form))
	bar.frame.ZIndex = 5
	local ratio = if spec.need > 0 then math.clamp(spec.have / spec.need, 0, 1) else 1
	bar.set(if spec.claimed then 1 else ratio, true)
	Ui.text({ Name = "Count", text = Format.coins(math.min(spec.have, spec.need)) .. " / " .. Format.coins(spec.need), type = "label", ink = true, align = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 7 }, bar.frame)
	-- the reward chip, gold, to the right of the bar
	local chipHolder = Ui.chip({ Name = "Reward", text = spec.reward, variant = "gold", icon = "coin", width = 92 + 0, height = T7.pick(T7.component.chip.height, form) }, face)
	chipHolder.AnchorPoint = Vector2.new(1, 0)
	chipHolder.Position = UDim2.new(1, -(btnW + 20), 0, 32)
	chipHolder.Size = UDim2.fromOffset(math.min(180, math.max(92, #spec.reward * 7 + 40)), T7.pick(T7.component.chip.height, form))
	chipHolder.ZIndex = 5
	local label = if spec.claimed then RC.panel.claimed elseif spec.locked then RC.panel.locked else RC.panel.claim
	local btn: any
	btn = Ui.button({
		Name = "Claim", label = label, variant = if spec.ready then "primary" elseif spec.claimed then "quiet" else "locked",
		width = btnW, height = math.max(48, h - 24), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -2),
		icon = if spec.claimed then "check" elseif not spec.ready then "lock" else nil, iconSize = 22,
		onClick = function()
			if spec.ready and spec.onClaim then
				spec.onClaim(btn, holder)
			else
				Motion.shake(face, { amplitude = 4 })
				Audio.play("denied", 0.5)
			end
		end,
	}, face)
	if spec.ready then
		-- the one thing to do here breathes (brand 7: one breathing element per region)
		Motion.breathe(btn, { glow = T7.accent.green.top, period = 0.8 })
	end
	return holder
end

------------------------------------------------------------------------ claims
local function claim(key: string, remote: string, args: { any }, btn: GuiObject, row: GuiObject)
	if busy[key] then
		return
	end
	busy[key] = true
	local res = Net.invoke(remote, table.unpack(args))
	busy[key] = nil
	if res and res.ok then
		local d = res.data or {}
		celebrateClaim(btn, row, d.coins, d.xp)
		if d.points then
			Motion.floatText(btn.AbsolutePosition, RC.level.point, T7.accent.green.top, { size = 24 })
		end
	else
		local code = if res then res.code else "Invalid"
		if remote == "ClaimIndexSet" and res and type(res.data) == "table" and res.data.reason == "Pending" then
			GoalsPanel.setsOpen = false
		end
		Motion.shake(row, { amplitude = 5 })
		Toasts.showCode(code)
	end
	task.defer(GoalsPanel.render)
end

------------------------------------------------------------------------ tabs
local function milestoneRows(state: any, parent: Instance)
	local list = R.milestones(Ret, R.milestoneCounts(state, GoalsPanel.shinyOrBetter), state.milestones or {})
	local order = 0
	-- ready ones first, then the next goal of each track
	local shown: { [string]: boolean } = {}
	local rows = {}
	for _, m in list do
		if m.ready then
			table.insert(rows, m)
			shown[m.id] = true
		end
	end
	for _, m in R.milestoneFronts(list) do
		if not shown[m.id] then
			table.insert(rows, m)
		end
	end
	local gate = GoalsPanel.gateCoins(state)
	local out = {}
	for _, m in rows do
		order += 1
		local coins = math.floor(gate * m.gateFraction)
		table.insert(out, makeRow(parent, order, {
			title = Copy.render((RC.milestones :: any)[m.track], { n = m.need }, fmt), have = m.have, need = m.need,
			reward = Copy.render(RC.panel.reward, { coins = coins, xp = m.xp }, fmt), ready = m.ready, claimed = m.claimed,
			onClaim = function(btn, row)
				claim("m:" .. m.id, "ClaimMilestone", { m.id }, btn, row)
			end,
		}))
	end
	return out
end

local function weeklyRows(state: any, parent: Instance)
	local out = {}
	if Locks.isLocked("WeeklyQuests") then
		local t = Ui.text({ Name = "Locked", text = Locks.text("WeeklyQuests"), type = "bodyL", ink = "soft", Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent)
		table.insert(out, t)
		return out
	end
	local w = R.weeklyNormalise(state.weekly or {}, os.time())
	local gate = GoalsPanel.gateCoins(state)
	local each = Ret.weekly.eachReward
	local order = 0
	for _, row in R.weeklyRows(Ret, w) do
		order += 1
		table.insert(out, makeRow(parent, order, {
			title = Copy.render((RC.weekly :: any)[row.id] or row.id, { n = row.target }, fmt), have = row.progress, need = row.target,
			reward = Copy.render(RC.panel.reward, { coins = math.floor(gate * each.gateFraction), xp = each.xp }, fmt),
			ready = row.ready, claimed = row.claimed,
			onClaim = function(btn, r)
				claim("w:" .. row.id, "ClaimWeekly", { row.id }, btn, r)
			end,
		}))
	end
	local done = 0
	for _, o in Ret.weekly.objectives do
		if w.claimed[o.id] then
			done += 1
		end
	end
	order += 1
	table.insert(out, makeRow(parent, order, {
		title = RC.panel.chest, have = done, need = #Ret.weekly.objectives,
		reward = Copy.render(RC.panel.chestBody, { n = Ret.weekly.chest.goldOneIn }), ready = R.weeklyChestReady(Ret, w), claimed = w.claimed.Chest == true,
		onClaim = function(btn, r)
			claim("w:Chest", "ClaimWeekly", { "Chest" }, btn, r)
		end,
	}))
	order += 1
	table.insert(out, Ui.text({ Name = "Resets", text = Copy.render(RC.panel.resetsIn, { time = Format.away(math.max(0, R.nextWeekAt(os.time()) - os.time())) }), size = 13, ink = "soft", outline = false, Size = UDim2.new(1, -16, 0, 22), LayoutOrder = order }, parent))
	return out
end

local function setRows(state: any, parent: Instance)
	local out = {}
	if not GoalsPanel.setsOpen then
		table.insert(out, Ui.text({ Name = "Pending", text = RC.panel.setPending, type = "bodyL", ink = "soft", Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent))
		return out
	end
	local order = 0
	for _, isl in Config.Islands do
		local steps = R.indexSetSteps(Ret, Config.Creatures, isl.id, state.index or {}, state.indexRewards or {}, SHINY, GOLD)
		-- one row per island: the first step not claimed
		for _, s in steps do
			if not s.claimed then
				order += 1
				local reward = if s.bonus.coins then Copy.render(RC.panel.setReward, { percent = Format.percent(s.bonus.coins) })
					elseif s.bonus.luck then Copy.render(RC.panel.setLuck, { percent = Format.percent(s.bonus.luck) })
					else Copy.render(RC.panel.setDamage, { percent = Format.percent(s.bonus.paintDamage or 0) })
				table.insert(out, makeRow(parent, order, {
					title = Copy.render((RC.sets :: any)[s.step], { island = isl.displayName }), have = s.have, need = s.need,
					reward = reward, ready = s.ready, claimed = false,
					onClaim = function(btn, r)
						claim("s:" .. isl.id .. s.step, "ClaimIndexSet", { isl.id, s.step }, btn, r)
					end,
				}))
				break
			end
		end
		if order >= 4 then
			break
		end
	end
	if order == 0 then
		table.insert(out, Ui.text({ Name = "Empty", text = RC.panel.noSets, type = "bodyL", ink = "soft", Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent))
	end
	return out
end

-- Coins of the next gate (the rewards are shares of it); the gate sign's own number.
function GoalsPanel.gateCoins(state: any): number
	local nextOrder = math.min((state.highestStage or 1) + 1, #Config.Stages)
	local st = Deps.stages.byOrder[nextOrder]
	if st then
		for _, req in st.gate or {} do
			if req.kind == "Coins" and type(req.amount) == "number" then
				return req.amount
			end
		end
	end
	return 100
end

------------------------------------------------------------------------ build and render
local root: Frame? = nil
local rootScale: UIScale? = nil
local face: any = nil

-- Lays the window out on the Paintbox panel shell (Kit7.shell and Kit7.bands): phones 90 x 82 percent under the top
-- bar row, tablet and PC centred; the teal header slab from the kit with the close button inside it, a teal tab row,
-- one scrolling well.
local function layout()
	local r, sc = root, rootScale
	if not r or not sc or not window then
		return
	end
	local info = Ui.info
	local scale = if info then info.scale else 1
	local vw, vh = if info then info.viewW else 844, if info then info.viewH else 390
	local form = if info then info.form else "phone"
	sc.Scale = scale
	r.Size = UDim2.fromScale(1 / scale, 1 / scale)
	local shell = Kit7.shell(form, vw, vh, scale, if info then info.margin else nil)
	window.Position = UDim2.fromOffset(shell.x + shell.w / 2, shell.y + shell.h / 2)
	window.Size = UDim2.fromOffset(shell.w, shell.h)
	return shell
end

local function build()
	local player = Players.LocalPlayer
	local sg = Instance.new("ScreenGui")
	sg.Name = "SplatGoals"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = false
	sg.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	sg.DisplayOrder = 21
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Enabled = false
	sg.Parent = player:WaitForChild("PlayerGui")
	gui = sg
	-- the scrim: ink at 45 percent (brand 4.2)
	backdrop = Ui.make("TextButton", { Name = "Backdrop", Text = "", AutoButtonColor = false, BackgroundColor3 = Ui.rgb(T7.colours.scrim), BackgroundTransparency = 0.55, Size = UDim2.fromScale(3, 3), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0 }, sg)
	backdrop.Activated:Connect(function()
		GoalsPanel.close()
	end)
	local r = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, sg)
	root = r
	rootScale = Ui.make("UIScale", { Scale = 1 }, r)
	local w = Ui.make("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(540, 440), BackgroundTransparency = 1 }, r)
	window = w
	local shell = layout() :: any
	local bands = Kit7.bands(shell, true, false)
	local _, f = Ui.surface({ Name = "Face", Size = UDim2.fromScale(1, 1), radius = T7.radius.panel, elevation = 3, fill = "paper", gloss = false }, w)
	face = f
	f.ClipsDescendants = true
	Ui.header(f, "goals", RC.panel.title, "goals", { height = shell.header, closeSpace = shell.close + shell.closeInset })
	local close = Ui.closeButton(f, function()
		GoalsPanel.close()
	end, shell.close)
	local closeHolder = close.Parent :: GuiObject
	closeHolder.AnchorPoint = Vector2.zero
	closeHolder.Position = UDim2.fromOffset(bands.closeX, bands.closeY)
	closeHolder.ZIndex = 6
	local tabHolder = Ui.make("Frame", { Name = "TabHolder", BackgroundTransparency = 1, Size = UDim2.fromOffset(bands.tabsW, bands.tabsH), Position = UDim2.fromOffset(bands.tabsX, bands.tabsY), ZIndex = 5 }, f)
	local specs = {}
	for i, label in RC.panel.tabs do
		specs[i] = { label = label, icon = TAB_ICON[i] }
	end
	tabs = Ui.tabs(tabHolder, specs, function(i: number)
		local dir = if i > tab then 1 else -1
		tab = i
		Audio.play("uiClick", 0.5)
		Motion.swap(body, dir, GoalsPanel.render)
	end, { accent = "teal", height = shell.tabs })
	local _, wellFace = Ui.well({ Name = "Well", Size = UDim2.fromOffset(bands.contentW, bands.contentH), Position = UDim2.fromOffset(bands.contentX, bands.contentY), ZIndex = 4 }, f)
	local list = Ui.make("ScrollingFrame", {
		Name = "Body", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = Ui.rgb(T7.colours.inkFaint), ZIndex = 5,
	}, wellFace)
	Ui.make("UIListLayout", { Padding = UDim.new(0, shell.gap), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, list)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10) }, list)
	body = list
end

local lastRender = 0
function GoalsPanel.render()
	if not isOpen or not body then
		return
	end
	lastRender = os.clock()
	local state = ClientState.get()
	if not state then
		return
	end
	for _, c in body:GetChildren() do
		if c:IsA("GuiObject") then
			Motion.cancelAll(c)
			c:Destroy()
		end
	end
	local rows = if tab == 1 then milestoneRows(state, body) elseif tab == 2 then weeklyRows(state, body) else setRows(state, body)
	if GoalsPanel.firstRender then
		GoalsPanel.firstRender = false
		Motion.entrance(rows, { step = 0.05, cap = 6 })
	end
end
GoalsPanel.firstRender = true

-- The layout the window was built for; a change (rotation, a resize) rebuilds it on the next open.
local builtFor = ""
local function layoutKey(): string
	local info = Ui.info
	return if info then string.format("%s:%d:%d", info.form, info.viewW, info.viewH) else "none"
end

function GoalsPanel.open(tabIndex: number?)
	if gui and not isOpen and builtFor ~= layoutKey() then
		(gui :: ScreenGui):Destroy()
		gui = nil
	end
	if not gui then
		build()
		builtFor = layoutKey()
	end
	if isOpen then
		return
	end
	isOpen = true
	Cursor.hold("goals")
	tab = tabIndex or tab
	tabs.select(tab, false)
	local sg = gui :: ScreenGui
	sg.Enabled = true
	layout()
	Audio.play("uiOpen", 0.6)
	Motion.open(window, { backdrop = backdrop, blur = true })
	GoalsPanel.firstRender = true
	GoalsPanel.render()
	for _, path in { "milestones", "weekly", "indexRewards", "stats", "index", "pen" } do
		table.insert(disconnects, ClientState.onChanged(path, function()
			-- coalesce: a tame changes stats, index and pen in one patch
			if os.clock() - lastRender > 0.2 then
				task.defer(GoalsPanel.render)
			end
		end))
	end
end

function GoalsPanel.close()
	if not isOpen then
		return
	end
	isOpen = false
	Cursor.release("goals")
	for _, d in disconnects do
		d()
	end
	disconnects = {}
	Audio.play("uiClose", 0.5)
	Motion.close(window, function()
		if not isOpen and gui then
			gui.Enabled = false
		end
	end, { backdrop = backdrop, blur = true })
end

function GoalsPanel.isOpen(): boolean
	return isOpen
end

return GoalsPanel
