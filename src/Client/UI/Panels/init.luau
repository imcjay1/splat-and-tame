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
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Layout = require(script.Parent.Layout)
local PanelClose = require(script.Parent.PanelClose)
local PanelNav = require(script.Parent.PanelNav)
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
local Theme7 = require(script.Parent.Theme7)
local HudSlots = require(script.Parent.HudSlots) :: any
local Kit7 = require(script.Parent.Kit7)
local Assets = require(script.Parent.Assets)
Kit7.use(Theme7)

local modules: { [string]: any } = {
	index = require(script.Index),
	rebirth = require(script.Rebirth),
	daily = require(script.Daily),
	eggs = require(script.Eggs),
	nest = require(script.Nest), -- pass 9 R9 Paint Nest
	offline = require(script.Offline),
	settings = require(script.Settings),
	shop = require(script.Shop),
	unlock = require(script.Unlock),
	map = require(script.Map),
	pets = require(script.Pets),
	stageEgg = require(script.StageEgg),
	quests = require(script.Quests),
	skills = require(script.Skills),
	more = require(script.More), -- pass 10, v157: the More sheet (touch phones)
}

local gui: ScreenGui
local rootFrame: Frame
local rootScale: UIScale
local backdrop: TextButton
local window: CanvasGroup
local face: any
local headerLayer: CanvasGroup?
local closeHolder: GuiObject
local tabsRow: Frame
local content: ScrollingFrame
-- The list's own padding. left: a full-width card draws its 3 px outline outside its box, and the content group
-- clips, so the list starts 4 px in (the card is then also 12 px or more from the panel's edge on a phone, where
-- the panel padding is 12). right: the same, plus the scroll bar. top: the card's top outline is in its slot.
local LIST_PAD = { left = 4, right = 8, top = 4 }
local staticList: Frame -- a noScroll module's list (same layout as `content`, but not a scroller)
local body: Frame -- the fixed (non-scrolling) body a `fixed` module draws into
local sideFrame: Frame -- the right-hand column a module may ask for (module.side): api.side
local applyBandsNow: () -> () = function() end
local contentGroup: CanvasGroup -- wraps the scroll area so a tab switch can fade it as one
local fadeTop: Frame
local fadeBottom: Frame
local layoutInfo: Layout.Info
local winW, winH = 540, 440
local openName: string? = nil
local openArgs: any = nil
local eggShop = { slots = {} :: any, restockAt = 0 }
local playTame: (any, any?) -> () = function() end
local autoHatch: (string, string?) -> () = function() end
local coinBurst: (number) -> () = function() end
local coinsTargetHook: (() -> GuiObject?)? = nil
local dirty = false
local holdUntil = 0 -- a celebration is playing: watched re-renders wait until it ends
local pendingFirst = false
local closeToken = 0
local tabIndex = 1
local tabMemory = PanelNav.newMemory() -- the tab each panel was last left on (nav10)
local tabsApi: any = nil
local tabsFor: string? = nil
local tabToken = 0
local overlay: Frame -- popovers (Index detail) live here, above the content and the close button

local api: any

------------------------------------------------------------------------ header
-- UI pass 7 shell (Kit7.shell and Kit7.bands): the window is Theme7.coverage of the screen (phones 90 x 82 percent
-- under the top bar row, tablet and PC centred), the header slab is the feature's colour with the 3D icon and the
-- voxel teeth (Ui.header), and the close button sits INSIDE the header.
local shell: Kit7.Shell = Kit7.shell("phone", 540, 440, 1, nil)
local headerRight: Frame? = nil
local shellBar = false -- a phone window that starts in the top bar row (Kit7.shell barRow)

-- The variant key for a panel's header: the island's colours when the panel is about one island, else the feature's
-- colour (Theme7.feature), else whatever accent the module still names.
local function headerVariant(name: string?, mod: any, args: any): string
	if mod.islandHeader and args and type(args.islandId) == "string" and Theme7.island[args.islandId] then
		return "island:" .. args.islandId
	end
	if mod.feature and Theme7.feature[mod.feature] then
		return "feature:" .. mod.feature
	end
	if name and Theme7.feature[name] then
		return "feature:" .. name
	end
	return mod.accent or "blue"
