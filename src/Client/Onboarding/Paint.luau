--!strict
-- Paintbox drawing helpers for brief 5's surfaces: onboarding cards and bubbles, the HUD pointer, and the world
-- billboards (stand boards, gate signs, chest hints, prompts). Roblox runtime. Since brief 1's kit (checkpoint K)
-- these are thin wrappers over UiKit: block = Ui.surface with a Theme7 fill, text = Ui.text with a Theme7 type token,
-- icon = Ui.icon with a ui7 key, chip = Ui.chip, recolour = Ui.setVariant. Only the voxel arrow (Paint.arrow) has no
-- kit equivalent. The wrappers keep the call sites of this brief unchanged.

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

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

-- The block (brand 4.1) through the kit: Ui.surface with the ramp as its fill, one ink outline round face and edge.
-- `flat` drops the gloss bevel (wells, plates, bubbles). Returns the kit's holder and face.
function Paint.block(parent: Instance, o: BlockOpts): Block
	local key = o.ramp or "paper"
	local holder, face = Ui.surface({
		Name = o.name or "Block", fill = key, Size = o.size or UDim2.fromOffset(120, 48), Position = o.position, AnchorPoint = o.anchor,
		radius = o.radius or T.radius.card, stroke = o.outline or T.outline.normal, edge = o.edge or T.edge.card,
		elevation = 2, gloss = o.bevel ~= false and not o.flat, ZIndex = o.zindex or 1,
	}, parent)
	return { holder = holder, face = face, ramp = T.accent[key] or T.ramp("paper") }
end

-- Re-colours a block in place (the done flash, a price that becomes affordable): Ui.setVariant.
function Paint.recolour(b: Block, rampKey: string)
	b.ramp = T.accent[rampKey] or b.ramp
	Ui.setVariant(b.face, rampKey)
end

export type TextOpts = {
	text: string, token: string?, colour: number?, onColour: boolean?, align: Enum.TextXAlignment?,
	size: UDim2?, position: UDim2?, anchor: Vector2?, zindex: number?, wrapped: boolean?, name: string?, px: number?, scaled: boolean?,
}

-- Text by type token through Ui.text: ink on paper (no outline) or white on colour with the ink outline for its size
-- (the kit decides the outline from the colour). Upper-case tokens (hero, mega, micro) are upper-cased here. One line
-- shrinks to fit (brand 3) unless `wrapped`; `scaled` fills the box (world billboards).
function Paint.text(parent: Instance, o: TextOpts): TextLabel
	local token = o.token or "body"
	local text = if T.typeCase(token) == "upper" then string.upper(o.text) else o.text
	local colour = o.colour or (if o.onColour then C.white else C.ink)
	return Ui.text({
		Name = o.name or "Text", text = text, type = token, size = o.px, colour = colour,
		align = o.align or Enum.TextXAlignment.Center, wrapped = o.wrapped == true,
		fit = not o.wrapped and not o.scaled, scaled = o.scaled == true,
		Size = o.size or UDim2.new(1, 0, 0, (o.px or Paint.size(token)) + 6), Position = o.position, AnchorPoint = o.anchor,
		ZIndex = o.zindex or 3,
	}, parent)
end

-- A 3D voxel icon by ui7 key (Ui.icon resolves the uploaded art; full colour, never tinted).
function Paint.icon(parent: Instance, key: string, size: number, zindex: number?): GuiObject
	local z = zindex or 4
	local ic = Ui.icon(key, size, nil, parent)
	ic.ZIndex = z
	for _, d in ic:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = z
		end
	end
	return ic
end

-- A chip (brand 4.5) through Ui.chip. Returns { holder, face } so callers can position and re-colour it.
function Paint.chip(parent: Instance, text: string, rampKey: string, opts: { position: UDim2?, anchor: Vector2?, zindex: number?, icon: string?, textColour: number?, height: number? }?): Block
	local o = opts or {}
	local h = o.height or T.pick(T.component.chip.height, Paint.form())
	local px = Paint.size("label")
	local iconW = if o.icon then h - 6 else 0
	local w = math.max(h, math.ceil(#text * px * 0.6) + T.component.chip.padX * 2 + iconW)
	local holder, label = Ui.chip({
		Name = "Chip", text = text, variant = rampKey, icon = o.icon, width = w, height = h, Position = o.position,
		AnchorPoint = o.anchor, ZIndex = o.zindex, colour = o.textColour,
	}, parent)
	local face = (label :: Instance).Parent :: Frame
	return { holder = holder, face = face, ramp = T.accent[rampKey] or T.ramp("paper") }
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
