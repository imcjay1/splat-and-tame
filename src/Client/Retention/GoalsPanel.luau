--!strict
-- The Goals panel (pass 4 retention): Milestones, Weekly and Index Sets tabs, each row with progress and a Claim
-- button. A claim punches the row, bursts confetti, flies coins to the counter and ticks the reward up. It is a
-- Panels module ("goals"), registered on first use (see host() below).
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
local Theme = require(UI:WaitForChild("Theme"))
local Kit7 = require(UI:WaitForChild("Kit7"))
local Theme7 = require(UI:WaitForChild("Theme7"))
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

local body: any = nil
local tab = 1
local busy: { [string]: boolean } = {}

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
-- One ui7 icon per row (QA ui7 round 2, N21 m1: every row wore the same star). Keys from Shared/Ui/Icons7.
GoalsPanel.ROW_ICON = {
	tames = "tame", species = "index", shinies = "shiny", stars = "star",
	WeekTames = "tame", WeekQuests = "quests", WeekStages = "gate", WeekFuse = "fuse", WeekLogin = "daily", Chest = "chest",
	Starter = "island", Shiny = "shiny", Gold = "golden",
} :: { [string]: string }

local function makeRow(parent: Instance, order: number, spec: { title: string, have: number, need: number, reward: string, rewards: { { icon: string, text: string } }?, ready: boolean, claimed: boolean, locked: boolean?, icon: string?, onClaim: ((btn: GuiObject, row: GuiObject) -> ())? }): GuiObject
	local form = Ui.form()
	local h = if form == "phone" then 76 else 88
	-- a list slot as tall as the row DRAWS (owner's spacing rule): rows are 12 px apart on their outlines
	local slot = Ui.slot(parent, h, Kit7.bleed("card"), order, "RowSlot")
	local holder, face = Ui.surface({ Name = "Row" .. order, Size = UDim2.new(1, 0, 0, h), radius = T7.radius.card, elevation = 2, edge = T7.component.card.edge, fill = "card", stroke = T7.outline.normal }, slot)
	-- icon tile
	local tileSize = h - 20
	local _, tile = Ui.surface({ Name = "Tile", Size = UDim2.fromOffset(tileSize, tileSize), Position = UDim2.fromOffset(10, 8), radius = T7.radius.button, elevation = 1, fill = if spec.claimed then "well" else "teal", ZIndex = 4 }, face)
	local ic = Ui.icon(spec.icon or TAB_ICON[tab] or "goals", math.floor(tileSize * 0.72), nil, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 6
	local textX = tileSize + 22
	local btnW = if form == "phone" then 104 else 124
	Ui.text({ Name = "Title", text = spec.title, type = "heading", ink = true, align = Enum.TextXAlignment.Left, Size = UDim2.new(1, -(textX + btnW + 24), 0, 26), Position = UDim2.fromOffset(textX, 6), fit = true, ZIndex = 5 }, face)
	-- Polish 8 (A4, A10, Goals 1): an unfinished goal has NO button and no long bar. Its progress is the `progress`
	-- button state (a face that fills in teal, the count as its label), which becomes the green Claim when the goal
	-- is done. The reward chip sits under the title. A claimed row shows a quiet "Done" with a tick.
	local chipH = T7.pick(T7.component.chip.height, form)
	-- rewards as an icon and a number each ("[coin] 360  [xp] 100"), never a sentence (polish 8, Goals 2; A2)
	local cx = textX
	for i, r in spec.rewards or { { icon = "coin", text = spec.reward } } do
		local cw = math.min(200, math.max(64, #r.text * 9 + 44))
		local chipHolder = Ui.chip({ Name = "Reward" .. i, text = r.text, variant = "gold", icon = r.icon, width = cw, height = chipH }, face)
		chipHolder.Position = UDim2.fromOffset(cx, 36)
		chipHolder.ZIndex = 5
		cx += cw + 8
	end
	local slotH = math.max(48, h - 28)
	local count = Format.coins(math.min(spec.have, spec.need)) .. " / " .. Format.coins(spec.need)
	local btn: any
	if spec.ready or spec.claimed then
		btn = Ui.button({
			Name = "Claim", label = if spec.claimed then RC.panel.claimed else RC.panel.claim, variant = if spec.ready then "primary" else "quiet",
			width = btnW, height = slotH, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -2),
			icon = if spec.claimed then "check" else nil, iconSize = 22,
			onClick = function()
				if spec.ready and spec.onClaim then
					spec.onClaim(btn, holder)
				end
			end,
		}, face)
	else
		local pw = if form == "phone" then 150 else 200
		local state = Ui.stateButton(face, {
			state = "progress", Name = "Progress", width = pw, height = slotH, ramp = "teal", text = count,
			ratio = if spec.need > 0 then math.clamp(spec.have / spec.need, 0, 1) else 0,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, -2), ZIndex = 5,
			onClick = function()
				Motion.shake(face, { amplitude = 4 })
				Audio.play("denied", 0.5)
			end,
		})
		btn = state.face
	end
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
	rows = Kit7.sortGoals(rows) -- claimable first, then the nearest to done (polish 8, Goals 4)
	for _, m in rows do
		order += 1
		local coins = math.floor(gate * m.gateFraction)
		table.insert(out, makeRow(parent, order, {
			title = Copy.render((RC.milestones :: any)[m.track], { n = m.need }, fmt), have = m.have, need = m.need,
			reward = "", rewards = { { icon = "coin", text = Format.coins(coins) }, { icon = "stat_xp", text = Format.coins(m.xp) } }, ready = m.ready, claimed = m.claimed, icon = GoalsPanel.ROW_ICON[m.track],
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
			reward = "", rewards = { { icon = "coin", text = Format.coins(math.floor(gate * each.gateFraction)) }, { icon = "stat_xp", text = Format.coins(each.xp) } },
			ready = row.ready, claimed = row.claimed, icon = GoalsPanel.ROW_ICON[row.id],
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
		reward = "", rewards = { { icon = "skillpoint", text = "+1" }, { icon = "egg", text = Copy.render(RC.panel.chestOdds, { n = Ret.weekly.chest.goldOneIn }) } }, ready = R.weeklyChestReady(Ret, w), claimed = w.claimed.Chest == true, icon = GoalsPanel.ROW_ICON.Chest,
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
				local reward = "+" .. Format.percent(s.bonus.coins or s.bonus.luck or s.bonus.paintDamage or 0)
				table.insert(out, makeRow(parent, order, {
					title = Copy.render((RC.sets :: any)[s.step], { island = isl.displayName }), have = s.have, need = s.need,
					reward = "", rewards = { { icon = if s.bonus.coins then "coin" elseif s.bonus.luck then "stat_luck" else "stat_paint", text = reward } }, ready = s.ready, claimed = false, icon = GoalsPanel.ROW_ICON[s.step] or "index",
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
-- QA ui7 round 2, N1: Goals used to be its own SplatGoals gui. It left the whole HUD up, sat at a different height
-- from every other panel and let the stage strip run under its header. It is now an ordinary Panels module
-- ("goals"): the same shell, the same HUD hide and coin plate, the same toast hold. Registered on first use, so
-- this file still loads without the panel host.
local panels: any = nil
local function host(): any
	if panels then
		return panels
	end
	local ok, P = pcall(require, UI:WaitForChild("Panels"))
	if not ok or type(P) ~= "table" or not (P :: any).register then
		return nil
	end
	panels = P
	local specs = {}
	for i, label in RC.panel.tabs do
		specs[i] = { label = label, icon = TAB_ICON[i] }
	end
	panels.register("goals", {
		title = RC.panel.title,
		feature = "goals",
		accent = "teal",
		icon = "goals",
		icon7 = "goals",
		watch = { "milestones", "weekly", "indexRewards", "stats", "index", "pen" },
		tabs = function(_api: any): { any }
			return specs
		end,
		render = function(content: Instance, api: any, _args: any)
			local state = ClientState.get()
			if not state then
				return
			end
			tab = math.clamp(api.tab or 1, 1, #specs)
			body = content
			local rows = if tab == 1 then milestoneRows(state, content) elseif tab == 2 then weeklyRows(state, content) else setRows(state, content)
			if api.firstRender then
				Motion.entrance(rows, { step = 0.05, cap = 6 })
			end
		end,
	})
	return panels
end

-- Kept for callers: a re-render is the host's refresh now.
function GoalsPanel.render()
	local P = host()
	if P and P.current() == "goals" and P.refresh then
		P.refresh()
	end
end

function GoalsPanel.open(tabIndex: number?)
	local P = host()
	if not P then
		return
	end
	if P.current() == "goals" then
		if tabIndex and P.setTab then
			P.setTab(tabIndex)
		end
		return -- Panels.open on the open panel would close it
	end
	P.open("goals", { tab = tabIndex or tab })
end

function GoalsPanel.close()
	local P = host()
	if P and P.current() == "goals" then
		P.close()
	end
end

function GoalsPanel.isOpen(): boolean
	return panels ~= nil and panels.current() == "goals"
end

return GoalsPanel
