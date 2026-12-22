--!strict
-- Pass 11 island11: the walk-up buy card for an island portal. The same docked card as the stand BuyPanel (bottom
-- centre above the XP bar, BuyPanelModel.layout + PromptModel.dock, Paint blocks) with no words: the next island's
-- picture, what it still needs as icon + number chips (level, index, tames), its coin price, and one wide button (the
-- unlock icon, green when one tap buys it; a padlock while something is short). Opened and closed by UI/IslandPortals
-- from its 0.15 s poll with hysteresis (Logic/IslandPortal.cardShown), so nothing here runs per frame and it never
-- flickers at the edge. Keyboard E / gamepad X press the button. Roblox runtime.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local BuyPanel = require(script.Parent.BuyPanel)
local BuyPanelModel = require(script.Parent.BuyPanelModel)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local PromptModel = require(script.Parent.PromptModel)
local Theme7 = require(script.Parent.Theme7)
local Ui = require(script.Parent.UiKit)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))

local PortalPanel = {}

local T = Theme7
local C = T.colours
local player = Players.LocalPlayer
local OPTS = { quest = true, utility = 4, players = true }
local ACTION = "SplatPortalPanel"

export type Need = { icon: string, text: string }
export type View = { name: string?, islandIcon: string, needs: { Need }, price: string, canBuy: boolean, canAfford: boolean }
export type Spec = { key: string, view: () -> View, buy: () -> () }

local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local current: Spec? = nil
local refs: any = nil
local builtFor = Vector2.zero -- the screen the open card was placed for

local dockHook: (boolean) -> () = function() end
function PortalPanel.setDockHook(fn: (boolean) -> ())
	dockHook = fn
end

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui :: ScreenGui, root :: Frame
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatPortalPanel", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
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

local function press()
	local spec = current
	if not spec then
		return
	end
	if spec.view().canBuy then
		spec.buy()
	else
		PortalPanel.deny()
	end
end

local function build()
	local _, r = ensure()
	if refs and refs.holder then
		refs.holder:Destroy()
	end
	builtFor = (gui :: ScreenGui).AbsoluteSize
	local R = BuyPanelModel.layout(dockCtx(), PromptModel.dock, true)
	local block = Paint.block(r, {
		name = "PortalPanel", ramp = "plate", size = UDim2.fromOffset(R.card.w, R.card.h), position = UDim2.fromOffset(R.card.x, R.card.y),
		radius = T.component.hudPlate.radius, outline = T.outline.normal, edge = PromptModel.EDGE, zindex = 2, bevel = false,
	})
	local face = block.face
	local tile = Paint.block(face, {
		name = "IslandTile", ramp = "paper", size = UDim2.fromOffset(R.icon.w, R.icon.h - T.edge.chip), position = UDim2.fromOffset(R.icon.x, R.icon.y),
		radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip, zindex = 4, bevel = false,
	})
	-- the needs row: icon + number pills across the title and stat lines (no words)
	local needs = Ui.make("Frame", {
		Name = "Needs", BackgroundTransparency = 1, Size = UDim2.fromOffset(R.title.w, R.stat.y + R.stat.h - R.title.y),
		Position = UDim2.fromOffset(R.title.x, R.title.y), ZIndex = 4,
	}, face)
	Ui.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, needs)
	-- the island's name, while coins are all it still needs (the row stood empty then)
	local title = Paint.text(face, { name = "Title", text = "", token = "heading", onColour = true, align = Enum.TextXAlignment.Left,
		size = needs.Size, position = needs.Position, zindex = 4 })
	-- one wide button with the price on it: green when one tap opens the island, red when coins are short, grey with a
	-- padlock while a level, index or tame need is short
	local btn = BuyPanel.button(face, R.buy1, "Go", "green", true)
	btn.hit.Activated:Connect(press)
	local lock = Paint.icon(btn.row, "lock", 32, 6)
	lock.LayoutOrder = 0
	refs = {
		holder = block.holder, tile = tile, needs = needs, title = title, btn = btn, lock = lock, shining = false,
		icon = nil :: any, iconKey = "", needsKey = "",
	}
end

function PortalPanel.refresh()
	local spec = current
	if not spec or not refs then
		return
	end
	local v = spec.view()
	if refs.iconKey ~= v.islandIcon then
		if refs.icon then
			refs.icon:Destroy()
		end
		local ic = Paint.icon(refs.tile.face, v.islandIcon, 32, 6)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		refs.icon, refs.iconKey = ic, v.islandIcon
	end
	local key = ""
	for _, n in v.needs do
		key ..= n.icon .. n.text .. ";"
	end
	if key ~= refs.needsKey then
		refs.needsKey = key
		for _, c in refs.needs:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, n in v.needs do
			local pill = Paint.chip(refs.needs, n.text, "paper", { icon = n.icon, zindex = 5 })
			pill.holder.LayoutOrder = i
		end
	end
	refs.title.Text = if #v.needs == 0 then v.name or "" else ""
	local ramp = if v.canBuy then "green" elseif not v.canAfford then "red" else "grey"
	refs.btn.price.Text = v.price
	refs.lock.Visible = not v.canBuy
	if refs.btn.ramp ~= ramp then
		refs.btn.ramp = ramp
		Paint.recolour(refs.btn.block, ramp)
	end
	if v.canBuy and not refs.shining then
		refs.shining = true
		Motion.shine(refs.btn.block.holder, { period = 2.5 })
	end
end

function PortalPanel.setVisible(on: boolean)
	if gui then
		(gui :: ScreenGui).Enabled = on
		-- the screen changed size with the card open (a resized window, a turned tablet): place it again
		if current and refs and gui.AbsoluteSize ~= builtFor then
			build()
			PortalPanel.refresh()
		end
	end
end

function PortalPanel.deny()
	if refs and refs.holder then
		Motion.shake(refs.holder, { amplitude = 4, flash = false })
	end
end

function PortalPanel.currentKey(): string?
	return if current then current.key else nil
end

local function onAction(_: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if not current then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		press()
	end
	return Enum.ContextActionResult.Sink
end

function PortalPanel.show(spec: Spec)
	if current and current.key == spec.key then
		PortalPanel.refresh()
		return
	end
	current = spec
	build()
	PortalPanel.refresh()
	dockHook(true)
	Motion.popIn(refs.holder, { from = 0.9 })
	ContextActionService:BindActionAtPriority(ACTION, onAction, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
end

function PortalPanel.hide(key: string?)
	if not current or (key ~= nil and current.key ~= key) then
		return
	end
	current = nil
	dockHook(false)
	ContextActionService:UnbindAction(ACTION)
	if refs and refs.holder then
		refs.holder:Destroy()
	end
	refs = nil
end

return PortalPanel
