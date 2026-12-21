--!strict
-- Toast system: Notify keys -> Copy.toasts -> rows at the top-centre. Roblox runtime.
-- Lives in its own ScreenGui (DisplayOrder 25: above the panels at 20, below the cinematic card at 30) so a toast
-- raised with a panel open no longer hides under the scrim. Rows are CanvasGroups that slide and fade (spec 2.3, 5.4).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Format = require(script.Parent.Format)
local Cursor = require(script.Parent.Cursor)
local Kit7 = require(script.Parent.Kit7)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Theme7 = require(script.Parent.Theme7)
local TierStyle = require(script.Parent.TierStyle)
local NoticeThrottle = require(script.Parent.NoticeThrottle)
local ToastQueue = require(script.Parent.ToastQueue)
local PanelNav = require(script.Parent.PanelNav)
local ShopModel = require(script.Parent.ShopModel)
local Ui = require(script.Parent.UiKit)
local Audio = require(script.Parent.Audio)
local Deps = require(script.Parent.Deps)
local EarlyCopy = require(script.Parent.EarlyCopy)
local FeatureGateClient = require(script.Parent.FeatureGateClient)

local Toasts = {}

-- ui7 3D icons per tone (Icons7.toast in the manifest): tick, cross, the blue info badge, the warning triangle.
local ICON_GLYPH: { [string]: string } = { good = "check", bad = "close", info = "info", warn = "warning", flock = "flock" }

local queue = ToastQueue.new(Theme7.flow.toastRows, Theme7.flow.toastSeconds)
local gui: ScreenGui
local uiScale: UIScale
local rootFrame: Frame
local container: Frame
type View = { holder: Frame, face: CanvasGroup, shadows: { Frame }, count: TextLabel, countPill: Frame, label: TextLabel }
local views: { [number]: View } = {}
local pause = ToastQueue.newPause()
local pausedAt = 0
local held: { ToastQueue.Held } = {}
local throttle = NoticeThrottle.new()
local lastModalAt = 0 -- os.clock() when a panel or centre card was last up (NoticeThrottle.settled)
local panelOpen = false -- a panel is open: one compact row, and only critical toasts; the rest wait in `panelHeld`
local panelHeld: { ToastQueue.Held } = {}
-- Pass 7: one toast row (Theme7.flow.toastRows). A different toast waits here for the row instead of pushing the
-- showing one out; a repeat of the showing one merges into its count chip.
type Waiting = { key: string, text: string, tone: string, seconds: number?, creatureId: string?, bump: number, style: ToastQueue.Style? }
local waiting: { Waiting } = {}
local MAX_WAITING = 6

-- Every UIStroke on a row: the face's, the holder's and the kit's Shadow block's (the ink outline lives there).
local function rowStrokes(v: { face: Instance, shadows: { Frame } }): { UIStroke }
	local out = {}
	local holder = v.face.Parent
	local list: { Instance } = { v.face }
	if holder then
		table.insert(list, holder)
	end
	for _, sh in v.shadows do
		table.insert(list, sh)
	end
	for _, inst in list do
		for _, st in inst:GetChildren() do
			if st:IsA("UIStroke") then
				if st:GetAttribute("BaseTransparency") == nil then
					st:SetAttribute("BaseTransparency", st.Transparency)
				end
				table.insert(out, st)
			end
		end
	end
	return out
end

local function numberFmt(_: string, v: any): string
	if type(v) == "number" then
		return Format.coins(v)
	end
	return tostring(v)
end

local function layoutRows()
	for i, it in queue.items do
		local v = views[it.id]
		if v then
			-- keep X: a compact row is inset, a full row is not
			Motion.tween(v.holder, Motion.dur.base, "decel", { Position = UDim2.new(v.holder.Position.X.Scale, 0, 0, ToastQueue.yOf(queue, i)) })
		end
	end
end