end

-- The 3D icon for a panel: its own ui7 key (module.icon7), the art named after the panel, else the old glyph.
local function headerIcon(name: string?, mod: any): string?
	if type(mod.icon7) == "string" then
		return mod.icon7
	end
	if name and Assets.ui7[name] then
		return name
	end
	return mod.icon
end

-- onb2 (Cameron 21 Dec: "easier to navigate", "integrated together"): screens that belong together switch from inside
-- the header, one tap, instead of closing one and hunting for the next button. The open one is the title; the others
-- are icon buttons beside it, with their red count.
local GROUPS = {
	{ "quests", "goals", "achievements", "daily" },
	{ "pets", "index", "skills" },
}
local function siblings(name: string?): { string }
	for _, g in GROUPS do
		if table.find(g, name or "") then
			local out = {}
			for _, id in g do
				if id ~= name and HudSlots.get(id) ~= nil and FeatureGateClient.hudVisible(id) and FeatureGateClient.panelAllowed(id) then
					table.insert(out, id)
				end
			end
			return out
		end
	end
	return {}
end

-- Where the header's title may start (design px from the window's left): past Roblox's buttons in the top bar row.
local function headerLead(): number
	if not shellBar then
		return 0
	end
	local ok, x = pcall(function(): number
		return (GuiService :: any).TopbarInset.Min.X
	end)
	return if ok and type(x) == "number" then math.max(0, x / math.max(layoutInfo.scale, 0.01) - shell.x + 8) else 0
end

local function addSiblings(hd: any)
	local ids = siblings(openName)
	if #ids == 0 then
		return
	end
	-- held upright a phone's header is full with the title and the coins (or the Index's stamps): the rail has these
	if layoutInfo.form == "phone" and layoutInfo.viewH > layoutInfo.viewW and table.find(GROUPS[2], openName or "") then
		return
	end
	local side = math.min(shell.close, shell.header - 10)
	local gap = 8 + 2 * Kit7.bleed("button").side
	local text = hd.title :: TextLabel
	local x = text.Position.X.Offset + math.ceil(text.TextBounds.X / math.max(layoutInfo.scale, 0.01)) + 20
	if text.TextBounds.X < 1 then
		x = text.Position.X.Offset + #text.Text * 13 + 20
	end
	for i, id in ids do
		local info = HudSlots.info(id)
		if info then
			local face = Ui.button({
				Name = "Go_" .. id, label = "", variant = "paper", icon = info.icon or id, layout = "stack", width = side, height = side, iconSize = math.floor(side * 0.7),
				minSize = 40, Position = UDim2.fromOffset(x + (i - 1) * (side + gap), math.floor((shell.header - side) / 2) - 1), ZIndex = 5,
				onClick = function()
					HudSlots.activate(id) -- the tile's own action: some panels (Goals) register themselves on first use
				end,
			}, hd.frame)
			local n = HudSlots.badgeCount(id)
			if n > 0 then
				Ui.badge(face, n)
			end
		end
	end
end

local function setHeader(mod: any, args: any, animate: boolean)
	local old = headerLayer
	local layer = Ui.make("CanvasGroup", { Name = "HeaderLayer", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, shell.header + 4), ZIndex = 2 }, face)
	local hd = Ui.header(layer, openName or "", mod.title or "", headerIcon(openName, mod), {
		height = shell.header, iconSize = shell.icon, closeSpace = shell.close + shell.closeInset, padding = shell.padding,
		variant = headerVariant(openName, mod, args), left = headerLead(),
	})
	task.defer(addSiblings, hd)
	headerLayer = layer
	headerRight = hd.right
	api.headerRight = hd.right -- a panel may put one context plate here (points, coins, a streak chip)
	if animate and old then
		layer.GroupTransparency = 1
		Motion.tween(layer, 0.18, "standard", { GroupTransparency = 0 }).finished:Once(function()
			old:Destroy()
		end)
	elseif old then
		old:Destroy()
	end
end

local railWanted = false -- the open panel asked for the phone tab rail (module.rail = true)
local sideWanted = 0 -- width of the right-hand column the open panel's current tab asked for (module.side)
local function bandsNow(hasTabs: boolean): Kit7.Bands
	return Kit7.bands(shell, hasTabs, railWanted, sideWanted)
