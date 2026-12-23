--!strict
-- The walk-up buy panel (16 Dec, Cameron: "having to press E each time for every single upgrade is so annoying").
-- Opens by itself when the player walks up to a stand and closes when they walk away (Stands calls show/hide from
-- its 0.15 s focus poll, so nothing here runs per frame). Name, level, the stat now and next, and three buttons that
-- each say how many and what it costs (x1, x10, Max): green when the coins cover it, red when they do not. Buy 1 repeats while held, faster and faster (BuyPanelModel.holdInterval). Keyboard: E buys
-- one, holding E repeats; gamepad: X the same, Y is Max. The face updates at once from the prediction; the owner
-- (Stands) reconciles with the server. Docked bottom-centre above the XP bar in the HUD's safe-area frame
-- (BuyPanelModel.layout, tested at 844x390, 1366x1024 and 1920x1080). Roblox runtime.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local BuyPanelModel = require(script.Parent.BuyPanelModel)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local PromptModel = require(script.Parent.PromptModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))

local BuyPanel = {}

local T = Theme7
local player = Players.LocalPlayer
local OPTS = { quest = true, utility = 4, players = true }
local ACTION = "SplatBuyPanel"

export type Face = { label: string, price: string, ok: boolean }
export type View = { icon: string, title: string, stat: string, one: Face, ten: Face, max: Face, isMax: boolean }
export type Spec = { key: string, view: () -> View, buy: (count: number) -> () }

local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local current: Spec? = nil
local refs: any = nil
local holdToken = 0
local lastActive = -math.huge -- QA4: os.clock() of the last show, hide or buy (UI/OpenGuard fall-through rule)

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui :: ScreenGui, root :: Frame
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatBuyPanel", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 19, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

local function dockCtx(): any
	local g, r = ensure()
	local a = g.AbsoluteSize
	local info = Layout.compute(math.max(a.X, 1), math.max(a.Y, 1), UserInputService.TouchEnabled, nil)
	;(scaleObj :: UIScale).Scale = info.scale
	r.Size = UDim2.fromScale(1 / info.scale, 1 / info.scale)
	local hud = Layout.hud(info, 6, OPTS)
	local z = Layout.phoneZones(info)
	return {
		viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = BuyPanelModel.dockTop(PromptModel.xpClearTop(hud.xp, hud.xpScale), info.viewH, info.compact),
		stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
	}
end

local function stopHold()
	holdToken += 1
end

-- Buy 1 now, then again after holdInterval(1), holdInterval(2)... until released or the panel goes.
local function startHold()
	local spec = current
	if not spec then
		return
	end
	lastActive = os.clock()
	stopHold()
	local token = holdToken
	spec.buy(1)
	task.spawn(function()
		local n = 1
		while true do
			task.wait(BuyPanelModel.holdInterval(n))
			if token ~= holdToken or current ~= spec then
				return
			end
			spec.buy(1)
			n += 1
		end
	end)
end

-- onb2: a buy card is up (the phone XP bar steps aside for it; UI.client wires this to the HUD).
local dockHook: (boolean) -> () = function() end
function BuyPanel.setDockHook(fn: (boolean) -> ())
	dockHook = fn
end

export type Btn = { block: any, count: TextLabel, price: TextLabel, row: Frame, ramp: string, okRamp: string, hit: TextButton }

-- One buy button: how many on top, the coin and the price under it. Shared with PortalPanel (one wide button).
function BuyPanel.button(parent: Instance, r: any, name: string, okRamp: string, oneLine: boolean?): Btn
	local b = Paint.block(parent, {
		name = name, ramp = okRamp, size = UDim2.fromOffset(r.w, r.h - T.edge.chip), position = UDim2.fromOffset(r.x, r.y),
		radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip, zindex = 4,
	})
	local count = Paint.text(b.face, { name = "Count", text = "", token = "heading", onColour = true, size = UDim2.new(1, -8, 0, 24),
		position = UDim2.fromOffset(4, 4), zindex = 6 })
	count.Visible = not oneLine
	local row = Ui.make("Frame", {
		Name = "Price", BackgroundTransparency = 1, ZIndex = 6,
		Size = if oneLine then UDim2.fromScale(1, 1) else UDim2.new(1, 0, 0, 24), Position = if oneLine then UDim2.fromOffset(0, 0) else UDim2.new(0, 0, 1, -28),
	}, b.face)
	Ui.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	local coin = Paint.icon(row, "coin", if oneLine then 36 else 20, 6)
	coin.LayoutOrder = 1
	local price = Ui.text({ Name = "Amount", text = "", type = "value", size = if oneLine then 30 else 18, Size = UDim2.fromScale(0, 1), ZIndex = 6 }, row)
	price.TextTruncate = Enum.TextTruncate.None -- it grows with its number ("120" became "1...")
	price.TextWrapped = false
	price.AutomaticSize = Enum.AutomaticSize.X
	price.LayoutOrder = 2
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 7, AutoButtonColor = false }, b.holder)
	return { block = b, count = count, price = price, row = row, ramp = okRamp, okRamp = okRamp, hit = hit }
