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
export type View = { islandIcon: string, needs: { Need }, price: string, canBuy: boolean, canAfford: boolean }
export type Spec = { key: string, view: () -> View, buy: () -> () }

local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local current: Spec? = nil
local refs: any = nil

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
		viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = PromptModel.xpClearTop(hud.xp, hud.xpScale),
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
	local R = BuyPanelModel.layout(dockCtx(), PromptModel.dock)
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
	local chip = Paint.block(face, {
		name = "Price", ramp = "gold", size = UDim2.fromOffset(R.price.w, R.price.h - T.edge.chip), position = UDim2.fromOffset(R.price.x, R.price.y),
		radius = T.radius.button, outline = T.outline.thin, edge = T.edge.chip, zindex = 4, bevel = false,
	})
	local price = Paint.text(chip.face, { text = "", token = "label", colour = C.ink, size = UDim2.new(1, -24, 1, 0), position = UDim2.fromOffset(22, 0), zindex = 6 })
	local coin = Paint.icon(chip.face, "coin", 18, 6)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0, 4, 0.5, 0)
	-- one wide button over the whole button row
	local bw = R.max.x + R.max.w - R.buy1.x
	local btn = Paint.block(face, {
		name = "Go", ramp = "green", size = UDim2.fromOffset(bw, R.buy1.h - T.edge.chip), position = UDim2.fromOffset(R.buy1.x, R.buy1.y),
		radius = T.radius.button, outline = T.outline.normal, edge = T.edge.chip, zindex = 4,
	})
	local hit = Ui.make("TextButton", { Name = "Hit", BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 7, AutoButtonColor = false }, btn.holder)
	hit.Activated:Connect(press)
	refs = {
		holder = block.holder, tile = tile, needs = needs, price = price, btn = btn, btnIcon = nil :: any, btnKey = "",
		icon = nil :: any, iconKey = "", needsKey = "", ramp = "green",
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
	refs.price.Text = v.price
	refs.price.TextColor3 = Paint.rgb(if v.canAfford then C.ink else T.accent.red.base)
	local ramp = if v.canBuy then "green" else "grey"
	if refs.ramp ~= ramp then
		refs.ramp = ramp
		Paint.recolour(refs.btn, ramp)
	end
	local bkey = if v.canBuy then "unlock" else "lock"
	if refs.btnKey ~= bkey then
		if refs.btnIcon then
			refs.btnIcon:Destroy()
		end
		local ic = Paint.icon(refs.btn.face, bkey, 30, 6)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		refs.btnIcon, refs.btnKey = ic, bkey
		if v.canBuy then
			Motion.shine(refs.btn.holder, { period = 2.5 })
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
	Motion.popIn(refs.holder, { from = 0.9 })
	ContextActionService:BindActionAtPriority(ACTION, onAction, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
end

function PortalPanel.hide(key: string?)
	if not current or (key ~= nil and current.key ~= key) then
		return
	end
	current = nil
	ContextActionService:UnbindAction(ACTION)
	if refs and refs.holder then
		refs.holder:Destroy()
	end
	refs = nil
end

return PortalPanel
