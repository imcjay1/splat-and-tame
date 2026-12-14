--!strict
-- Paintbox building blocks for brief 4's screens (shop, eggs, map, rebirth, settings, welcome back, unlock). Roblox
-- runtime; every colour, radius, outline and edge comes from Theme7 (docs/ui_brand.md section 4). Brief 1's UiKit
-- restyle adds Ui.well / Ui.tag / Ui.burst / Ui.robux with the same looks; these screens can move over to them once
-- that lands, nothing here depends on it.
--
-- The block (brand book 4.1): a holder in the ramp's edge colour with the ink outline, and a face inside it, shorter
-- by the edge, with the ramp gradient and a white bevel along its top. Pressing moves the face down into the edge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(script.Parent.Assets)
local Motion = require(script.Parent.Motion)
local ShopModel = require(script.Parent.ShopModel)
local Theme7 = require(script.Parent.Theme7)
local Ui: any = require(script.Parent.UiKit)

local Icons7: any = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7"))

local Blocks7 = {}
Blocks7.Icons7 = Icons7

local T = Theme7
local INK = T.colours.ink

local function rgb(hex: number): Color3
	local r, g, b = T.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end
Blocks7.rgb = rgb

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, hex: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = rgb(hex or INK)
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end
Blocks7.stroke = stroke