end

-- module.side(tab, fullWidth, form) -> width of a right-hand column that never scrolls, or 0. The host sizes
-- api.side for it (from the top of the tab row down) and narrows the tabs and the content to make room.
local function sideFor(mod: any, tab: number): number
	if type(mod.side) ~= "function" then
		return 0
	end
	local full = Kit7.bands(shell, true, railWanted, 0)
	local ok, w = pcall(mod.side, tab, full.contentW, layoutInfo.form)
	return if ok and type(w) == "number" and w > 0 then math.floor(w) else 0
end

------------------------------------------------------------------------ rendering
local function updateFades()
	local pos, canvas, view = content.CanvasPosition.Y, content.AbsoluteCanvasSize.Y, content.AbsoluteSize.Y
	fadeTop.Visible = content.Visible and pos > 2
	fadeBottom.Visible = content.Visible and canvas - view - pos > 2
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
	Kit.clear(body)
	Kit.clear(sideFrame)
	local wantSide = sideFor(mod, tabIndex)
	if wantSide ~= sideWanted then
		sideWanted = wantSide
		applyBandsNow()
	end
	sideFrame.Visible = sideWanted > 0
	-- A module with `fixed = true` (or a function of the tab) lays out its own body at api.contentW by api.contentH
	-- and nothing scrolls unless it builds a well that does (brand book 4.2: at most one scrolling well, and the
	-- detail card and the action buttons never scroll away). Everything else renders into the scrolling list.
	local fixed = mod.fixed == true or (type(mod.fixed) == "function" and mod.fixed(tabIndex) == true)
	-- noScroll: a compact card that budgets its rows to the body (welcome back) is not in a scroller at all. It
	-- renders into a plain list frame, so nothing clips its button and no scroll track can show (QA round 2, N9:
	-- a 227.4 px canvas in a 225.6 px scroller drew a track line and cut Collect's right end).
	local static = mod.noScroll == true and not fixed
	Kit.clear(staticList)
	content.Visible = not fixed and not static
	staticList.Visible = static
	body.Visible = fixed
	api.firstRender = first
	api.tab = tabIndex
	api.contentW = if fixed then bandsNow(tabsApi ~= nil).contentW else bandsNow(tabsApi ~= nil).contentW - (if static then 2 * LIST_PAD.left else LIST_PAD.left + LIST_PAD.right)
	local ok, err = pcall(mod.render, if fixed then body elseif static then staticList else content, api, openArgs)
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
	local b = bandsNow(hasTabs)
	-- a module with noClose = true has no close button (welcome back: Collect is the only way out)
	local openMod = if openName then modules[openName] else nil
	closeHolder.Visible = not (openMod and openMod.noClose == true)
	closeHolder.Position = UDim2.fromOffset(b.closeX, b.closeY)
	closeHolder.Size = UDim2.fromOffset(shell.close, shell.close - Theme7.edge.button)
	tabsRow.Visible = hasTabs
	tabsRow.Position = UDim2.fromOffset(b.tabsX, b.tabsY)
	tabsRow.Size = UDim2.fromOffset(b.tabsW, b.tabsH)
	if b.side then
		sideFrame.Position = UDim2.fromOffset(b.side.x, b.side.y)
		sideFrame.Size = UDim2.fromOffset(b.side.w, b.side.h)
		api.sideW, api.sideH = b.side.w, b.side.h
	else
		api.sideW, api.sideH = 0, 0
	end
	api.side = sideFrame
	-- the group is CLIP_PAD bigger than the band on every side and its children sit CLIP_PAD in, so a card that
	-- fills the band keeps its outline and block edge (Kit7.clipFrame; iPad 16 Dec, the Pets Team row and Upgrade card)
	local clip = Kit7.clipFrame({ x = b.contentX, y = b.contentY, w = b.contentW, h = b.contentH })
	contentGroup.Position = UDim2.fromOffset(clip.x, clip.y)
	contentGroup.Size = UDim2.fromOffset(clip.w, clip.h)
	fadeTop.Position = UDim2.fromOffset(b.contentX, b.contentY)
	fadeTop.Size = UDim2.fromOffset(b.contentW - 6, 16)
	-- owner's Studio capture: the last quest row was cut by the panel's bottom with nothing to say it scrolls. The
	-- bottom fade is 40 px now (it was 16 and went unseen) and the list ends with 20 px of padding.
	fadeBottom.Position = UDim2.fromOffset(b.contentX, b.contentY + b.contentH - 40)
	fadeBottom.Size = UDim2.fromOffset(b.contentW - 6, 40)
	api.minTouch = layoutInfo.minTouch
	api.contentH = b.contentH
	api.contentW = b.contentW - LIST_PAD.left - LIST_PAD.right -- the list's width: the scroll area less its side padding
	api.windowW, api.windowH = winW, winH
	api.form, api.landscape = layoutInfo.form, layoutInfo.landscape
	api.shell = shell
	api.gap, api.padding = shell.gap, shell.padding
	Kit.form = layoutInfo.form
end

applyBandsNow = function()
	applyBands(tabsApi ~= nil)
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
	railWanted = false
	if not labels or #labels == 0 then
		return
	end
	-- a panel with many tabs asks for the icon rail on phones (module.rail = true); a `tabs` row may be a string
	-- or { label, icon }
	railWanted = mod.rail == true and shell.rail > 0
	sideWanted = sideFor(mod, tabIndex)
	applyBands(true) -- the tab row needs its size before the tabs are built at their natural widths
	tabsFor = openName
	tabCount = #labels
	selectTab = function(i: number)
		local dir = if i > tabIndex then -1 elseif i < tabIndex then 1 else 0 -- a later tab pushes the content left
		tabIndex = i
		if openName then
			PanelNav.remember(tabMemory, openName, i)
		end
		pendingFirst = true
		Audio.play("uiTab", 0.45) -- pass 9: a tab has its own small sound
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
	-- a phone held upright (22 Dec): five tabs have no room for their names, so they are their pictures; and there is no
	-- free end of the row for a note (the Shop's and the quest count ran into the tabs)
	local upright = layoutInfo ~= nil and layoutInfo.form == "phone" and layoutInfo.viewH > layoutInfo.viewW
	if upright and #labels >= 5 then
		local pictures: { any } = {}
		for _, l in labels do
			local spec = if type(l) == "table" then table.clone(l) else { label = l }
			if (spec :: any).icon then
				(spec :: any).label = ""
			end
			table.insert(pictures, spec)
		end
		labels = pictures
	end
	tabsApi = Ui.tabs(tabsRow, labels, selectTab :: (number) -> (), { accent = headerVariant(openName, mod, openArgs), rail = railWanted })
	tabsApi.frame.Size = UDim2.fromScale(1, 1)
	api.tabsRight = tabsApi.right -- the free end of the tab row, for context chips
	if upright and tabsApi.right then
		tabsApi.right.Visible = false
	end
	tabsApi.select(tabIndex, false)
end

------------------------------------------------------------------------ public
function Panels.refresh()
	if openName then
		render()
	end
end

-- A refusal while a panel is open ("Not enough coins", "Pen full") shows IN the panel: a red notice along the bottom
-- of the window for a few seconds (QA ui7 round 2, N8: the toast used to draw over the panel from its own gui).
-- One at a time; the newest replaces the last. Returns false when no panel is open, so the toast shows as usual.
function Panels.notice(text: string, tone: string?): boolean
	if openName == nil or not face or not face.Parent then
		return false
	end
	local old = face:FindFirstChild("Notice")
	if old then
		old:Destroy()
	end
	local bad = tone == nil or tone == "bad"
	local h = 40
	local holder, plate = Ui.surface({
		Name = "Notice", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -(shell.padding + 4)), Size = UDim2.new(1, -shell.padding * 4, 0, h),
		fill = if bad then "red" else "plate", radius = Theme7.radius.button, elevation = 2, stroke = Theme7.outline.normal, canvas = true, ZIndex = 60,
	}, face)
	holder.Name = "Notice"
	local ic = Ui.icon(if bad then "close" else "info", 24, nil, plate)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 10, 0.5, 0)
	ic.ZIndex = 61
	local label = Ui.text({ Name = "Label", text = text, type = "bodyL", colour = Theme7.colours.white, align = Enum.TextXAlignment.Left, scaled = true,
		Size = UDim2.new(1, -52, 1, -8), Position = UDim2.fromOffset(42, 4), ZIndex = 61 }, plate)
	label.TextWrapped = false
	for _, d in holder:GetDescendants() do
		if d:IsA("GuiObject") then
			d.Active = false -- it never takes a tap from the button under it
		end
	end
	holder.Active = false
	Motion.popIn(holder, { from = 0.9 })
	task.delay(2.8, function()
		if holder.Parent then
			holder:Destroy()
		end
	end)
	return true
