--!strict
-- Panel host: one modal panel at a time (index, rebirth, daily, eggs, offline, settings, shop, unlock).
-- Its own ScreenGui (SplatPanels, above the HUD) holds a backdrop and one window: header band with the panel's
-- accent, optional segmented tabs, a scroll area with edge fades, and a close button hanging off the top-right corner.
-- Opening a panel locks the blaster so taps do not fire. Panels live in Panels/<Name>.luau and expose
-- { title, accent, icon, watch = {state paths}, tabs?, render(content, api, args), onClose? }; the host re-renders an
-- open panel when a watched path changes. Layout maths is PanelModels (Lune-tested). Roblox runtime.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local BlasterLink = require(script.Parent.BlasterLink)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local Layout = require(script.Parent.Layout)
local PanelClose = require(script.Parent.PanelClose)
local PanelModels = require(script.Parent.PanelModels)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Kit = require(script.Kit)
local Cursor = require(script.Parent.Cursor)
local Motion = require(script.Parent.Motion)
local Ui: any = require(script.Parent.UiKit)

local sessionStart = os.clock()
local Panels = {}

local C = Theme.colours :: any
local LOCK = "panel"
local PAD = PanelModels.WINDOW_PAD

local modules: { [string]: any } = {
	index = require(script.Index),
	rebirth = require(script.Rebirth),
	daily = require(script.Daily),
	eggs = require(script.Eggs),
	offline = require(script.Offline),
	settings = require(script.Settings),
	shop = require(script.Shop),
	unlock = require(script.Unlock),
	map = require(script.Map),
	pets = require(script.Pets),
	stageEgg = require(script.StageEgg),
	quests = require(script.Quests),
	skills = require(script.Skills),
}

local gui: ScreenGui
local rootFrame: Frame
local rootScale: UIScale
local backdrop: TextButton
local window: CanvasGroup
local face: any
local headerLayer: CanvasGroup?
local titleLabel: TextLabel
local titleIcon: GuiObject?
local closeHolder: GuiObject
local tabsRow: Frame
local content: ScrollingFrame
local contentGroup: CanvasGroup -- wraps the scroll area so a tab switch can fade it as one
local fadeTop: Frame
local fadeBottom: Frame
local layoutInfo: Layout.Info
local winW, winH = 540, 440
local openName: string? = nil
local openArgs: any = nil
local eggShop = { slots = {} :: any, restockAt = 0 }
local playTame: (any) -> () = function() end
local coinBurst: (number) -> () = function() end
local coinsTargetHook: (() -> GuiObject?)? = nil
local dirty = false
local holdUntil = 0 -- a celebration is playing: watched re-renders wait until it ends
local pendingFirst = false
local closeToken = 0
local tabIndex = 1
local tabsApi: any = nil
local tabsFor: string? = nil
local tabToken = 0
local overlay: Frame -- popovers (Index detail) live here, above the content and the close button

local api: any

------------------------------------------------------------------------ header
-- Header layer: rounded top band plus a square filler over its lower half (so only the top corners are round).
local function buildHeaderLayer(top: number, bottom: number, h: number): CanvasGroup
	local layer = Ui.make("CanvasGroup", { Name = "HeaderLayer", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h), ZIndex = 2 }, face)
	local band = Ui.frame({ Name = "Band", Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Ui.rgb(bottom) }, layer)
	Ui.corner(band, Theme.radius.xl)
	Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(top), Ui.rgb(bottom)), Rotation = 90 }, band)
	band.BackgroundColor3 = Color3.new(1, 1, 1) -- gradients multiply the fill
	local filler = Ui.frame({ Name = "Filler", Position = UDim2.new(0, 0, 0, math.floor(h / 2)), Size = UDim2.new(1, 0, 0, h - math.floor(h / 2)), BackgroundColor3 = Ui.rgb(bottom) }, layer)
	Ui.make("UIGradient", { Color = ColorSequence.new(Ui.rgb(Theme.lerpHex(top, bottom, 0.5)), Ui.rgb(bottom)), Rotation = 90 }, filler)
	filler.BackgroundColor3 = Color3.new(1, 1, 1)
	-- paint-drip pattern tiled over the band (art only)
	local pattern = Ui.slice("panel_header_pattern", { Name = "Pattern", Size = UDim2.new(1, 0, 0, h), ImageTransparency = 0.88, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(128, 32), ZIndex = 2 }, layer)
	if pattern then
		Ui.corner(pattern, Theme.radius.xl)
	end
	-- soft highlight along the top, and an ink line under the band
	local gl = Ui.frame({ Name = "Gloss", BackgroundColor3 = Ui.rgb(0xFFFFFF), Position = UDim2.fromOffset(6, 5), Size = UDim2.new(1, -12, 0, math.floor(h * 0.34)) }, layer)
	Ui.corner(gl, Theme.radius.normal)
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.72), NumberSequenceKeypoint.new(1, 1) }) }, gl)
	Ui.frame({ Name = "Line", Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = Ui.rgb(C.ink), BackgroundTransparency = 0.35 }, layer)
	return layer
