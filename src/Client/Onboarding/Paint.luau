--!strict
-- Paintbox drawing helpers for brief 5's surfaces: onboarding cards and bubbles, the HUD pointer, and the world
-- billboards (stand boards, gate signs, chest hints, prompts). Roblox runtime. Every colour, radius, outline and edge
-- comes from Theme7 (docs/ui_brand.md section 4.1): a raised thing is a holder in the ramp's edge colour with one ink
-- outline, and a face inside it with the top-to-bottom gradient and the white bevel, sitting `edge` px higher.
-- Brief 1's kit (checkpoint K) gives UiKit the same anatomy; these helpers keep this brief's screens on the brand
-- before and after it lands, and use Ui.icon for the 3D voxel icons so they pick up the ui7 asset ids automatically.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Icons7: any = nil
do
	local ok, mod = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7", 10) :: ModuleScript)
	end)
	if ok and type(mod) == "table" then
		Icons7 = mod
	end
end

local Paint = {}

local T = Theme7
local C = T.colours

function Paint.rgb(hex: number): Color3
	return Color3.fromRGB((hex // 65536) % 256, (hex // 256) % 256, hex % 256)
end

function Paint.form(): string
	local ok, f = pcall(Ui.form)
	return if ok and type(f) == "string" then f else "phone"
end

function Paint.scale(): number
	local ok, s = pcall(Ui.scale)
	return if ok and type(s) == "number" and s > 0 then s else 1
end

-- Type size for a token on this device (never under the readable floor).
function Paint.size(token: string): number
	return T.type(token, Paint.form(), Paint.scale())
end

local fontCache: { [string]: Font } = {}
function Paint.font(token: string): Font
	local face = T.typeFont(token)
	local f = fontCache[face]
	if f then
		return f
	end
	local spec = T.fontFaces[face] or T.fontFaces.body
	local ok, made = pcall(function()
		return Font.new(spec.family, (Enum.FontWeight :: any)[spec.weight] or Enum.FontWeight.Bold)
	end)
	f = if ok then made else Font.fromEnum(Enum.Font.FredokaOne)
	fontCache[face] = f :: Font
	return f :: Font
end

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end
Paint.make = make

function Paint.corner(parent: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, if radius >= 999 then 999 else radius) }, parent)
end

function Paint.stroke(parent: Instance, thickness: number, hex: number?, transparency: number?): UIStroke
	return make("UIStroke", {
		Thickness = thickness, Color = Paint.rgb(hex or C.ink), Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

export type BlockOpts = {
	name: string?, ramp: string?, size: UDim2?, position: UDim2?, anchor: Vector2?, radius: number?,
	outline: number?, edge: number?, bevel: boolean?, zindex: number?, flat: boolean?,
}
export type Block = { holder: Frame, face: Frame, ramp: Theme7.Ramp }

-- The block (brand 4.1): holder in ramp.edge with the ink outline, face on top with the gradient and the bevel.
-- `flat` drops the gradient (paper wells, plates that should read as one colour).
function Paint.block(parent: Instance, o: BlockOpts): Block
	local ramp = T.ramp(o.ramp or "paper")
	local radius = o.radius or T.radius.card
	local edge = o.edge or T.edge.card
	local z = o.zindex or 1
	local holder = make("Frame", {
		Name = o.name or "Block", BackgroundColor3 = Paint.rgb(ramp.edge), BorderSizePixel = 0,
		Size = o.size or UDim2.fromOffset(120, 48), Position = o.position or UDim2.new(), AnchorPoint = o.anchor or Vector2.zero,
		Active = false, ZIndex = z,
	}, parent) :: Frame
	Paint.corner(holder, radius)
	Paint.stroke(holder, o.outline or T.outline.normal)
	local face = make("Frame", {
		Name = "Face", BackgroundColor3 = Paint.rgb(ramp.base), BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -edge), Position = UDim2.fromOffset(0, 0), Active = false, ZIndex = z + 1,
	}, holder) :: Frame
	face:SetAttribute("Edge", edge)
	Paint.corner(face, radius)
	if not o.flat then
		make("UIGradient", {
			Color = ColorSequence.new(Paint.rgb(ramp.top), Paint.rgb(ramp.bottom)), Rotation = 90,
		}, face)
	end
	if o.bevel ~= false then
		local b = T.bevel
		local bevel = make("Frame", {
			Name = "Bevel", BackgroundColor3 = Paint.rgb(C.white), BackgroundTransparency = b.transparency, BorderSizePixel = 0,
			Size = UDim2.new(1, -b.inset * 2, b.height, 0), Position = UDim2.fromOffset(b.inset, b.inset), Active = false, ZIndex = z + 1,
		}, face)
		Paint.corner(bevel, math.max(radius - b.inset, 2))
		make("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }), Rotation = 90,
		}, bevel)
	end
	return { holder = holder, face = face, ramp = ramp }
