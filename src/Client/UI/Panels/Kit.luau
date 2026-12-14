--!strict
-- Shared builders for panel contents, on top of UiKit. Roblox runtime.
-- Every builder takes sizes and positions at creation: buttons and cards are holder > shadow + face, so setting
-- Size or Position on the returned face afterwards would split it from its shadow.

local Theme = require(script.Parent.Parent.Theme)
local Motion = require(script.Parent.Parent.Motion)
local Ui: any = require(script.Parent.Parent.UiKit)

local Theme7 = require(script.Parent.Parent.Theme7)
local Kit7 = require(script.Parent.Parent.Kit7)
Kit7.use(Theme7)

local Kit = {}

local C = Theme.colours :: any
local P = Theme7.colours

-- UI pass 7: panel bodies are paper and cards are white, so text in a panel is ink with no outline. Screens written
-- for the old dark panels pass the light text colours of Theme; Kit.label and Kit.fit translate those here, so a
-- panel that has not been moved over yet is still readable. New code passes Theme7 ink colours (or nothing).
local INK_FOR: { [number]: number } = {
	[C.white] = P.ink, [C.text] = P.ink, [C.muted] = P.inkSoft, [C.faint] = P.inkFaint,
	[C.coin] = Theme7.accent.gold.onLight, [C.gold] = Theme7.accent.gold.onLight,
	[C.good] = Theme7.accent.green.onLight, [C.bad] = Theme7.accent.red.onLight,
	[C.warn] = Theme7.accent.orange.onLight, [C.button] = Theme7.accent.blue.onLight,
}
function Kit.ink(colour: number?): number
	if colour == nil then
		return P.ink
	end
	return INK_FOR[colour] or colour
end

Kit.form = "desktop" -- set by the host on every layout
Kit.Motion = Motion
Kit.Ui = Ui

function Kit.type(token: string): number
	if Theme7.typeScale[token] then
		return Theme7.type(token, Kit.form)
	end
	return Theme.type(token, Kit.form)
end

-- { top, bottom, shadow } for a Theme.grad key, "rarity:<id>" or a flat colour key; never nil.
function Kit.grad(key: string): { top: number, bottom: number, shadow: number }
	local f = Kit7.fill(key)
	if f then
		return { top = f.top, bottom = f.bottom, shadow = f.edge }
	end
	local g = Theme.gradFor(key)
	if g then
		return g
	end
	local flat = Theme.flatFor(key)
	return { top = flat, bottom = flat, shadow = Theme.darken(flat, 0.45) }
end

function Kit.clear(content: Instance)
	Motion.cancelAll(content)
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

-- A full-width row with a fixed height inside the content list.
function Kit.row(content: Instance, height: number, order: number?): Frame
	-- The row reserves the 3 px outline of whatever it holds, above and below (Kit7.bleed("row")): a button filling
	-- a row used to draw 3 px into the list's padding on each side. The content area is still `height` tall.
	local b = Kit7.bleed("row")
	local row = Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height + b.top + b.bottom), LayoutOrder = order or 0 }, content)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, b.top), PaddingBottom = UDim.new(0, b.bottom) }, row)
	return row
end

-- Raised card (e1, large radius, card gradient, gloss). Returns the face; its Parent is the sized holder.
function Kit.card(content: Instance, height: number, fill: string?, order: number?, strokeThickness: number?): any
	-- The card sits in a list slot that is as tall as what it DRAWS: its box, its outline above and below and its
	-- block edge (QA round 8: cards 10 px apart as boxes were 1 px apart on screen, or overlapping). The list's
	-- padding is now the gap you see.
	local slot = Ui.slot(content, height, Kit7.bleed("card"), order, "CardSlot")
	local _, face = Ui.surface({
		Name = "Card", Size = UDim2.new(1, 0, 0, height), fill = fill or "card", radius = Theme7.component.card.radius,
		elevation = 2, edge = Theme7.component.card.edge, stroke = strokeThickness or Theme7.component.card.outline, gloss = false,
	}, slot)
	return face
end

function Kit.label(parent: Instance, text: string, size: number, colour: number?, align: Enum.TextXAlignment?, wrapped: boolean?): TextLabel
	return Ui.text({
		text = text, size = size, colour = Kit.ink(colour), align = align or Enum.TextXAlignment.Left, wrapped = wrapped,
		Size = UDim2.fromScale(1, 1),
	}, parent)