end

local function accentColours(mod: any, args: any): (number, number)
	if mod.islandHeader and args then
		local island = if args.islandId then api.config.IslandById[args.islandId] else nil
		local a, b = PanelModels.islandHeader(island)
		if a and b then
			return a, b
		end
	end
	local g = Kit.grad(mod.accent or "button")
	return g.top, g.bottom
end

local function setHeader(top: number, bottom: number, animate: boolean)
	local h = PanelModels.frame(winW, winH, layoutInfo.minTouch, false).header
	local old = headerLayer
	local new = buildHeaderLayer(top, bottom, h)
	headerLayer = new
	if animate and old then
		new.GroupTransparency = 1
		Motion.tween(new, 0.18, "standard", { GroupTransparency = 0 }).finished:Once(function()
			old:Destroy()
		end)
	elseif old then
		old:Destroy()
	end
end

local function setTitle(mod: any, dark: boolean)
	titleLabel.Text = mod.title
	titleLabel.TextColor3 = Ui.rgb(if dark then C.ink else C.white)
	local stroke = titleLabel:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Enabled = not dark
	end
	if titleIcon then
		titleIcon:Destroy()
		titleIcon = nil
	end
	if mod.icon then
		local ic = Ui.icon(mod.icon, 40, mod.iconTint or (if dark then C.ink else C.white), face)
		ic.Position = UDim2.fromOffset(18, math.floor((PanelModels.frame(winW, winH, layoutInfo.minTouch, false).header - 40) / 2))
		ic.ZIndex = 6
		titleIcon = ic
	end
end

------------------------------------------------------------------------ rendering
local function updateFades()
	local pos, canvas, view = content.CanvasPosition.Y, content.AbsoluteCanvasSize.Y, content.AbsoluteSize.Y
	fadeTop.Visible = pos > 2
	fadeBottom.Visible = canvas - view - pos > 2
end

local function render()
	local mod = if openName then modules[openName] else nil
	if not mod then
		return
	end
	local first = pendingFirst
	pendingFirst = false
	local scroll = content.CanvasPosition
	Kit.clear(content)
	api.firstRender = first
	api.tab = tabIndex
	local ok, err = pcall(mod.render, content, api, openArgs)
	api.firstRender = false
	if not ok then
		warn("Panels: " .. tostring(openName) .. " render failed: " .. tostring(err))
	end
	task.defer(function()
		content.CanvasPosition = if first then Vector2.zero else scroll
		updateFades()
	end)
end

local function applyBands(hasTabs: boolean)
	local b = PanelModels.frame(winW, winH, layoutInfo.minTouch, hasTabs)
	titleLabel.Size = UDim2.fromOffset(math.max(40, b.titleW - 48), b.header)
	titleLabel.Position = UDim2.fromOffset(66, 0)
	closeHolder.Position = UDim2.fromOffset(b.closeX, b.closeY)
	closeHolder.Size = UDim2.fromOffset(b.closeSize, b.closeSize)
	tabsRow.Visible = hasTabs
	tabsRow.Position = UDim2.fromOffset(14, b.tabsTop)
	tabsRow.Size = UDim2.fromOffset(winW - 28, b.tabs)
	contentGroup.Position = UDim2.fromOffset(14, b.contentTop)
	contentGroup.Size = UDim2.fromOffset(winW - 28, b.contentH)
	fadeTop.Position = contentGroup.Position
	fadeTop.Size = UDim2.fromOffset(winW - 28 - 6, 16)
	fadeBottom.Position = UDim2.fromOffset(14, b.contentTop + b.contentH - 16)
	fadeBottom.Size = UDim2.fromOffset(winW - 28 - 6, 16)
	api.minTouch = layoutInfo.minTouch
	api.contentH = b.contentH
	api.contentW = winW - 28 - 8 -- the list's width: scroll area minus its right padding (the 5 px bar floats inside it)
	api.windowW, api.windowH = winW, winH
	api.form, api.landscape = layoutInfo.form, layoutInfo.landscape
	Kit.form = layoutInfo.form