end

-- Re-colours a block in place (the unlock flood, a price that becomes affordable).
function Paint.recolour(b: Block, rampKey: string)
	local ramp = T.ramp(rampKey)
	b.ramp = ramp
	b.holder.BackgroundColor3 = Paint.rgb(ramp.edge)
	b.face.BackgroundColor3 = Paint.rgb(ramp.base)
	local g = b.face:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new(Paint.rgb(ramp.top), Paint.rgb(ramp.bottom))
	end
end

export type TextOpts = {
	text: string, token: string?, colour: number?, onColour: boolean?, align: Enum.TextXAlignment?,
	size: UDim2?, position: UDim2?, anchor: Vector2?, zindex: number?, wrapped: boolean?, name: string?, px: number?,
}

-- Text by type token. Ink text has no stroke; white text on colour (onColour) carries the ink stroke for its size
-- (Theme7.strokeFor). Upper-case tokens (hero, mega, micro) are upper-cased here.
function Paint.text(parent: Instance, o: TextOpts): TextLabel
	local token = o.token or "body"
	local px = o.px or Paint.size(token)
	local text = if T.typeCase(token) == "upper" then string.upper(o.text) else o.text
	local colour = o.colour or (if o.onColour then C.white else C.ink)
	local l = make("TextLabel", {
		Name = o.name or "Text", BackgroundTransparency = 1, Text = text, TextColor3 = Paint.rgb(colour),
		FontFace = Paint.font(token), TextSize = px, TextWrapped = o.wrapped == true, TextScaled = false,
		TextXAlignment = o.align or Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
		Size = o.size or UDim2.new(1, 0, 0, px + 6), Position = o.position or UDim2.new(), AnchorPoint = o.anchor or Vector2.zero,
		Active = false, ZIndex = o.zindex or 3,
	}, parent) :: TextLabel
	if o.onColour then
		local th = T.strokeFor(px)
		if th > 0 then
			make("UIStroke", { Thickness = th, Color = Paint.rgb(C.ink), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round }, l)
		end
	end
	if not o.wrapped then
		-- one line wherever possible: shrink to fit rather than wrap (brand 3)
		make("UITextSizeConstraint", { MaxTextSize = px, MinTextSize = math.min(px, T.READABLE_FLOOR_PX) }, l)
		l.TextScaled = true
	end
	return l
end

-- A 3D voxel icon by ui7 key: the uploaded art from Icons7 (full colour, never tinted, brand 6). Before an id exists
-- for a key, Ui.icon draws its fallback.
function Paint.icon(parent: Instance, key: string, size: number, zindex: number?): GuiObject
	local z = zindex or 4
	local id = if Icons7 and Icons7.ids then Icons7.ids[key] else nil
	if type(id) == "string" and id ~= "" then
		return make("ImageLabel", {
			Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Image = id, ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(size, size), Active = false, ZIndex = z,
		}, parent)
	end
	local ic = Ui.icon(key, size, nil, parent)
	ic.ZIndex = z
	for _, d in ic:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = z
		end
	end
	return ic
