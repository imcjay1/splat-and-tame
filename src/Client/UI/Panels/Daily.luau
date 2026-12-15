--!strict
-- Daily gift: a 7-tile reward track on a dotted path, a claim button, and a ~1.6 s claim celebration whose beats are
-- PanelModels.DAILY_CELEBRATION. Day 7 is the big chest tile.
local Assets = require(script.Parent.Parent.Assets)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Kit7 = require(script.Parent.Parent.Kit7)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local T7 = require(script.Parent.Parent.Theme7)
local celebrating = false -- input on the tile is ignored while the celebration plays

local function amountText(d: any, api: any): string
	if d.kind == "Coins" then
		return Format.coins(d.amount or 0)
	elseif d.kind == "LuckBoost" then
		return Copy.render(Copy.panels.dailyLuckShort, { minutes = d.minutes or 0 })
	end
	local egg = if d.eggId then api.config.EggById[d.eggId] else nil
	return if egg then PanelModels.podShort(egg.displayName) else "Pod"
end

-- "Streak 8 days. Streak bonus: +10% coins, +2h away. Next bonus at 14 days: ..." from Config.Retention.streak.
local streakCopy: any = nil
do
	local client = script.Parent.Parent.Parent -- Daily -> Panels -> UI -> Client
	local ret = client:FindFirstChild("Retention")
	local mod = ret and ret:FindFirstChild("RetentionCopy")
	if mod then
		local ok, c = pcall(require, mod)
		if ok then
			streakCopy = (c :: any).streak
		end
	end
end
local function streakLines(state: any, api: any): string?
	local ret = api.config.Retention
	local streak = state.daily and state.daily.streak or 0
	if not ret or not streakCopy or streak <= 0 then
		return nil
	end
	local cur, nxt = nil, nil
	for _, t in ret.streak.tiers do
		if streak >= t.days then
			cur = t
		elseif not nxt then
			nxt = t
		end
	end
	local parts = { Copy.render(streakCopy.line, { n = streak }) }
	if cur then
		table.insert(parts, Copy.render(streakCopy.active, { coins = Format.percent(cur.coins), hours = cur.offlineCapHours }))
	end
	if nxt then
		table.insert(parts, Copy.render(streakCopy.next, { days = nxt.days, coins = Format.percent(nxt.coins), hours = nxt.offlineCapHours }))
	end
	return table.concat(parts, ". ")
end

-- ui7 3D icons: the chest on day 7, else the coin, the clover or the egg.
local function iconKey(d: any): string
	if d.day == 7 then
		return "chest"
	end
	return if d.kind == "Coins" then "coin" elseif d.kind == "LuckBoost" then "stat_luck" else "egg"
end

type TileRef = { holder: GuiObject, icon: GuiObject, tile: any }