end

local selectTab: ((number) -> ())? = nil -- what a tap on tab i does (the connected swap and re-render)
local tabCount = 0

local function buildTabs(mod: any)
	if tabsApi then
		tabsApi.frame:Destroy()
		tabsApi = nil
	end
	tabsFor = nil
	selectTab, tabCount = nil, 0
	local labels = if mod.tabs then mod.tabs(api) else nil
	if not labels or #labels == 0 then
		return
	end
	tabsFor = openName
	tabCount = #labels
	selectTab = function(i: number)
		local dir = if i > tabIndex then -1 elseif i < tabIndex then 1 else 0 -- a later tab pushes the content left
		tabIndex = i
		pendingFirst = true
		Audio.play("uiClick", 0.5)
		overlay:ClearAllChildren()
		-- a quick second tap just replaces the swap in flight
		tabToken += 1
		local token = tabToken
		Motion.cancelAll(contentGroup)
		if Motion.isReduced() then
			content.CanvasPosition = Vector2.zero
			render()
			return
		end
		-- pass 4: a connected swap. The old tab slides out towards the side the new tab is on, the new one arrives
		-- from the other side, then its items pop in.
		Motion.swap(contentGroup, dir, function()
			if token ~= tabToken or not openName then
				return
			end
			content.CanvasPosition = Vector2.zero
			render()
		end)
	end
	tabsApi = Ui.tabs(tabsRow, labels, selectTab :: (number) -> ())
	tabsApi.frame.Size = UDim2.fromScale(1, 1)
	tabsApi.select(tabIndex, false)
end

------------------------------------------------------------------------ public
function Panels.refresh()
	if openName then
		render()
	end
end

function Panels.isOpen(): boolean
	return openName ~= nil
end

-- Switches the open panel to tab i exactly as a tap on the tab would (the bar slides, the content swaps), without
-- closing the panel. Returns false when no panel with tabs is open or i is not one of its tabs. Panel modules reach
-- it as api.setTab(i).
function Panels.setTab(i: number): boolean
	local fn = selectTab
	if not openName or not tabsApi or not fn or type(i) ~= "number" or i < 1 or i > tabCount then
		return false
	end
	if i ~= tabIndex then
		tabsApi.select(i, true)
		fn(i)
	end
	return true
end

function Panels.current(): string?
	return openName
end

-- Bottom edge of the open window's header and tab bands in design px (toasts stay below it), or nil while closed.
function Panels.bandsBottom(): number?
	if openName == nil or layoutInfo == nil then
		return nil
	end
	local b = PanelModels.frame(winW, winH, layoutInfo.minTouch, tabsApi ~= nil)
	local _, y = PanelModels.windowOrigin(layoutInfo.viewW, layoutInfo.viewH, layoutInfo.margin, winW, winH, b.closeSize)
	return y + b.contentTop
end

-- The open panel's window, for gamepad focus (PadNav). nil while closed.
function Panels.window(): GuiObject?
	return if openName ~= nil then window else nil
end

-- Re-renders of watched state wait this long (a celebration is on screen). One render happens afterwards.
function Panels.pauseRender(seconds: number)
	holdUntil = math.max(holdUntil, os.clock() + seconds)
	local name = openName
	task.delay(seconds + 0.02, function()
		if openName == name and os.clock() >= holdUntil then
			render()
		end
	end)
end

-- End a pause early (a hold-to-confirm was released) and show the latest state.
function Panels.resumeRender()
	holdUntil = 0
	if openName then
		render()
	end
end

-- instant: no animation (cinematics call this so the panel is gone on the same frame).
-- UI.client hands over the HUD's side-button rects so the backdrop can tell a button tap from a dismiss tap.
local hudHit: (() -> { PanelModels.HitRect })? = nil
function Panels.setHudHitTest(fn: () -> { PanelModels.HitRect })
	hudHit = fn
