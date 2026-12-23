--!strict
-- Pass 11 unlock summary (Cameron, 21 Dec 18:18: "hundreds of pop-ups one after the other ... put into one pop-up
-- showing everything you unlocked all at the same time ... a low opacity, well structured pop-up that players can
-- easily close"). Roblox runtime; the rules are UnlockSummaryModel (Lune-tested).
--
-- Every centre reward or unlock card (RevealCard, level ups, skill points, stamps and badges, gate and island
-- unlocks, blaster upgrades, quests) is a Present item that carries `summary` tiles. Present hands those to the
-- collector here instead of queueing a card each: tiles that arrive within a short window, or while the panel is
-- queued or open, all land on ONE panel. The panel is a Present item itself, so it never shows during the tutorial
-- (the budget holds the tiles) and never over a tame reveal or an open panel.
--
-- The panel: a light dim (the world shows through), a dark translucent card, a header with a sparkle and the tile
-- count, a grid of tiles (icon plus a number, or at most two words), staggered pop-in. One big X; a tap outside, B on
-- a gamepad and AUTO_CLOSE seconds of nothing also close it. As it leaves, the HUD comes back and each new
-- feature's icon flies to its HUD button. It keeps clear of the walk-up BuyPanel (above it or beside it; it waits
-- out of sight when there is no room). Pet popups above animals (PetPopup) are not part of this.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local FeatureGateClient = require(script.Parent.FeatureGateClient) :: any
local HudFrame = require(script.Parent.HudFrame)
local Layout = require(script.Parent.Layout)
local Model = require(script.Parent.UnlockSummaryModel)
local Motion = require(script.Parent.Motion)
local Present = require(script.Parent.Present)
local RevealCard = require(script.Parent.RevealCard)
local TierArt = require(script.Parent.TierArt)
local Theme7 = require(script.Parent.Theme7) :: any
local Ui: any = require(script.Parent.UiKit)

local UnlockSummary = {}

UnlockSummary.Model = Model
UnlockSummary.FLY_WAIT = 0.35 -- the HUD slides back before the icons fly home
UnlockSummary.FLY_SECONDS = 0.6
UnlockSummary.POLL = 0.25 -- idle and BuyPanel checks (a task loop, not a per-frame handler)
UnlockSummary.DIM = 0.78 -- backdrop transparency: low opacity, the world shows through
UnlockSummary.CARD = 0.22 -- card transparency
local ACTION = "SplatSummaryClose"

local player = Players.LocalPlayer
local st = Model.new()
local pendingClosers: { () -> () } = {}
local openClosers: { () -> () } = {}
local taps: { [string]: () -> () } = {} -- tile key -> its tap action (a blaster opens the shop)
local counter = 0
local flushQueued = false
local gui: ScreenGui? = nil

type View = {
	redraw: () -> (),
	close: (source: string) -> (),
	closing: boolean,
	shownAt: number,
	panel: GuiObject,
}
local view: View? = nil

-- The walk-up BuyPanel's rect in screen pixels, or nil. Lazy: BuyPanel waits for Onboarding at require time.
local avoidProbe: (() -> { x: number, y: number, w: number, h: number }?)? = nil
function UnlockSummary.setAvoidProbe(fn: (() -> { x: number, y: number, w: number, h: number }?)?)
	avoidProbe = fn
end
UnlockSummary.HOLD = 9
local holdProbe: () -> boolean = function()
	return false
end
local screenProbe: () -> boolean = function()
	return false
end
-- 23 Dec: a screen the player opened (a panel, the skill tree, a hatching egg). The tiles wait until it is closed, however long.
function UnlockSummary.setScreenProbe(fn: () -> boolean)
	screenProbe = fn
end
function UnlockSummary.setHoldProbe(fn: () -> boolean)
	holdProbe = fn