end

-- Text with a fixed place. Shrinks to fit (never below 11) instead of clipping.
function Kit.fit(parent: Instance, text: string, size: number, colour: number?, align: Enum.TextXAlignment?, size2: UDim2, pos: UDim2, anchor: Vector2?): TextLabel
	local l = Ui.text({
		text = text, size = size, colour = Kit.ink(colour), align = align or Enum.TextXAlignment.Left, wrapped = false,
		Size = size2, Position = pos, AnchorPoint = anchor or Vector2.zero,
	}, parent)
	Ui.fitLine(l, 11, size, "display") -- one line, shrinks to the box, never wraps
	return l
end

function Kit.bar(parent: Instance, ratio: number, variant: string?, height: number?, segments: number?): any
	return Ui.progress(parent, { ratio = ratio, variant = variant or "green", height = height or Theme7.pick(Theme7.component.progress.height, Kit.form), stripes = ratio < 1, segments = segments })
end

function Kit.icon(parent: Instance, key: string, size: number, tint: number?): GuiObject
	return Ui.icon(key, size, tint, parent)
end

-- Heading row with an optional right-aligned chip.
function Kit.section(content: Instance, title: string, order: number, right: string?): Frame
	local row = Kit.row(content, 34, order)
	Kit.fit(row, title, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.new(if right then 0.62 else 1, 0, 1, 0), UDim2.new())
	if right then
		local chip = Ui.chip({ text = right, variant = "paper", width = 110, height = Theme7.pick(Theme7.component.chip.height, Kit.form) }, row)
		chip.AnchorPoint = Vector2.new(1, 0.5)
		chip.Position = UDim2.new(1, 0, 0.5, 0)
	end
	return row
end

export type ActionOpts = {
	variant: string?, width: number?, height: number?, size: number?, icon: string?, order: number?,
	Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, shine: boolean?, breathe: boolean?, quiet: boolean?, glowScale: number?,
}

-- Action button sized for thumbs. A disabled tap shakes the button and plays `denied`.
function Kit.action(parent: Instance, api: any, text: string, enabled: boolean, onClick: () -> (), opts: ActionOpts?): any
	local o: ActionOpts = opts or {}
	local variant = if enabled then (o.variant or "button") else "disabled"
	local btn: any
	btn = Ui.button({
		text = text, label = text, width = o.width or 200, height = o.height or api.minTouch, minSize = api.minTouch,
		size = o.size or Kit.type("heading"), variant = variant, fill = variant, icon = o.icon, elevation = 2,
		Position = o.Position, AnchorPoint = o.AnchorPoint, ZIndex = o.ZIndex, LayoutOrder = o.order,
		-- Ui.button plays uiClick once per tap; a disabled button is silent there and plays `denied` instead
		sound = if enabled then (if o.quiet then false else nil) else false,
		onClick = function()
			if enabled then
				onClick()
			else
				api.audio.play("denied", 0.5)
				local holder = btn.Parent
				Motion.shake(if holder and holder.Name ~= "Row" then holder else btn)
			end
		end,
	}, parent)
	if enabled and o.breathe then
		Motion.breathe(btn.Parent or btn, { glow = (Kit.grad(variant)).bottom, glowScale = o.glowScale })
	end
	-- A4: the idle shine belongs to the screen's one primary (green) button, one sweep every 3.5 s. A caller can
	-- still ask for it on another button (a premium offer) or turn it off with shine = false.
	if enabled and (o.shine == true or (o.shine == nil and (variant == "green" or variant == "primary"))) then
		Motion.shine(btn, { period = 3.5 })
	end
	return btn
end

-- The holder of a card or button: what to place, fade or stagger.
function Kit.holder(face: Instance): GuiObject
	local p = face.Parent
	if p and p:IsA("Frame") and p:FindFirstChild("Shadow") then
		return p
	end
	return face :: any
end

-- Entrance stagger, only on the first render after open or a tab switch.
function Kit.enter(items: { GuiObject }, api: any)
	if api.firstRender and #items > 0 then
		Motion.stagger(items)
	end
end

-- Screen-pixel centre of a GuiObject (for flyTo and confetti origins).
function Kit.centre(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

return Kit