end

function Panels.close(instant: boolean?)
	if not openName then
		return
	end
	local mod = modules[openName]
	if mod and mod.onClose then
		pcall(mod.onClose, api)
	end
	openName = nil
	ProximityPromptService.Enabled = PanelClose.promptsEnabled(false)
	closeToken += 1
	overlay:ClearAllChildren()
	local token = closeToken
	BlasterLink.unlock(LOCK)
	Cursor.release("panel")
	Audio.play("uiClose", 0.6)
	Motion.cancelAll(content)
	if instant == true then
		Motion.closeInstant(window, { backdrop = backdrop, blur = true })
		rootFrame.Visible = false
		Kit.clear(content)
		return
	end
	Motion.close(window, function()
		if token == closeToken and not openName then
			rootFrame.Visible = false
			Kit.clear(content)
		end
	end, { backdrop = backdrop, blur = true })
end

-- The one way to ask for a close: X, backdrop tap, Escape, the Roblox menu and gamepad B all land here.
function Panels.requestClose(source: string): boolean
	if PanelClose.decide(openName ~= nil, source) ~= "close" then
		return false
	end
	Panels.close()
	return true
end

function Panels.open(name: string, args: any?)
	local mod = modules[name]
	if not mod then
		return
	end
	if openName == name and name ~= "eggs" then
		Panels.close() -- tapping the same button again closes it
		return
	end
	local switching = openName ~= nil
	if switching then
		local prev = modules[openName :: string]
		if prev and prev.onClose then
			pcall(prev.onClose, api)
		end
	end
	openName = name
	openArgs = args
	ProximityPromptService.Enabled = PanelClose.promptsEnabled(true)
	closeToken += 1
	tabToken += 1
	overlay:ClearAllChildren()
	Motion.cancelAll(contentGroup)
	contentGroup.GroupTransparency = 0
	tabIndex = if args and type(args.tab) == "number" then args.tab else 1
	pendingFirst = true
	holdUntil = 0
	local top, bottom = accentColours(mod, args)
	local dark = (mod.accent == "gold")
	buildTabs(mod)
	applyBands(tabsApi ~= nil)
	setTitle(mod, dark)
	if switching then
		-- already on screen: cross-fade header colour and content, no re-scale
		setHeader(top, bottom, true)
		Audio.play("uiClick", 0.5)
		content.CanvasPosition = Vector2.zero
		render()
	else
		setHeader(top, bottom, false)
		rootFrame.Visible = true
		BlasterLink.lock(LOCK)
		Cursor.hold("panel") -- PC: the pointer is free and visible while a panel is open
		Audio.play("uiOpen", 0.6)
		content.CanvasPosition = Vector2.zero
		Kit.clear(content)
		Motion.open(window, { backdrop = backdrop, blur = true })
		-- content staggers in once the window is on its way (0.10 s per the spec)
		task.delay(0.08, function()
			if openName == name then
				render()
			end
		end)
	end
	if name == "shop" then
		Deps.Net.send("ClientEvent", "ShopOpened", ClientEvents.shopOpened((os.clock() - sessionStart) / 60, "button"))
	elseif name == "index" then
		Deps.Net.send("ClientEvent", "IndexOpened", ClientEvents.indexOpened(0))
	end
end

function Panels.setEggShop(slots: any, restockAt: number)
	eggShop = { slots = slots, restockAt = restockAt }
	if openName == "eggs" then
		render()
	end
end