end

-- A panel that lives outside Panels/ (Goals, in Client/Retention) joins the same shell: same window, same HUD hide,
-- same coin plate, same toast hold (QA ui7 round 2, N1: Goals was its own gui and left the whole HUD up). Safe before
-- or after init; the module has the usual shape ({ title, feature, watch, tabs?, render }).
local watched: { [string]: boolean } = {}
local function watchModule(name: string, mod: any)
	if watched[name] then
		return
	end
	watched[name] = true
	for _, path in mod.watch or {} do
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

local started = false
function Panels.register(name: string, mod: any)
	mod.watch = mod.watch or {}
	modules[name] = mod
	if started then
		watchModule(name, mod)
	end
end

-- Is the open panel a compact card (module popup = true)? The phone coin plate does not ride in a popup's header.
function Panels.isPopup(): boolean
	local mod = if openName then modules[openName] else nil
	return mod ~= nil and mod.popup == true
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

-- The open panel's tab and how many it has (0 when it has none): the gamepad's LB / RB step through them.
function Panels.tabInfo(): (number, number)
	if not openName or not tabsApi then
		return 1, 0
	end
	return tabIndex, tabCount
end

-- pass 11: a takeover screen (the one-page skill tree) reports itself through its module's takeoverOpen()
local function takeoverName(): string?
	for name, mod in modules do
		if type(mod.takeoverOpen) == "function" then
			local ok, open = pcall(mod.takeoverOpen)
			if not ok then
				warn("Panels: " .. name .. " takeoverOpen failed: " .. tostring(open))
			elseif open == true then
				return name
			end
		end
	end
	return nil