end

-- Red when the coins do not cover it, its own colour when they do.
function BuyPanel.paintButton(b: Btn, f: Face)
	b.count.Text = f.label
	b.price.Text = f.price
	local ramp = if f.ok then b.okRamp else "red"
	if b.ramp ~= ramp then
		b.ramp = ramp
		Paint.recolour(b.block, ramp)
	end
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local builtFor = Vector2.zero -- the screen the open card was placed for

local function build()
	local g, r = ensure()
	builtFor = g.AbsoluteSize
	if refs and refs.holder then
		refs.holder:Destroy()
	end
	local ctx = dockCtx()
	local one = not FeatureGateClient.tutorialDone() -- onb1: a new player's first upgrade is one big button
	local R = BuyPanelModel.layout(ctx, PromptModel.dock, one)
	local block = Paint.block(r, {
		name = "BuyPanel", ramp = "plate", size = UDim2.fromOffset(R.card.w, R.card.h), position = UDim2.fromOffset(R.card.x, R.card.y),
		radius = T.component.hudPlate.radius, outline = T.outline.normal, edge = PromptModel.EDGE, zindex = 2, bevel = false,
	})
	local face = block.face
	local tile = Paint.block(face, {
		name = "IconTile", ramp = "paper", size = UDim2.fromOffset(R.icon.w, R.icon.h - T.edge.chip), position = UDim2.fromOffset(R.icon.x, R.icon.y),
		radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip, zindex = 4, bevel = false,
	})
	local title = Paint.text(face, { name = "Title", text = "", token = "heading", onColour = true, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.title.w, R.title.h), position = UDim2.fromOffset(R.title.x, R.title.y), zindex = 4 })
	local stat = Paint.text(face, { name = "Stat", text = "", token = "bodyL", colour = T.accent.green.top, align = Enum.TextXAlignment.Left,
		size = UDim2.fromOffset(R.stat.w, R.stat.h), position = UDim2.fromOffset(R.stat.x, R.stat.y), zindex = 4 })
	stat.Visible = not one -- the arrow bounces over this line on the first card, and a first purchase needs no numbers
	local b1 = BuyPanel.button(face, R.buy1, "Buy1", "green", one)
	b1.hit.InputBegan:Connect(function(input)
		if isPress(input) then
			startHold()
		end
	end)
	b1.hit.InputEnded:Connect(function(input)
		if isPress(input) then
			stopHold()
		end
	end)
	b1.hit.MouseLeave:Connect(stopHold)
	refs = { holder = block.holder, tile = tile, title = title, stat = stat, b1 = b1, b10 = nil :: any, bm = nil :: any, icon = nil :: any, iconKey = "", one = one, arrow = nil :: any }
	if one then
		-- the tutorial's own arrow bounces on the button. No words.
		local arrow = Paint.icon(b1.block.holder, "guide_arrow", 32, 9)
		arrow.Name = "TeachArrow"
		arrow.AnchorPoint = Vector2.new(0.5, 1)
		-- over the middle of the button, stopping short of the price (it stood off to the right, at nothing)
		arrow.Position = UDim2.new(0.5, 0, 0, 1)
		Motion.loop(arrow, 0.45, "sine", { Position = UDim2.new(0.5, 0, 0, 8) }, true)
		refs.arrow = arrow
		return
	end
	local function press(b: Btn, n: number)
		b.hit.Activated:Connect(function()
			if current then
				lastActive = os.clock()
				current.buy(n)
			end
		end)
	end
	refs.b10 = BuyPanel.button(face, R.buy10, "Buy10", "green")
	refs.bm = BuyPanel.button(face, R.max, "BuyMax", "gold")
	press(refs.b10, 10)
	press(refs.bm, 0)
end

