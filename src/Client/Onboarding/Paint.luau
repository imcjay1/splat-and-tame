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

Paint.ARROW_ICON = "guide_arrow" -- the one arrow image (Icons7)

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

-- The guide arrow: ONE arrow language (owner, ui9/arrow2) for the world marker (UI/WorldArrow), the HUD pointer and
-- the screen-edge arrow. It is the ui7 icon "guide_arrow" (assets/ui7/icons: glossy gold, wide triangle head, thick
-- shaft, ink outline), pointing down in its own frame; rotate the returned holder to aim it. Until that image loads
-- (no uploaded id) it falls back to drawnArrow below.
function Paint.arrow(parent: Instance, size: number, zindex: number?): Frame
	local z = zindex or 4
	local holder = make("Frame", { Name = "Arrow", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Active = false, ZIndex = z }, parent) :: Frame
	local ic = Ui.icon(Paint.ARROW_ICON, size, nil, holder)
	if ic:IsA("ImageLabel") then
		ic.Name = "Image"
		ic.Size = UDim2.fromScale(1, 1)
		ic.ZIndex = z
		return holder
	end
	ic:Destroy()
	holder:Destroy()
	return Paint.drawnArrow(parent, size, z)
end

-- The fallback drawn arrow (pass 9): a true triangle head (the lower half of a square turned 45 degrees, cut by a
-- CanvasGroup, which clips rotated content) with its ink line along the top edge, under the shaft.
function Paint.drawnArrow(parent: Instance, size: number, zindex: number?): Frame
	local z = zindex or 4
	local gold = T.ramp("gold")
	local holder = make("Frame", { Name = "Arrow", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Active = false, ZIndex = z }, parent) :: Frame
	local stroke = T.outline.normal
	local edgeDy = math.max(2, math.floor(size * 0.07))
	local headTop = 0.46 -- the triangle's flat top, as a share of the size
	local half = 0.42 -- half the triangle's width (and its height: a right-angled point)
	local function head(name: string, hex: number, dy: number, zz: number, outlined: boolean)
		-- a clip that shows only what lies below the head's top line
		local clip = make("CanvasGroup", {
			Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, headTop, dy),
			Size = UDim2.new(half * 2, stroke * 2, half, stroke + 2), Active = false, ZIndex = zz,
		}, holder)
		-- the square's centre sits on the clip's top edge, so its lower half is the triangle
		local side = half * math.sqrt(2) / (half * 2) -- the square's side as a share of the clip width
		local sq = make("Frame", {
			Name = "Square", BackgroundColor3 = Paint.rgb(hex), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromScale(side, side * 2), Rotation = 45, Active = false, ZIndex = zz,
		}, clip)
		make("UIAspectRatioConstraint", { AspectRatio = 1 }, sq)
		Paint.corner(sq, math.max(2, math.floor(size * 0.05)))
		if outlined then
			Paint.stroke(sq, stroke)
			make("UIGradient", { Color = ColorSequence.new(Paint.rgb(gold.top), Paint.rgb(gold.bottom)), Rotation = 90 }, sq)
			-- the ink line along the flat top
			make("Frame", { Name = "TopLine", BackgroundColor3 = Paint.rgb(T.colours.ink), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, stroke),
				Position = UDim2.fromOffset(0, 0), Active = false, ZIndex = zz + 1 }, clip)
		end
		return clip
	end
	local function shaft(name: string, hex: number, dy: number, zz: number): Frame
		local f = make("Frame", {
			Name = name, BackgroundColor3 = Paint.rgb(hex), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0.06, dy), Size = UDim2.fromScale(0.3, headTop - 0.06 + 0.04), Active = false, ZIndex = zz,
		}, holder)
		Paint.corner(f, math.max(2, math.floor(size * 0.06)))
		return f
	end
	-- the edge copies (darker, a few px lower), then the faces with the ink outline; the shaft sits over the head's top
	shaft("ShaftEdge", gold.edge, edgeDy, z)
	head("HeadEdge", gold.edge, edgeDy, z, false)
	head("Head", gold.base, 0, z + 1, true)
	local sh = shaft("Shaft", gold.base, 0, z + 3)
	Paint.stroke(sh, stroke)
	make("UIGradient", { Color = ColorSequence.new(Paint.rgb(gold.top), Paint.rgb(gold.bottom)), Rotation = 90 }, sh)
	return holder
end

return Paint