end

function Panels.current(): string?
	return openName or takeoverName()
end

-- Whether the open panel wants the coin plate in its header on phones. A panel that seats its own plate there
-- (Skills: skill points) says `coinPlate = false`, and the HUD takes the coin plate away while it is open.
function Panels.wantsCoinPlate(): boolean
	local mod = if openName then modules[openName] else nil
	return mod == nil or mod.coinPlate ~= false
end

-- Bottom edge of the open window's header and tab bands in design px (toasts stay below it), or nil while closed.
function Panels.bandsBottom(): number?
	if openName == nil or layoutInfo == nil then
		return nil
	end
	return shell.y + bandsNow(tabsApi ~= nil).contentY
end

-- The open panel's window, for gamepad focus (PadNav). nil while closed.
-- The shell Panels is drawing now and its scale (brief 2: a phone's coin plate rides in this header).
function Panels.shell(): (Kit7.Shell, number)
	return shell, if layoutInfo then layoutInfo.scale else 1
end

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
		-- pass 11 QA1 (the Stage Map would not close, the blur stayed): a window still showing with no panel open
		-- is a close that was lost mid-animation. Finish it now, so the X or a backdrop tap always clears the screen.
		if rootFrame and rootFrame.Visible then
			closeToken += 1
			Motion.closeInstant(window, { backdrop = backdrop, blur = true })
			rootFrame.Visible = false
			Kit.clear(content)
		end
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
	-- watchdog: if the close tween was cancelled (a cinematic, a Present card, a takeover), still end closed with no
	-- blur and no dim
	task.delay(0.6, function()
		if token == closeToken and not openName and rootFrame.Visible then
			Motion.closeInstant(window, { backdrop = backdrop, blur = true })
			rootFrame.Visible = false
			Kit.clear(content)
		end
	end)
end

-- The one way to ask for a close: X, backdrop tap, Escape, the Roblox menu and gamepad B all land here.
function Panels.requestClose(source: string): boolean
	-- noClose: the X is hidden and the backdrop, Escape, the Roblox menu and gamepad B do not close it either; the
	-- panel closes itself (api.close) when its one action is taken
	local openMod = if openName then modules[openName] else nil
	if openMod and openMod.noClose == true then
		return false
	end
	if PanelClose.decide(openName ~= nil, source) ~= "close" then
		if openName == nil and rootFrame and rootFrame.Visible then
			Panels.close(true) -- a stale window: the tap still clears it
			return true
		end
		return false
	end
	Panels.close()
	return true
end

-- The window grows out of the HUD button that opened it: the offset (design px) from the window's resting centre
-- towards that button, a fraction of the way. nil when the panel has no HUD button (a stand, a popup).
local function openOrigin(name: string): Vector2?
	if not hudHit or not layoutInfo then
		return nil
	end
	local ok, rects = pcall(hudHit)
	if not ok or type(rects) ~= "table" then
		return nil
	end
	for _, r in rects do
		if r.id == name then
			local cx, cy = shell.x + shell.w / 2, shell.y + shell.h / 2
			return Vector2.new((r.x + r.w / 2 - cx) * 0.3, (r.y + r.h / 2 - cy) * 0.3)
		end
	end
	return nil
end

local topClear: (() -> number?)? = nil -- set by Panels.setTopClear (UI.client: the coin plate's bottom edge, screen px)
-- Size and place the window for the open module: a full panel, or a compact card for a module with popup = true.
local shellPopup = false
local shellLarge = false -- module.large = true: the larger window (Theme7.largeCoverage)
local shellDocks = false -- the window was sized without clearing the coin plate (module.large or module.dockCoins)
local function sizeWindow()
	local info = layoutInfo
	if not info then
		return
	end
	local mod = if openName then modules[openName] else nil
	shellPopup = mod ~= nil and mod.popup == true
	shellLarge = mod ~= nil and mod.large == true
	-- the coin plate stays on screen while a panel is open: the shell's top clears it (screen px -> design px). A panel
	-- that docks the plate in its own header (module.large or module.dockCoins: Pets, Rebirth; UI.client COIN_DOCK)
	-- has no plate above it to clear, so it keeps the full window (QA ui8: Pets lost 134 pt of body to it on PC)
	local docks = mod ~= nil and (mod.large == true or mod.dockCoins == true)
	shellDocks = docks
	local clearPx = if docks then nil else (topClear and topClear() or nil)
	-- a popup module may say how much body its rows need (module.popupBody(form)); the card is then that tall
	local wantBody: number? = nil
	if mod and shellPopup and type(mod.popupBody) == "function" then
		local ok, v = pcall(mod.popupBody, info.form)
		wantBody = if ok and type(v) == "number" then v else nil
	end
	shell = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, if clearPx then clearPx / info.scale else nil, shellPopup, wantBody, shellLarge, info.compact == true)
	shellBar = info.compact == true and not shellPopup
	winW, winH = shell.w, shell.h
	window.Size = UDim2.fromOffset(winW + 2 * PAD, winH + 2 * PAD)
	window.Position = UDim2.fromOffset(shell.x + winW / 2, shell.y + winH / 2)
	local holder = face.Parent :: Frame
	holder.Size = UDim2.fromOffset(winW, winH)
	-- phones: no flat shadow under the panel, so the block's edge and outline end on screen (Kit7.shellUnder)
	local flat = holder:FindFirstChild("FlatShadow")
	if flat and flat:IsA("GuiObject") then
		flat.Visible = info.form ~= "phone"
	end
end

function Panels.open(name: string, args: any?)
	local mod = modules[name]
	if not mod then
		return
	end
	-- spawn11: the one door every opener goes through (the Daily Gift chest's prompt opened Gifts mid-tutorial)
	if not FeatureGateClient.panelAllowed(name) then
		return
	end
	-- pass 11: a full-screen screen of its own (the one-page skill tree) takes over instead of the panel window
	if type(mod.takeover) == "function" then
		if openName then
			Panels.close(true)
		end
		local okT, errT = pcall(mod.takeover, args)
		if not okT then
			warn("Panels: " .. name .. " takeover failed: " .. tostring(errT))
		end
		return
	end
	-- one panel at a time (PanelNav.openDecision): the same button again closes it, another panel swaps in place
	if PanelNav.openDecision(openName, name, name == "eggs") == "toggle" then
		Panels.close()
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
	-- a compact card, a full panel and a large panel are different windows; a fresh open (nothing on screen yet) also
	-- re-places the window from the shell, so a position left displaced by a cut-short slide never carries over
	if not switching or (mod.popup == true) ~= shellPopup or (mod.large == true) ~= shellLarge or (mod.large == true or mod.dockCoins == true) ~= shellDocks then
		Motion.cancelAll(window)
		sizeWindow()
	end
	ProximityPromptService.Enabled = PanelClose.promptsEnabled(true)
	closeToken += 1
	tabToken += 1
	overlay:ClearAllChildren()
	Motion.cancelAll(contentGroup)
	contentGroup.GroupTransparency = 0
	-- nav10: a caller's tab wins (a toast shortcut, the Map's island); else the tab this panel was last left on
	local tabLabels = if mod.tabs then mod.tabs(api) else nil
	local lockedTabs: { [number]: boolean } = {}
	if tabLabels then
		for i, l in tabLabels do
			if type(l) == "table" and l.locked == true then
				lockedTabs[i] = true
			end
		end
	end
	tabIndex = PanelNav.startTab(tabMemory, name, if args and type(args.tab) == "number" then args.tab else nil, if tabLabels then #tabLabels else 0, lockedTabs)
	pendingFirst = true
	holdUntil = 0
	buildTabs(mod)
	applyBands(tabsApi ~= nil)
	if switching then
		-- already on screen: cross-fade header colour and content, no re-scale
		setHeader(mod, args, true)
		Audio.play("uiClick", 0.5)
		content.CanvasPosition = Vector2.zero
		render()
	else
		setHeader(mod, args, false)
		rootFrame.Visible = true
		BlasterLink.lock(LOCK)
		Cursor.hold("panel") -- PC: the pointer is free and visible while a panel is open
		Audio.play("uiOpen", 0.6)
		content.CanvasPosition = Vector2.zero
		Kit.clear(content)
		Motion.open(window, { backdrop = backdrop, blur = true, from = openOrigin(name) })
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

-- The pod shop's slots as the server last sent them (pass 9: Auto open picks its next pod from these).
function Panels.eggShopSlots(): { any }
	return if type(eggShop.slots) == "table" then eggShop.slots else {}
end

-- The host reads its own view size: the panels gui ignores the GUI inset (the backdrop dims the whole screen), so
-- the HUD's Info is only a trigger. The window still sits inside the safe area, using the real insets as margins.
-- UI.client hands over the coin plate's bottom edge in screen px (the panel's top stays below it).
function Panels.setTopClear(fn: () -> number?)
	topClear = fn
end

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
	sizeWindow()
	local hasTabs = tabsApi ~= nil
	applyBands(hasTabs)
	if openName then
		local mod = modules[openName]
		buildTabs(mod) -- natural-width tabs depend on the row's width
		if tabsApi then
			tabsApi.select(tabIndex, false)
		end
		applyBands(tabsApi ~= nil)
		setHeader(mod, openArgs, false)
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

function Panels.init(_root: Instance, hooks: { playTame: (any, any?) -> (), autoHatch: ((string, string?) -> ())?, coinBurst: (number) -> (), coinsTarget: (() -> GuiObject?)? })
	playTame, coinBurst = hooks.playTame, hooks.coinBurst
	if hooks.autoHatch then
		autoHatch = hooks.autoHatch
	end
	coinsTargetHook = hooks.coinsTarget

	gui = Ui.make("ScreenGui", {
		Name = "SplatPanels", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	rootFrame = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, gui)
	rootScale = Ui.make("UIScale", { Scale = 1 }, rootFrame)

	backdrop = Ui.make("TextButton", {
		Name = "PanelBackdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.rgb(Theme7.colours.scrim),
		BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 1,
	}, rootFrame)
	backdrop.Selectable = false -- the gamepad closes with B, never by selecting the scrim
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
		Name = "Face", Size = UDim2.fromOffset(540, 440), Position = UDim2.fromOffset(PAD, PAD), fill = "paper",
		radius = Theme7.component.panel.radius, elevation = 3, stroke = Theme7.component.panel.outline, gloss = false,
	}, window)
	-- a window tap must not fall through to the backdrop and close it (first child, so everything else draws above)
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 1 }, face)
	sink.Active = true
	sink.Selectable = false -- never a gamepad stop: it is only there to swallow taps

	tabsRow = Ui.make("Frame", { Name = "TabsRow", BackgroundTransparency = 1, Visible = false, ZIndex = 4 }, face)
	contentGroup = Ui.make("CanvasGroup", { Name = "ContentGroup", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 }, face)
	-- the band inside the grown group (Kit7.CLIP_PAD): Content, Body and Static fill it, not the group
	local CLIP = Kit7.CLIP_PAD
	local BAND_POS, BAND_SIZE = UDim2.fromOffset(CLIP, CLIP), UDim2.new(1, -2 * CLIP, 1, -2 * CLIP)
	-- a kit scroll area as big as the grown group: rows keep the outline and edge they draw past the band
	content = Ui.scrollArea({
		Name = "Content", Position = BAND_POS, Size = BAND_SIZE, BackgroundTransparency = 1, BorderSizePixel = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ScrollBarThickness = 5, ScrollBarImageColor3 = Ui.rgb(Theme7.colours.inkFaint),
		ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3,
	}, contentGroup, CLIP, { left = LIST_PAD.left, right = LIST_PAD.right, top = LIST_PAD.top, bottom = 20 })
	-- 12 px between cards, measured on what is drawn: every item reserves its own outline and edge (Ui.slot, Kit.row)
	Ui.make("UIListLayout", { Padding = UDim.new(0, Kit7.space("card")), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, content)
	body = Ui.make("Frame", { Name = "Body", BackgroundTransparency = 1, Position = BAND_POS, Size = BAND_SIZE, Visible = false, ZIndex = 3 }, contentGroup)
	staticList = Ui.make("Frame", { Name = "Static", BackgroundTransparency = 1, Position = BAND_POS, Size = BAND_SIZE, Visible = false, ZIndex = 3 }, contentGroup)
	Ui.make("UIListLayout", { Padding = UDim.new(0, Kit7.space("card")), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, staticList)
	-- 6 px each side: a full-width button's outline and edge draw outside its face, and the content group clips
	-- (QA ui7 round 3, m6: Collect's left outline was cut flat by about 2 px on phones)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, LIST_PAD.left), PaddingRight = UDim.new(0, LIST_PAD.left), PaddingTop = UDim.new(0, LIST_PAD.top) }, staticList)
	sideFrame = Ui.make("Frame", { Name = "Side", BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, face)
	-- (the list's own padding, LIST_PAD and 20 below, is in its scroll area's padding above)

	-- edge fades hint at more content above or below
	local mid = Theme7.colours.paper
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

	-- the close button sits inside the header slab, at its right end (Kit7.bands); it never hangs off the corner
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
		-- pass 9: the egg hatch. r is one TameResult or a list (BuyEggs); ctx { mode, eggId, art }
		playTame = function(r: any, ctx: any?)
			playTame(r, ctx)
		end,
		autoHatch = function(eggId: string, art: string?)
			autoHatch(eggId, art)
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
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonSelect)
	GuiService.MenuOpened:Connect(function()
		Panels.requestClose("menu")
	end)

	-- Reduced motion and low effects drive Motion; the server value is the source of truth once state arrives.
	applySettingsToMotion()
	ClientState.onChanged("settings", applySettingsToMotion)

	-- re-render an open panel when something it watches changes (debounced to one render per 0.25 s)
	started = true
	Toasts.setInlineSink(Panels.notice)
	Ui.watchScrollers(Players.LocalPlayer:WaitForChild("PlayerGui")) -- the scroll-bar rule, for every scroller
	for name, mod in modules do
		watchModule(name, mod)
	end
end

return Panels