-- The host reads its own view size: the panels gui ignores the GUI inset (the backdrop dims the whole screen), so
-- the HUD's Info is only a trigger. The window still sits inside the safe area, using the real insets as margins.
function Panels.applyLayout(_hudInfo: Layout.Info?)
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local insets = { top = 0, left = 0, bottom = 0, right = 0 }
	local ok, tl, br = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and tl and br then
		insets = { top = (tl :: Vector2).Y, left = (tl :: Vector2).X, bottom = (br :: Vector2).Y, right = (br :: Vector2).X }
	end
	local info = Layout.compute(size.X, size.Y, UserInputService.TouchEnabled, insets)
	layoutInfo = info
	rootScale.Scale = info.scale
	rootFrame.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local sideW = math.max(info.minTouch, 56)
	winW, winH = PanelModels.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
	local hasTabs = tabsApi ~= nil
	local b = PanelModels.frame(winW, winH, info.minTouch, hasTabs)
	local x, y = PanelModels.windowOrigin(info.viewW, info.viewH, info.margin, winW, winH, b.closeSize)
	window.Size = UDim2.fromOffset(winW + 2 * PAD, winH + 2 * PAD)
	window.Position = UDim2.fromOffset(x + winW / 2, y + winH / 2)
	local holder = face.Parent :: Frame
	holder.Size = UDim2.fromOffset(winW, winH)
	applyBands(hasTabs)
	if openName then
		local mod = modules[openName]
		local top, bottom = accentColours(mod, openArgs)
		setHeader(top, bottom, false)
		setTitle(mod, mod.accent == "gold")
		render()
	end
end

