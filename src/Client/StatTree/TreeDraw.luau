--!strict
-- Paintbox drawing helpers for the skill tree (pass 7, Roblox runtime): the chunky block (ink outline, gradient face,
-- a hard block edge underneath), paper wells, Theme7 text and the pass 7 voxel icons with their fallback.
-- Every colour, radius and stroke comes from UI/Theme7. This is the small part of the kit the tree needs while
-- brief 1's UiKit lands; the tree's screens draw through here so the look changes in one place.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Icons7: any = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7"))
local Assets = require(UI:WaitForChild("Assets"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local TreeDraw = {}

local T7: any = Theme7
local C = T7.colours
local form = "desktop"

export type Ramp = { top: number, bottom: number, edge: number }

function TreeDraw.setForm(f: string?)
	form = f or "desktop"
end

function TreeDraw.form(): string
	return form
end

function TreeDraw.rgb(hex: number): Color3
	local r, g, b = Theme7.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end
local rgb = TreeDraw.rgb

function TreeDraw.pick(value: any): number
	return Theme7.pick(value, form)
end

local function uiScale(): number
	local ok, s = pcall(Ui.scale)
	return if ok and type(s) == "number" and s > 0 then s else 1
end

-- Text size for a Theme7 type token on this device, never under the readable floor on screen.
function TreeDraw.size(token: string): number
	return Theme7.type(token, form, uiScale())
end

local fontCache: { [string]: Font } = {}
function TreeDraw.font(token: string): Font
	local cached = fontCache[token]
	if cached then
		return cached
	end
	local def = T7.fontFaces[token] or T7.fontFaces.body
	local ok, f = pcall(function()
		return Font.new(def.family, (Enum.FontWeight :: any)[def.weight])
	end)
	local face: Font = if ok and f then f else Font.fromEnum((Enum.Font :: any)[def.fallback] or Enum.Font.GothamBold)
	fontCache[token] = face
	return face
end

-- Ramps for the two paper surfaces, shaped like an accent ramp so a block can wear them.
TreeDraw.cardRamp = { top = C.card, bottom = C.card, edge = C.cardEdge } :: Ramp
TreeDraw.wellRamp = { top = C.paperWell, bottom = C.paperWell, edge = C.paperEdge } :: Ramp
TreeDraw.blankRamp = { top = C.card, bottom = C.paper, edge = C.cardEdge } :: Ramp -- a node that can be bought

export type TextProps = {
	text: string?, token: string?, size: number?, font: string?, colour: number?,
	onColour: boolean?, -- white with the ink stroke (text on an accent or a plate); otherwise ink with no stroke
	align: Enum.TextXAlignment?, alignY: Enum.TextYAlignment?, wrapped: boolean?,
	fit: number?, -- one line, shrinking to the box but never under this size
	scaled: number?, -- wrapped, shrinking to the box but never under this size
	Size: UDim2?, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, Name: string?,
}
function TreeDraw.text(parent: Instance?, p: TextProps): TextLabel
	local token = p.token or "body"
	local size = p.size or TreeDraw.size(token)
	local text = p.text or ""
	if p.token and Theme7.typeCase(token) == "upper" then
		text = string.upper(text)
	end
	local onColour = p.onColour == true
	local label: TextLabel = Ui.make("TextLabel", {
		Name = p.Name or "Text", BackgroundTransparency = 1, FontFace = TreeDraw.font(p.font or Theme7.typeFont(token)),
		TextSize = size, TextColor3 = rgb(p.colour or (if onColour then C.white else C.ink)),
		TextXAlignment = p.align or Enum.TextXAlignment.Center, TextYAlignment = p.alignY or Enum.TextYAlignment.Center,
		TextWrapped = p.wrapped or false, Text = text, RichText = false, Active = false,
		Size = p.Size or UDim2.fromScale(1, 1), Position = p.Position or UDim2.new(), AnchorPoint = p.AnchorPoint or Vector2.zero,
		ZIndex = p.ZIndex or 3,
	}, parent)
	if onColour then
		Ui.make("UIStroke", { Name = "Ink", Thickness = Theme7.strokeFor(size), Color = rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, label)
	end
	if p.fit then
		Ui.fitLine(label, math.min(p.fit, size), size, "display")
	elseif p.scaled then
		label.TextWrapped = true
		label.TextScaled = true
		Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = math.min(p.scaled, size) }, label)
	end
	return label
end

-- Switch a label between white-with-stroke (on colour) and plain ink (on paper) without rebuilding it.
function TreeDraw.setOnColour(label: TextLabel, onColour: boolean, inkHex: number?)
	label.TextColor3 = rgb(if onColour then C.white else (inkHex or C.ink))
	local stroke = label:FindFirstChild("Ink")
	if onColour and not stroke then
		Ui.make("UIStroke", { Name = "Ink", Thickness = Theme7.strokeFor(label.TextSize), Color = rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, label)
	elseif stroke and stroke:IsA("UIStroke") then
		stroke.Enabled = onColour
	end
end

export type BlockProps = {
	Name: string?, Size: UDim2, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?,
	ramp: Ramp, radius: number?, outline: number?, edge: number?, bevel: boolean?,
	button: boolean?, -- the holder is a TextButton with press motion (the face sinks onto its edge)
	sound: string?,
}
-- The Paintbox block: holder > Edge (the voxel side, carrying the ink outline) + Face (the gradient top).
-- Content goes in the face. Returns holder, face.
function TreeDraw.block(parent: Instance?, p: BlockProps): (any, Frame)
	local radius = p.radius or T7.radius.card
	local edge = p.edge or T7.edge.card
	local holder: any = Ui.make(if p.button then "TextButton" else "Frame", {
		Name = p.Name or "Block", BackgroundTransparency = 1, BorderSizePixel = 0, Size = p.Size,
		Position = p.Position or UDim2.new(), AnchorPoint = p.AnchorPoint or Vector2.zero, ZIndex = p.ZIndex or 1,
	}, parent)
	if p.button then
		holder.Text = ""
		holder.AutoButtonColor = false
	end
	local base: Frame = Ui.make("Frame", { Name = "Edge", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(p.ramp.edge), ZIndex = 1, Active = false }, holder)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, radius) }, base)
	local outline = p.outline or T7.outline.normal
	if outline > 0 then
		Ui.make("UIStroke", { Name = "Outline", Thickness = outline, Color = rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, base)
	end
	local face: Frame = Ui.make("Frame", {
		Name = "Face", BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -edge), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2, Active = false,
	}, holder)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, radius) }, face)
	Ui.make("UIGradient", { Name = "FaceGradient", Rotation = 90, Color = ColorSequence.new(rgb(p.ramp.top), rgb(p.ramp.bottom)) }, face)
	if p.bevel ~= false then
		local inset = T7.bevel.inset
		local hi: Frame = Ui.make("Frame", {
			Name = "Bevel", BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(inset, inset),
			Size = UDim2.new(1, -2 * inset, T7.bevel.height, 0), ZIndex = 1, Active = false,
		}, face)
		Ui.make("UICorner", { CornerRadius = UDim.new(0, math.max(2, radius - inset)) }, hi)
		Ui.make("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, T7.bevel.transparency), NumberSequenceKeypoint.new(1, 1) }),
		}, hi)
	end
	if p.button then
		Motion.press(holder, { face = face, sound = p.sound or "" })
	end
	return holder, face
