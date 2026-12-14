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
local Toasts = require(UI:WaitForChild("Toasts"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local R = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Retention4")) :: any
local RC = require(script.Parent.RetentionCopy)

local GoalsPanel = {}

local C = Theme.colours :: any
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
	Motion.confetti(centre, 22, { Theme.grad.gold.top, Theme.grad.good.top, C.white })
	if coins and coins > 0 then
		Audio.play("coinBurst", 0.8)
		local target = Hud.coinsTarget()
		if target then
			Motion.flyFrom(btn, target, "coin", 10)
		end
		Motion.floatText(centre, "+" .. Format.coins(coins), Theme.grad.gold.top, { size = 30 })
	end
	if xp and xp > 0 then
		task.delay(0.25, function()
			Motion.floatText(centre + Vector2.new(0, 34), "+" .. tostring(xp) .. " XP", Theme.grad.good.top, { size = 22 })
		end)
	end
end

-- One row: title, progress bar with "have/need", reward line, Claim button (good, breathing when ready).
local function makeRow(parent: Instance, order: number, spec: { title: string, have: number, need: number, reward: string, ready: boolean, claimed: boolean, locked: boolean?, onClaim: ((btn: GuiObject, row: GuiObject) -> ())? }): GuiObject
	local holder, face = Ui.surface({ Name = "Row" .. order, Size = UDim2.new(1, -8, 0, 84), radius = Theme.radius.normal, elevation = 1, fill = if spec.ready then "surface" else "sunk", stroke = Theme.stroke.thin, LayoutOrder = order }, parent)
	Ui.text({ Name = "Title", text = spec.title, font = "heavy", type = "bodyL", align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -150, 0, 26), Position = UDim2.fromOffset(14, 8), fit = true, ZIndex = 5 }, face)
	local bar = Ui.progress(face, { height = 12, variant = if spec.claimed then "gold" else "good", stripes = spec.ready, ratio = 0, stroke = Theme.stroke.thin })
	bar.frame.Position = UDim2.fromOffset(14, 40)
	bar.frame.Size = UDim2.new(1, -170, 0, 12)
	bar.frame.ZIndex = 5
	local ratio = if spec.need > 0 then math.clamp(spec.have / spec.need, 0, 1) else 1
	bar.set(if spec.claimed then 1 else ratio, true)
	Ui.text({ Name = "Count", text = Format.coins(math.min(spec.have, spec.need)) .. "/" .. Format.coins(spec.need), font = "heavy", size = 12, colour = C.muted, outline = false, align = Enum.TextXAlignment.Right, Size = UDim2.new(0, 90, 0, 14), Position = UDim2.new(1, -250, 0, 56), ZIndex = 5 }, face)
	Ui.text({ Name = "Reward", text = spec.reward, font = "heavy", size = 13, colour = Theme.grad.gold.top, outline = false, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -260, 0, 16), Position = UDim2.fromOffset(14, 58), fit = true, ZIndex = 5 }, face)
	local label = if spec.claimed then RC.panel.claimed elseif spec.locked then RC.panel.locked else RC.panel.claim
	local btn: any
	btn = Ui.button({
		Name = "Claim", label = label, variant = if spec.ready then "good" elseif spec.claimed then "neutral" else "disabled",
		width = 124, height = 56, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), size = 18,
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
		Motion.breathe(btn, { glow = Theme.grad.good.top, period = 0.8 })
		Motion.shine(btn, { period = 2.6 })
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
			Motion.floatText(btn.AbsolutePosition, RC.level.point, Theme.grad.good.top, { size = 24 })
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
		local t = Ui.text({ Name = "Locked", text = Locks.text("WeeklyQuests"), type = "bodyL", colour = C.muted, Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent)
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
	table.insert(out, Ui.text({ Name = "Resets", text = Copy.render(RC.panel.resetsIn, { time = Format.away(math.max(0, R.nextWeekAt(os.time()) - os.time())) }), size = 13, colour = C.muted, outline = false, Size = UDim2.new(1, -16, 0, 22), LayoutOrder = order }, parent))
	return out
end

local function setRows(state: any, parent: Instance)
	local out = {}
	if not GoalsPanel.setsOpen then
		table.insert(out, Ui.text({ Name = "Pending", text = RC.panel.setPending, type = "bodyL", colour = C.muted, Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent))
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
		table.insert(out, Ui.text({ Name = "Empty", text = RC.panel.noSets, type = "bodyL", colour = C.muted, Size = UDim2.new(1, -16, 0, 60), LayoutOrder = 1, wrapped = true }, parent))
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
local function build()
	local player = Players.LocalPlayer
	local sg = Instance.new("ScreenGui")
	sg.Name = "SplatGoals"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 21
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Enabled = false
	sg.Parent = player:WaitForChild("PlayerGui")
	gui = sg
	backdrop = Ui.make("TextButton", { Name = "Backdrop", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, sg)
	backdrop.Activated:Connect(function()
		GoalsPanel.close()
	end)
	local w = Ui.make("CanvasGroup", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 560), BackgroundTransparency = 1 }, sg)
	window = w
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(560, 620) }, w)
	local _, face = Ui.surface({ Name = "Face", Size = UDim2.new(1, -16, 1, -16), Position = UDim2.fromOffset(8, 8), radius = Theme.radius.large, elevation = 3, fill = "surface", stroke = Theme.stroke.thick }, w)
	Ui.text({ Name = "Title", text = RC.panel.title, type = "title", font = "heavy", Size = UDim2.new(1, -90, 0, 44), Position = UDim2.fromOffset(18, 10), align = Enum.TextXAlignment.Left, fit = true, ZIndex = 5 }, face)
	Ui.closeButton(face, function()
		GoalsPanel.close()
	end)
	local tabHolder = Ui.make("Frame", { Name = "TabHolder", BackgroundTransparency = 1, Size = UDim2.new(1, -36, 0, 56), Position = UDim2.fromOffset(18, 58), ZIndex = 5 }, face)
	tabs = Ui.tabs(tabHolder, RC.panel.tabs, function(i: number)
		local dir = if i > tab then 1 else -1
		tab = i
		Audio.play("uiClick", 0.5)
		Motion.swap(body, dir, GoalsPanel.render)
	end)
	local list = Ui.make("ScrollingFrame", {
		Name = "Body", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -24, 1, -134), Position = UDim2.fromOffset(12, 124),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ZIndex = 5,
	}, face)
	Ui.make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, list)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, list)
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

function GoalsPanel.open(tabIndex: number?)
	if not gui then
		build()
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
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1024, 768)
	window.Size = UDim2.fromOffset(math.min(560, vp.X - 24), math.min(620, vp.Y - 60))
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
