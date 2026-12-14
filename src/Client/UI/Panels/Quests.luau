--!strict
-- Quests (polish pass 8, card anatomy A5): one card per quest: an icon tile, the title over a short bar, and the
-- reward (coin and number) on the right. A finished quest swaps the reward for a Claim button that carries it, and
-- claimable cards sort to the top. Tabs: Today, Rush and Weekly; the last two show
-- locked, naming the stage that opens them, until they open. Claiming is one server call; the card refreshes from
-- the patched state. Text, numbers and the card layout are QuestModel (Lune-tested). Roblox runtime.
local Copy = require(script.Parent.Parent.Copy)
local Deps = require(script.Parent.Parent.Deps)
local Format = require(script.Parent.Parent.Format)
local Locks = require(script.Parent.Parent.Locks)
local QuestAdapter = require(script.Parent.Parent.QuestAdapter)
local QuestModel = require(script.Parent.Parent.QuestModel)
local T7 = require(script.Parent.Parent.Theme7)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local P = T7.colours
local claiming: { [string]: boolean } = {} -- a double tap must not send two claims

-- The claim lands (A8): a green tick stamp slams onto the card from 1.4x and the card shakes 3 px, while the coins
-- fly from the button to the coin plate. The card is rebuilt from the patched state right after.
local function stamp(card: GuiObject)
	local tick = Ui.icon("check", 56, nil, card)
	tick.Name = "Stamp"
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.fromScale(0.5, 0.5)
	tick.ZIndex = 20
	local sc = Motion.scaleOf(tick)
	sc.Scale = 1.4
	Motion.tween(sc, Motion.dur.fast, "decel", { Scale = 1 })
	Motion.shake(Kit.holder(card), { amplitude = 3 })
end

local function claimRow(api: any, row: any, button: GuiObject, card: GuiObject)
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
	if card.Parent then
		stamp(card)
	end
	local target = api.coinsTarget()
	if target then
		Motion.flyTo(from, target, "coin", 10, {})
	else
		api.coinBurst(10)
	end
	Motion.confetti(from, 18, { T7.accent.gold.base, T7.accent.gold.top, T7.accent.green.top, P.white }, {})
end

-- A number in the value face (hero font), ink on paper or white with the stroke on a colour face. Sized to its text
-- (AutomaticSize) inside a horizontal list.
local function valueText(parent: Instance, text: string, size: number, colour: number, order: number, keepCase: boolean?): TextLabel
	-- keepCase: "15m" of luck must not read as "15M" (millions) once the hero face upper-cases it
	local l = Ui.text({ Name = "Value", text = text, font = "hero", size = size, colour = colour, outline = colour ~= P.ink, keepCase = keepCase, ZIndex = 8 }, parent)
	l.Size = UDim2.new(0, 0, 1, 0)
	l.AutomaticSize = Enum.AutomaticSize.X
	l.LayoutOrder = order
	return l
end

local function hList(parent: Instance, gap: number): Frame
	local row = Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Active = false }, parent)
	Ui.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	return row
end

-- icon + number pairs ("[coin] 25  [luck] 15m") into a list
local function parts(row: Frame, list: { QuestModel.RewardPart }, iconSize: number, size: number, colour: number, from: number)
	for i, part in list do
		local ic = Ui.icon(part.icon, if i == 1 then iconSize else math.floor(iconSize * 0.8), nil, row)
		ic.LayoutOrder = from + i * 2
		ic.ZIndex = 8
		valueText(row, part.text, if i == 1 then size else math.floor(size * 0.8), colour, from + i * 2 + 1, part.icon == "stat_luck")
	end
end