-- The row's shadow frames sit in the holder beside the CanvasGroup, so fading the face alone leaves them drawn as blank
-- coloured pills (QA 11 Dec retest 2 issue 2). Every hide and show of a row goes through here so the whole row goes.
local function setRowShown(v: View, shown: boolean, dur: number)
	Motion.cancelAll(v.face)
	Motion.tween(v.face, dur, if shown then "standard" else "exit", { GroupTransparency = if shown then 0 else 1 })
	for _, sh in v.shadows do
		Motion.cancelAll(sh)
		Motion.tween(sh, dur, if shown then "standard" else "exit", { BackgroundTransparency = if shown then 0 else 1 })
	end
	-- a CanvasGroup's own UIStroke ignores GroupTransparency, and the kit puts the ink outline on the Shadow block:
	-- without this an empty outline stays over the reveal
	for _, st in rowStrokes(v) do
		local base: number = st:GetAttribute("BaseTransparency")
		Motion.tween(st, dur, if shown then "standard" else "exit", { Transparency = if shown then base else 1 })
	end
end

-- Creature id for a toast that is about one creature (a tame); the icon is drawn on the left of the row.
local iconFor: { [number]: string } = {}

-- Sizes a row to its text (ToastQueue.pillWidth): the pill is as wide as the icon, the words and the count pill
-- need, inside the room the layout gives the stack. The label keeps shrinking as the last resort, so nothing is
-- ever clipped.
local function fitRow(v: View, item: ToastQueue.Item)
	local rowH = item.h
	local textX = rowH + 6
	local size = v.label:GetAttribute("DesignSize")
	local px: number = if type(size) == "number" then size else Theme7.type(if (item.style and item.style.compact) then "body" else "bodyL", Ui.form(), 1)
	local ok, bounds = pcall(function()
		return game:GetService("TextService"):GetTextSize(item.text, px, Enum.Font.GothamBold, Vector2.new(4000, 200))
	end)
	local textW = if ok and bounds and bounds.X > 0 then bounds.X * 1.06 + 4 else #item.text * px * 0.58 + 4
	local room = container.AbsoluteSize.X / math.max(uiScale.Scale, 0.01)
	if room < 40 then
		room = 300
	end
	local counted = item.count > 1 or PanelNav.toastGo(item.key) ~= nil -- a shortcut row carries its "Open" chip
	local w = ToastQueue.pillWidth(textW, textX, counted, room)
	v.holder.Size = UDim2.fromOffset(w, rowH)
	v.label.Size = UDim2.new(1, -(textX + (if counted then ToastQueue.COUNT_W else 16)), 1, -6)
	-- pass 11 QA2: two lines rather than a clipped end when one line cannot fit even at the smallest size
	v.label.TextWrapped = ToastQueue.wrapNeeded(textW, px, w - (textX + (if counted then ToastQueue.COUNT_W else 16)))
end