end

-- Whether a ui7 icon has its uploaded art (callers with a hand-drawn fallback use this).
function Paint.hasIcon(key: string): boolean
	local id = if Icons7 and Icons7.ids then Icons7.ids[key] else nil
	return type(id) == "string" and id ~= ""
end

-- A chip (brand 4.5): small block with a label, ramp face; ink or white-stroked label by the ramp.
function Paint.chip(parent: Instance, text: string, rampKey: string, opts: { position: UDim2?, anchor: Vector2?, zindex: number?, icon: string?, textColour: number?, height: number? }?): Block
	local o = opts or {}
	local h = o.height or T.pick(T.component.chip.height, Paint.form())
	local px = Paint.size("label")
	local iconW = if o.icon then h - 6 else 0
	local w = math.max(h, math.ceil(#text * px * 0.6) + T.component.chip.padX * 2 + iconW)
	local b = Paint.block(parent, {
		name = "Chip", ramp = rampKey, size = UDim2.fromOffset(w, h), position = o.position, anchor = o.anchor,
		radius = T.radius.chip, outline = T.outline.thin, edge = T.edge.chip, zindex = o.zindex, bevel = false,
	})
	local ramp = T.ramp(rampKey)
	local onColour = ramp.label == "white" and o.textColour == nil
	if o.icon then
		local ic = Paint.icon(b.face, o.icon, iconW, (o.zindex or 1) + 2)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 6, 0.5, 0)
	end
	Paint.text(b.face, {
		text = text, token = "label", onColour = onColour,
		colour = o.textColour or (if onColour then nil else C.ink),
		size = UDim2.new(1, -(T.component.chip.padX + iconW + 4), 1, 0), position = UDim2.fromOffset(iconW + 6, 0),
		zindex = (o.zindex or 1) + 2,
	})
	return b
end

-- The voxel arrow (HUD pointer, world guide, edge arrow): a gold arrow with an ink outline sitting on its darker gold
-- edge, so it reads as a little toy block. Points down in its own frame; rotate the returned holder to aim it.
function Paint.arrow(parent: Instance, size: number, zindex: number?): Frame
	local z = zindex or 4
	local gold = T.ramp("gold")
	local holder = make("Frame", { Name = "Arrow", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Active = false, ZIndex = z }, parent) :: Frame
	local function piece(name: string, x: number, y: number, w: number, h: number, rot: number, hex: number, dy: number, zz: number)
		local f = make("Frame", {
			Name = name, BackgroundColor3 = Paint.rgb(hex), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(x, 0, y, dy), Size = UDim2.fromScale(w, h), Rotation = rot, Active = false, ZIndex = zz,
		}, holder)
		Paint.corner(f, math.max(2, math.floor(size * 0.06)))
		return f
	end
	local edgeDy = math.max(2, math.floor(size * 0.07))
	-- the edge copy (darker, a few px lower), then the face with the ink outline
	piece("ShaftEdge", 0.5, 0.36, 0.3, 0.46, 0, gold.edge, edgeDy, z)
	piece("HeadEdge", 0.5, 0.62, 0.48, 0.48, 45, gold.edge, edgeDy, z)
	local shaft = piece("Shaft", 0.5, 0.36, 0.3, 0.46, 0, gold.base, 0, z + 1)
	local head = piece("Head", 0.5, 0.62, 0.48, 0.48, 45, gold.base, 0, z + 1)
	Paint.stroke(shaft, T.outline.normal)
	Paint.stroke(head, T.outline.normal)
	make("UIGradient", { Color = ColorSequence.new(Paint.rgb(gold.top), Paint.rgb(gold.bottom)), Rotation = 90 }, shaft)
	make("UIGradient", { Color = ColorSequence.new(Paint.rgb(gold.top), Paint.rgb(gold.bottom)), Rotation = 45 }, head)
	return holder
end

return Paint