-- UI pass 7 tile (brand book: Daily). claimed = a flat well with a tick; today = a raised gold block that breathes;
-- future = a paper tile with its day number. Text is ink throughout (gold, paper and wells all take ink).
local function buildTile(canvas: Instance, api: any, d: any, t: any, onTap: (() -> ())?): TileRef
	local status: string = d.status
	local today = status == "today"
	local claimed = status == "claimed"
	-- Polish 8 (Daily 1): three looks a new player can tell apart without reading.
	--   today: a white card raised on a 6 px edge, breathing, with a red "Today" tag;
	--   claimed: flat paper with a green tick stamp (never gold: gold is money and premium);
	--   day 7, the prize: 1.4 times as wide, a gold face with the burst behind a big chest.
	local prize = d.day == 7 and not claimed
	local holder, face = Ui.surface({
		Name = "Day" .. d.day, Size = UDim2.fromOffset(t.w, t.h), Position = UDim2.fromOffset(t.x, t.y + (if claimed then 3 else 0)), ZIndex = 3,
		fill = if prize then "gold" elseif today then "card" else "paper", radius = T7.component.card.radius, elevation = 2,
		edge = if today then 6 elseif claimed then 2 else T7.edge.chip, stroke = T7.component.card.outline, gloss = prize,
	}, canvas)
	if prize then
		local burst = Ui.burst(face)
		burst.ZIndex = 4
	end
	-- the "Day N" label sits under today's ribbon, apart from it (PanelModels.dailyTodayLabel; QA pass 9 m6)
	local labelTop = 6
	if today then
		local tag = Ui.tag(holder, Copy.panels.dailyToday, "red")
		tag.ZIndex = 12
		local tagSpec = T7.component.tag
		labelTop = PanelModels.dailyTodayLabel(tag.Size.X.Offset, tag.Size.Y.Offset, tagSpec.outline, Kit7.block(1).edge, tagSpec.rotate, Kit7.space("sibling"))
	end
	local ink = if claimed then T7.colours.inkFaint else T7.colours.ink
	local pad = if t.w < 70 then 2 else 6
	local labelH = 20
	local lab = Kit.fit(face, Copy.render(Copy.panels.dailyDay, { day = d.day }), Kit.type("label"), ink, Enum.TextXAlignment.Center, UDim2.new(1, -2 * pad, 0, labelH), UDim2.fromOffset(pad, labelTop))
	lab.ZIndex = 6
	-- reward text: sized here (PanelModels.dailyAmountFit), never cut with dots; two lines when one cannot fit
	local boxW = t.w - 2 * pad
	local fit = PanelModels.dailyAmountFit(amountText(d, api), boxW, Kit.type("heading"), math.max(PanelModels.DAILY_MIN_SIZE, Theme.readableFloor(Ui.scale())))
	local lineH = fit.size + 4
	local amountH = lineH * #fit.lines
	-- QA pass 9 phone re-test: on a short tile the label under today's ribbon left the icon no room, and the coin sat
	-- on "Day 1". There the ribbon alone says the day (Claim reads "Claim day 1"), and the icon takes the label's room.
	local top = labelTop + labelH
	if today and t.h - top - amountH - 16 < PanelModels.DAILY_ICON_MIN then
		lab.Visible = false
		top = labelTop
	end
	local isz = math.max(PanelModels.DAILY_ICON_MIN, math.min(if prize then 96 else 60, t.w - 16, t.h - top - amountH - 16))
	local icon = Ui.icon(iconKey(d), isz, nil, face)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0, top + (t.h - top - amountH - 12) / 2)
	icon.ZIndex = 6
	local amt = Ui.text({
		text = table.concat(fit.lines, "\n"), size = fit.size, colour = ink, wrapped = false, font = "display",
		Size = UDim2.new(1, -2 * pad, 0, amountH), Position = UDim2.new(0, pad, 1, -amountH - 6),
	}, face)
	amt.TextSize = fit.size -- Ui.text raises small sizes to the readable floor; the fit already allowed for it
	amt.TextTruncate = Enum.TextTruncate.None
	amt.ZIndex = 6
	if claimed then
		if icon:IsA("ImageLabel") then
			icon.ImageTransparency = 0.6
		end
		local ck = Ui.icon("check", math.min(44, t.w - 18), nil, face)
		ck.AnchorPoint = Vector2.new(0.5, 0.5)
		ck.Position = icon.Position
		ck.ZIndex = 8
	end
	if today then
		Motion.breathe(holder, {})
		if onTap then
			-- the whole tile is a second way to claim; the green button under the row is the primary one
			local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, face)
			hit.Activated:Connect(onTap)
		end
	end
	return { holder = holder, icon = icon, tile = t }
end

