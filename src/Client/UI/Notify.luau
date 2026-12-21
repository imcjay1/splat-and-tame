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
local LevelUpStage = require(script.Parent.LevelUpStage)
local RewardCard = require(script.Parent.RewardCard)
local Cursor = require(script.Parent.Cursor)
local Theme = require(script.Parent.Theme)
local Kit7 = require(script.Parent.Kit7)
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
	burst: number?, -- a ray burst turning behind the card, this many times its size (the level-up card)
	stage: { level: number }?, -- the player's level-up: a staged celebration (LevelUpStage) instead of the generic card
	rowsTitle: string?, -- a small heading over the reward lines
	onShow: (() -> ())?, onClose: (() -> ())?,
	downgrade: (() -> ())?, -- R1 first-session budget: the toast form shown instead of the card (FirstSession)
	-- pass 9 (blasters9): a picture under the header, drawn by the caller into a transparent frame artH tall (the
	-- new-blaster reveal puts a spinning ViewportFrame there)
	art: ((frame: Frame) -> ())?, artH: number?,
	-- pass 11 summary11: tiles for the one unlock summary panel (UnlockSummaryModel.Tile). A popup with tiles is a tile
	-- on that panel instead of a card (onClose runs when the panel closes); the card is only the fallback.
	summary: { any }?,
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

-- Pass 7 (QA ui7 M5): every generic card is a Paintbox popup: a paper body with the ink outline, a header slab in the
-- card's colour carrying its 3D icon and title, ink text on paper, the amount in hero gold, buttons sized to fit.
local ACCENT7: { [string]: string } = { good = "green", info = "blue", warn = "orange", bad = "red" }

-- Polish pass 8 (#8): the player's level-up is a celebration, not a dialog. LevelUpStage draws it (violet slab, the
-- level badge in mega, LEVEL UP in hero, reward tiles, rays, one "Nice!" button); the queue, the scrim, the cursor
-- and the close are the same as every other card's.
local function buildLevelStage(spec: PopupSpec)
	local st: any
	st = LevelUpStage.build(rootFrame, {
		level = (spec.stage :: any).level, rows = spec.rows, viewW = viewW, viewH = viewH, form = Ui.form(),
		heroText = Copy.ui7skills.levelUpHero, buttonText = Copy.ui7skills.nice,
		onPrimary = function()
			local c = card
			if not c or c.closing or c.holder ~= st.holder then
				return
			end
			st.leave() -- rays off, the skill point token flies to the Skills tile
			closeCard()
		end,
	})
	card = { holder = st.holder, face = st.face, closing = false, panel = false, seenOpen = true, openedAt = os.clock(), spec = spec, done = pendingDone or function() end }
	backdrop.Visible = true
	Cursor.hold("popup")
	Audio.play(spec.sound or "uiOpen", 0.7)
	Motion.open(st.face, { backdrop = backdrop, blur = false })
	st.play()
	if spec.onShow then
		task.spawn(spec.onShow)
	end
end