end
local function avoidPx(): { x: number, y: number, w: number, h: number }?
	if avoidProbe then
		local ok, r = pcall(avoidProbe :: any)
		return if ok then r else nil
	end
	local mod = script.Parent:FindFirstChild("BuyPanel")
	local ok, r = pcall(function(): any
		local BP = if mod then require(mod :: any) else nil
		return if BP and type(BP.rect) == "function" then BP.rect() else nil
	end)
	return if ok then r else nil
end

local function ensure(): ScreenGui
	if gui and gui.Parent then
		return gui :: ScreenGui
	end
	gui = Ui.make("ScreenGui", {
		Name = "SplatSummary", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 28, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	return gui :: ScreenGui
end

local function sfx(key: string, fallback: string, volume: number?)
	local ok, snd = pcall(Audio.play, key, volume)
	if not ok or snd == nil then
		pcall(Audio.play, fallback, volume)
	end
end

-- look12: every tile is a bright block in its kind's own colour (Theme7 ramps, as the rest of the game's buttons and
-- cards), so nine unlocks read as nine different prizes instead of nine grey squares.
local RAMP: { [string]: string } = {
	jackpot = "gold", island = "gold", stage = "green", feature = "blue", blaster = "orange", level = "violet", skillpoint = "violet", rebirth = "teal",
	egg = "pink", rare = "pink", unlock = "blue", achievement = "gold", badge = "gold", stamp = "orange", milestone = "teal", quest = "green",
	petlevel = "teal", boost = "green", coins = "gold", gems = "pink", reward = "teal",
}
local function rampFor(t: Model.Tile): any
	return Theme7.accent[RAMP[t.kind] or "teal"] or Theme7.accent.teal
end

------------------------------------------------------------------------ the panel
-- Layout in design points for the current screen: (lay, scale, viewW, viewH).
local function measure(n: number): (Model.Lay?, number)
	local g = ensure()
	local size = g.AbsoluteSize
	local info = Layout.compute(math.max(size.X, 1), math.max(size.Y, 1), UserInputService.TouchEnabled, nil)
	local scale = info.scale
	local okTop, top = pcall(HudFrame.safeTop, size, 0, scale)
	local a = avoidPx()
	local avoid = if a then { x = a.x / scale, y = a.y / scale, w = a.w / scale, h = a.h / scale } else nil
	return Model.layout(info.viewW, info.viewH, n, if okTop then top else nil, avoid, info.compact, scale), scale
end
UnlockSummary._measure = measure

local function draw(done: () -> ()): View
	local g = ensure()
	local root = Ui.make("Frame", { Name = "Summary", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, g)
	local scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	-- the tap-outside layer: a light dim, so the world still shows through
	local dim = Ui.make("TextButton", {
		Name = "Dim", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(Theme7.colours.scrim),
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1,
	}, g)
	Motion.tween(dim, 0.2, "standard", { BackgroundTransparency = UnlockSummary.DIM })
	local panel = Ui.make("Frame", {
		Name = "Panel", BackgroundColor3 = Ui.rgb(Theme7.colours.ink), BackgroundTransparency = UnlockSummary.CARD, BorderSizePixel = 0,
		Size = UDim2.fromOffset(200, 120), ZIndex = 4, Active = true,
	}, root)
	Ui.corner(panel, 26)
	Ui.gradient(panel, 0x5A4BD8, 0x241A66, 90)
	local edge = Ui.stroke(panel, 4, 0xFFFFFF, 0)
	TierArt.gradient(edge, TierArt.look.Gold.rim, 60, 5)
	-- light turning slowly behind the card: a prize, not a form
	if not Motion.isLowEffects() then
		local rays = TierArt.image("rays_12", panel, 1, 0xFFE27A, 3, 0.62)
		if rays then
			rays.Size = UDim2.fromScale(1.7, 1.7)
			local sq = Instance.new("UIAspectRatioConstraint")
			sq.DominantAxis = Enum.DominantAxis.Width
			sq.Parent = rays
			if not Motion.isReduced() then
				Motion.loop(rays, 26, "linear", { Rotation = 360 })
			end
		end
	end
	-- a tap on the card is an interaction (it restarts the idle clock), never a close
	local sink = Ui.make("TextButton", {
		Name = "Sink", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4,
	}, panel)
	local head = Ui.make("Frame", { Name = "Header", BackgroundTransparency = 1, ZIndex = 5 }, panel)
	local headIcon = Ui.icon("chest_open", 40, nil, head)
	headIcon.Name = "HeadIcon"
	headIcon.AnchorPoint = Vector2.new(0, 0.5)
	headIcon.Position = UDim2.new(0, 0, 0.5, 0)
	headIcon.ZIndex = 6
	local headCount = Ui.text({
		Name = "Count", text = "", type = "title", font = "hero", fit = true, minSize = 14, align = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -50, 1, 0), Position = UDim2.fromOffset(50, 0), ZIndex = 6,
	}, head)
	TierArt.gradient(headCount, TierArt.look.Gold.text, 90, nil)
	if not Motion.isReduced() then
		Motion.loop(headIcon, 0.6, "sine", { Rotation = 8 }, true)
	end
	local grid = Ui.make("ScrollingFrame", {
		Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, ZIndex = 5,
		ScrollingDirection = Enum.ScrollingDirection.Y, ClipsDescendants = true, CanvasSize = UDim2.fromOffset(0, 0),
	}, panel)

	local me: View
	local drawnKeys: { [string]: boolean } = {}
	local tileViews: { [string]: GuiObject } = {}
	local hidden = false
	local firstDraw = true

	local function relayout()
		if me.closing then
			return
		end
		local all = Model.tiles(st)
		local tiles = Model.capped(all)
		local lay, scale = measure(#tiles)
		scaleObj.Scale = scale
		root.Size = UDim2.fromScale(1 / scale, 1 / scale)
		if not lay then
			-- no room clear of the BuyPanel: wait out of sight (the idle clock waits too)
			if not hidden then
				hidden = true
				panel.Visible = false
				dim.BackgroundTransparency = 1
			end
			Model.touch(st, os.clock())
			return
		end
		if hidden then
			hidden = false
			panel.Visible = true
			dim.BackgroundTransparency = UnlockSummary.DIM
			Motion.popIn(panel, { from = 0.85 })
		end
		local L = lay :: Model.Lay
		panel.Position = UDim2.fromOffset(L.panel.x, L.panel.y)
		panel.Size = UDim2.fromOffset(L.panel.w, L.panel.h)
		head.Position = UDim2.fromOffset(L.head.x, L.head.y)
		head.Size = UDim2.fromOffset(L.head.w, L.head.h)
		headCount.Text = tostring(#all)
		grid.Position = UDim2.fromOffset(L.grid.x, L.grid.y)
		grid.Size = UDim2.fromOffset(L.grid.w, L.grid.h)
		grid.CanvasSize = UDim2.fromOffset(0, L.rows * (L.tile + L.gap) - L.gap)
		grid.ScrollBarThickness = if L.scrolls then 4 else 0
		local fresh = 0
		local keep: { [string]: boolean } = {}
		for _, t in tiles do
			keep[t.key] = true
		end
		for key, tv in tileViews do
			if not keep[key] then
				tv:Destroy() -- pushed out of the best MAX_TILES by a better one
				tileViews[key] = nil
			end
		end
		for i, t in tiles do
			local cell = L.cells[i]
			local word = Model.tileWord(t, cell.w) -- fits whole at WORD_PX, or the tile is icon only (QA3: "SHOOT...")
			local sig = string.format("%d,%d,%d|%s|%s", cell.x, cell.y, cell.w, tostring(word), t.icon)
			local holder = tileViews[t.key]
			if holder and holder:GetAttribute("Sig") == sig then
				holder.Name = "Tile_" .. i
				continue -- unchanged: keep it (and its animation)
			end
			if holder then
				holder:Destroy() -- rebuilt at its new cell and size (a stacked count may have changed)
			end
			holder = Ui.make("Frame", {
				Name = "Tile_" .. i, BackgroundColor3 = Ui.rgb(rampFor(t).edge), BorderSizePixel = 0,
				Position = UDim2.fromOffset(cell.x, cell.y), Size = UDim2.fromOffset(cell.w, cell.h), ZIndex = 6,
			}, grid)
			local h = holder :: GuiObject
			h:SetAttribute("TileKey", t.key)
			h:SetAttribute("TileKind", t.kind)
			h:SetAttribute("Sig", sig)
			tileViews[t.key] = h
			Ui.corner(h, 18)
			local ramp = rampFor(t)
			local big = Model.rank(t.kind) >= 85
			local ink = Ui.stroke(h, 3, Theme7.colours.ink, 0)
			ink.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			local face = Ui.make("Frame", { Name = "Face", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -6), ClipsDescendants = true, ZIndex = 6 }, h)
			Ui.corner(face, 18)
			if big then
				TierArt.gradient(face, TierArt.look.Gold.face, 70, nil)
			else
				Ui.gradient(face, ramp.top, ramp.bottom, 90)
			end
			TierArt.image("glow_soft", face, 1.25, 0xFFFFFF, 6, 0.45)
			local iconSize = math.floor(cell.w * (if word then 0.64 else 0.74))
			local ic = Ui.icon(t.icon, iconSize, nil, h)
			ic.Name = "Icon"
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = if word then UDim2.fromScale(0.5, 0.39) else UDim2.fromScale(0.5, 0.47)
			ic.ZIndex = 7
			if word then
				local wl = Ui.text({
					Name = "Word", text = word :: string, type = "label", font = "hero", fit = true, minSize = Model.WORD_PX,
					AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -8, 0.26, 0), ZIndex = 8,
				}, h)
				if wl and wl:IsA("TextLabel") then
					wl.TextTruncate = Enum.TextTruncate.None
				end
			end
			local tap = taps[t.key]
			if tap then
				local hit = Ui.make("TextButton", { Name = "Hit", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, h)
				hit.Activated:Connect(function()
					task.spawn(tap)
					me.close("x")
				end)
			end
			if not drawnKeys[t.key] then
				drawnKeys[t.key] = true
				fresh += 1
				-- staggered pop-in; a tile that joins an open panel pops at once
				local delay = if firstDraw then (i - 1) * Model.STAGGER else 0
				Motion.popIn(h, { from = 0.4, delay = delay })
				-- QA3 (p11d_05): late tiles stayed at the pop's start scale when their spring was cut; land them anyway
				task.delay(delay + 0.8, function()
					local sc = h:FindFirstChildOfClass("UIScale")
					if sc and h.Parent then
						sc.Scale = 1
					end
				end)
			end
		end
		if fresh > 0 and L.scrolls then
			grid.CanvasPosition = Vector2.new(0, 0)
		end
		firstDraw = false
	end

	local function finish(list: { Model.Tile })
		local flyers = Model.flyers(list)
		task.delay(UnlockSummary.FLY_WAIT, function()
			local flew = false
			if not Motion.isReduced() then
				for _, t in flyers do
					local from = tileViews[t.key]
					local target = RevealCard.target(t.featureId :: string)
					if from and target and RevealCard.onScreen(target) then
						local at = from.AbsolutePosition + from.AbsoluteSize / 2
						local ok = pcall(Motion.flyTo, Vector2.new(at.X, at.Y), target, t.icon, 1, { size = 48 })
						flew = flew or ok
						task.delay(UnlockSummary.FLY_SECONDS - 0.05, function()
							if target.Parent then
								Motion.pop(target, { peak = 1.2 })
							end
						end)
					end
				end
			end
			task.delay(if flew then UnlockSummary.FLY_SECONDS else 0, function()
				root:Destroy()
				dim:Destroy()
				local closers = openClosers
				openClosers = {}
				for _, fn in closers do
					task.spawn(fn)
				end
				done()
			end)
		end)
	end

	me = {
		redraw = relayout,
		closing = false,
		shownAt = os.clock(),
		panel = panel,
		close = function(source: string)
			if me.closing or Model.closeFor(source, st.open, os.clock() - me.shownAt) ~= "close" then
				return
			end
			me.closing = true
			if view == me then
				view = nil
			end
			pcall(function()
				ContextActionService:UnbindAction(ACTION)
			end)
			local list = Model.close(st) -- from now, new tiles start the next panel
			sfx("uiClose", "uiOpen", 0.5)
			Motion.tween(dim, 0.18, "exit", { BackgroundTransparency = 1 })
			Motion.tween(Motion.scaleOf(panel), 0.18, "backIn", { Scale = 0 })
			task.delay(0.2, function()
				panel.Visible = false
			end)
			finish(list)
			;(UnlockSummary :: any).schedule() -- defined further down
		end,
	}
	dim.Activated:Connect(function()
		me.close("outside")
	end)
	sink.Activated:Connect(function()
		Model.touch(st, os.clock())
	end)
	local _, scale0 = measure(1)
	local closeFace = Ui.closeButton(panel, function()
		me.close("x")
	end, Model.closeSize(scale0))
	local closeBtn = panel:FindFirstChild("Close")
	if closeBtn and closeBtn:IsA("GuiObject") then
		closeBtn.AnchorPoint = Vector2.new(1, 0)
		closeBtn.Position = UDim2.new(1, -8, 0, 8)
		closeBtn.ZIndex = 10
		-- QA3 (p11d_05: a red square with no X): the X is drawn, two white bars with an ink outline, never an image
		-- that may not have loaded
		local face: Instance = closeFace or closeBtn
		for _, d in closeBtn:GetDescendants() do
			if d.Name == "Icon" and d:IsA("ImageLabel") then
				d:Destroy()
			end
		end
		if not face:FindFirstChild("X") then
			for _, rot in { 45, -45 } do
				local bar = Ui.make("Frame", {
					Name = "X", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.62, 0.15), Rotation = rot, BackgroundColor3 = Color3.new(1, 1, 1),
					BorderSizePixel = 0, ZIndex = 12, Active = false,
				}, face)
				Ui.corner(bar, 4)
				Ui.stroke(bar, 2, Theme7.colours.ink)
			end
		end
	end
	ContextActionService:BindActionAtPriority(ACTION, function(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin and Model.CLOSE_KEYS[input.KeyCode.Name] then
			me.close("pad_b")
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.ButtonB)
	relayout()
	Motion.popIn(panel, { from = 0.7 })
	if not Motion.isReduced() then
		local p = panel.AbsolutePosition + panel.AbsoluteSize / 2
		Motion.confetti(Vector2.new(p.X, p.Y), if Motion.isLowEffects() then 12 else 40, { Theme7.accent.gold.base, 0xFF4F6D, 0x3DDC84, 0x4FA3FF })
	end
	-- one sound for the whole panel: the player's level fanfare when a level is on it, else the reveal chime
	local hasLevel = false
	for _, t in st.shown do
		hasLevel = hasLevel or t.kind == "level"
	end
	if hasLevel then
		sfx("levelUpFanfare", "goalDone", 0.7)
	else
		sfx("Reveal", "goalDone", 0.8)
	end
	return me
end
UnlockSummary._draw = draw

------------------------------------------------------------------------ the loop
-- One pass of the open panel's checks: auto-close once idle, keep clear of the BuyPanel. Returns false once closed.
function UnlockSummary.poll(): boolean
	local v = view
	if not v or v.closing then
		return false
	end
	if Model.idle(st, os.clock()) then
		v.close("auto")
		return false
	end
	v.redraw()
	return true
end

local function openPanel()
	counter += 1
	local id = "summary:" .. counter
	local leaving: (() -> boolean)? = nil
	Present.enqueue({
		id = id,
		priority = Present.priority.normal,
		maxSeconds = 120,
		hudSeconds = 90,
		-- drawn until it starts to leave: the HUD comes back for the fly-home
		drawnProbe = function(): boolean
			return leaving ~= nil and not (leaving :: () -> boolean)()
		end,
		show = function(done: () -> ())
			local ok, v = pcall(draw, done)
			if not ok then
				warn("UnlockSummary: " .. tostring(v))
				Model.close(st)
				local closers = openClosers
				openClosers = {}
				for _, fn in closers do
					task.spawn(fn)
				end
				done()
				return
			end
			local me = v :: View
			view = me
			Model.touch(st, os.clock())
			leaving = function(): boolean
				return me.closing
			end
			task.spawn(function()
				while UnlockSummary.poll() do
					task.wait(UnlockSummary.POLL)
				end
			end)
		end,
		hide = function()
			local v = view
			if v then
				v.close("auto")
			end
		end,
	})
end

-- Opens the waiting tiles once the window is quiet and there is room (clear of the BuyPanel).
function UnlockSummary.tick(): boolean
	flushQueued = false
	local now = os.clock()
	if not Model.due(st, now) then
		local left = Model.waitLeft(st, now)
		if left then
			UnlockSummary.schedule(left + 0.03)
		end
		return false
	end
	if screenProbe() then
		UnlockSummary.schedule(UnlockSummary.POLL)
		return false
	end
	-- a pet popup is up: let it finish first, so the two never share the screen (at most HOLD seconds)
	if holdProbe() and now - st.lastAt < UnlockSummary.HOLD then
		UnlockSummary.schedule(UnlockSummary.POLL)
		return false
	end
	local lay = measure(math.min(#st.pending, Model.MAX_TILES + 1))
	if not lay then
		UnlockSummary.schedule(UnlockSummary.POLL)
		return false
	end
	Model.flush(st, now)
	openClosers = pendingClosers
	pendingClosers = {}
	openPanel()
	return true
end

function UnlockSummary.dismiss()
	local v = view
	if v and not v.closing then
		v.close("auto")
	end
end

function UnlockSummary.schedule(after: number?)
	if flushQueued then
		return
	end
	local left = after or Model.waitLeft(st, os.clock())
	if left == nil then
		return
	end
	flushQueued = true
	task.delay(left, UnlockSummary.tick)
end

-- Adds tiles (an item's `summary`). `closed` runs once the panel that showed them has gone.
function UnlockSummary.add(tiles: { Model.Tile }, closed: (() -> ())?): string
	local now = os.clock()
	local verdict = "ignored"
	for _, t in tiles do
		local tap = (t :: any).tap
		if type(tap) == "function" then
			taps[t.key] = tap
		end
		local v = Model.add(st, t, now)
		if v ~= "ignored" then
			verdict = v
		end
	end
	if verdict == "ignored" then
		return verdict
	end
	if closed then
		table.insert(if st.open then openClosers else pendingClosers, closed)
	end
	if st.open then
		local v = view
		if v and not v.closing then
			pcall(v.redraw)
			sfx("uiOpen", "uiOpen", 0.4)
		end
	else
		UnlockSummary.schedule()
	end
	return verdict
end

-- the features with a HUD button of their own
local onHud: { [string]: boolean } = {}
for _, id in FeatureGateClient.FeatureGate.hud do
	onHud[id] = true
end

-- Present's collector: every item carrying tiles lands here.
local function collect(item: Present.Item): boolean
	local tiles = item.summary
	if type(tiles) ~= "table" or #tiles == 0 then
		return false
	end
	if FeatureGateClient.firstStages() then
		local few = Model.early(tiles :: any, onHud)
		if #few == 0 then -- nothing worth stopping a new player for: over before it started
			if item.summaryClosed then
				task.spawn(item.summaryClosed)
			end
			return true
		end
		tiles = few :: any
	end
	return UnlockSummary.add(tiles :: any, item.summaryClosed) ~= "ignored"
end

function UnlockSummary.isOpen(): boolean
	return st.open
end

function UnlockSummary.close(source: string?)
	local v = view
	if v then
		v.close(source or "x")
	end
end

-- tests: the open panel's view (shownAt, closing)
function UnlockSummary._view(): any
	return view
end

function UnlockSummary.state(): Model.State
	return st
end

Present.setCollector(collect)

return UnlockSummary