local function runCelebration(api: any, m: any, ref: TileRef, dots: { any }, day: any)
	local cel = PanelModels.DAILY_CELEBRATION
	celebrating = true
	api.pauseRender(cel.total + 0.5)
	local centre = Kit.centre(ref.holder)
	local function at(id: string, fn: () -> ())
		for _, b in cel.beats do
			if b.id == id then
				task.delay(b.at, fn)
				return
			end
		end
	end
	at("pop", function()
		Motion.punch(ref.holder, 0.25)
		api.audio.play("bannerRare", 0.6)
	end)
	at("lift", function()
		local p = ref.icon.Position
		Motion.tween(ref.icon, 0.2, "decel", { Position = p - UDim2.fromOffset(0, 30) })
		-- day 7: the chest opens as the reward lifts out (art only; the shape fallback stays closed)
		if day.day == 7 and ref.icon:IsA("ImageLabel") then
			local open = Assets.get("chest_open")
			if open and Assets.isReal(open.id) then
				ref.icon.Image = open.id
			end
		end
	end)
	at("fly", function()
		if day.kind == "Coins" or day.kind == "LuckBoost" then
			-- the reward flies to the coin plate, which punches as it lands (A8); with no plate to aim at (a
			-- cinematic hid the HUD) coins burst from the tile instead, so a claim always shows where it went
			local target = api.coinsTarget()
			if target then
				Motion.flyTo(Kit.centre(ref.holder), target, if day.kind == "Coins" then "coin" else "stat_luck", 12, {})
				task.delay(0.9, function()
					if target.Parent then
						Motion.punch(target, 0.08)
					end
				end)
			else
				api.coinBurst(12)
			end
		else
			Motion.pop(ref.icon) -- the pod pops; the egg opens through the existing Eggs flow
		end
	end)
	at("confetti", function()
		Motion.confetti(centre, 36, { T7.accent.gold.base, T7.accent.gold.top, T7.accent.green.top, T7.colours.white }, {})
	end)
	at("stamp", function()
		local stamp = Ui.icon("check", math.min(56, ref.tile.w - 12), nil, ref.holder)
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.Position = UDim2.fromScale(0.5, 0.5)
		stamp.ZIndex = 30
		local sc = Ui.make("UIScale", { Scale = 2.2 }, stamp)
		Motion.tween(sc, 0.18, "backIn", { Scale = 1 }).finished:Once(function()
			Motion.shake(ref.holder, { amplitude = 4 })
			Motion.punch(stamp, 0.15)
		end)
	end)
	at("path", function()
		-- the path segment leaving today's tile fills over 0.4 s, dot by dot
		local seg: { any } = {}
		for _, d in dots do
			if d.model.segment == day.day then
				table.insert(seg, d.frame)
			end
		end
		for k, f in seg do
			Motion.tween(f, 0.12, "decel", { BackgroundColor3 = Ui.rgb(Kit.grad("good").bottom) }, (k - 1) * 0.4 / math.max(#seg, 1))
		end
	end)
	task.delay(cel.total, function()
		celebrating = false
	end)
end

-- The daily gift tab (before pass 9, the whole panel).
local function renderDaily(content: Instance, api: any, _args: any)
	local state = api.state()
	local m = PanelModels.daily(state, api.config.Economy.dailyGift, os.time(), state.incomePerSecond or 0)
	local gap = api.gap or 8
	local btnH = math.max(T7.pick(T7.component.button.height.large, api.form), api.minTouch)
	local streakText = streakLines(state, api)
	local ret = api.config.Retention
	local streakN = state.daily and state.daily.streak or 0
	local hasCard = ret ~= nil and streakCopy ~= nil and ret.streak ~= nil
	-- the streak card needs at least 64 px; it grows into whatever the row of seven leaves (see below)
	-- Spacing on drawn edges (owner's rule; QA round 8: Claim sat on the streak card). The list is 12 px between
	-- what is drawn; the day row, the streak card's slot and the button row each reserve their own outline and
	-- edge, and the budget below counts all of it so the three still fit without scrolling.
	local listGap = Kit7.space("card")
	local cardBleed, rowBleed = Kit7.bleed("card"), Kit7.bleed("row")
	local DAYS_TOP = 8 -- room over the day tiles for their outline and the "Today" tag
	local buttonRowH = btnH + T7.edge.button + rowBleed.top + rowBleed.bottom
	-- one row of seven, sized so the row, the streak line and the button all show without scrolling; on a short
	-- phone band the streak card gives way so Claim stays on screen (PanelModels.dailyBudget)
	local roomH
	roomH, hasCard = PanelModels.dailyBudget(api.contentH, buttonRowH, listGap, 64 + cardBleed.top + cardBleed.bottom + listGap,
		DAYS_TOP + T7.edge.button + 4 + 12, hasCard)
	local tiles, rowH = Kit7.dailyPrizeRow(api.contentW - 6, roomH, PanelModels.DAILY7_GAP)
	local canvas = Ui.make("Frame", { Name = "Days", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, DAYS_TOP + rowH + T7.edge.button + 4), LayoutOrder = 1, ClipsDescendants = false }, content)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, DAYS_TOP), PaddingLeft = UDim.new(0, 3) }, canvas)
	local items: { GuiObject } = {}

	-- the streak chip lives in the header plate (api.headerRight), not in the body
	local streak = state.daily and state.daily.streak or 0
	if api.headerRight and streak > 0 and not api.headerRight:FindFirstChild("StreakChip") then
		local chipHolder = Ui.chip({
			Name = "StreakChip", text = Copy.render(Copy.panels.dailyStreakChip, { n = streak }), variant = "paper", icon = "streak",
			width = 132, height = T7.pick(T7.component.chip.height, api.form),
		}, api.headerRight)
		chipHolder.Name = "StreakChip"
	end

	local todayRef: TileRef? = nil
	local claim: () -> ()
	local claimButton: any = nil
	local swapToWaiting: (() -> ())? = nil
	for i, t in tiles do
		local d = m.days[i]
		if d then
			local ref = buildTile(canvas, api, d, t, if d.status == "today" and m.claimable then function()
				claim()
			end else nil)
			table.insert(items, ref.holder)
			if d.status == "today" then
				todayRef = ref
			end
		end
	end
	Kit.enter(items, api)

	if hasCard then
		-- N19: a streak card in the room the row leaves, instead of one thin line over an empty third of the panel
		local cur, nxt, ratio = PanelModels.dailyStreak(streakN, ret.streak.tiers)
		local cardH = PanelModels.dailyStreakCardH(api.contentH, DAYS_TOP + rowH + T7.edge.button + 4, buttonRowH, listGap)
		local card = Kit.card(content, cardH, "card", 2)
		local iconSize = math.min(48, cardH - 20)
		local ic = Ui.icon("streak", iconSize, nil, card)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 12, 0.5, 0)
		ic.ZIndex = 6
		local x = 12 + iconSize + 12
		local tw = api.contentW - x - 14
		local title = if streakN > 0 then Copy.render(streakCopy.line, { n = streakN }) else Copy.panels.dailyStreakStart
		Kit.fit(card, title, Kit.type("heading"), T7.colours.ink, Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 24), UDim2.fromOffset(x, 6)).ZIndex = 6
		local line = if nxt then Copy.render(streakCopy.next, { days = nxt.days, coins = Format.percent(nxt.coins), hours = nxt.offlineCapHours })
			elseif cur then Copy.render(streakCopy.top, { coins = Format.percent(cur.coins), hours = cur.offlineCapHours }) else ""
		Kit.fit(card, line, Kit.type("label"), T7.accent.gold.onLight, Enum.TextXAlignment.Left, UDim2.fromOffset(tw, 18), UDim2.fromOffset(x, 30)).ZIndex = 6
		-- pips toward the next bonus (polish 8, Daily 4): filled ones in gold, the rest empty wells. On a short
		-- card they sit at the right of the title line instead of on a row of their own.
		local total, filled = PanelModels.streakPips(streakN, cur, nxt)
		if total > 0 then
			local pip, pgap = 16, 6
			local rowW = total * pip + (total - 1) * pgap
			local own = cardH >= 84
			local px = if own then x else api.contentW - 14 - rowW
			local py = if own then cardH - pip - 14 else 10
			for i = 1, total do
				local dot = Ui.make("Frame", {
					Name = "Pip" .. i, Size = UDim2.fromOffset(pip, pip), Position = UDim2.fromOffset(px + (i - 1) * (pip + pgap), py),
					BackgroundColor3 = Ui.rgb(if i <= filled then T7.accent.gold.base else T7.colours.paperWell), BorderSizePixel = 0, ZIndex = 6,
				}, card)
				Ui.pill(dot)
				Ui.stroke(dot, T7.outline.thin, T7.colours.ink)
			end
		end
		local _ = ratio
		local _ = streakText
	end

	local btnRow = Kit.row(content, btnH + T7.edge.button, 3)
	local today = m.days[m.day]
	local label: string
	if m.claimable then
		label = Copy.render(Copy.panels.dailyClaimDay, { day = m.day })
	else
		label = Copy.render(Copy.panels.dailyNext, { time = Format.clock(PanelModels.dailyCountdown(os.time())) })
	end
	claim = function()
		if celebrating or not m.claimable then
			return
		end
		local res = api.net.invoke("ClaimDailyGift")
		if not res.ok then
			api.toasts.showCode(res.code)
			return
		end
		api.toasts.show("DailyGiftClaimed")
		-- N19: the button kept "Claim day 1" for about 2 s (the panel re-renders after the celebration). It
		-- turns into the grey countdown the moment the server says yes.
		m.claimable = false
		if claimButton and claimButton.Parent then
			local holder = Kit.holder(claimButton)
			Motion.cancelAll(holder)
			holder:Destroy()
			claimButton = nil
			if swapToWaiting then
				swapToWaiting()
			end
		end
		if todayRef then
			runCelebration(api, m, todayRef, {}, today)
		end
	end
	local bw = math.min(320, api.contentW)
	local function showWaiting()
		-- Polish 8 (A4, Daily 3): the timer is the `waiting` state (paper face, the clock, ink), never a grey slab
		local wait = Ui.stateButton(btnRow, {
			state = "waiting", Name = "NextGift", width = math.min(280, api.contentW), height = btnH + T7.edge.button, size = "large",
			text = Copy.render(Copy.panels.dailyNext, { time = Format.clock(PanelModels.dailyCountdown(os.time())) }),
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
		})
		-- countdown to the next UTC day, once a second; at zero the panel re-reads state and offers the next gift
		task.spawn(function()
			while wait.holder.Parent do
				local left = PanelModels.dailyCountdown(os.time())
				wait.setText(Copy.render(Copy.panels.dailyNext, { time = Format.clock(left) }))
				if left >= 86399 then
					api.refresh()
					return
				end
				task.wait(1)
			end
		end)
	end
	swapToWaiting = showWaiting
	if m.claimable then
		-- the one primary action of the screen: green Claim (it carries the idle shine, Kit.action)
		claimButton = Kit.action(btnRow, api, label, true, claim, { variant = "green", width = bw, height = btnH, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), breathe = true, size = Kit.type("button") })
	else
		showWaiting()
	end