local function gradient(parent: Instance, top: number, bottom: number, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(rgb(top), rgb(bottom))
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

------------------------------------------------------------------------ icons
-- True when a ui7 icon key (or an old Assets key) has an uploaded image.
function Blocks7.hasIcon(key: string): boolean
	return Icons7.get(key) ~= "" or Assets.has(key)
end

-- A 3D voxel icon by ui7 key (Icons7, full colour, never tinted); falls back to Ui.icon (old art or a shape).
function Blocks7.icon(key: string, size: number, parent: Instance?): GuiObject
	local id = Icons7.get(key)
	if id ~= "" then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Image = id
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = UDim2.fromOffset(size, size)
		img.Active = false
		img:SetAttribute("FullColour", true)
		img.Parent = parent
		return img
	end
	return Ui.icon(key, size, nil, parent)
end

------------------------------------------------------------------------ text
local fontCache: { [string]: Font } = {}
function Blocks7.font(face: string): Font
	local f = fontCache[face]
	if f then
		return f
	end
	local spec = T.fontFaces[face] or T.fontFaces.body
	local ok, made = pcall(function()
		return Font.new(spec.family, (Enum.FontWeight :: any)[spec.weight] or Enum.FontWeight.Regular)
	end)
	f = if ok then made else Font.fromEnum(Enum.Font.GothamBold)
	fontCache[face] = f :: Font
	return f :: Font
end

export type TextProps = {
	text: string,
	token: string?, -- Theme7.typeScale key (default "body")
	form: string?,
	size: number?, -- explicit px (overrides the token)
	colour: number?, -- hex; default ink
	onColour: boolean?, -- white-on-colour text: adds the ink stroke for its size (brand book 2.3)
	align: Enum.TextXAlignment?,
	yAlign: Enum.TextYAlignment?,
	wrap: boolean?,
	fit: boolean?, -- shrink to fit (never under 12)
	Size: UDim2?, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?,
}

function Blocks7.text(parent: Instance, p: TextProps): TextLabel
	local token = p.token or "body"
	local size = p.size or T.type(token, p.form)
	local l = Instance.new("TextLabel")
	l.Name = p.Name or "Text"
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.FontFace = Blocks7.font(T.typeFont(token))
	l.TextSize = size
	l.Text = if T.typeCase(token) == "upper" then string.upper(p.text) else p.text
	l.TextColor3 = rgb(p.colour or INK)
	l.TextXAlignment = p.align or Enum.TextXAlignment.Center
	l.TextYAlignment = p.yAlign or Enum.TextYAlignment.Center
	l.TextWrapped = p.wrap == true
	l.Size = p.Size or UDim2.fromScale(1, 1)
	l.Position = p.Position or UDim2.new()
	l.AnchorPoint = p.AnchorPoint or Vector2.zero
	l.ZIndex = p.ZIndex or 5
	l.Active = false
	if p.onColour then
		local s = Instance.new("UIStroke")
		s.Thickness = T.strokeFor(size)
		s.Color = rgb(INK)
		s.LineJoinMode = Enum.LineJoinMode.Round
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		s.Parent = l
	end
	if p.fit then
		l.TextScaled = true
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = size
		c.MinTextSize = T.READABLE_FLOOR_PX
		c.Parent = l
	end
	l.Parent = parent
	return l
end

------------------------------------------------------------------------ the block
export type BlockProps = {
	ramp: string?, -- Theme7.accent key (green, gold, paper, ...)
	top: number?, bottom: number?, edgeColour: number?, -- or explicit colours
	radius: number?, outline: number?, edge: number?,
	bevel: boolean?,
	Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?, LayoutOrder: number?,
	className: string?, -- "Frame" (default) or "TextButton" for the face
}

-- Returns holder (place, size and stagger this) and face (put content here).
function Blocks7.block(parent: Instance, p: BlockProps): (Frame, GuiObject)
	local ramp = if p.ramp then T.ramp(p.ramp) else nil
	local top = p.top or (if ramp then ramp.top else T.colours.card)
	local bottom = p.bottom or (if ramp then ramp.bottom else T.colours.card)
	local edgeC = p.edgeColour or (if ramp then ramp.edge else T.colours.cardEdge)
	local radius = p.radius or T.radius.card
	local edge = p.edge or T.edge.card
	local z = p.ZIndex or 2
	local holder = Instance.new("Frame")
	holder.Name = p.Name or "Block"
	holder.Size = p.Size
	holder.Position = p.Position or UDim2.new()
	holder.AnchorPoint = p.AnchorPoint or Vector2.zero
	holder.BackgroundColor3 = rgb(edgeC)
	holder.BorderSizePixel = 0
	holder.ZIndex = z
	holder.LayoutOrder = p.LayoutOrder or 0
	corner(holder, radius)
	stroke(holder, p.outline or T.outline.normal)
	local face: GuiObject
	if p.className == "TextButton" then
		local b = Instance.new("TextButton")
		b.Text = ""
		b.AutoButtonColor = false
		face = b
	else
		face = Instance.new("Frame")
	end
	face.Name = "Face"
	face.Size = UDim2.new(1, 0, 1, -edge)
	face.Position = UDim2.new()
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	face.BorderSizePixel = 0
	face.ZIndex = z
	corner(face, radius)
	gradient(face, top, bottom)
	if p.bevel ~= false then
		local bev = Instance.new("Frame")
		bev.Name = "Bevel"
		bev.BackgroundColor3 = Color3.new(1, 1, 1)
		bev.BackgroundTransparency = T.bevel.transparency
		bev.BorderSizePixel = 0
		bev.Position = UDim2.fromOffset(T.bevel.inset, T.bevel.inset)
		bev.Size = UDim2.new(1, -T.bevel.inset * 2, 0, math.max(2, math.floor(radius * 0.4)))
		bev.ZIndex = z
		bev.Active = false
		corner(bev, math.max(2, radius - T.bevel.inset))
		bev.Parent = face
	end
	face.Parent = holder
	holder.Parent = parent
	return holder, face
end

-- A sunk well: paperWell, ink outline, no edge, a soft shade along the inside top (brand book 4.1).
function Blocks7.well(parent: Instance, p: { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?, LayoutOrder: number?, fill: number?, radius: number? }): Frame
	local f = Instance.new("Frame")
	f.Name = p.Name or "Well"
	f.Size = p.Size
	f.Position = p.Position or UDim2.new()
	f.AnchorPoint = p.AnchorPoint or Vector2.zero
	f.BackgroundColor3 = rgb(p.fill or T.colours.paperWell)
	f.BorderSizePixel = 0
	f.ZIndex = p.ZIndex or 2
	f.LayoutOrder = p.LayoutOrder or 0
	corner(f, p.radius or T.component.well.radius)
	stroke(f, T.component.well.outline)
	local shade = Instance.new("Frame")
	shade.Name = "InnerShade"
	shade.BackgroundColor3 = rgb(T.colours.paperEdge)
	shade.BackgroundTransparency = 0.55
	shade.BorderSizePixel = 0
	shade.Size = UDim2.new(1, 0, 0, 6)
	shade.ZIndex = f.ZIndex
	shade.Active = false
	corner(shade, p.radius or T.component.well.radius)
	shade.Parent = f
	f.Parent = parent
	return f
end

------------------------------------------------------------------------ press
-- The face drops into the edge on press and springs back (brand book 4.1): Motion.press sinks the face it is given,
-- so handing it the face (not the holder) makes the edge show above it, like a key going down.
function Blocks7.pressable(hit: GuiButton, face: GuiObject)
	Motion.press(hit, { face = face, sound = "" })
end

------------------------------------------------------------------------ buttons
-- A button label's text size: the token's size, but never taller than 58 percent of the face (the rest is the
-- bevel and breathing room), so hero digits sit inside the block. faceH 0 = unknown (scale-sized button).
function Blocks7.labelSize(tokenSize: number, faceH: number): number
	return ShopModel.labelSize(tokenSize, faceH, T.READABLE_FLOOR_PX)
end

export type ButtonProps = {
	variant: string, -- "premium" | "primary" | "secondary" | "danger" | "quiet" | "locked" | "coin"
	text: string,
	robux: boolean?, -- premium: draw the Robux glyph before the number
	coin: boolean?, -- coin price: the coin icon before the number
	icon: string?,
	form: string?,
	token: string?, -- label type token (default "button"; prices use "hero")
	Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?,
	onClick: (() -> ())?,
	onRefused: (() -> ())?, -- a tap on a locked button
	audio: any?,
}

local VARIANT = {
	premium = "gold", primary = "green", secondary = "blue", danger = "red", quiet = "paper", locked = "grey", coin = "green",
} :: { [string]: string }

function Blocks7.button(parent: Instance, p: ButtonProps): (Frame, TextButton)
	local rampKey = VARIANT[p.variant] or "blue"
	local ramp = T.ramp(rampKey)
	local locked = p.variant == "locked"
	local edge = if locked then 3 else T.component.button.edge
	local holder, face = Blocks7.block(parent, {
		ramp = rampKey, radius = T.component.button.radius, outline = T.component.button.outline, edge = edge,
		Size = p.Size, Position = p.Position, AnchorPoint = p.AnchorPoint, ZIndex = p.ZIndex or 6, Name = p.Name or "Button",
		className = "TextButton",
	})
	local btn = face :: TextButton
	local z = (p.ZIndex or 6) + 1
	local labelColour = if ramp.label == "ink" then INK else T.colours.white
	local onColour = ramp.label ~= "ink"
	-- The label row is centred in the face and scaled down (never up) when it is wider than the face, so a price
	-- like "299" in the hero face always fits beside the Robux glyph (QA ui7 M3: the digits broke out of the button).
	local row = Instance.new("Frame")
	row.Name = "Content"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -16, 1, 0)
	row.Position = UDim2.fromOffset(8, 0)
	row.ZIndex = z
	row.Active = false
	row.Parent = btn
	local inner = Instance.new("Frame")
	inner.Name = "Fit"
	inner.BackgroundTransparency = 1
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0, 1)
	inner.AutomaticSize = Enum.AutomaticSize.X
	inner.ZIndex = z
	inner.Active = false
	inner.Parent = row
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = inner
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = inner
	local function refit()
		local natural = list.AbsoluteContentSize.X / math.max(fitScale.Scale, 0.01)
		local room = row.AbsoluteSize.X
		if natural > 0 and room > 0 then
			fitScale.Scale = math.clamp(room / natural, 0.4, 1)
		end
	end
	list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(refit)
	row:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	task.defer(refit)
	local faceH = if p.Size.Y.Offset > 0 then p.Size.Y.Offset - edge else 0
	row = inner :: Frame
	local token = p.token or "button"
	local size = Blocks7.labelSize(T.type(token, p.form), faceH)
	if p.robux then
		-- Roblox's own Robux glyph (private-use U+E002, drawn by Builder Sans), in ink, on gold only
		local g = Blocks7.text(row, { text = utf8.char(0xE002), token = "heading", size = math.floor(size * 0.9), colour = INK, Size = UDim2.fromOffset(size, size), ZIndex = z, Name = "Robux" })
		g.FontFace = Blocks7.font("bodyBold")
		g.LayoutOrder = 1
	elseif p.coin or p.icon or locked then
		local key = if p.coin then "coin" elseif locked then "lock" else p.icon :: string
		local ic = Blocks7.icon(key, if faceH > 0 then math.min(math.floor(size * 1.15), math.floor(faceH * 0.74)) else math.floor(size * 1.15), row)
		ic.LayoutOrder = 1
		ic.ZIndex = z
	end
	local l = Blocks7.text(row, { text = p.text, token = token, size = size, form = p.form, colour = labelColour, onColour = onColour, ZIndex = z, Name = "Label" })
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 2
	if not locked then
		Blocks7.pressable(btn, face)
	end
	btn.Activated:Connect(function()
		if locked then
			Motion.shake(holder)
			if p.audio then
				p.audio.play("denied", 0.5)
			end
			if p.onRefused then
				p.onRefused()
			end
			return
		end
		if p.audio then
			p.audio.play("uiClick", 0.5)
		end
		if p.onClick then
			p.onClick()
		end
	end)
	return holder, btn