local function build(item: ToastQueue.Item)
	local tone = ToastQueue.TONES[item.tone] or ToastQueue.TONES.info
	local style: ToastQueue.Style = item.style or {}
	if style.tint then
		-- rarity tint: the colour on top, a deeper shade of it underneath (kept for the row's accents; the text itself is always the plate's label colour)
		tone = { style.tint, TierStyle.lerp(style.tint, 0x000000, 0.35) }
	end
	local compact = style.compact == true
	local ROW_H = item.h
	local slot = #queue.items
	for i, it in queue.items do
		if it == item then
			slot = i
		end
	end
	local restY = ToastQueue.yOf(queue, slot)
	-- pass 7 (brand book 4.7): an ink plate, a 3D icon, one line of white text with the colour on the key word (here
	-- the whole line takes the tone's colour when it is a rarity or a warning), a gold count chip when repeats merge
	local t7 = Theme7.component.toast
	local holder, face = Ui.plate({
		Name = "Toast", Size = UDim2.new(1, 0, 0, ROW_H), AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, restY - 16), -- centred; its width is set by fitRow (the pill hugs its text)
		radius = t7.radius, edge = t7.edge, stroke = t7.outline, canvas = true,
	}, container)
	face.GroupTransparency = 1
	local creatureIcon = Ui.creatureIcon(face, Deps.Config.Icons, iconFor[item.id], true, { Size = UDim2.fromOffset(ROW_H - 10, ROW_H - 10), Position = UDim2.fromOffset(8, 5), ZIndex = 5 })
	if not creatureIcon then
		local gs = math.min(32, ROW_H - 12)
		local glyph = Ui.icon(style.icon or ICON_GLYPH[item.tone] or "info", gs, Theme.colours.white, face)
		glyph.Position = UDim2.fromOffset(12, (ROW_H - gs) / 2)
		glyph.ZIndex = 5
	end
	iconFor[item.id] = nil
	local textX = ROW_H + 6
	local label = Ui.text({
		text = item.text, type = if compact then "body" else "bodyL", Size = UDim2.new(1, -(textX + 16), 1, -6), Position = UDim2.fromOffset(textX, 3),
		align = Enum.TextXAlignment.Left, wrapped = true, scaled = true, ZIndex = 5,
	}, face)
	label.Name = "Label"
	-- one line, always (brand book 4.7; QA ui7 round 2, N18 found two-line toasts): the text shrinks to fit the
	-- pill, down to 11 px, and never wraps
	label.TextWrapped = false
	local fitC = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	fitC.MinTextSize = 11
	fitC.Parent = label
	-- Polish 8 item 2 (brand A3, "never ink on ink"): the text colour comes from the plate fill and nothing else.
	-- It used to be the tone or rarity colour pushed towards contrast, and "Not unlocked yet" came out dark on the
	-- dark plate. One toast style: white on ink, no stroke; the tone lives in the icon.
	local plateFill = Kit7.fill("plate")
	label.TextColor3 = Ui.rgb(if plateFill then plateFill.label else Theme7.colours.white)
	local labelStroke = label:FindFirstChildOfClass("UIStroke")
	if labelStroke then
		labelStroke.Enabled = false
	end
	local pillHolder, pill = Ui.surface({ Name = "CountPill", Size = UDim2.fromOffset(46, 28), Position = UDim2.new(1, -54, 0.5, -14), radius = Theme7.radius.chip, elevation = 1, fill = "gold", stroke = Theme7.outline.thin, ZIndex = 5 }, face)
	pillHolder.Visible = item.count > 1
	local count = Ui.text({ text = "x" .. item.count, type = "label", ink = true, Size = UDim2.fromScale(1, 1), ZIndex = 6 }, pill)
	pill = pillHolder
	local shadows: { Frame } = {}
	local sh = holder:FindFirstChild("Shadow")
	if sh and sh:IsA("Frame") then
		sh.BackgroundTransparency = 1 -- fades in with the face, like the rest of the row
		table.insert(shadows, sh)
	end
	-- Toasts never take clicks: they sit over panels and the HUD (QA: they blocked clicks under Auto Tag).
	holder.Active = false
	for _, d in holder:GetDescendants() do
		if d:IsA("GuiObject") then
			d.Active = false
			d.Interactable = false
		end
	end
	holder.Interactable = false
	-- nav10: the few toasts that are about a panel carry an "Open" chip and take one tap to go there ("New blaster in
	-- the shop" opens the Blasters tab). Only these rows take clicks; every other toast still lets taps through.
	local go = PanelNav.toastGo(item.key)
	if go then
		count.Text = "Open"
		pill.Visible = true
		local tap = Instance.new("TextButton")
		tap.Name = "GoTap"
		tap.Text = ""
		tap.BackgroundTransparency = 1
		tap.Size = UDim2.fromScale(1, 1)
		tap.ZIndex = 9
		tap.AutoButtonColor = false
		tap.Active = true
		tap.Interactable = true
		tap.Parent = holder
		tap.Activated:Connect(function()
			local ok, Panels = pcall(function(): any
				return require(script.Parent.Panels :: any)
			end)
			if ok and Panels then
				Audio.play("uiClick", 0.5)
				Panels.open(go.panel, { tab = go.tab or PanelNav.tabIndex(ShopModel.TABS, go.tabName), source = "toast" })
			end
		end)
	end
	views[item.id] = { holder = holder, face = face, shadows = shadows, count = count, countPill = pill, label = label }
	fitRow(views[item.id], item)
	-- slides down 16 px and fades in (brand book 7)
	local v = views[item.id]
	for _, st in rowStrokes(v) do
		st.Transparency = 1
	end
	Motion.tween(holder, 0.24, "decel", { Position = UDim2.new(holder.Position.X.Scale, 0, 0, restY) })
	Motion.tween(face, 0.2, "standard", { GroupTransparency = 0 })
	for _, s in shadows do
		Motion.tween(s, 0.2, "standard", { BackgroundTransparency = 0 })
	end
	for _, st in rowStrokes(v) do
		Motion.tween(st, 0.2, "standard", { Transparency = st:GetAttribute("BaseTransparency") :: number })
	end
end

local function remove(item: ToastQueue.Item)
	local v = views[item.id]
	views[item.id] = nil
	if not v then
		return
	end
	Motion.cancelAll(v.holder)
	Motion.tween(v.holder, 0.18, "exit", { Position = v.holder.Position - UDim2.fromOffset(0, 16) })
	for _, sh in v.shadows do
		Motion.cancelAll(sh)
		Motion.tween(sh, 0.18, "exit", { BackgroundTransparency = 1 })
	end
	for _, st in rowStrokes(v) do
		Motion.tween(st, 0.18, "exit", { Transparency = 1 })
	end
	Motion.tween(v.face, 0.18, "exit", { GroupTransparency = 1 }):onDone(function()
		v.holder:Destroy()
	end)
end

local function reallyShow(key: string, text: string, tone: string, seconds: number?, creatureId: string?, bump: number, style: ToastQueue.Style?)
	-- one row: a different toast waits for it (a repeat of the showing one still merges below)
	local showing = queue.items[1]
	if queue.maxVisible <= 1 and showing and showing.key ~= key then
		for _, w in waiting do
			if w.key == key then
				w.bump += 1
				w.text = text
				return
			end
		end
		if #waiting < MAX_WAITING then
			table.insert(waiting, { key = key, text = text, tone = tone, seconds = seconds, creatureId = creatureId, bump = bump, style = style })
		end
		return
	end
	local item, isNew = ToastQueue.push(queue, key, text, tone, os.clock(), seconds, style)
	if isNew then
		if creatureId then
			iconFor[item.id] = creatureId
		end
		-- the queue may have dropped its oldest row
		for id, v in views do
			local alive = false
			for _, it in queue.items do
				if it.id == id then
					alive = true
					break
				end
			end
			if not alive then
				views[id] = nil
				Motion.cancelAll(v.holder)
				v.holder:Destroy()
			end
		end
		build(item)
		Audio.play(if tone == "bad" then "denied" else "toast", if style and style.compact then 0.35 else 0.6)
	else
		local v = views[item.id]
		if v then
			v.label.Text = item.text -- the wording can change between repeats (collect copies)
			v.count.Text = "x" .. item.count
			v.countPill.Visible = true
			fitRow(v, item)
			Motion.punch(v.countPill, 0.3)
			Motion.punch(v.holder, 0.04)
		end
	end
	for _ = 2, bump do
		local it = ToastQueue.push(queue, key, text, tone, os.clock(), seconds, style)
		local v = views[it.id]
		if v then
			v.count.Text = "x" .. it.count
			v.countPill.Visible = true
			fitRow(v, it)
		end
	end
	layoutRows()
end

-- `style` (ToastQueue.Style): tint, compact, group. `count` > 1 shows the row already counted up ("x3").
-- The panel host's inline notice: (text, tone) -> shown? While a panel is open a refusal is shown there.
local inlineSink: ((string, string) -> boolean)? = nil
function Toasts.setInlineSink(fn: ((string, string) -> boolean)?)
	inlineSink = fn
end

function Toasts.showText(key: string, text: string, tone: string, seconds: number?, creatureId: string?, style: ToastQueue.Style?, count: number?)
	local n = math.max(1, count or 1)
	-- pass 11 QA3: the first-session phase (tutorial through stage 3) shows icons and numbers, never a sentence
	if not (style and style.early) and FeatureGateClient.wordless() then
		local line, icon = EarlyCopy.toast(key, text, nil)
		if line == nil then
			return
		end
		text = line
		style = { tint = if style then style.tint else nil, compact = true, group = if style then style.group else nil,
			groupMax = if style then style.groupMax else nil, icon = icon, early = true }
	end
	-- live2: a one-line toast is the small pill, so it sits tight under the coin plate (Cameron: it read as mid-screen)
	if style == nil and #text <= 44 then
		style = { compact = true }
	end
	-- QA ui7 M7: toasts started while a panel was open. The flag from UI.client is polled (up to 0.25 s late) and
	-- only knows Panels; Cursor knows every modal surface (panels, the Goals panel, cards, offers) the moment it
	-- opens. Only an action the player just took and was refused (tone "bad") still shows at once.
	-- a card run counts as modal through its gaps (QA ui7 round 4: a toast flickered in between two unlock cards)
	local modalNow = panelOpen or Cursor.isFree()
	if modalNow then
		lastModalAt = os.clock()
	end
	local modal = modalNow or (lastModalAt > 0 and not NoticeThrottle.settled(lastModalAt, os.clock()) and not NoticeThrottle.isCritical(tone))
	if modal and NoticeThrottle.isCritical(tone) then
		-- QA ui7 round 2, N8: a refused action's toast was drawn over the open panel. With a panel open it goes
		-- INTO the panel (the inline notice the panel host registered); over a centre card it waits like the rest.
		if panelOpen and inlineSink and inlineSink(text, tone) then
			return
		end
		ToastQueue.hold(panelHeld, { key = key, text = text, tone = tone, seconds = seconds, creatureId = creatureId, count = n, style = style }, 6)
		return
	end
	if modal then
		ToastQueue.hold(panelHeld, { key = key, text = text, tone = tone, seconds = seconds, creatureId = creatureId, count = n, style = style }, 6)
		return
	end
	-- the same plain words again, right after they were shown: once is enough (a live row merges instead)
	if style == nil and not NoticeThrottle.isCritical(tone) then
		local live = false
		for _, it in queue.items do
			live = live or it.key == key
		end
		if not live and not NoticeThrottle.allow(throttle, "repeat:" .. key, text, os.clock(), NoticeThrottle.REPEAT_SECONDS) then
			return
		end
	end
	if ToastQueue.isPaused(pause) then
		ToastQueue.hold(held, { key = key, text = text, tone = tone, seconds = seconds, creatureId = creatureId, count = n, style = style }, 6)
		return
	end
	reallyShow(key, text, tone, seconds, creatureId, n, style)
end

-- The small collect toast (pass 4): "<Pet name> collected", tinted by rarity, one line. Repeats of the same species
-- and variant merge into "x3"; at most CollectRule.config.toastRows collect rows show at once.
function Toasts.showCollect(key: string, text: string, tint: number?, creatureId: string?, seconds: number?, maxRows: number?)
	Toasts.showText(key, text, "good", seconds or 2.2, creatureId, { tint = tint, compact = true, group = "collect", groupMax = maxRows or 2 })
end

-- Big reveals and the rebirth stack pause the toasts. New ones wait in `held`; rows already on screen fade out so
-- they cannot sit over the reveal and give the creature away (QA 11 Dec issue 2), and come back with the time they
-- had left once every owner has let go. `owner` names who is pausing ("cinematic", "rebirth").
function Toasts.setPaused(on: boolean, owner: string?)
	if not ToastQueue.setPause(pause, owner or "cinematic", on) then
		return
	end
	if on then
		pausedAt = os.clock()
		for _, v in views do
			Motion.cancelAll(v.holder)
			setRowShown(v, false, 0.15)
		end
		return
	end
	ToastQueue.shift(queue, os.clock() - pausedAt)
	for _, v in views do
		setRowShown(v, true, 0.25)
	end
	layoutRows()
	local list = held
	held = {}
	for _, h in list do
		reallyShow(h.key, h.text, h.tone, h.seconds, h.creatureId, h.count, h.style)
	end
end

-- A panel opened or closed. Open: non-critical toasts queue (they used to stack over the shop and quest cards). Closed:
-- the queue shows, oldest first. UI.client calls this from its panel watcher, and re-seats the single compact row.
function Toasts.setPanelOpen(on: boolean)
	if panelOpen == on then
		return
	end
	panelOpen = on
	if on then
		return
	end
	local list = panelHeld
	panelHeld = {}
	for _, h in list do
		Toasts.showText(h.key, h.text, h.tone, h.seconds, h.creatureId, h.style, h.count)
	end
end

-- Rows on screen now, so a tier card can sit below them.
function Toasts.rowCount(): number
	return #queue.items
end

-- Notify remote entry point: unknown keys are dropped, never shown raw.
function Toasts.show(key: string, params: { [string]: any }?)
	local entry = Copy.toast(key)
	if not entry then
		warn("Toasts: no copy for Notify key '" .. tostring(key) .. "'")
		return
	end
	local creatureId = if params and type(params.creatureId) == "string" then params.creatureId else nil
	if key == "PenFull" then
		-- the server sends this on every tame once the pen is full: once per 30 s, and again when the capacity changes
		local state = ClientState.get()
		local cap = if params and type(params.capacity) == "number" then params.capacity elseif state then state.penCapacity or -1 else -1
		if not NoticeThrottle.allow(throttle, key, tostring(cap), os.clock(), NoticeThrottle.PEN_FULL_SECONDS) then
			return
		end
	end
	local okC, Celeb = pcall(require, script.Parent.Celebrations)
	if key == "IslandUnlocked" and okC and not (Celeb :: any).allowUnlock() then
		return -- a rebirth re-unlocked it: no toast, no ribbon
	end
	-- celebrations that ride on a toast key (island ribbon, rebirth): the module sits beside this one. They run first
	-- so the rebirth stack can pause the toasts before "Rebirth 1 complete" would show over its REBIRTH word; the
	-- toast then waits in `held` and shows when the stack ends (spec 5.3: toast after).
	local ok, Celebrations = pcall(require, script.Parent.Celebrations)
	if ok then
		(Celebrations :: any).onToast(key, params)
	end
	-- The queue merges on the key alone and takes the newest text. A Copy toast whose wording comes from params
	-- ("Stage 4 unlocked", "Stage 5 unlocked") is a different message each time, so its text is part of its key:
	-- two different unlocks stay two rows instead of becoming "Stage 5 unlocked x2".
	local text = Copy.render(entry.text, params, numberFmt)
	local style: ToastQueue.Style? = nil
	if FeatureGateClient.wordless() then
		local line, icon = EarlyCopy.toast(key, text, params)
		if line == nil then
			return
		end
		text = line
		style = { compact = true, icon = icon, early = true }
	end
	Toasts.showText(if params then key .. "|" .. text else key, text, entry.tone, entry.seconds, creatureId, style)
end

-- Result code of a failed C2S Function -> toast.
function Toasts.showCode(code: string)
	local key = (Copy.codeToKey :: any)[code]
	if key then
		Toasts.show(key)
	end
end

function Toasts.applyLayout(rect: { x: number, y: number, w: number, h: number }, rows: number)
	uiScale.Scale = Ui.scale()
	rootFrame.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	gui.Enabled = true
	container.Position = UDim2.fromOffset(rect.x, rect.y)
	container.Size = UDim2.fromOffset(rect.w, rect.h)
	ToastQueue.setMax(queue, rows)
	layoutRows()
end

-- `_root` is the SplatUI root; toasts get their own higher ScreenGui instead (same insets and scale).
function Toasts.init(_root: Instance)
	gui = Ui.make("ScreenGui", {
		Name = "SplatNotify", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 25, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	local root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, gui)
	uiScale = Ui.make("UIScale", { Scale = 1 }, root)
	rootFrame = root
	container = Ui.make("Frame", { Name = "Toasts", BackgroundTransparency = 1, Size = UDim2.fromOffset(300, 144), ZIndex = 5, Active = false }, root)
	RunService.Heartbeat:Connect(function()
		if ToastQueue.isPaused(pause) then
			return
		end
		local gone = ToastQueue.update(queue, os.clock())
		for _, it in gone do
			remove(it)
		end
		if #gone > 0 then
			layoutRows()
		end
		-- Owner's Studio capture: "Pen full" sat under the open Index. It had started before the panel opened, so
		-- the hold at show time never saw it. A toast that is up when something modal opens is taken down and held
		-- with the rest; it shows again, in full, once the panel or card is gone.
		local modal = panelOpen or Cursor.isFree()
		if modal then
			lastModalAt = os.clock()
		end
		if modal then
			local pulled = false
			for i = #queue.items, 1, -1 do
				local it = queue.items[i]
				do
					table.remove(queue.items, i)
					table.insert(panelHeld, 1, { key = it.key, text = it.text, tone = it.tone, seconds = it.seconds, count = it.count, style = it.style })
					remove(it)
					pulled = true
				end
			end
			if pulled then
				layoutRows()
			end
		end
		-- nothing modal is up any more: the toasts held for it show now, oldest first
		-- ...but only once things have settled: the gap between two unlock cards is not "nothing modal"
		if not modal and #panelHeld > 0 and NoticeThrottle.settled(lastModalAt, os.clock()) then
			local list = panelHeld
			panelHeld = {}
			for _, h in list do
				Toasts.showText(h.key, h.text, h.tone, h.seconds, h.creatureId, h.style, h.count)
			end
		end
		-- the row is free: the next waiting toast takes it, after a short beat so the two do not blur together
		if #queue.items == 0 and #waiting > 0 and #gone == 0 then
			local w = table.remove(waiting, 1) :: Waiting
			reallyShow(w.key, w.text, w.tone, w.seconds, w.creatureId, w.bump, w.style)
		end
	end)
end

return Toasts
