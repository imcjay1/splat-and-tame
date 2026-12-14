--!strict
-- The notification stack (pass 4): one door for everything that tells the player something. Roblox runtime; the
-- queueing is NotifyStack (Lune-tested). API for builders: docs/ui_motion_api.md.
--
--   top toasts     Notify.toast / Notify.text   small, merged, rate-limited (Toasts, ToastQueue, NoticeThrottle)
--   centre popups  Notify.popup                 one at a time, never over a cinematic or an open panel
--   side notices   Notify.side                  short lines down the right edge
--
-- Ready-made: Notify.offlineEarnings() (the welcome-back popup) and Notify.levelUp(...).

local Players = game:GetService("Players")

local Audio = require(script.Parent.Audio)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local NotifyStack = require(script.Parent.NotifyStack)
local Present = require(script.Parent.Present)
local Cursor = require(script.Parent.Cursor)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7)
local TierStyle = require(script.Parent.TierStyle)
local Toasts = require(script.Parent.Toasts)
local ToastQueue = require(script.Parent.ToastQueue)
local Ui: any = require(script.Parent.UiKit)

local Notify = {}

Notify.priority = NotifyStack.priority

export type Button = { text: string?, variant: string?, onClick: (() -> ())? }
export type PopupSpec = {
	id: string, -- one popup per id: pushing it again while it waits replaces its content
	priority: number?, -- Notify.priority.low | normal | high | urgent
	-- either an existing panel...
	panel: string?, panelArgs: any?,
	-- ...or a card built here:
	title: string?, body: string?, icon: string?, accent: string?, -- accent: "good" | "info" | "warn" | "bad"
	amount: { value: number, from: number?, icon: string?, format: ((number) -> string)?, flyTo: GuiObject? }?, -- ticks up with a punch
	rows: { { icon: string?, text: string } }?, -- reward lines, staggered in
	button: Button?, secondary: Button?,
	autoClose: number?, sound: string?, confetti: number?,
	onShow: (() -> ())?, onClose: (() -> ())?,
	-- pass 7: the welcome-back card (mock ui7_mock_welcome_*) instead of the generic layout
	welcome: { coins: number, away: number?, cap: number?, onClaim: (() -> ())? }?,
}
export type SideSpec = { key: string, text: string, tone: string?, icon: string?, seconds: number? }

type Hooks = { openPanel: (string, any?) -> (), isPanelOpen: () -> boolean, isBusy: () -> boolean, coinsTarget: (() -> GuiObject?)? }

local stack = NotifyStack.new()
local hooks: Hooks? = nil
local gui: ScreenGui
local rootFrame: Frame
local uiScale: UIScale
local backdrop: TextButton
local sideColumn: Frame
local card: { holder: GuiObject, face: GuiObject, closing: boolean, panel: boolean, seenOpen: boolean, openedAt: number, spec: PopupSpec, done: () -> () }? = nil
local pendingDone: (() -> ())? = nil -- the Present `done` for the card being built
local sideHeld: { SideSpec } = {}
local sideViews: { [number]: { holder: GuiObject, face: GuiObject, label: TextLabel } } = {}
local viewW, viewH = 800, 450