end

-- The flat Owned well with the green tick (brand book 10): no edge, so it never looks pressable.
function Blocks7.owned(parent: Instance, text: string, p: { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, form: string? }): Frame
	local w = Blocks7.well(parent, { Size = p.Size, Position = p.Position, AnchorPoint = p.AnchorPoint, ZIndex = p.ZIndex, Name = "Owned", radius = T.component.button.radius })
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.ZIndex = (p.ZIndex or 2) + 1
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	row.Parent = w
	local size = T.type("button", p.form)
	local tick = Blocks7.icon("check", math.floor(size * 1.2), row)
	tick.LayoutOrder = 1
	tick.ZIndex = row.ZIndex
	local l = Blocks7.text(row, { text = text, token = "button", form = p.form, colour = T.accent.green.onLight, ZIndex = row.ZIndex })
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 2
	return w
end

------------------------------------------------------------------------ chips, tags, plates
function Blocks7.chip(parent: Instance, p: { text: string, ramp: string?, icon: string?, form: string?, Size: UDim2?, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?, LayoutOrder: number? }): Frame
	local rampKey = p.ramp or "paper"
	local ramp = T.ramp(rampKey)
	local h = T.pick(T.component.chip.height, p.form)
	local holder, face = Blocks7.block(parent, {
		ramp = rampKey, radius = T.component.chip.radius, outline = T.component.chip.outline, edge = T.component.chip.edge,
		Size = p.Size or UDim2.fromOffset(0, h), Position = p.Position, AnchorPoint = p.AnchorPoint, ZIndex = p.ZIndex or 6, Name = p.Name or "Chip",
		LayoutOrder = p.LayoutOrder, bevel = false,
	})
	if not p.Size then
		holder.AutomaticSize = Enum.AutomaticSize.X
	end
	local z = (p.ZIndex or 6) + 1
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = face
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, T.component.chip.padX)
	pad.PaddingRight = UDim.new(0, T.component.chip.padX)
	pad.Parent = face
	if p.icon then
		local ic = Blocks7.icon(p.icon, math.floor(h * 0.75), face)
		ic.LayoutOrder = 1
		ic.ZIndex = z
	end
	local l = Blocks7.text(face, { text = p.text, token = "label", form = p.form, colour = if ramp.label == "ink" then INK else T.colours.white, onColour = ramp.label ~= "ink", ZIndex = z })
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 2
	return holder
