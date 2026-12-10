--!strict
-- Shared builders for panel contents, on top of UiKit (through UiShim until Builder A's additions land). Roblox runtime.
-- Every builder takes sizes and positions at creation: buttons and cards are holder > shadow + face, so setting
-- Size or Position on the returned face afterwards would split it from its shadow.

local Theme = require(script.Parent.Parent.Theme)
local Shim = require(script.Parent.UiShim)
local Motion = Shim.Motion
local Ui: any = Shim.Ui

local Kit = {}

local C = Theme.colours :: any

Kit.form = "desktop" -- set by the host on every layout
Kit.Motion = Motion
Kit.Ui = Ui

-- Type scale (docs/ui_vfx_spec.md 1.4): phone, tablet, desktop.
local TYPE: { [string]: { number } } = {
	hero = { 64, 72, 76 }, display = { 40, 44, 46 }, title = { 28, 30, 32 }, heading = { 22, 24, 24 },
	bodyL = { 18, 19, 20 }, body = { 16, 16, 17 }, label = { 14, 14, 15 }, micro = { 12, 12, 13 },
}
function Kit.type(token: string): number
	local real = (Theme :: any).type
	if real then
		return real(token, Kit.form)
	end
	local row = TYPE[token] or TYPE.body
	return if Kit.form == "phone" then row[1] elseif Kit.form == "tablet" then row[2] else row[3]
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
	return Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order or 0 }, content)
end

-- Raised card (e1, large radius, card gradient, gloss). Returns the face; its Parent is the sized holder.
function Kit.card(content: Instance, height: number, fill: string?, order: number?, strokeThickness: number?): any
	local holder, face = Ui.surface({
		Name = "Card", Size = UDim2.new(1, 0, 0, height), fill = fill or "card", radius = Shim.radius("large", 20),
		elevation = 1, stroke = strokeThickness or Theme.stroke.normal, LayoutOrder = order or 0,
	}, content)
	-- room under the card for its 3 px shadow
	holder.Size = UDim2.new(1, 0, 0, height)
	return face
end

function Kit.label(parent: Instance, text: string, size: number, colour: number?, align: Enum.TextXAlignment?, wrapped: boolean?): TextLabel
	local dark = (colour or C.text) == C.ink
	return Ui.text({
		text = text, size = size, colour = colour or C.text, align = align or Enum.TextXAlignment.Left, wrapped = wrapped,
		Size = UDim2.fromScale(1, 1), outline = not dark, strokeThickness = Shim.strokeFor(size),
	}, parent)
end

-- Text with a fixed place. Shrinks to fit (never below 11) instead of clipping.
function Kit.fit(parent: Instance, text: string, size: number, colour: number?, align: Enum.TextXAlignment?, size2: UDim2, pos: UDim2, anchor: Vector2?): TextLabel
	local l = Ui.text({
		text = text, size = size, colour = colour or C.text, align = align or Enum.TextXAlignment.Left, wrapped = false,
		Size = size2, Position = pos, AnchorPoint = anchor or Vector2.zero, outline = (colour or C.text) ~= C.ink,
		strokeThickness = Shim.strokeFor(size),
	}, parent)
	l.TextScaled = true
	Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 11 }, l)
	return l
end

function Kit.bar(parent: Instance, ratio: number, variant: string?, height: number?, segments: number?): any
	return Ui.progress(parent, { ratio = ratio, variant = variant or "good", height = height or 14, stripes = ratio < 1, segments = segments })
end

function Kit.icon(parent: Instance, key: string, size: number, tint: number?): GuiObject
	return Ui.icon(key, size, tint, parent)
end

-- Heading row with an optional right-aligned chip.
function Kit.section(content: Instance, title: string, order: number, right: string?): Frame
	local row = Kit.row(content, 34, order)
	Kit.fit(row, title, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.new(if right then 0.62 else 1, 0, 1, 0), UDim2.new())
	if right then
		local chip = Ui.chip({ text = right, variant = "good", width = 110, height = 26 }, row)
		chip.AnchorPoint = Vector2.new(1, 0.5)
		chip.Position = UDim2.new(1, 0, 0.5, 0)
	end
	return row
end

export type ActionOpts = {
	variant: string?, width: number?, height: number?, size: number?, icon: string?, order: number?,
	Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, shine: boolean?, breathe: boolean?, quiet: boolean?,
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
		sound = false, -- Kit plays uiClick / denied itself
		onClick = function()
			if enabled then
				if not o.quiet then
					api.audio.play("uiClick", 0.7)
				end
				onClick()
			else
				api.audio.play("denied", 0.5)
				local holder = btn.Parent
				Motion.shake(if holder and holder.Name ~= "Row" then holder else btn)
			end
		end,
	}, parent)
	if enabled and o.breathe then
		Motion.breathe(btn.Parent or btn, { glow = (Shim.grad(variant)).bottom })
	end
	if enabled and o.shine then
		Motion.shine(btn, { period = 3.3 })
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