-- Card anatomy A5 (docs/ui_polish8.md): icon tile, title over a short bar, and the reward on the right; a claimable
-- quest carries its reward inside the Claim button. Outlines stop at three levels: panel, card, and a 2 px line on
-- the tile, bar and chip.
local function buildCard(content: Instance, api: any, row: any, order: number, hero: boolean): any
	local r = QuestModel.cardRects(api.contentW, api.form, api.minTouch)
	local card = Kit.card(content, r.h, "card", order)
	local dim = row.expired
	local claimable = row.done and not dim
	local valueSize = Kit.type("button")
	-- icon tile: the quest colour washed to 25 percent, a 2 px line, the quest's 3D icon at 75 percent
	local tileFill: any = if dim then "well" else QuestModel.wash(if claimable then T7.accent.green.base else T7.ramp(T7.feature.quests).base, 0.25)
	local _, tile = Ui.surface({
		Name = "Tile", Position = UDim2.fromOffset(r.tile.x, r.tile.y), Size = UDim2.fromOffset(r.tile.w, r.tile.h - QuestModel.EDGE.tile),
		fill = tileFill, radius = T7.radius.button, elevation = 1, edge = QuestModel.EDGE.tile, stroke = T7.outline.thin, ZIndex = 5,
	}, card)
	local ic = Ui.icon(if claimable then "check" else (row.icon or "quests"), math.floor(r.tile.w * 0.75), nil, tile)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	ic.ZIndex = 6
	if dim and ic:IsA("ImageLabel") then
		ic.ImageTransparency = 0.5
	end
	local title = Kit.fit(card, QuestAdapter.text(row), Kit.type("heading"), if dim then P.inkFaint else P.ink, Enum.TextXAlignment.Left,
		UDim2.fromOffset(r.title.w, r.title.h), UDim2.fromOffset(r.title.x, r.title.y))
	title.ZIndex = 6
	-- the bar: 2 px line inside a card (A3), the count inside it; full and green once done
	local bar = Ui.progress(card, { ratio = if dim then 0 else row.ratio, variant = if claimable then "green" else "orange", height = r.bar.h, stripes = not claimable and not dim, stroke = T7.outline.thin })
	bar.frame.Position = UDim2.fromOffset(r.bar.x, r.bar.y)
	bar.frame.Size = UDim2.fromOffset(r.bar.w, r.bar.h)
	bar.frame.ZIndex = 6
	local value = Kit.fit(bar.frame, QuestAdapter.progressText(row), Kit.type("label"), P.ink, Enum.TextXAlignment.Center, UDim2.fromScale(1, 1), UDim2.new())
	value.ZIndex = 8
	local list = QuestModel.rewardParts(row, Format.coins, Copy.panels.dailyLuckShort)
	if claimable then
		-- the reward moves into the button: "Claim [coin] 25". Only the first claimable breathes and shines.
		local btn: any
		btn = Kit.action(card, api, "", true, function()
			claimRow(api, row, btn, card)
		end, {
			variant = "green", width = r.claim.w, height = r.claim.h - QuestModel.EDGE.claim, Position = UDim2.fromOffset(r.claim.x, r.claim.y),
			size = valueSize, ZIndex = 7, breathe = hero, shine = hero, glowScale = 1.08,
		})
		local inner = hList(btn, 6)
		local word = Ui.text({ Name = "Word", text = Copy.quests.claim, type = "button", colour = P.white, ZIndex = 8 }, inner)
		word.Size = UDim2.new(0, 0, 1, 0)
		word.AutomaticSize = Enum.AutomaticSize.X
		word.LayoutOrder = 1
		parts(inner, { list[1] }, math.floor(valueSize * 1.2), valueSize, P.white, 1)
	else
		-- the reward chip: gold-washed paper, a 2 px line and no block edge (an edge says "tap me" or "costs Robux")
		local chip = Ui.make("Frame", {
			Name = "Reward", Position = UDim2.fromOffset(r.reward.x, r.reward.y), Size = UDim2.fromOffset(r.reward.w, r.reward.h),
			BackgroundColor3 = Ui.rgb(if dim then P.paperWell else QuestModel.wash(T7.accent.gold.base, 0.25)), BorderSizePixel = 0, ZIndex = 6, Active = false,
		}, card)
		Ui.corner(chip, T7.radius.button)
		Ui.stroke(chip, T7.outline.thin, P.ink)
		local inner = hList(chip, 6)
		if dim then
			local l = Ui.text({ Name = "Expired", text = Copy.quests.expired, type = "label", colour = P.inkFaint, ZIndex = 8 }, inner)
			l.Size = UDim2.new(0, 0, 1, 0)
			l.AutomaticSize = Enum.AutomaticSize.X
		else
			parts(inner, list, 32, valueSize, P.ink, 0)
		end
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
			-- a locked tab names what opens it ("Rush, Stage 6"); the corner padlock comes from the tab row (Quests item 6)
			local name = (Copy.ui7.questTabs :: any)[tab.id]
			local def = if tab.feature then Deps.Config.UnlockById[tab.feature] else nil
			local label = QuestModel.tabLabel(name, tab.locked == true, def, Copy.stage.hudStage, Copy.ui7.levelShort)
			table.insert(out, { label = label, locked = tab.locked == true, icon = if tab.id == "today" then "quests" elseif tab.id == "rush" then "rush" else "weekly" })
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
		local rows = QuestModel.sorted(view.rows)
		local hero = QuestModel.heroClaim(rows)
		for _, row in rows do
			table.insert(items, Kit.holder(buildCard(content, api, row, order, row.id == hero)))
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
