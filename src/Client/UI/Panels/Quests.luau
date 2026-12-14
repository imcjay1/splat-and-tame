--!strict
-- Quests (UI pass 7, Paintbox): one card per quest: an icon tile, the title, a striped bar and the reward chip. A
-- finished quest turns its bar into a green Claim button in place. Tabs: Today, Rush and Weekly; the last two show
-- locked, naming the stage that opens them, until they open. Claiming is one server call; the card refreshes from
-- the patched state. Text, numbers and the card layout are QuestModel (Lune-tested). Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Locks = require(script.Parent.Parent.Locks)
local QuestAdapter = require(script.Parent.Parent.QuestAdapter)
local QuestModel = require(script.Parent.Parent.QuestModel)
local T7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local P = T7.colours
local claiming: { [string]: boolean } = {} -- a double tap must not send two claims

local function claimRow(api: any, row: any, button: GuiObject)
	if claiming[row.id] then
		return
	end
	claiming[row.id] = true
	local from = Kit.centre(button)
	local res = api.net.invoke("ClaimQuest", row.id)
	claiming[row.id] = nil
	if not res.ok then
		api.toasts.show((Copy.questCodeToKey :: any)[res.code] or "Busy")
		return
	end
	api.audio.play("bannerRare", 0.5)
	local target = api.coinsTarget()
	if target then
		Motion.flyTo(from, target, "coin", 10, {})
	else
		api.coinBurst(10)
	end
	Motion.confetti(from, 18, { T7.accent.gold.base, T7.accent.gold.top, T7.accent.green.top, P.white }, {})
end

local function buildCard(content: Instance, api: any, row: any, order: number): any
	local r = QuestModel.cardRects(api.contentW, api.form, api.minTouch)
	local card = Kit.card(content, r.h, "card", order)
	local dim = row.expired
	-- icon tile: the feature colour, the quest's icon on it
	local _, tile = Ui.surface({
		Name = "Tile", Position = UDim2.fromOffset(r.tile.x, r.tile.y), Size = UDim2.fromOffset(r.tile.w, r.tile.h - T7.edge.chip),
		-- done: the green tick on a pale well (on a green tile the ui7 tick, itself green, read as a flat blob)
		fill = if dim then "grey" elseif row.done then "well" else "feature:quests", radius = T7.radius.button, elevation = 1, ZIndex = 5,
	}, card)
	local ic = Ui.icon(if row.done then "check" else (row.icon or "quests"), math.floor(r.tile.w * 0.66), P.white, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 6
	local title = Kit.fit(card, QuestAdapter.text(row), Kit.type("bodyL"), if dim then P.inkFaint else P.ink, Enum.TextXAlignment.Left,
		UDim2.fromOffset(r.title.w, r.title.h), UDim2.fromOffset(r.title.x, r.title.y))
	title.ZIndex = 6
	-- reward chip: gold, the coin and the amount
	local chip = Ui.chip({
		Name = "Reward", text = QuestAdapter.rewardText(row), variant = if dim then "well" else "gold", icon = if dim then nil else "coin",
		width = r.reward.w, height = r.reward.h - T7.edge.chip, Position = UDim2.fromOffset(r.reward.x, r.reward.y), ZIndex = 6,
	}, card)
	chip.Name = "Reward"
	if row.done then
		-- the bar becomes the Claim button, in the same place and at the same size
		local btn: any
		btn = Kit.action(card, api, Copy.quests.claim, true, function()
			claimRow(api, row, btn)
		end, {
			variant = "green", width = r.bar.w, height = r.bar.h - T7.edge.button, Position = UDim2.fromOffset(r.bar.x, r.bar.y),
			-- no breathe here: a wide button scaling up and down swelled into the reward chip beside it
			size = Kit.type("button"), ZIndex = 7,
		})
	else
		local barH = math.min(r.bar.h, T7.pick(T7.component.progress.height, api.form))
		local bar = Kit.bar(card, if dim then 0 else row.ratio, "orange", barH)
		bar.frame.Position = UDim2.fromOffset(r.bar.x, r.bar.y + math.floor((r.bar.h - barH) / 2))
		bar.frame.Size = UDim2.fromOffset(r.bar.w, barH)
		bar.frame.ZIndex = 6
		local value = Kit.fit(bar.frame, QuestAdapter.progressText(row), Kit.type("label"), P.ink, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
		value.ZIndex = 8
	end
	return card
end

local function buildAllDone(content: Instance, api: any, view: any, order: number)
	local card = Kit.card(content, 112, "card", order)
	local ck = Kit.icon(card, "check", 44)
	ck.AnchorPoint = Vector2.new(0.5, 0)
	ck.Position = UDim2.new(0.5, 0, 0, 8)
	ck.ZIndex = 6
	Kit.fit(card, Copy.quests.allDoneTitle, Kit.type("heading"), P.ink, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 54)).ZIndex = 6
	local sub = Kit.fit(card, QuestAdapter.countdownText(view), Kit.type("body"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 82))
	sub.ZIndex = 6
	-- the countdown ticks once a second; at midnight the panel re-reads state and shows the new set
	task.spawn(function()
		while sub.Parent do
			local v = QuestAdapter.view()
			sub.Text = QuestAdapter.countdownText(v)
			if v.secondsLeft >= 86399 then
				api.refresh()
				return
			end
			task.wait(1)
		end
	end)
	return card
end

-- A tab that is not open yet (QA ui7 round 2, N22: it was one small card in an empty panel, wearing the scroll
-- icon). The locked state fills the body: a large grey tile with the TAB'S OWN icon (rush, weekly) and its corner
-- padlock, the tab's name, and what opens it. Nothing to tap. Sizes are QuestModel.lockedRects.
local function buildLocked(content: Instance, api: any, feature: string, title: string, icon: string)
	local r = QuestModel.lockedRects(api.contentW, api.contentH or 240)
	local card = Kit.card(content, r.h, "well", 1)
	local _, tile = Ui.surface({ Name = "Lock", Position = UDim2.fromOffset(r.tile.x, r.tile.y), Size = UDim2.fromOffset(r.tile.w, r.tile.h - T7.edge.button), fill = "grey", radius = T7.radius.card, elevation = 2, edge = T7.edge.button, ZIndex = 5 }, card)
	Ui.lockTile(tile, icon)
	Kit.fit(card, title, Kit.type("title"), P.ink, Enum.TextXAlignment.Center, UDim2.fromOffset(r.title.w, r.title.h), UDim2.fromOffset(r.title.x, r.title.y)).ZIndex = 6
	Kit.fit(card, Locks.text(feature), Kit.type("bodyL"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.fromOffset(r.text.w, r.text.h), UDim2.fromOffset(r.text.x, r.text.y)).ZIndex = 6
end

-- Rush and Weekly quests are played from the Goals panel (Retention); once open this tab sends the player there.
local function buildElsewhere(content: Instance, api: any, title: string, tabIndex: number)
	local card = Kit.card(content, 124, "card", 1)
	Kit.fit(card, title, Kit.type("heading"), P.ink, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 10)).ZIndex = 6
	Kit.fit(card, Copy.ui7.questsInGoals, Kit.type("body"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 40)).ZIndex = 6
	Kit.action(card, api, Copy.ui7.openGoals, true, function()
		local client = script.Parent.Parent.Parent
		local ret = client:FindFirstChild("Retention")
		local mod = ret and ret:FindFirstChild("GoalsPanel")
		if mod then
			local ok, Goals = pcall(require, mod)
			if ok and type(Goals) == "table" and Goals.open then
				Goals.open(tabIndex) -- Goals is a panel in this same shell now: the window stays and its content swaps
			end
		end
	end, { variant = "blue", width = math.min(240, api.contentW - 24), height = math.max(api.minTouch, 44), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 68), size = Kit.type("button"), ZIndex = 7 })
