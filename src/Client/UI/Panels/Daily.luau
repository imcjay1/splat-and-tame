--!strict
-- Daily gift: a 7-tile reward track on a dotted path, a claim button, and a ~1.6 s claim celebration whose beats are
-- PanelModels.DAILY_CELEBRATION. Day 7 is the big chest tile.
local Assets = require(script.Parent.Parent.Assets)
local Copy = require(script.Parent.Parent.Copy)
local Format = require(script.Parent.Parent.Format)
local PanelModels = require(script.Parent.Parent.PanelModels)
local Theme = require(script.Parent.Parent.Theme)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local C = Theme.colours :: any
local celebrating = false -- input on the tile is ignored while the celebration plays
local TOP_PAD = 20 -- room above the track for the lifted "today" tile and its glow ring
local SIDE_PAD = 20 -- room left and right so the ring is not clipped by the content edge (QA 10 Dec issue 12)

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

local function iconKey(d: any): string
	if d.day == 7 then
		return "chest_daily"
	end
	return if d.kind == "Coins" then "coin_stack" elseif d.kind == "LuckBoost" then "clover" else "pod"
end

type TileRef = { holder: GuiObject, icon: GuiObject, tile: any }

local function buildTile(canvas: Instance, api: any, d: any, t: any): TileRef
	local status: string = d.status
	local big = d.day == 7
	local today = status == "today"
	local y = t.y + TOP_PAD - (if today then 6 else 0)
	local holder, face = Ui.surface({
		Name = "Day" .. d.day, Size = UDim2.fromOffset(t.w, t.h), Position = UDim2.fromOffset(t.x + SIDE_PAD, y), ZIndex = 3,
		fill = if today then "gold" elseif status == "claimed" then "card" else "sunk",
		radius = Theme.radius.large, elevation = if today then 3 else 1, stroke = Theme.stroke.normal,
	}, canvas)
	local ink = today
	local textColour = if today then C.ink elseif status == "locked" then C.faint else C.white
	local fade = if status == "claimed" then 0.65 else 0
	local pad = if big then 6 elseif t.w < 70 then 2 else 4 -- narrow tiles give the reward text every pixel they can
	local lab = Kit.fit(face, Copy.render(Copy.panels.dailyDay, { day = d.day }), Kit.type("label"), textColour, Enum.TextXAlignment.Center, UDim2.new(1, -2 * pad, 0, 18), UDim2.fromOffset(pad, 6))
	lab.ZIndex = 6
	lab.TextTransparency = fade
	local isz = math.min(if big then 56 else 44, t.w - 16, t.h - 58)
	local eggTint = if d.kind == "Egg" then PanelModels.eggTint(if d.eggId then api.config.EggById[d.eggId] else nil, api.config.IslandById, Kit.grad("buttonAlt").top) else 0
	local icon = Ui.icon(iconKey(d), isz, if status == "claimed" then 0xFFFFFF elseif d.kind == "LuckBoost" then C.good elseif d.kind == "Egg" then eggTint elseif today then C.ink else C.coin, face)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 26)
	icon.ZIndex = 6
	if status == "claimed" then
		-- a green tint over the tile, a big check on top, the reward itself faded back
		local tint = Ui.frame({ Name = "Tint", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(Kit.grad("good").bottom), BackgroundTransparency = 0.6, ZIndex = 5, Active = false }, face)
		Ui.corner(tint, Theme.radius.large)
		local ck = Ui.icon("check", math.min(48, t.w - 18), Kit.grad("good").top, face)
		ck.AnchorPoint = Vector2.new(0.5, 0.5)
		ck.Position = UDim2.new(0.5, 0, 0.45, 0)
		ck.ZIndex = 8
	end
	-- reward text: sized here (PanelModels.dailyAmountFit), never cut with dots; two lines when one cannot fit
	local boxW = t.w - 2 * pad
	local fit = PanelModels.dailyAmountFit(amountText(d, api), boxW, Kit.type("heading"), math.max(PanelModels.DAILY_MIN_SIZE, Theme.readableFloor(Ui.scale())))
	local lineH = fit.size + 4
	local amt = Ui.text({
		text = table.concat(fit.lines, "\n"), size = fit.size, colour = textColour, wrapped = false,
		Size = UDim2.new(1, -2 * pad, 0, lineH * #fit.lines), Position = UDim2.new(0, pad, 1, -(lineH * #fit.lines) - 6),
		outline = textColour ~= C.ink, strokeThickness = Theme.textStroke(fit.size),
	}, face)
	amt.TextSize = fit.size -- Ui.text raises small sizes to the readable floor; the fit already allowed for it
	amt.TextTruncate = Enum.TextTruncate.None
	amt.ZIndex = 6
	amt.TextTransparency = fade
	if big then
		-- day 7 always has a gold border
		local b = Ui.make("Frame", { Name = "GoldBorder", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, face)
		Ui.corner(b, Theme.radius.large)
		local s = Ui.make("UIStroke", { Thickness = 3, Color = Ui.rgb(0xFFFFFF), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round }, b)
		local g = Kit.grad("gold")
		Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(g.top), Ui.rgb(g.bottom)), Rotation = 90 }, s)
	end
	if today then
		Motion.rays(holder, C.coin)
		Motion.breathe(holder, { glow = C.coin })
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
			local open = Assets.get("chest_daily_open")
			if open and Assets.isReal(open.id) then
				ref.icon.Image = open.id
			end
		end
	end)
	at("fly", function()
		if day.kind == "Coins" or day.kind == "LuckBoost" then
			local target = api.coinsTarget()
			if target then
				Motion.flyTo(Kit.centre(ref.holder), target, if day.kind == "Coins" then "coin" else "luck", 12, {})
			elseif day.kind == "Coins" then
				api.coinBurst(12)
			end
		else
			Motion.pop(ref.icon) -- the pod pops; the egg opens through the existing Eggs flow
		end
	end)
	at("confetti", function()
		Motion.confetti(centre, 36, { C.coin, 0xFFE680, Kit.grad("good").top, 0xFFFFFF }, {})
	end)
	at("stamp", function()
		local stamp = Ui.icon("check", math.min(56, ref.tile.w - 12), Kit.grad("good").top, ref.holder)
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

return {
	title = Copy.panels.dailyTitle,
	accent = "buttonAlt",
	icon = "daily",
	watch = { "daily", "boosts" },
	render = function(content: Instance, api: any, _args: any)
		local state = api.state()
		local m = PanelModels.daily(state, api.config.Economy.dailyGift, os.time(), state.incomePerSecond or 0)
		local tiles, canvasH = PanelModels.dailyTiles(api.form, api.landscape, api.contentW - 2 * SIDE_PAD)
		local canvas = Ui.make("Frame", { Name = "Track", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, canvasH + TOP_PAD + 16), LayoutOrder = 1, ClipsDescendants = false }, content)
		local items: { GuiObject } = {}

		-- dotted path behind the tiles; the part up to the last claimed day is filled
		local dots: { any } = {}
		for _, dm in PanelModels.pathDots(tiles) do
			local filled = PanelModels.segmentFilled(m.days, dm.segment)
			local f = Ui.frame({ Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(dm.x + SIDE_PAD, dm.y + TOP_PAD), Size = UDim2.fromOffset(5, 5), BackgroundColor3 = Ui.rgb(if filled then Kit.grad("good").bottom else C.sunk), ZIndex = 2 }, canvas)
			Ui.pill(f)
			table.insert(dots, { frame = f, model = dm })
		end

		local todayRef: TileRef? = nil
		for i, t in tiles do
			local d = m.days[i]
			if d then
				local ref = buildTile(canvas, api, d, t)
				table.insert(items, ref.holder)
				if d.status == "today" then
					todayRef = ref
				end
			end
		end
		Kit.enter(items, api)

		-- pass 4 streak line (design 5.2): the streak, its standing bonus and the next tier to reach
		local streakText = streakLines(state, api)
		if streakText then
			local sc = Kit.card(content, 58, nil, 2)
			local lbl = Kit.fit(sc, streakText, Kit.type("body"), Theme.grad.gold.top, Enum.TextXAlignment.Center, UDim2.new(1, -20, 1, -8), UDim2.fromOffset(10, 4))
			lbl.ZIndex = 5
			Motion.popIn(Kit.holder(sc), { delay = 0.15 })
		end

		local btnRow = Kit.row(content, math.max(64, api.minTouch + 8), 3)
		local today = m.days[m.day]
		local label: string
		if m.claimable then
			label = Copy.render(Copy.panels.dailyClaimDay, { day = m.day })
		else
			label = Copy.render(Copy.panels.dailyNext, { time = Format.clock(PanelModels.dailyCountdown(os.time())) })
		end
		local bw = math.min(300, api.contentW)
		local b = Kit.action(btnRow, api, label, m.claimable, function()
			if celebrating then
				return
			end
			local res = api.net.invoke("ClaimDailyGift")
			if not res.ok then
				api.toasts.showCode(res.code)
				return
			end
			api.toasts.show("DailyGiftClaimed")
			if todayRef then
				runCelebration(api, m, todayRef, dots, today)
			end
		end, { variant = "gold", width = bw, height = 64, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), breathe = true, size = Kit.type("heading") })
		if not m.claimable then
			-- countdown to the next UTC day, once a second; at zero the panel re-reads state and offers the next gift
			task.spawn(function()
				while b.Parent do
					local left = PanelModels.dailyCountdown(os.time())
					b.Text = Copy.render(Copy.panels.dailyNext, { time = Format.clock(left) })
					if left >= 86399 then
						api.refresh()
						return
					end
					task.wait(1)
				end
			end)
		end
	end,
}