end

-- Recolour a block in place (a node changing state, a tab being picked).
function TreeDraw.setRamp(holder: Instance, ramp: Ramp)
	local base = holder:FindFirstChild("Edge")
	if base and base:IsA("Frame") then
		base.BackgroundColor3 = rgb(ramp.edge)
	end
	local face = holder:FindFirstChild("Face")
	local grad = if face then face:FindFirstChild("FaceGradient") else nil
	if grad and grad:IsA("UIGradient") then
		grad.Color = ColorSequence.new(rgb(ramp.top), rgb(ramp.bottom))
	end
end

-- A sunk paper well: flat fill, ink outline, no block edge.
function TreeDraw.well(parent: Instance?, props: { [string]: any }): Frame
	local f: Frame = Ui.make("Frame", {
		Name = props.Name or "Well", BorderSizePixel = 0, BackgroundColor3 = rgb(props.fill or C.paperWell), Size = props.Size,
		Position = props.Position or UDim2.new(), AnchorPoint = props.AnchorPoint or Vector2.zero, ZIndex = props.ZIndex or 1,
	}, parent)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, props.radius or T7.component.well.radius) }, f)
	local outline: number = if props.outline == nil then T7.component.well.outline else props.outline
	if outline > 0 then
		Ui.make("UIStroke", { Name = "Outline", Thickness = outline, Color = rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, f)
	end
	return f
end

-- Image id of a pass 7 icon: TreeDraw.id("node", "SplatCrit"), TreeDraw.id("branch", "Blaster"), TreeDraw.id("skillpoint").
-- "" when it is not uploaded.
function TreeDraw.id(sectionOrKey: string, name: string?): string
	local ok, id = pcall(Icons7.get, sectionOrKey, name)
	return if ok and type(id) == "string" and Assets.isReal(id) then id else ""
end

-- A pass 7 voxel icon by image id. With no id it draws `fallback` (an old atlas glyph) tinted `tint`.
-- Returns the icon and whether it is the real art (art is never tinted, only dimmed: TreeDraw.dimIcon).
function TreeDraw.icon(parent: Instance?, id: string, fallback: string, size: number, tint: number?): (any, boolean)
	if id ~= "" then
		local img = Ui.make("ImageLabel", {
			Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Image = id, ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(size, size), Active = false,
		}, parent)
		return img, true
	end
	return Ui.icon(fallback, size, tint or C.white, parent), false
end

-- Locked things show their icon muted: art goes grey and a little see-through, a glyph takes `tint`.
function TreeDraw.dimIcon(icon: any, isArt: boolean, muted: boolean, tint: number)
	if isArt then
		if icon:IsA("ImageLabel") then
			icon.ImageColor3 = if muted then rgb(T7.accent.grey.base) else Color3.new(1, 1, 1)
			icon.ImageTransparency = if muted then 0.25 else 0
		end
	else
		Ui.tintIcon(icon, tint)
	end
end

function TreeDraw.centre(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

return TreeDraw