end

local function tabsNow(): { QuestModel.Tab }
	return QuestModel.tabs(Locks.isLocked)
end

return {
	title = Copy.quests.title,
	feature = "quests",
	accent = "orange",
	icon = "star",
	icon7 = "quests",
	watch = { "quests", "stats" },
	tabs = function(_api: any): { any }
		local out: { any } = {}
		for _, tab in tabsNow() do
			table.insert(out, { label = (Copy.ui7.questTabs :: any)[tab.id], locked = tab.locked == true, icon = if tab.id == "today" then "quests" elseif tab.id == "rush" then "rush" else "weekly" })
		end
		return out
	end,
	render = function(content: Instance, api: any, _args: any)
		local tab = tabsNow()[api.tab or 1] or tabsNow()[1]
		local label = (Copy.ui7.questTabs :: any)[tab.id]
		if tab.id ~= "today" then
			if tab.locked and tab.feature then
				buildLocked(content, api, tab.feature, label, if tab.id == "rush" then "rush" else "weekly")
			else
				buildElsewhere(content, api, label, 2)
			end
			return
		end
		local view = QuestAdapter.view()
		local items: { GuiObject } = {}
		-- the day's claim count sits at the free end of the tab row
		-- rebuilt on every render: it was made once and kept, so it read "0/9 claimed" all session (QA ui7 M3)
		local oldChip = if api.tabsRight then api.tabsRight:FindFirstChild("Claimed") else nil
		if oldChip then
			oldChip:Destroy()
		end
		if api.tabsRight then
			local chip = Ui.chip({
				text = Copy.render(Copy.quests.claimedChip, { done = view.claimedToday, cap = view.cap }), variant = "paper",
				width = 120, height = T7.pick(T7.component.chip.height, api.form), AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0),
			}, api.tabsRight)
			chip.Name = "Claimed"
		end
		if not view.known then
			local card = Kit.card(content, 72, "well", 2)
			Kit.fit(card, Copy.quests.loading, Kit.type("bodyL"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 23)).ZIndex = 5
			return
		end
		local order = 2
		for _, row in view.rows do
			table.insert(items, Kit.holder(buildCard(content, api, row, order)))
			order += 1
		end
		if view.allDone then
			table.insert(items, Kit.holder(buildAllDone(content, api, view, order)))
			order += 1
		elseif view.held == 0 then
			local card = Kit.card(content, 72, "well", order)
			Kit.fit(card, Copy.quests.empty, Kit.type("bodyL"), P.inkSoft, Enum.TextXAlignment.Center, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 23)).ZIndex = 5
			order += 1
		end
		local note = Kit.row(content, 28, order)
		Kit.label(note, Copy.quests.rotates, Kit.type("label"), P.inkFaint, Enum.TextXAlignment.Center, true).ZIndex = 5
		Kit.enter(items, api)
	end,
}