-- Screen-pixel target for coin flights: the HUD coins pill, found by name (A's Hud owns it).
function Panels.coinsTarget(): GuiObject?
	if coinsTargetHook then
		local t = coinsTargetHook()
		if t then
			return t
		end
	end
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = if pg then pg:FindFirstChild("SplatUI") else nil
	local pill = if hud then hud:FindFirstChild("Coins", true) else nil
	return if pill and pill:IsA("GuiObject") then pill else nil
end

local function applySettingsToMotion()
	local s = (ClientState.get() or {}).settings or {}
	Motion.setReduced(s.reducedMotion == true)
	Motion.setLowEffects(s.lowEffects == true)
end

function Panels.init(_root: Instance, hooks: { playTame: (any) -> (), coinBurst: (number) -> (), coinsTarget: (() -> GuiObject?)? })
	playTame, coinBurst = hooks.playTame, hooks.coinBurst
	coinsTargetHook = hooks.coinsTarget

	gui = Ui.make("ScreenGui", {
		Name = "SplatPanels", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	rootFrame = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, gui)
	rootScale = Ui.make("UIScale", { Scale = 1 }, rootFrame)

	backdrop = Ui.make("TextButton", {
		Name = "PanelBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(C.scrim),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 1,
	}, rootFrame)
	-- the scale root is smaller than the screen when scale > 1; the backdrop must still cover everything
	backdrop.AnchorPoint = Vector2.new(0.5, 0.5)
	backdrop.Position = UDim2.fromScale(0.5, 0.5)
	backdrop.Size = UDim2.fromScale(1.4, 1.4)
	-- A tap on the dim area closes the panel, unless it lands on a HUD side button: then that button's panel opens in
	-- its place (spec 4.1 crossfade). The HUD sits under this gui, so the backdrop has to do the hit test.
	backdrop.Activated:Connect(function(input: InputObject?)
		local id: string? = nil
		if hudHit and input then
			local inset = GuiService:GetGuiInset()
			local pos = input.Position
			local mouse = UserInputService:GetMouseLocation()
			id = PanelModels.hitButton(PanelModels.tapPoints(
				{ x = pos.X, y = pos.Y }, { x = mouse.X, y = mouse.Y }, { x = inset.X, y = inset.Y }
			), hudHit())
		end
		if id and modules[id] and id ~= openName then
			Panels.open(id)
		else
			Panels.requestClose("backdrop")
		end
	end)

	-- the window is a CanvasGroup (one fade for everything); it is PAD bigger than the face on every side so the
	-- close button's overhang and the shadow are not clipped
	window = Ui.make("CanvasGroup", {
		Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(540 + 2 * PAD, 440 + 2 * PAD), BackgroundTransparency = 1, ZIndex = 2,
	}, rootFrame)
	local holder
	holder, face = Ui.surface({
		Name = "Face", Size = UDim2.fromOffset(540, 440), Position = UDim2.fromOffset(PAD, PAD), fill = "surface",
		radius = Theme.radius.xl, elevation = 3, stroke = (Theme.stroke :: any).heavy or 5, gloss = false,
	}, window)
	-- a window tap must not fall through to the backdrop and close it (first child, so everything else draws above)
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 1 }, face)
	sink.Active = true

	titleLabel = Ui.text({ text = "", size = Kit.type("title"), Size = UDim2.fromOffset(300, 56), Position = UDim2.fromOffset(66, 0), align = Enum.TextXAlignment.Left, ZIndex = 6, strokeThickness = Theme.stroke.normal }, face)
	Ui.fitLine(titleLabel, 14, 32, "display")

	tabsRow = Ui.make("Frame", { Name = "TabsRow", BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, face)
	contentGroup = Ui.make("CanvasGroup", { Name = "ContentGroup", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 }, face)
	content = Ui.make("ScrollingFrame", {
		Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ScrollBarThickness = 5, ScrollBarImageColor3 = Ui.rgb(C.faint),
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3,
	}, contentGroup)
	Ui.make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, content)
	Ui.make("UIPadding", { PaddingBottom = UDim.new(0, 10), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4) }, content)

	-- edge fades hint at more content above or below
	local mid = C.panel
	local function fade(name: string, reverse: boolean): Frame
		local f = Ui.frame({ Name = name, BackgroundColor3 = Ui.rgb(mid), ZIndex = 5, Visible = false, Active = false }, face)
		Ui.make("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new(if reverse then { NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) } else { NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		}, f)
		return f
	end
	fadeTop, fadeBottom = fade("FadeTop", false), fade("FadeBottom", true)
	content:GetPropertyChangedSignal("CanvasPosition"):Connect(updateFades)
	content:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(updateFades)

	-- close button hangs over the top-right corner (the window group is padded so it is not clipped)
	closeHolder = Ui.closeButton(face, function()
		Panels.requestClose("x")
	end).Parent :: GuiObject
	if closeHolder == face then
		closeHolder = face -- fallback for a real UiKit that returns the holder itself
	end
	-- above the Overlay layer (30): whatever a panel draws over itself, the X stays on top and takes the tap
	closeHolder.ZIndex = 31
	overlay = Ui.make("Frame", { Name = "Overlay", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 30, Active = false }, face)

	api = {
		minTouch = 56,
		net = Deps.Net,
		toasts = Toasts,
		audio = Audio,
		clientState = ClientState,
		config = Deps.Config,
		rebirthCosts = Deps.rebirthCosts,
		firstRender = false,
		tab = 1,
		overlay = function(): Frame
			return overlay
		end,
		clearOverlay = function()
			overlay:ClearAllChildren()
		end,
		motion = Motion,
		state = function(): any
			return ClientState.get() or {}
		end,
		coins = function(): number
			return ClientState.coinsNow()
		end,
		serverNow = function(): number
			return ClientState.serverNow()
		end,
		eggShop = function(): any
			return eggShop
		end,
		setTab = function(i: number): boolean
			return Panels.setTab(i)
		end,
		close = function()
			Panels.close()
		end,
		open = function(name: string, args: any?)
			Panels.open(name, args)
		end,
		refresh = Panels.refresh,
		pauseRender = Panels.pauseRender,
		resumeRender = Panels.resumeRender,
		coinsTarget = Panels.coinsTarget,
		playTame = function(r: any)
			playTame(r)
		end,
		coinBurst = function(n: number)
			coinBurst(n)
		end,
	}

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Panels.applyLayout(nil)
	end)
	Panels.applyLayout(nil)

	-- Escape and gamepad B close the open panel through the same path as the X. Escape also opens Roblox's own menu and
	-- cannot always be sunk, so the menu opening closes the panel too (it only ever closes, never reopens).
	ContextActionService:BindActionAtPriority("SplatPanelClose", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local source = if input.KeyCode == Enum.KeyCode.Escape then "escape" else "pad_b"
		if Panels.requestClose(source) then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB)
	GuiService.MenuOpened:Connect(function()
		Panels.requestClose("menu")
	end)

	-- Reduced motion and low effects drive Motion; the server value is the source of truth once state arrives.
	applySettingsToMotion()
	ClientState.onChanged("settings", applySettingsToMotion)

	-- re-render an open panel when something it watches changes (debounced to one render per 0.25 s)
	for name, mod in modules do
		for _, path in mod.watch do
			ClientState.onChanged(path, function()
				if openName == name and not dirty then
					dirty = true
					task.delay(math.max(0.25, holdUntil - os.clock()), function()
						dirty = false
						if openName == name and os.clock() >= holdUntil then
							render()
						end
					end)
				end
			end)
		end
	end
end

return Panels