------------------------------------------------------------------------ top toasts
-- A Copy.toasts key with params (what the server's Notify remote sends).
function Notify.toast(key: string, params: { [string]: any }?)
	Toasts.show(key, params)
end

-- Free text. `id` merges repeats ("x3"). tone: "good" | "bad" | "info" | "warn".
function Notify.text(id: string, text: string, tone: string?, seconds: number?)
	Toasts.showText(id, text, tone or "info", seconds)
end

------------------------------------------------------------------------ centre popups
-- The card's shadows sit beside its CanvasGroup face, so they fade with it by hand (the same trap as the toast rows).
local function fadeShadows(holder: Instance, shown: boolean, dur: number)
	for _, name in { "Shadow", "SoftShadow" } do
		local sh = holder:FindFirstChild(name)
		if sh and sh:IsA("GuiObject") then
			local prop = if sh:IsA("ImageLabel") then "ImageTransparency" else "BackgroundTransparency"
			if sh:GetAttribute("RestAlpha") == nil then
				sh:SetAttribute("RestAlpha", (sh :: any)[prop])
			end
			local rest: number = sh:GetAttribute("RestAlpha")
			if shown then
				(sh :: any)[prop] = 1
			end
			Motion.tween(sh, dur, if shown then "standard" else "exit", { [prop] = if shown then rest else 1 })
		end
	end
end

local function closeCard(instant: boolean?)
	local c = card
	if not c or c.closing then
		return
	end
	c.closing = true
	local finished = false
	local function done()
		if finished then
			return
		end
		finished = true
		if card == c then
			card = nil
		end
		c.holder:Destroy()
		backdrop.Visible = false
		Cursor.release("popup")
		if c.spec.onClose then
			task.spawn(c.spec.onClose)
		end
		c.done() -- the centre is free: the presentation queue moves on
	end
	if instant then
		Motion.closeInstant(c.face, { backdrop = backdrop, blur = false })
		done()
	else
		Audio.play("uiClose", 0.5)
		fadeShadows(c.holder, false, 0.14)
		Motion.close(c.face, done, { backdrop = backdrop, blur = false })
		task.delay(0.6, done) -- if the close motion is ever cancelled, the queue must still move on
	end
end

local function buildCard(spec: PopupSpec)
	local accent = (ToastQueue.TONES :: any)[spec.accent or "info"] or ToastQueue.TONES.info
	local w = math.min(360, viewW - 32)
	local pad = 18
	local y = pad
	local holder, face = Ui.surface({
		Name = "Popup", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, 100),
		radius = Theme.radius.large, elevation = 3, fill = "surface", canvas = true, ZIndex = 5,
	}, rootFrame)
	local function line(text: string, token: string, colour: number, h: number): TextLabel
		local l = Ui.text({ text = text, type = token, colour = colour, wrapped = true, scaled = true, Size = UDim2.new(1, -pad * 2, 0, h), Position = UDim2.fromOffset(pad, y), ZIndex = 5 }, face)
		y += h + 8
		return l
	end
	-- QA pass 4 B3: the title was the accent darkened (ensureContrast darkens a fill under white text), which is
	-- unreadable on the dark card. It is now the accent lightened until it reads on both ends of the surface gradient.
	local surface = Theme.grad.surface
	local titleColour = TierStyle.readableOn(accent[1], { surface.top, surface.bottom }, NotifyStack.TITLE_CONTRAST)
	local staged: { GuiObject } = {}
	if spec.icon then
		local ic = Ui.icon(spec.icon, 56, nil, face)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.new(0.5, 0, 0, y)
		ic.ZIndex = 5
		y += 56 + 8
		table.insert(staged, ic)
	end
	if spec.title then
		table.insert(staged, line(spec.title, "heading", titleColour, 34))
	end
	local amountLabel: TextLabel? = nil
	local am = spec.amount
	if am then
		local row = Ui.make("Frame", { Name = "Amount", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(0, 52), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 5 }, face)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local ic = Ui.icon(am.icon or "coin", 44, nil, row)
		ic.LayoutOrder = 1
		local fmt: (number) -> string = am.format or (Format.coins :: any)
		local l = Ui.text({ text = fmt(am.from or 0), type = "display", colour = Theme.colours.coin, Size = UDim2.fromOffset(0, 52), ZIndex = 5 }, row)
		l.AutomaticSize = Enum.AutomaticSize.X
		l.LayoutOrder = 2
		amountLabel = l
		y += 52 + 8
	end
	if spec.body then
		local bodySize = Theme.type("body", Ui.form(), Ui.scale())
		local bodyH = NotifyStack.textHeight(#spec.body, w - pad * 2, bodySize)
		table.insert(staged, line(spec.body, "body", Theme.colours.text, bodyH))
	end
	for _, r in spec.rows or {} do
		local row = Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.new(1, -pad * 2, 0, 30), Position = UDim2.fromOffset(pad, y), ZIndex = 5 }, face)
		local x = 0
		if r.icon then
			local ic = Ui.icon(r.icon, 26, nil, row)
			ic.Position = UDim2.fromOffset(0, 2)
			ic.ZIndex = 5
			x = 34
		end
		Ui.text({ text = r.text, type = "body", colour = Theme.colours.text, align = Enum.TextXAlignment.Left, scaled = true, Size = UDim2.new(1, -x, 1, 0), Position = UDim2.fromOffset(x, 0), ZIndex = 5 }, row)
		y += 34
		table.insert(staged, row)
	end
	y += 6
	local btnH = math.max(52, Ui.minTouch())
	local buttons: { { def: Button, primary: boolean } } = {}
	if spec.secondary then
		table.insert(buttons, { def = spec.secondary, primary = false })
	end
	table.insert(buttons, { def = spec.button or {}, primary = true })
	local bw = (w - pad * 2 - (#buttons - 1) * 10) / #buttons
	local primaryFace: GuiObject? = nil
	for i, b in buttons do
		local def = b.def
		local btn = Ui.button({
			label = def.text or Copy.notify.ok, variant = def.variant or (if b.primary then "good" else "button"),
			width = bw, height = btnH, Position = UDim2.fromOffset(pad + (i - 1) * (bw + 10), y), ZIndex = 6,
			onClick = function()
				local c = card
				if not c or c.closing then
					return
				end
				if b.primary and am and am.flyTo and amountLabel then
					Motion.flyFrom(amountLabel, am.flyTo, am.icon or "coin", 12, {})
				end
				if def.onClick then
					task.spawn(def.onClick)
				end
				closeCard()
			end,
		}, face)
		if b.primary then
			primaryFace = btn
		end
	end
	y += btnH + pad
	holder.Size = UDim2.fromOffset(w, y)

	card = { holder = holder, face = face, closing = false, panel = false, seenOpen = true, openedAt = os.clock(), spec = spec, done = pendingDone or function() end }
	backdrop.Visible = true
	Cursor.hold("popup") -- PC: the pointer is free and visible while a card is up
	Audio.play(spec.sound or "uiOpen", 0.7)
	Motion.open(face, { backdrop = backdrop, blur = false }) -- dim only: a popup is lighter than a panel
	fadeShadows(holder, true, 0.2)
	Motion.stagger(staged, nil, { step = 0.05 })
	if am and amountLabel then
		task.delay(0.18, function()
			if card and card.face == face and amountLabel.Parent then
				Motion.countTo(amountLabel, am.from or 0, am.value, nil, am.format)
			end
		end)
	end
	if primaryFace then
		Motion.breathe(primaryFace, {})
	end
	if (spec.confetti or 0) > 0 then
		task.delay(0.2, function()
			if holder.Parent then
				Motion.confetti(holder.AbsolutePosition + Vector2.new(holder.AbsoluteSize.X / 2, 20), spec.confetti :: number, { accent[1], Theme.colours.coin, Theme.colours.white })
			end
		end)
	end
	if spec.autoClose then
		-- never less than the queue's read time, however short the caller asked for
		task.delay(Present.readSeconds(spec.autoClose), function()
			if card and card.face == face then
				closeCard()
			end
		end)
	end
	if spec.onShow then
		task.spawn(spec.onShow)
	end
end

-- The welcome-back card (pass 7, mock ui7_mock_welcome_*): a teal header with the clock, the pen in a well on the
-- left, and on the right the line, the amount in hero gold ticking up, "Away 1h 42m" and "Earns for up to 2h" chips
-- and one Collect button. No close button: Collect is the only way out. On Collect the coins fly to the coin plate.
local function buildWelcome(spec: PopupSpec)
	local wl = spec.welcome :: any
	local form = Ui.form()
	local cov = Theme7.popupCoverage[form] or Theme7.popupCoverage.phone
	local w = math.floor(math.clamp(viewW * cov.w * 1.05, 320, 700))
	local h = math.floor(math.clamp(viewH * cov.h, 240, 380))
	local holder, face = Ui.surface({
		Name = "Welcome", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h),
		radius = Theme7.radius.panel, elevation = 3, fill = "paper", stroke = Theme7.outline.panel, canvas = true, ZIndex = 5,
	}, rootFrame)
	local hdr = Ui.header(face, "offline", Copy.ui7Hud.welcomeTitle, "clock", { closeSpace = 0 })
	local top = hdr.frame.Size.Y.Offset + 10
	local pad = 14
	local wellW = math.floor((w - pad * 3) * 0.42)
	local _, well = Ui.well({ Name = "Pen", Size = UDim2.fromOffset(wellW, h - top - pad), Position = UDim2.fromOffset(pad, top), ZIndex = 5 }, face)
	Ui.burst(well)
	local pen = Ui.icon("pen", math.floor(math.min(wellW, h - top - pad) * 0.62), nil, well)
	pen.AnchorPoint = Vector2.new(0.5, 0.5)
	pen.Position = UDim2.fromScale(0.5, 0.55)
	pen.ZIndex = 6
	local stackIc = Ui.icon("coin", math.floor(wellW * 0.22), nil, well)
	stackIc.AnchorPoint = Vector2.new(1, 0)
	stackIc.Position = UDim2.new(1, -8, 0, 8)
	stackIc.ZIndex = 6
	local rx = pad * 2 + wellW
	local rw = w - rx - pad
	local staged: { GuiObject } = {}
	local line = Ui.text({ Name = "Line", text = Copy.ui7Hud.welcomeLine, type = "body", ink = "soft", wrapped = true, scaled = true,
		Size = UDim2.fromOffset(rw, 26), Position = UDim2.fromOffset(rx, top), ZIndex = 6 }, face)
	table.insert(staged, line)
	local row = Ui.make("Frame", { Name = "Amount", BackgroundTransparency = 1, Position = UDim2.fromOffset(rx, top + 30), Size = UDim2.fromOffset(rw, 60), ZIndex = 6 }, face)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local coinIc = Ui.icon("coin", 48, nil, row)
	coinIc.LayoutOrder = 1
	local amount = Ui.text({ Name = "Value", text = "+0", type = "hero", font = "hero", colour = Theme7.accent.gold.base, Size = UDim2.fromOffset(0, 58), ZIndex = 7 }, row)
	amount.AutomaticSize = Enum.AutomaticSize.X
	amount.LayoutOrder = 2
	table.insert(staged, row)
	local chips = Ui.make("Frame", { Name = "Chips", BackgroundTransparency = 1, Position = UDim2.fromOffset(rx, top + 96), Size = UDim2.fromOffset(rw, 34), ZIndex = 6 }, face)
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	local cw = math.floor((rw - 8) / 2)
	if wl.away and wl.away > 0 then
		local c1 = Ui.chip({ Name = "Away", text = Copy.render(Copy.ui7Hud.awayChip, { away = Format.away(wl.away) }), variant = "teal", width = cw, height = 32, icon = "clock", iconSize = 20, LayoutOrder = 1 }, chips)
		c1.LayoutOrder = 1
	end
	if wl.cap and wl.cap > 0 then
		local c2 = Ui.chip({ Name = "Cap", text = Copy.render(Copy.ui7Hud.capChip, { cap = Format.away(wl.cap) }), variant = "paper", width = cw, height = 32, LayoutOrder = 2 }, chips)
		c2.LayoutOrder = 2
	end
	table.insert(staged, chips)
	local bh = math.max(52, Ui.minTouch())
	local collected = false
	local btn = Ui.button({
		Name = "Collect", label = Copy.ui7Hud.collect, variant = "green", width = rw, height = bh, Position = UDim2.fromOffset(rx, h - pad - bh), ZIndex = 7,
		onClick = function()
			if collected then
				return
			end
			collected = true
			local target = hooks and hooks.coinsTarget and hooks.coinsTarget()
			if target then
				Motion.flyFrom(amount, target, "coin", 14, {})
			end
			if wl.onClaim then
				task.spawn(wl.onClaim)
			end
			task.delay(0.25, closeCard)
		end,
	}, face)
	table.insert(staged, btn)
	card = { holder = holder, face = face, closing = false, panel = false, seenOpen = true, openedAt = os.clock(), spec = spec, done = pendingDone or function() end }
	backdrop.Visible = true
	Cursor.hold("popup")
	Audio.play("uiOpen", 0.7)
	Motion.open(face, { backdrop = backdrop, blur = false })
	fadeShadows(holder, true, 0.2)
	Motion.stagger(staged, nil, { step = 0.05 })
	task.delay(0.2, function()
		if card and card.face == face then
			Motion.countTo(amount, 0, wl.coins, 0.9, function(n: number): string
				return "+" .. Format.withCommas(math.floor(n))
			end)
		end
	end)
	Motion.breathe(btn, {})
end

local function openPopup(spec: PopupSpec, done: () -> ())
	local h = hooks
	if spec.panel then
		if not h then
			done()
			return
		end
		-- a panel-backed popup (the offline panel): the panel is the card; it counts as showing until it closes
		card = { holder = rootFrame, face = rootFrame, closing = false, panel = true, seenOpen = false, openedAt = os.clock(), spec = spec, done = done }
		h.openPanel(spec.panel, spec.panelArgs)
		if spec.onShow then
			task.spawn(spec.onShow)
		end
		return
	end
	pendingDone = done
	local ok, err = pcall(if spec.welcome then buildWelcome else buildCard, spec)
	pendingDone = nil
	if not ok then
		warn("Notify: popup '" .. tostring(spec.id) .. "' failed: " .. tostring(err))
		card = nil
		backdrop.Visible = false
		Cursor.release("popup")
		done()
	end
end

-- Queues a centre popup. Returns "queued", "updated" (same id was waiting: content replaced) or "showing".
function Notify.popup(spec: PopupSpec): string
	-- Pass 7: every centre card goes through the one presentation queue (Present), with stage cards, island
	-- ribbons and tame reveals, so no two things are ever in the centre together.
	return Present.enqueue({
		id = spec.id, priority = spec.priority,
		show = function(done: () -> ())
			openPopup(spec, done)
		end,
		hide = function()
			local c = card
			if c and c.spec == spec and not c.panel then
				closeCard(true)
			end
		end,
	})
end

function Notify.cancelPopup(id: string)
	local c = card
	if c and c.spec.id == id and not c.panel then
		closeCard() -- on screen: it leaves with its close motion, then the queue moves on
	else
		Present.cancel(id)
	end
end

-- Centre items waiting or showing (cards, stage cards, ribbons).
function Notify.pending(): number
	return Present.pending()
end

------------------------------------------------------------------------ side notices
local function layoutSide()
	for i, it in stack.side do
		local v = sideViews[it.id]
		if v then
			Motion.tween(v.holder, Motion.dur.base, "decel", { Position = UDim2.fromOffset(0, NotifyStack.sideY(i)) })
		end
	end
end

local function removeSide(id: number)
	local v = sideViews[id]
	sideViews[id] = nil
	if not v then
		return
	end
	Motion.cancelAll(v.holder)
	Motion.slideOut(v.face, "right", function()
		v.holder:Destroy()
	end, { distance = 24 })
end

-- A short line on the right edge (a pet levelled up, offline earnings are on). Same key merges; a key repeats at most
-- every NotifyStack.config.sideInterval seconds. Never takes taps.
-- Pass 7: the right-edge side notices are retired (Theme7.flow.sideRows = 0). The API stays for callers; a side
-- notice is now a toast in the one toast row (it waits behind a centre moment like every toast).
function Notify.side(spec: SideSpec)
	Toasts.showText("side:" .. spec.key, spec.text, spec.tone or "info", spec.seconds)
end

------------------------------------------------------------------------ ready-made
-- The welcome-back popup. With no arguments it queues the existing Offline panel (it reads the pending amount from
-- state and claims through ClaimOfflineEarnings). Pass coins and onClaim to show a card instead.
local lastSummary: { away: number?, cap: number? }
function Notify.offlineEarnings(opts: { coins: number?, body: string?, onClaim: (() -> ())?, priority: number? }?): string
	local o = opts or {}
	if o.coins == nil then
		return Notify.popup({ id = "offline", panel = "offline", priority = o.priority or Notify.priority.high })
	end
	-- pass 7: the Paintbox welcome-back card; the away time and the cap come from the last OfflineSummary
	local away = (o :: any).away or lastSummary.away
	local cap = (o :: any).cap or lastSummary.cap
	return Notify.popup({
		id = "offline", priority = o.priority or Notify.priority.high,
		welcome = { coins = o.coins, away = away, cap = cap, onClaim = o.onClaim },
	})
end

-- The last welcome-back summary from the server (Retention sends the card; this remembers what its chips need).
lastSummary = { away = nil :: number?, cap = nil :: number? }

-- A level-up. big = true: a centre popup with the reward rows (player level, a milestone). Otherwise a side notice
-- ("Puff Bun reached level 3"). `name` is the pet's name for pet level-ups.
function Notify.levelUp(opts: { level: number, name: string?, big: boolean?, rows: { { icon: string?, text: string } }?, id: string?, onClose: (() -> ())? })
	if opts.big then
		Notify.popup({
			id = opts.id or "levelUp", priority = Notify.priority.normal, accent = "good", icon = "star", sound = "petLevelUp", confetti = 24,
			title = Copy.render(Copy.notify.levelUpTitle, { level = opts.level }),
			body = if opts.name then Copy.render(Copy.notify.petLevelUp, { pet = opts.name, level = opts.level }) else Copy.render(Copy.notify.levelUpBody, { level = opts.level }),
			rows = opts.rows, onClose = opts.onClose,
		})
		return
	end
	Audio.play("petLevelUp", 0.6)
	Notify.side({
		key = "LevelUp:" .. (opts.name or "player"), tone = "good", icon = "star",
		text = if opts.name then Copy.render(Copy.notify.petLevelUp, { pet = opts.name, level = opts.level }) else Copy.render(Copy.notify.levelUpBody, { level = opts.level }),
	})
end

------------------------------------------------------------------------ wiring
-- Something else has taken part of the right edge (the player list while it is open): side notices go under it.
local sideClear: { x: number, y: number, w: number, h: number }? = nil
local sideBaseY = 0
function Notify.setSideClear(rect: { x: number, y: number, w: number, h: number }?)
	sideClear = rect
	if sideColumn then
		local y = sideBaseY
		if rect and rect.y + rect.h + 8 > y then
			y = rect.y + rect.h + 8
		end
		sideColumn.Position = UDim2.fromOffset(sideColumn.Position.X.Offset, y)
	end
end

function Notify.applyLayout(info: any, hud: any?)
	if not gui then
		return
	end
	uiScale.Scale = Ui.scale()
	rootFrame.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	viewW, viewH = info.viewW, info.viewH
	-- clear of the stage strip, the chips above it and the toast column on every device (NotifyStack.sideRect)
	local avoid: { any } = {}
	if hud then
		for _, key in { "strip", "pen", "flock", "toasts" } do
			if hud[key] then
				table.insert(avoid, hud[key])
			end
		end
	end
	local r = NotifyStack.sideRect(viewW, viewH, info.margin.right, info.form == "phone", avoid)
	sideColumn.Size = UDim2.fromOffset(r.w, r.h)
	sideBaseY = r.y
	sideColumn.Position = UDim2.fromOffset(r.x, r.y)
	Notify.setSideClear(sideClear)
end

function Notify.init(h: Hooks)
	hooks = h
	gui = Ui.make("ScreenGui", {
		Name = "SplatPopups", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 22, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- above panels (20), under toasts (25) and reveals (30)
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	rootFrame = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, gui)
	uiScale = Ui.make("UIScale", { Scale = 1 }, rootFrame)
	backdrop = Ui.make("TextButton", {
		Name = "Backdrop", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Visible = false,
		BackgroundColor3 = Ui.rgb(Theme.colours.scrim), BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(3, 3), ZIndex = 1,
	}, rootFrame)
	sideColumn = Ui.make("Frame", { Name = "Side", BackgroundTransparency = 1, Active = false, ZIndex = 3, Size = UDim2.fromOffset(200, 140) }, rootFrame)
	-- the welcome-back chips: remember the away time and cap of the last summary (Retention shows the card)
	task.spawn(function()
		local ok, Net = pcall(function()
			return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any
		end)
		if ok and Net then
			Net.onEvent("OfflineSummary", function(_coins: any, seconds: any, capSeconds: any)
				lastSummary.away = if type(seconds) == "number" then seconds else nil
				lastSummary.cap = if type(capSeconds) == "number" then capSeconds else nil
			end)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.15)
			local now = os.clock()
			local c = card
			if c and c.panel and not c.closing then
				-- the panel has been seen open and is now closed (or never opened: something closed it at once)
				local open = h.isPanelOpen()
				if open then
					c.seenOpen = true
				elseif c.seenOpen or now - c.openedAt > 0.5 then
					card = nil
					if c.spec.onClose then
						task.spawn(c.spec.onClose)
					end
					c.done()
				end
			end
			-- side notices never sit beside a centre card or a reveal: they wait, then show
			local busy = Present.isBusy()
			sideColumn.Visible = not busy
			if not busy and #sideHeld > 0 then
				local list = sideHeld
				sideHeld = {}
				for _, sp in list do
					Notify.side(sp)
				end
			end
			local gone = NotifyStack.updateSide(stack, now)
			for _, it in gone do
				removeSide(it.id)
			end
			if #gone > 0 then
				layoutSide()
			end
		end
	end)
end

return Notify