local function buildCard(spec: PopupSpec)
	if spec.stage then
		buildLevelStage(spec)
		return
	end
	local accent = (ToastQueue.TONES :: any)[spec.accent or "info"] or ToastQueue.TONES.info
	local ramp = ACCENT7[spec.accent or "info"] or (if Theme7.accent[spec.accent or ""] then spec.accent :: string else "blue")
	local cov = Theme7.popupCoverage[Ui.form()] or Theme7.popupCoverage.phone
	local w = math.floor(math.clamp(viewW * cov.w, 300, 460))
	local pad = 18
	local holder, face = Ui.surface({
		Name = "Popup", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, 100),
		radius = Theme7.radius.panel, elevation = 3, fill = "paper", stroke = Theme7.outline.panel, canvas = true, ZIndex = 5,
	}, rootFrame)
	local hdr = Ui.header(face, "unlock", spec.title or "", spec.icon, { variant = ramp, closeSpace = 0 })
	if spec.burst and not Motion.isReduced() then
		-- behind the card (the holder is not clipped): slow rays in the card's colour, gone with the card
		local rays = Ui.burst(holder)
		rays.Size = UDim2.fromScale(spec.burst, spec.burst)
		rays.ZIndex = 0
		local tint = Ui.rgb(Theme7.ramp(ramp).top)
		for _, d in rays:GetDescendants() do
			if d:IsA("ImageLabel") then
				d.ImageColor3 = tint
				d.ImageTransparency = 0.25
			elseif d:IsA("Frame") then
				d.BackgroundColor3 = tint
				d.BackgroundTransparency = 0.45
			end
		end
		Motion.popIn(rays, { from = 0.4, delay = 0.05 })
		Motion.loop(rays, 18, "linear", { Rotation = 360 }, false)
	end
	local y = hdr.frame.Size.Y.Offset + 12
	local function line(text: string, token: string, _colour: number, h: number): TextLabel
		local l = Ui.text({ text = text, type = token, ink = true, wrapped = true, scaled = true, Size = UDim2.new(1, -pad * 2, 0, h), Position = UDim2.fromOffset(pad, y), ZIndex = 5 }, face)
		y += h + 8
		return l
	end
	-- QA pass 4 B3: the title was the accent darkened (ensureContrast darkens a fill under white text), which is
	-- unreadable on the dark card. It is now the accent lightened until it reads on both ends of the surface gradient.
	local surface = Theme.grad.surface
	local titleColour = TierStyle.readableOn(accent[1], { surface.top, surface.bottom }, NotifyStack.TITLE_CONTRAST)
	local staged: { GuiObject } = {}
	local _ = titleColour -- the title lives in the header slab now
	if spec.art then
		local artH = spec.artH or 150
		local artFrame = Ui.make("Frame", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.new(1, -pad * 2, 0, artH), Position = UDim2.fromOffset(pad, y), ZIndex = 5 }, face)
		local okArt, errArt = pcall(spec.art, artFrame)
		if not okArt then
			warn("Notify: popup art failed: " .. tostring(errArt))
		end
		table.insert(staged, artFrame)
		y += artH + 8
	end
	local amountLabel: TextLabel? = nil
	local am = spec.amount
	if am then
		local row = Ui.make("Frame", { Name = "Amount", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(0, 52), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 5 }, face)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, Theme7.spacing.panel.sibling), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local ic = Ui.icon(am.icon or "coin", 44, nil, row)
		ic.LayoutOrder = 1
		local fmt: (number) -> string = am.format or (Format.coins :: any)
		local l = Ui.text({ text = fmt(am.from or 0), type = "hero", font = "hero", colour = Theme7.accent.gold.base, Size = UDim2.fromOffset(0, 52), ZIndex = 5 }, row)
		l.AutomaticSize = Enum.AutomaticSize.X
		l.LayoutOrder = 2
		amountLabel = l
		y += 52 + 8
	end
	if spec.body then
		local bodySize = Theme.type("body", Ui.form(), Ui.scale())
		local bodyH = NotifyStack.textHeight(#spec.body, w - pad * 2, bodySize)
		table.insert(staged, line(spec.body, "body", Theme7.colours.ink, bodyH))
	end
	if spec.rowsTitle and spec.rows and #spec.rows > 0 then
		local heading = Ui.text({
			Name = "RowsTitle", text = spec.rowsTitle, type = "micro", colour = Theme7.ramp(ramp).onLight, outline = false, align = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -pad * 2, 0, 18), Position = UDim2.fromOffset(pad, y), ZIndex = 5,
		}, face)
		y += 22
		table.insert(staged, heading)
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
		Ui.text({ text = r.text, type = "body", ink = true, align = Enum.TextXAlignment.Left, scaled = true, Size = UDim2.new(1, -x, 1, 0), Position = UDim2.fromOffset(x, 0), ZIndex = 5 }, row)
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
	-- buttons always fit inside the card (QA ui7 M5: the OK button ran off the right edge)
	-- 8 px between the two DRAWN buttons: each draws a 3 px outline outside its box (owner's spacing rule; the
	-- boxes were 10 px apart, so the buttons were 4 px apart on screen)
	local btnGap = Kit7.pad(Kit7.space("sibling"), Kit7.bleed("button"), Kit7.bleed("button"), "x")
	local bw = math.floor((w - pad * 2 - (#buttons - 1) * btnGap) / #buttons)
	local primaryFace: GuiObject? = nil
	for i, b in buttons do
		local def = b.def
		local btn = Ui.button({
			label = def.text or Copy.notify.ok, variant = def.variant or (if b.primary then "green" else "paper"),
			width = bw, height = btnH, minSize = math.min(48, bw), Position = UDim2.fromOffset(pad + (i - 1) * (bw + btnGap), y), ZIndex = 6,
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
				-- a card in a Paintbox ramp (the violet level-up) throws its own colour; tone cards keep theirs
				local own: number = if Theme7.accent[spec.accent or ""] then Theme7.ramp(ramp).base else accent[1]
				Motion.confetti(holder.AbsolutePosition + Vector2.new(holder.AbsoluteSize.X / 2, 20), spec.confetti :: number, { own, Theme.colours.coin, Theme.colours.white })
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
	local ok, err = pcall(buildCard, spec)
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
		id = spec.id, priority = spec.priority, downgrade = spec.downgrade,
		summary = spec.summary, summaryClosed = spec.onClose,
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
-- The welcome-back card: brief 4's Offline panel (mock ui7_mock_welcome_*), through the Present queue. It reads the
-- pending coins from state and pays through ClaimOfflineEarnings on Collect; `coins` and `onClaim` are ignored
-- (kept in the signature for older callers).
function Notify.offlineEarnings(opts: { coins: number?, body: string?, onClaim: (() -> ())?, priority: number? }?): string
	local o = opts or {}
	return Notify.popup({ id = "offline", panel = "offline", priority = o.priority or Notify.priority.high })
end

-- A level-up. big = true: a centre popup with the reward rows (player level, a milestone). Otherwise a side notice
-- ("Puff Bun reached level 3"). `name` is the pet's name for pet level-ups.
function Notify.levelUp(opts: { level: number, name: string?, big: boolean?, rows: { { icon: string?, text: string } }?, id: string?, onClose: (() -> ())? })
	if opts.big then
		-- QA N17: level and skill moments are violet (Theme7.role.skill), the point is the skill point token, and a
		-- player's every-5th level is the bigger moment: rays behind the card, more confetti and a named reward list.
		local player = opts.name == nil
		local milestone = player and opts.level % 5 == 0
		local rows = opts.rows
		if player and rows then
			rows = table.clone(rows)
			for i, r in rows do
				if r.icon == "star" then
					rows[i] = { icon = "skillpoint", text = r.text } -- callers still name the old glyph for the point
				end
			end
		end
		if player then
			-- 16 Dec reward bundling: a player's level up is a row on the combined Rewards card (with the stamp or
			-- achievement that landed beside it), not a card of its own. Level ups always open the card, even in Compact.
			local parts: { string } = {}
			local extra: { any } = {} -- pass 11 summary11: each reward row is a tile (icon and number)
			for _, r in rows or {} do
				table.insert(parts, r.text)
				if r.icon == "skillpoint" then
					table.insert(extra, { key = "skillpoint", kind = "skillpoint", icon = "skillpoint", count = 1 })
				elseif r.icon == "egg" then
					table.insert(extra, { key = "egg:level", kind = "egg", icon = "egg", count = 1, countPrefix = "+" })
				elseif r.icon == "stat_luck" then
					table.insert(extra, { key = "boost:luck", kind = "boost", icon = "stat_luck", label = "x2" })
				end
			end
			RewardCard.submit({
				id = "level:" .. tostring(opts.level), kind = "level", icon = "level_up", value = opts.level, tiles = extra,
				title = Copy.render(Copy.rewards.levelTitle, { level = opts.level }),
				line = if #parts > 0 then table.concat(parts, ", ") else Copy.rewards.levelLine,
			})
			if opts.onClose then
				task.spawn(opts.onClose)
			end
			if milestone then
				Audio.play("goalDone", 0.5)
			end
			return
		end
		-- a pet's big level-up keeps the card; its violet header carries the gold star (the green arrow fought it)
		Notify.popup({
			id = opts.id or "levelUp", priority = Notify.priority.normal, accent = Theme7.role.skill, icon = "star", sound = "petLevelUp",
			summary = { { key = "petlevel:" .. tostring(opts.name), kind = "petlevel", icon = "pet_level", count = opts.level, countPrefix = "Lv", value = opts.level } },
			confetti = if milestone then 60 else 24, burst = if milestone then 2.6 else nil,
			rowsTitle = if milestone then Copy.render(Copy.ui7skills.levelReward, { level = opts.level }) else nil,
			title = Copy.render(Copy.notify.levelUpTitle, { level = opts.level }),
			body = if opts.name then Copy.render(Copy.notify.petLevelUp, { pet = opts.name, level = opts.level }) else Copy.render(Copy.notify.levelUpBody, { level = opts.level }),
			rows = rows, onClose = opts.onClose,
			downgrade = function()
				Audio.play("petLevelUp", 0.6)
				Notify.side({ key = "LevelUp:" .. (opts.name or "player"), tone = "good", icon = "level_up",
					text = if opts.name then Copy.render(Copy.notify.petLevelUp, { pet = opts.name, level = opts.level }) else Copy.render(Copy.notify.levelUpBody, { level = opts.level }) })
				if opts.onClose then
					task.spawn(opts.onClose)
				end
			end,
		})
		if milestone then
			Audio.play("goalDone", 0.5)
		end
		return
	end
	Audio.play("petLevelUp", 0.6)
	Notify.side({
		key = "LevelUp:" .. (opts.name or "player"), tone = "good", icon = "level_up",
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