end

-- Pass 9 (design review docs/retention9.md 3.2, "the one Gift HUD entry"): Retention's gift tabs (the daily spin and
-- the playtime gifts, Client/Retention/GiftsPanel) follow the daily gift's own tab. Loaded on first use: Retention
-- requires the HUD, which loads this panel.
local gifts: any = nil
local giftsTried = false
local function giftTabs(): any
	if not giftsTried then
		giftsTried = true
		local client = script.Parent.Parent.Parent -- Daily -> Panels -> UI -> Client
		local ret = client:FindFirstChild("Retention")
		local mod = ret and ret:FindFirstChild("GiftsPanel")
		if mod then
			local ok, g = pcall(require, mod)
			if ok and type(g) == "table" then
				gifts = g
			end
		end
	end
	return gifts
end
local DAILY_TAB = { label = Copy.panels.dailyTab, icon = "daily" }


return {
	title = Copy.panels.dailyTitle,
	feature = "daily",
	accent = "red",
	icon = "daily",
	watch = { "daily", "boosts", "spin" },
	tabs = function(_api: any): { any }
		local g = giftTabs()
		if not g then
			return { DAILY_TAB }
		end
		return { DAILY_TAB, g.tabs[1], g.tabs[2] }
	end,
	render = function(content: Instance, api: any, args: any)
		local g = giftTabs()
		local tab = api.tab or 1
		if g and tab > 1 then
			g.renderTab(tab - 1, content, api)
			return
		end
		renderDaily(content, api, args)
	end,
}