end

-- A corner ribbon (MOST POPULAR red, BEST VALUE green, NEW blue), rotated -4 degrees (brand book 4.5).
function Blocks7.tag(parent: Instance, text: string, ramp: string, p: { Position: UDim2, AnchorPoint: Vector2?, ZIndex: number?, form: string? }): Frame
	local size = T.type("micro", p.form)
	local h = math.max(T.component.tag.height, size + 12)
	local holder, face = Blocks7.block(parent, {
		ramp = ramp, radius = 6, outline = T.component.tag.outline, edge = 3, Size = UDim2.fromOffset(0, h),
		Position = p.Position, AnchorPoint = p.AnchorPoint, ZIndex = p.ZIndex or 20, Name = "Tag", bevel = false,
	})
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.Rotation = T.component.tag.rotate
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = face
	local l = Blocks7.text(face, { text = text, token = "micro", form = p.form, colour = T.colours.white, onColour = true, ZIndex = (p.ZIndex or 20) + 1 })
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	return holder
end

-- The HUD-style dark plate with the coin and the count in `hero` gold (the shop header's context plate).
function Blocks7.coinPlate(parent: Instance, text: string, p: { Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, form: string? }): (Frame, TextLabel)
	local holder, face = Blocks7.block(parent, {
		ramp = "plate", radius = T.component.hudPlate.radius, outline = T.component.hudPlate.outline, edge = T.component.hudPlate.edge,
		Size = p.Size, Position = p.Position, AnchorPoint = p.AnchorPoint, ZIndex = p.ZIndex or 10, Name = "CoinPlate", bevel = false,
	})
	local z = (p.ZIndex or 10) + 1
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = face
	local h = p.Size.Y.Offset
	local coin = Blocks7.icon("coin", math.floor(h * 0.78), face)
	coin.LayoutOrder = 1
	coin.ZIndex = z
	local l = Blocks7.text(face, { text = text, token = "hero", size = math.floor(h * 0.62), colour = T.accent.gold.top, onColour = true, ZIndex = z, Name = "Count" })
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 2
	return holder, l
end

------------------------------------------------------------------------ art tiles
-- A colour tile with a soft burst of rays behind the art (brand book 10). A CanvasGroup clips the rotated rays to
-- the tile's rounded top. Uses the ui7_burst image once uploaded; until then, 12 drawn rays.
function Blocks7.artTile(parent: Instance, rampKey: string, p: { Size: UDim2, Position: UDim2?, ZIndex: number?, radius: number?, rays: boolean?, top: number?, bottom: number? }): CanvasGroup
	local ramp = T.ramp(rampKey)
	local g = Instance.new("CanvasGroup")
	g.Name = "ArtTile"
	g.Size = p.Size
	g.Position = p.Position or UDim2.new()
	g.BackgroundColor3 = Color3.new(1, 1, 1)
	g.BorderSizePixel = 0
	g.ZIndex = p.ZIndex or 3
	corner(g, p.radius or T.radius.card)
	gradient(g, p.top or ramp.top, p.bottom or ramp.bottom)
	if p.rays ~= false then
		local burstId = Icons7.get("tiles", "burst")
		if burstId ~= "" then
			local img = Instance.new("ImageLabel")
			img.Name = "Burst"
			img.BackgroundTransparency = 1
			img.Image = burstId
			img.ImageColor3 = Color3.new(1, 1, 1)
			img.ImageTransparency = 0.55
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.62)
			img.Size = UDim2.fromScale(1.6, 1.6)
			img.SizeConstraint = Enum.SizeConstraint.RelativeXX
			img.ZIndex = g.ZIndex
			img.Parent = g
		else
			for i = 0, 11 do
				local ray = Instance.new("Frame")
				ray.Name = "Ray"
				ray.BackgroundColor3 = Color3.new(1, 1, 1)
				ray.BackgroundTransparency = if i % 2 == 0 then 0.72 else 0.86
				ray.BorderSizePixel = 0
				ray.AnchorPoint = Vector2.new(0.5, 0.5)
				ray.Position = UDim2.fromScale(0.5, 0.62)
				ray.Size = UDim2.new(0.16, 0, 3, 0)
				ray.Rotation = i * 15
				ray.ZIndex = g.ZIndex
				ray.Active = false
				ray.Parent = g
			end
		end
	end
	g.Parent = parent
	return g
end

-- Product art (full colour, never tinted), sized `size` and anchored at its centre-bottom.
function Blocks7.art(parent: Instance, key: string, size: number, p: { Position: UDim2, AnchorPoint: Vector2?, ZIndex: number? }): GuiObject
	local img = Blocks7.icon(key, size, parent)
	img.AnchorPoint = p.AnchorPoint or Vector2.new(0.5, 1)
	img.Position = p.Position
	img.ZIndex = p.ZIndex or 6
	return img
end

return Blocks7