function BuyPanel.refresh()
	local spec = current
	if not spec or not refs then
		return
	end
	if refs.one and FeatureGateClient.tutorialDone() then
		stopHold()
		build() -- the tutorial ended with the card open: the full set of buttons
	end
	local v = spec.view()
	if refs.iconKey ~= v.icon then
		if refs.icon then
			refs.icon:Destroy()
		end
		local ic = Paint.icon(refs.tile.face, v.icon, 34, 6)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		refs.icon, refs.iconKey = ic, v.icon
	end
	refs.title.Text = v.title
	refs.stat.Text = v.stat
	for _, p in { { refs.b1, v.one }, { refs.b10, v.ten }, { refs.bm, v.max } } :: { any } do
		if p[1] then
			BuyPanel.paintButton(p[1], p[2])
			p[1].block.holder.Visible = not v.isMax
		end
	end
	if refs.arrow then
		refs.arrow.Visible = v.one.ok
	end
end

-- The quick pop on a confirmed or predicted buy: one short punch, never queued.
function BuyPanel.pop()
	if refs and refs.title then
		Motion.punch(refs.title, 0.12)
	end
end

function BuyPanel.deny()
	if refs and refs.holder then
		Motion.shake(refs.holder, { amplitude = 4, flash = false })
	end
end

function BuyPanel.currentKey(): string?
	return if current then current.key else nil
end

local function onAction(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if not current then
		return Enum.ContextActionResult.Pass
	end
	if input.KeyCode == Enum.KeyCode.ButtonY then
		if state == Enum.UserInputState.Begin then
			lastActive = os.clock()
			current.buy(0)
		end
		return Enum.ContextActionResult.Sink
	end
	if state == Enum.UserInputState.Begin then
		startHold()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		stopHold()
	end
	return Enum.ContextActionResult.Sink
end

function BuyPanel.show(spec: Spec)
	if current and current.key == spec.key then
		return
	end
	stopHold()
	current = spec
	lastActive = os.clock()
	build()
	BuyPanel.refresh()
	dockHook(true)
	Motion.popIn(refs.holder, { from = 0.9 })
	ContextActionService:BindActionAtPriority(ACTION, onAction, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.E, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY)
end

function BuyPanel.hide(key: string?)
	if not current or (key ~= nil and current.key ~= key) then
		return
	end
	stopHold()
	current = nil
	dockHook(false)
	lastActive = os.clock()
	ContextActionService:UnbindAction(ACTION)
	if refs and refs.holder then
		refs.holder:Destroy()
	end
	refs = nil
end

-- Pass 11 summary11: the open panel's rect in screen pixels (nil when closed or hidden), so a centre moment (the
-- unlock summary) can sit clear of it instead of covering the Buy buttons.
function BuyPanel.rect(): { x: number, y: number, w: number, h: number }?
	if not current or not refs or not refs.holder or not refs.holder.Parent then
		return nil
	end
	if gui and not (gui :: ScreenGui).Enabled then
		return nil
	end
	local h = refs.holder :: GuiObject
	local p, sz = h.AbsolutePosition, h.AbsoluteSize
	if sz.X <= 0 or sz.Y <= 0 then
		return nil
	end
	-- the panel's ScreenGui keeps the top inset (IgnoreGuiInset off): the summary draws with it ignored
	local okI, topLeft = pcall(function(): Vector2
		return (game:GetService("GuiService"):GetGuiInset())
	end)
	local inset = if okI and topLeft then topLeft else Vector2.zero
	return { x = p.X + inset.X, y = p.Y + inset.Y, w = sz.X, h = sz.Y }
end

-- The top of the open card (AbsolutePosition space), or nil: a prompt card in the same dock stands on it (PromptUi.standOn).
function BuyPanel.top(): number?
	if BuyPanel.rect() == nil then
		return nil
	end
	return ((refs :: any).holder :: GuiObject).AbsolutePosition.Y
end

-- QA4: is the panel up, and seconds since it last showed, hid or bought (UI/OpenGuard).
function BuyPanel.isOpen(): boolean
	return current ~= nil and BuyPanel.rect() ~= nil
end

function BuyPanel.sinceActive(): number
	return os.clock() - lastActive
end

FeatureGateClient.onChanged(function()
	BuyPanel.refresh()
end)

function BuyPanel.setVisible(on: boolean)
	if gui then
		(gui :: ScreenGui).Enabled = on
		-- the screen changed size with the card open (a resized window, a turned tablet): place it again
		if current and refs and gui.AbsoluteSize ~= builtFor then
			stopHold()
			build()
			BuyPanel.refresh()
		end
	end
end

return BuyPanel
