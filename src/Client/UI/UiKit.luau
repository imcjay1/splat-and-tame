--!strict
-- Instance helpers: surfaces with layered shadows, gradients, icons with shape fallbacks, buttons, chips, bars, badges,
-- toggles and tabs. Roblox runtime only. Spec: docs/ui_vfx_spec.md sections 1 and 7.1.
-- Existing helpers (Ui.make, frame, text, button, coin, tween...) keep their old call shapes.
--
-- Every surface is Holder (positioned, owns scale effects) -> Shadow + Face (centre-anchored, fills the holder).
-- Motion.press moves the Face (its RestPosition attribute is the resting place) and Motion.pop, punch and breathe
-- scale the Holder (see Motion.scaleOf), so a pressed button never fights a breathing one.

local TweenService = game:GetService("TweenService")

local Assets = require(script.Parent.Assets)
local TapModel = require(script.Parent.TapModel)
local Curves = require(script.Parent.MotionCurves)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local CreatureIcon = require(script.Parent.CreatureIcon)
local IconShapes = require(script.Parent.IconShapes)
local ShinePlacement = require(script.Parent.ShinePlacement)

local Ui = {}

local C = Theme.colours

-- Set by UI.client on every layout pass: the type scale and the touch minimum depend on the device.
Ui.info = nil :: any
function Ui.setLayout(info: any)
	Ui.info = info
end
function Ui.form(): string
	return if Ui.info then Ui.info.form else "phone"
end
function Ui.scale(): number
	return if Ui.info then Ui.info.scale else 1
end
function Ui.minTouch(): number
	return if Ui.info then Ui.info.minTouch else 56
end

function Ui.rgb(hex: number): Color3
	local r, g, b = Theme.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

------------------------------------------------------------------------ fonts
local function pickFont(): Enum.Font
	for _, name in Theme.fonts do
		local ok, font = pcall(function()
			return (Enum.Font :: any)[name]
		end)
		if ok and font then
			return font
		end
	end
	return Enum.Font.GothamBold
end
Ui.font = pickFont() -- legacy Enum.Font, kept for old callers

local fontCache: { [string]: Font } = {}
function Ui.fontFace(token: string): Font
	local cached = fontCache[token]
	if cached then
		return cached
	end
	local def = (Theme.fontFaces :: any)[token] or Theme.fontFaces.body
	local ok, f = pcall(function()
		return Font.new(def.family, (Enum.FontWeight :: any)[def.weight])
	end)
	local face: Font
	if ok and f then
		face = f
	else
		face = Font.fromEnum((Enum.Font :: any)[def.fallback] or Enum.Font.GothamBold)
	end
	fontCache[token] = face
	return face
end

------------------------------------------------------------------------ basics
function Ui.make(className: string, props: { [string]: any }?, parent: Instance?): any
	local inst: any = Instance.new(className)
	if props then
		for k, v in props do
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function cornerUDim(radius: number): UDim
	return if radius >= 999 then UDim.new(1, 0) else UDim.new(0, radius)
end

function Ui.corner(parent: Instance, radius: number?): any
	return Ui.make("UICorner", { CornerRadius = cornerUDim(radius or Theme.radius.normal) }, parent)
end

function Ui.pill(parent: Instance): any
	return Ui.make("UICorner", { CornerRadius = UDim.new(1, 0) }, parent)
end

-- Outline. On a TextLabel this strokes the glyphs, on a Frame the border.
function Ui.stroke(parent: Instance, thickness: number?, hex: number?, transparency: number?): any
	return Ui.make("UIStroke", {
		Thickness = thickness or Theme.stroke.normal,
		Color = Ui.rgb(hex or C.ink),
		Transparency = transparency or 0,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

local function borderStroke(parent: Instance, thickness: number, hex: number?): any
	local s = Ui.stroke(parent, thickness, hex)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return s
end

function Ui.frame(props: { [string]: any }, parent: Instance?): any
	local p = { BackgroundColor3 = Ui.rgb(C.panel), BorderSizePixel = 0 }
	for k, v in props do
		p[k] = v
	end
	return Ui.make("Frame", p, parent)
end

function Ui.tween(inst: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, repeatCount: number?, reverses: boolean?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, repeatCount or 0, reverses or false), goal)
	tw:Play()
	return tw
end

------------------------------------------------------------------------ gradients
local function colourSeq(stops: { { number } }): ColorSequence
	local pts: { ColorSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(pts, ColorSequenceKeypoint.new(s[1], Ui.rgb(s[2])))
	end
	return ColorSequence.new(pts)
end

local function numberSeq(stops: { { number } }): NumberSequence
	local pts: { NumberSequenceKeypoint } = {}
	for _, s in stops do
		table.insert(pts, NumberSequenceKeypoint.new(s[1], s[2]))
	end
	return NumberSequence.new(pts)
end

function Ui.gradient(parent: Instance, top: number, bottom: number, rotation: number?): any
	return Ui.make("UIGradient", {
		Name = "Gradient",
		Color = ColorSequence.new(Ui.rgb(top), Ui.rgb(bottom)),
		Rotation = rotation or 90,
	}, parent)
end

-- The background Frame of a CanvasGroup face (made on first use, ZIndex 0 so it sits under every child). Paint
-- gradients here, never on the CanvasGroup itself. The group's own corner radius clips it.
function Ui.canvasFill(face: GuiObject, flat: number?): Frame
	local existing = face:FindFirstChild("FillBg")
	if existing and existing:IsA("Frame") then
		return existing
	end
	return Ui.make("Frame", {
		Name = "FillBg", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 0, Active = false,
		-- a gradient multiplies the fill, so it starts white; a flat face passes its colour
		BackgroundColor3 = if flat then Ui.rgb(flat) else Color3.new(1, 1, 1),
	}, face)
end

-- Replace the gradient on a canvas face's background (top to bottom, or `rotation`). Safe to call again.
function Ui.setCanvasGradient(face: GuiObject, top: number, bottom: number, rotation: number?): UIGradient
	local fill = Ui.canvasFill(face)
	for _, c in fill:GetChildren() do
		if c:IsA("UIGradient") then
			Motion.cancelAll(c)
			c:Destroy()
		end
	end
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	local g = Ui.gradient(fill, top, bottom, rotation or 90)
	g.Name = "FaceGradient"
	return g
end

local function rarityIdOf(key: string): string?
	return string.match(key, "^rarity:(%a+)$")
end

-- Theme.grad key or "rarity:<id>" (Mythic spins, Secret sweeps; both stay still in reduced motion).
function Ui.gradientFor(parent: Instance, key: string): any
	local id = rarityIdOf(key)
	local r = if id then (Theme.rarity :: any)[id] else nil
	if r and r.animated == "mythic" then
		local g = Ui.make("UIGradient", { Name = "Gradient", Color = colourSeq(Theme.recipes.mythic.stops), Rotation = 0 }, parent)
		Motion.loop(g, Theme.recipes.mythic.spinSeconds, "linear", { Rotation = 360 }, false)
		return g
	elseif r and r.animated == "aurora" then
		local g = Ui.make("UIGradient", { Name = "Gradient", Color = colourSeq(Theme.recipes.aurora.stops), Rotation = 0, Offset = Vector2.new(-1, 0) }, parent)
		Motion.loop(g, Theme.recipes.aurora.sweepSeconds, "sine", { Offset = Vector2.new(1, 0) }, true)
		return g
	end
	local pair = Theme.gradFor(key)
	if pair then
		return Ui.gradient(parent, pair.top, pair.bottom, 90)
	end
	local flat = Theme.flatFor(key)
	return Ui.gradient(parent, flat, flat, 90)
end

-- "coin" or "rarity:<id>" on a TextLabel (set TextColor3 to white so the gradient shows true).
function Ui.textGradient(label: TextLabel, key: string): any
	if key == "coin" then
		return Ui.make("UIGradient", {
			Name = "TextGradient",
			Color = ColorSequence.new(Ui.rgb(Theme.recipes.text.coinTop), Ui.rgb(Theme.recipes.text.coinBottom)),
			Rotation = 90,
		}, label)
	end
	local g = Ui.gradientFor(label, key)
	g.Name = "TextGradient"
	return g
end

-- Inner highlight on an e1 to e3 face. Sits under the label: callers give text a higher ZIndex.
function Ui.gloss(face: GuiObject, radius: number): Frame
	local g = Ui.make("Frame", {
		Name = "Gloss",
		Position = UDim2.fromOffset(Theme.gloss.inset, Theme.gloss.inset),
		Size = UDim2.new(1, -Theme.gloss.inset * 2, Theme.gloss.heightScale, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 1,
	}, face)
	Ui.corner(g, math.max(0, math.min(radius, 999) - Theme.gloss.inset))
	Ui.make("UIGradient", { Rotation = 90, Transparency = numberSeq(Theme.gloss.transparency) }, g)
	return g
end

local function childClasses(inst: Instance): { string }
	local out: { string } = {}
	for _, c in inst:GetChildren() do
		table.insert(out, c.ClassName)
	end
	return out
end

-- True when `inst` lays out its children (a layout object is among them).
function Ui.hasLayout(inst: Instance?): boolean
	return inst ~= nil and ShinePlacement.hasLayout(childClasses(inst))
end

-- Clipping container holding a white band with the shine gradient. Motion.shine drives ShineGradient.Offset.
-- Rounded clipping only works inside a CanvasGroup; elsewhere the layer is inset by half the radius.
-- A layer parented into a layout container becomes a layout row and inflates it, so a face that lays out its
-- children gets the layer as a sibling overlay (same box, kept in step), and returns nil if the parent lays out too.
function Ui.shineLayer(face: GuiObject): Frame?
	local existing = face:FindFirstChild("ShineLayer") or (if face.Parent then face.Parent:FindFirstChild("ShineLayer_" .. face.Name) else nil)
	if existing and existing:IsA("GuiObject") then
		return existing :: Frame
	end
	local corner = face:FindFirstChildOfClass("UICorner")
	local r = if corner and corner.CornerRadius.Offset > 0 then corner.CornerRadius.Offset elseif corner then 12 else 0
	local inset = if face:IsA("CanvasGroup") then 0 else math.floor(r / 2)
	local parentInst = face.Parent
	local where = ShinePlacement.decide(Ui.hasLayout(face), Ui.hasLayout(parentInst))
	if where == "none" or (where == "sibling" and not (parentInst and parentInst:IsA("GuiObject"))) then
		return nil
	end
	local layer = Ui.make("Frame", {
		Name = "ShineLayer",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Active = false,
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		ZIndex = 3,
	}, if where == "inside" then face else nil)
	if where == "sibling" then
		local host = parentInst :: GuiObject
		layer.Name = "ShineLayer_" .. face.Name
		layer:SetAttribute("ShineFor", face.Name)
		layer.ZIndex = face.ZIndex + 1
		local function sync()
			if not face.Parent then
				return
			end
			local p = face.AbsolutePosition - host.AbsolutePosition
			layer.Position = UDim2.fromOffset(p.X + inset, p.Y + inset)
			layer.Size = UDim2.fromOffset(math.max(0, face.AbsoluteSize.X - inset * 2), math.max(0, face.AbsoluteSize.Y - inset * 2))
		end
		sync()
		face:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
		face:GetPropertyChangedSignal("AbsolutePosition"):Connect(sync)
		face.Destroying:Connect(function()
			layer:Destroy()
		end)
		layer.Parent = host
	end
	local band = Ui.make("Frame", {
		Name = "Shine",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Active = false,
	}, layer)
	Ui.make("UIGradient", {
		Name = "ShineGradient",
		Rotation = Theme.recipes.shine.rotation,
		Transparency = numberSeq(Theme.recipes.shine.transparency),
		Offset = Vector2.new(Theme.recipes.shine.from, 0),
	}, band)
	return layer
end

-- Soft ring behind a call-to-action (Motion.breathe). Uses glow_ring, or a thick tinted outline until the art lands.
function Ui.glowRing(parent: GuiObject, tint: number, scale: number?): GuiObject
	local s = scale or 1.4
	local entry = Assets.get("glow_ring")
	if entry and Assets.isReal(entry.id) then
		return Ui.make("ImageLabel", {
			Name = "GlowRing", BackgroundTransparency = 1, Image = entry.id, ImageColor3 = Ui.rgb(tint), ImageTransparency = 0.65,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(s, s),
			ZIndex = 0, Active = false,
		}, parent)
	end
	local f = Ui.make("Frame", {
		Name = "GlowRing", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(s, s),
		ZIndex = 0, Active = false,
	}, parent)
	Ui.pill(f)
	Ui.make("UIStroke", { Thickness = 6, Color = Ui.rgb(tint), Transparency = 0.65 }, f)
	return f
end

-- Which instance and property carry a glow ring's transparency.
function Ui.ringTransparency(ring: GuiObject): (Instance, string)
	if ring:IsA("ImageLabel") then
		return ring, "ImageTransparency"
	end
	return ring:FindFirstChildOfClass("UIStroke") :: Instance, "Transparency"
end

------------------------------------------------------------------------ icons and coin
function Ui.creatureIcon(parent: Instance, icons: { [string]: string }?, id: string?, found: boolean, props: { [string]: any }?): ImageLabel?
	local icon = CreatureIcon.iconFor(icons, id, found)
	if not icon then
		return nil
	end
	local p: { [string]: any } = {
		Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Image = icon.image,
		ImageColor3 = Ui.rgb(icon.colour), ScaleType = Enum.ScaleType.Fit,
	}
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Ui.make("ImageLabel", p, parent)
end

-- Draws an IconShapes shape into `root` (see IconShapes for the part format). Every part gets an ink copy underneath
-- first so overlapping parts read as one outlined silhouette. Parts in the tint carry the IconTint attribute so
-- Ui.tintIcon can recolour them later.
local function drawShape(root: Frame, parts: { IconShapes.Part }, size: number, tint: number)
	local out = IconShapes.outline(size)
	local function place(p: IconShapes.Part, grow: number, name: string): any
		local w, h = p.w * size + grow, p.h * size + grow
		if p.kind == "O" then
			local th = math.max(2, math.floor(size * 0.1))
			w, h = p.w * size - th + grow * 0.5, p.h * size - th + grow * 0.5
		end
		local f = Ui.make("Frame", {
			Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(p.x, p.y), Size = UDim2.fromOffset(w, h),
			Rotation = p.rot or 0, BorderSizePixel = 0, BackgroundTransparency = if p.kind == "O" then 1 else 0, Active = false,
		}, root)
		if p.kind == "o" or p.kind == "O" then
			Ui.pill(f)
		else
			Ui.corner(f, math.max(1, math.floor(math.min(w, h) * 0.22)))
		end
		return f
	end
	for _, p in parts do
		if p.c ~= "i" then
			local f = place(p, out * 2, "Outline")
			f.ZIndex = 1
			if p.kind == "O" then
				Ui.make("UIStroke", { Thickness = math.max(2, math.floor(size * 0.1)) + out * 2, Color = Ui.rgb(C.ink), LineJoinMode = Enum.LineJoinMode.Round }, f)
			else
				f.BackgroundColor3 = Ui.rgb(C.ink)
			end
		end
	end
	for _, p in parts do
		local f = place(p, 0, "Part")
		f.ZIndex = 2
		local colour: number = if p.c == "t" or p.c == nil then tint elseif p.c == "w" then C.white elseif p.c == "i" then C.ink else p.c :: number
		local tinted = p.c == "t" or p.c == nil
		if p.kind == "O" then
			local st = Ui.make("UIStroke", { Thickness = math.max(2, math.floor(size * 0.1)), Color = Ui.rgb(colour), LineJoinMode = Enum.LineJoinMode.Round }, f)
			if tinted then
				st:SetAttribute("IconTint", true)
			end
		else
			f.BackgroundColor3 = Ui.rgb(colour)
			if tinted then
				f:SetAttribute("IconTint", true)
			end
		end
	end
end

-- Atlas glyph or single image by Assets key. With no uploaded art it draws the glyph's shape fallback (IconShapes:
-- a few ink-outlined Frames), or a filled disc for a key with no shape. Never text. Full-colour art (coin, chests,
-- shop images) ignores the tint: ImageColor3 would multiply it. Glyphs are white with an ink outline, so the tint
-- colours them and leaves the outline dark.
function Ui.icon(key: string, size: number, tint: number?, parent: Instance?): any
	local entry = Assets.get(key)
	if entry and Assets.isReal(entry.id) then
		local e: any = entry
		local img = Ui.make("ImageLabel", {
			Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Image = entry.id,
			ImageColor3 = if e.colour then Color3.new(1, 1, 1) else Ui.rgb(tint or C.white), ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(size, size), Active = false,
		}, parent)
		if e.colour then
			img:SetAttribute("FullColour", true)
		end
		if e.rect and e.size then
			img.ImageRectOffset = Vector2.new(e.rect[1], e.rect[2])
			img.ImageRectSize = Vector2.new(e.size[1], e.size[2])
		end
		return img
	end
	-- full-colour art keeps its own colours in the fallback too; glyphs take the tint
	local base = if entry and (entry :: any).colour then ((Assets.fallbackTint :: any)[key] or C.coin) else (tint or (Assets.fallbackTint :: any)[key] or C.white)
	local shape = IconShapes.get(key)
	local f = Ui.make("Frame", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(size, size), Active = false }, parent)
	f:SetAttribute("IconFallback", true)
	if shape then
		drawShape(f, shape, size, base)
	else
		local d = Ui.make("Frame", {
			Name = "Part", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.78, 0.78),
			BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(base), Active = false,
		}, f)
		d:SetAttribute("IconTint", true)
		Ui.pill(d)
		Ui.stroke(d, 2, C.ink)
	end
	return f
end

function Ui.tintIcon(icon: any, hex: number)
	if icon:IsA("ImageLabel") then
		if not icon:GetAttribute("FullColour") then
			icon.ImageColor3 = Ui.rgb(hex)
		end
		return
	end
	for _, d in icon:GetDescendants() do
		if d:GetAttribute("IconTint") then
			if d:IsA("UIStroke") then
				d.Color = Ui.rgb(hex)
			elseif d:IsA("GuiObject") then
				d.BackgroundColor3 = Ui.rgb(hex)
			end
		end
	end
end

-- A 9-slice (or plain) image by Assets key, or nil while the art is not uploaded so the caller keeps its shape
-- fallback. props are applied last (Size, Position, ImageColor3, ImageTransparency, ZIndex...).
function Ui.slice(key: string, props: { [string]: any }?, parent: Instance?): any
	local entry = Assets.get(key)
	if not (entry and Assets.isReal(entry.id)) then
		return nil
	end
	local e: any = entry
	local p: { [string]: any } = { Name = key, BackgroundTransparency = 1, BorderSizePixel = 0, Image = entry.id, Active = false }
	if e.slice then
		p.ScaleType = Enum.ScaleType.Slice
		p.SliceCenter = Rect.new(e.slice[1], e.slice[2], e.slice[3], e.slice[4])
	end
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Ui.make("ImageLabel", p, parent)
end

-- The coin image, or the old two-disc shape until coin.png is uploaded.
function Ui.coin(size: number, parent: Instance?): any
	local entry = Assets.get("coin")
	if entry and Assets.isReal(entry.id) then
		return Ui.make("ImageLabel", {
			Name = "Coin", BackgroundTransparency = 1, Image = entry.id, ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(size, size), Active = false,
		}, parent)
	end
	local c = Ui.frame({ Name = "Coin", Size = UDim2.fromOffset(size, size), BackgroundColor3 = Ui.rgb(C.coin) }, parent)
	Ui.pill(c)
	Ui.stroke(c, math.max(2, size / 10), C.ink)
	local inner = Ui.frame({ Size = UDim2.fromScale(0.56, 0.56), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Ui.rgb(0xFFE79A) }, c)
	Ui.pill(inner)
	return c
end

-- Vignette or screen-edge glow: the vignette image tinted, or four fading edge strips until the art lands.
function Ui.vignette(parent: Instance, name: string): Frame
	local holder = Ui.make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false, Visible = true }, parent)
	local entry = Assets.get("vignette")
	if entry and Assets.isReal(entry.id) then
		Ui.make("ImageLabel", {
			Name = "Image", BackgroundTransparency = 1, Image = entry.id, Size = UDim2.fromScale(1, 1),
			ImageColor3 = Ui.rgb(0x000000), ImageTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Active = false,
		}, holder)
		return holder
	end
	local edges = {
		{ UDim2.new(0, 0, 0, 0), UDim2.fromScale(1, 0.28), 90 },
		{ UDim2.fromScale(0, 0.72), UDim2.fromScale(1, 0.28), 270 },
		{ UDim2.new(0, 0, 0, 0), UDim2.fromScale(0.2, 1), 0 },
		{ UDim2.fromScale(0.8, 0), UDim2.fromScale(0.2, 1), 180 },
	}
	for i, e in edges do
		local strip = Ui.make("Frame", {
			Name = "Edge" .. i, Position = e[1], Size = e[2], BackgroundColor3 = Ui.rgb(0x000000),
			BackgroundTransparency = 1, BorderSizePixel = 0, Active = false,
		}, holder)
		Ui.make("UIGradient", { Rotation = e[3], Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, strip)
	end
	return holder
end

-- Tint and fade a vignette made by Ui.vignette (transparency 1 = invisible).
function Ui.tintVignette(v: Frame, hex: number, transparency: number)
	local img = v:FindFirstChild("Image")
	if img and img:IsA("ImageLabel") then
		img.ImageColor3 = Ui.rgb(hex)
		img.ImageTransparency = transparency
		return
	end
	for _, c in v:GetChildren() do
		if c:IsA("Frame") then
			c.BackgroundColor3 = Ui.rgb(hex)
			c.BackgroundTransparency = transparency
		end
	end
end

------------------------------------------------------------------------ text
-- One line, always. TextScaled forces wrapping in Roblox (it reads back TextWrapped = true), so single-line labels
-- pick their size from the width instead (Theme.fitSize) and refit when the text or the box changes. The range lives
-- in the FitMin / FitMax attributes so layout code can change the cap with Ui.setFitMax.
function Ui.fitLine(label: any, minSize: number, maxSize: number, fontToken: string?)
	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd -- belt and braces: a line that cannot fit is cut, never wrapped
	label:SetAttribute("FitMin", minSize)
	label:SetAttribute("FitMax", maxSize)
	local function refit()
		local w = label.AbsoluteSize.X
		if w < 1 then
			return
		end
		local lo: number = label:GetAttribute("FitMin") or minSize
		local hi: number = label:GetAttribute("FitMax") or maxSize
		-- measure the real glyphs: TextBounds and AbsoluteSize are both in screen px, so any UIScale cancels out
		-- (the per-font estimate alone under-sized labels by about a third in Studio)
		label.TextSize = hi
		local tb = label.TextBounds.X
		local size: number
		if tb > 0 then
			size = if tb <= w - 2 then hi else math.clamp(math.floor(hi * (w - 2) / tb), math.min(lo, hi), hi)
		else
			size = Theme.fitSize(label.Text, w, lo, hi, fontToken)
		end
		if label.TextSize ~= size then
			label.TextSize = size
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(refit)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	label:GetAttributeChangedSignal("FitMax"):Connect(refit)
	task.delay(1, refit) -- again once the font has streamed in (TextBounds change with the real glyphs)
	label.TextSize = maxSize
	refit()
end

function Ui.setFitMax(label: any, maxSize: number)
	if label:GetAttribute("FitMax") then
		label:SetAttribute("FitMax", maxSize)
	else
		label.TextSize = maxSize
	end
end

-- Bold outlined text. props.size is in design px; props.type is a Theme.type token (size and font follow the device);
-- props.font is a Theme.fontFaces token. props.fit keeps one line and shrinks to the box (min 10, props.minSize);
-- TextScaled is off unless props.scaled, and then gets a size constraint (but it wraps: use fit for single lines).
function Ui.text(props: { [string]: any }, parent: Instance?): any
	local token: string? = props.type
	local size: number = props.size or (if token then Theme.type(token, Ui.form(), Ui.scale()) else 22)
	size = math.max(size, Theme.readableFloor(Ui.scale()))
	local colour: number = props.colour or C.text
	local fontToken: string = props.font or (if token then Theme.typeFont(token) else "display")
	local label: any = Ui.make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Ui.fontFace(fontToken),
		TextSize = size,
		TextColor3 = Ui.rgb(colour),
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextYAlignment = props.alignY or Enum.TextYAlignment.Center,
		TextWrapped = props.wrapped or false,
		TextScaled = props.scaled or false,
		Text = props.text or "",
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		ZIndex = props.ZIndex or 1,
		Name = props.Name or "Text",
		RichText = false,
		Active = false,
	}, parent)
	if props.fit then
		Ui.fitLine(label, props.minSize or 10, size, fontToken)
	elseif props.scaled then
		Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = math.min(size, Theme.readableFloor(Ui.scale())) }, label)
	end
	-- an ink outline on dark glyphs blots them into a smear, so dark text never gets one
	local thickness: number = props.strokeThickness or Theme.textStroke(size, colour)
	if props.outline ~= false and thickness > 0 and colour ~= C.inkText then
		Ui.stroke(label, thickness, C.ink)
	end
	return label
end

------------------------------------------------------------------------ surfaces
type Fill = { flat: number, top: number?, bottom: number?, shadow: number, key: string? }

-- Flat accent hexes that belong to a gradient token, so legacy flat-colour callers get the new look.
local FLAT_KEYS = { "button", "good", "gold", "bad", "buttonAlt", "pink", "neutral", "disabled", "warn", "flock" }
local flatToKey: { [number]: string } = {}
for _, k in FLAT_KEYS do
	local v = (C :: any)[k]
	if flatToKey[v] == nil then
		flatToKey[v] = k
	end
end

local function resolveFill(fill: any): Fill
	if fill == nil then
		fill = "surface"
	end
	if type(fill) == "number" and flatToKey[fill] then
		fill = flatToKey[fill]
	end
	if type(fill) == "string" then
		local g = Theme.gradFor(fill)
		if g then
			return { flat = Theme.flatFor(fill), top = g.top, bottom = g.bottom, shadow = g.shadow, key = fill }
		end
		fill = (C :: any)[fill] or C.panel
	end
	local flat: number = fill
	return { flat = flat, top = nil, bottom = nil, shadow = Theme.darken(flat, 0.45), key = nil }
end
Ui.resolveFill = resolveFill

-- Holder -> Shadow + Face. `faceClass` is Frame, CanvasGroup or TextButton. Returns holder, face.
local function buildSurface(props: { [string]: any }, faceClass: string, parent: Instance?): (any, any)
	local elev: number = props.elevation or 0
	local e = Theme.elevation[elev] or Theme.elevation[0]
	local radius: number = props.radius or Theme.radius.normal
	local fill = resolveFill(props.fill)
	local holder = Ui.make("Frame", {
		Name = props.Name or "Surface",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.fromOffset(100, 40),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		ZIndex = props.ZIndex or 1,
		LayoutOrder = props.LayoutOrder or 0,
		Visible = props.Visible ~= false,
	}, parent)
	holder:SetAttribute("UiHolder", true)

	local softReal = false
	if e.soft then
		local entry = Assets.get("shadow_soft_9s")
		if entry and Assets.isReal(entry.id) then
			softReal = true
			local s = Theme.SOFT_SHADOW
			local sl: any = entry.slice or { 48, 48, 80, 80 }
			Ui.make("ImageLabel", {
				Name = "SoftShadow", BackgroundTransparency = 1, Image = entry.id, ImageColor3 = Color3.new(0, 0, 0),
				ImageTransparency = s.transparency, ScaleType = Enum.ScaleType.Slice,
				SliceCenter = Rect.new(sl[1], sl[2], sl[3], sl[4]),
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, s.offsetY),
				Size = UDim2.new(1, s.grow * 2, 1, s.grow * 2), ZIndex = 0, Active = false,
			}, holder)
		end
	end
	-- With the soft shadow image in place the solid offset block is not drawn: its hard lower edge showed through the
	-- soft fade (QA 11 Dec retest 2, e3 window). The frame still exists, fully transparent, because Banners, Kit.holder
	-- and setVariant look it up by name. Without the image it stays as the visible fallback.
	if e.shadowY > 0 then
		local sh = Ui.make("Frame", {
			Name = "Shadow", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(fill.shadow), BackgroundTransparency = if softReal then 1 else 0,
			Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, e.shadowY), ZIndex = 1, Active = false,
		}, holder)
		Ui.corner(sh, radius)
	end

	local face: any = Ui.make(faceClass, {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		BackgroundColor3 = if fill.top then Color3.new(1, 1, 1) else Ui.rgb(fill.flat),
		ZIndex = 2,
	}, holder)
	Ui.corner(face, radius)
	-- A UIGradient parented to a CanvasGroup tints the whole composited group, text and icons included (QA 11 Dec
	-- issue 1). So a canvas face keeps its fill on a background Frame underneath the content; the group itself
	-- stays untinted and only its GroupTransparency is ever touched.
	local gradHost: Instance = face
	if faceClass == "CanvasGroup" then
		face.GroupTransparency = 0
		face.BackgroundTransparency = 1
		gradHost = Ui.canvasFill(face, if fill.top then nil else fill.flat)
	end
	if fill.key then
		Ui.gradientFor(gradHost, fill.key).Name = "FaceGradient"
	end
	local strokeThickness: number = props.stroke or (if elev >= 3 then Theme.stroke.heavy elseif elev == 2 then Theme.stroke.thick elseif elev == 1 then Theme.stroke.normal else 0)
	if strokeThickness > 0 then
		borderStroke(face, strokeThickness)
	end
	local wantGloss = if props.gloss == nil then elev >= 1 else props.gloss
	if wantGloss and fill.key ~= "sunk" then
		Ui.gloss(face, radius)
	end
	face:SetAttribute("UiFace", true)
	face:SetAttribute("RestPosition", UDim2.fromScale(0.5, 0.5))
	face:SetAttribute("PressDepth", e.press)
	return holder, face
end

-- Returns holder, face (a Frame, or a CanvasGroup when props.canvas). Content goes inside the face.
function Ui.surface(props: { [string]: any }, parent: Instance?): (any, any)
	return buildSurface(props, if props.canvas then "CanvasGroup" else "Frame", parent)
end

-- Re-colour a surface or button built by UiKit. With `fade` seconds the new colours cross-fade in over an overlay.
function Ui.setVariant(face: GuiObject, key: string, fade: number?)
	local fill = resolveFill(key)
	local holder = face.Parent
	local grad = face:FindFirstChild("FaceGradient")
	local shadow = if holder then holder:FindFirstChild("Shadow") else nil
	local function commit()
		if grad and grad:IsA("UIGradient") and fill.top and fill.bottom then
			grad.Color = ColorSequence.new(Ui.rgb(fill.top), Ui.rgb(fill.bottom))
		end
		if shadow and shadow:IsA("Frame") then
			shadow.BackgroundColor3 = Ui.rgb(fill.shadow)
		end
		local label = face:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			local col = Theme.textOn(fill.flat)
			label.TextColor3 = Ui.rgb(col)
			local st = label:FindFirstChildOfClass("UIStroke")
			if st then
				st.Enabled = col ~= C.inkText
			end
		end
		face:SetAttribute("Variant", key)
	end
	if fade and fade > 0 and fill.top and fill.bottom then
		local old = face:FindFirstChild("VariantFade")
		if old then
			old:Destroy()
		end
		local overlay = Ui.make("Frame", {
			Name = "VariantFade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0, Active = false,
		}, face)
		local corner = face:FindFirstChildOfClass("UICorner")
		if corner then
			corner:Clone().Parent = overlay
		end
		Ui.gradient(overlay, fill.top, fill.bottom, 90)
		Motion.tween(overlay, fade, "standard", { BackgroundTransparency = 0 }):onDone(function()
			commit()
			overlay:Destroy()
		end)
	else
		commit()
	end
end

------------------------------------------------------------------------ buttons
-- Chunky button. Returns the TextButton (the face); its Parent is the holder. Props: text/label, variant (Theme.grad
-- key) or fill (key or flat hex), icon (Assets key), iconSize, layout "stack" (icon over label), elevation (2), size
-- (label size), width/height/minSize, sound (false for none), onClick, Name, Position, AnchorPoint, ZIndex.
-- Old callers that set Position, Size, AnchorPoint, Visible or Text on the returned button still work: those are
-- forwarded to the holder and the label.
function Ui.button(props: { [string]: any }, parent: Instance?): any
	local minSize: number = props.minSize or 56
	local w = math.max(props.width or minSize, minSize)
	local h = math.max(props.height or minSize, minSize)
	local fillSpec: any = props.variant or props.fill or "button"
	local fill = resolveFill(fillSpec)
	local holder, face = buildSurface({
		Name = props.Name or "Button", Size = UDim2.fromOffset(w, h), Position = props.Position, AnchorPoint = props.AnchorPoint,
		ZIndex = props.ZIndex, LayoutOrder = props.LayoutOrder, Visible = props.Visible,
		radius = props.radius or Theme.radius.normal, elevation = props.elevation or 2, fill = fillSpec,
		stroke = props.stroke or Theme.stroke.thick,
	}, "TextButton", parent)
	face.AutoButtonColor = false
	face.Text = ""
	face.Active = true

	local textColour = Theme.textOn(fill.flat)
	local labelText: string = props.label or props.text or ""
	local textSize: number = props.size or Theme.type("heading", Ui.form(), Ui.scale())
	local iconKey: string? = props.icon
	local iconSize: number = props.iconSize or 34
	local label: any
	if iconKey and props.layout == "stack" then
		local icon = Ui.icon(iconKey, iconSize, if props.iconTint then props.iconTint else nil, face)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.4)
		icon.ZIndex = 5
		label = Ui.text({
			Name = "Label", text = labelText, font = "heavy", size = props.labelSize or Theme.type("label", Ui.form(), Ui.scale()),
			colour = textColour, Size = UDim2.new(1, -8, 0.3, 0), Position = UDim2.fromScale(0.5, 0.8), AnchorPoint = Vector2.new(0.5, 0.5),
			fit = true, ZIndex = 5,
		}, face)
	elseif iconKey then
		local row = Ui.make("Frame", { Name = "Row", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Active = false }, face)
		Ui.make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		local icon = Ui.icon(iconKey, iconSize, if props.iconTint then props.iconTint else nil, row)
		icon.ZIndex = 5
		icon.LayoutOrder = 1
		label = Ui.text({
			Name = "Label", text = labelText, size = textSize, colour = textColour, Size = UDim2.new(0, math.max(20, w - iconSize - 26), 1, -8),
			fit = true, ZIndex = 5,
		}, row)
		label.LayoutOrder = 2
	else
		label = Ui.text({
			Name = "Label", text = labelText, size = textSize, colour = textColour, Size = UDim2.new(1, -16, 1, -8),
			Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), fit = true, ZIndex = 5,
		}, face)
	end

	Motion.press(face, { face = face, sound = if props.sound == false then "" else props.sound })
	if props.onClick then
		face.Activated:Connect(props.onClick)
	end

	-- compatibility: callers that treat the face as the positioned button
	local FILL, CENTRE = UDim2.fromScale(1, 1), Vector2.new(0.5, 0.5)
	face:GetPropertyChangedSignal("Size"):Connect(function()
		local s = face.Size
		-- A squash is Motion's own write to the face and must never reach the holder (QA pass 4 B2). Two guards: the
		-- flag Motion holds while it squashes, and the value itself (Curves.isSquashSize), which no timing can defeat.
		if s ~= FILL and not Motion.isSquashing(face) and not Curves.isSquashSize(s.X.Scale, s.X.Offset, s.Y.Scale, s.Y.Offset) then
			holder.Size = s
			face.Size = FILL
		end
	end)
	face:GetPropertyChangedSignal("Position"):Connect(function()
		local p = face.Position
		if p.X.Scale ~= 0.5 or p.Y.Scale ~= 0.5 then
			holder.Position = p
			face.Position = UDim2.fromScale(0.5, 0.5)
		end
	end)
	face:GetPropertyChangedSignal("AnchorPoint"):Connect(function()
		local a = face.AnchorPoint
		if a ~= CENTRE then
			holder.AnchorPoint = a
			face.AnchorPoint = CENTRE
		end
	end)
	face:GetPropertyChangedSignal("Visible"):Connect(function()
		holder.Visible = face.Visible
	end)
	face:GetPropertyChangedSignal("Text"):Connect(function()
		if face.Text ~= "" then
			label.Text = face.Text
			face.Text = ""
		end
	end)
	return face
end

function Ui.setButtonText(face: GuiObject, text: string)
	local label = face:FindFirstChild("Label", true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- 52 px (never below the touch minimum) red close button with an X built from two rotated Frames.
function Ui.closeButton(parent: Instance, onClick: () -> ()): TextButton
	local size = math.max(52, Ui.minTouch())
	-- Closes on Activated or on its own press-and-release, whichever comes first, once (TapModel, QA pass 4 B4).
	local tap = TapModel.new()
	local function fire()
		local ok, err = pcall(onClick)
		if not ok then
			warn("Ui.closeButton: " .. tostring(err))
		end
	end
	local face = Ui.button({
		Name = "Close", variant = "bad", width = size, height = size, minSize = size, radius = 16, elevation = 2,
		onClick = function()
			if TapModel.activated(tap, os.clock()) then
				fire()
			end
		end,
		sound = false, -- the host plays uiClose itself (a backdrop tap closes too), so no second click
	}, parent)
	for _, rot in { 45, -45 } do
		local bar = Ui.make("Frame", {
			Name = "X", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.6, 0.12), Rotation = rot, BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0, ZIndex = 6, Active = false,
		}, face)
		Ui.corner(bar, Theme.radius.xs)
		Ui.stroke(bar, 2, C.ink)
	end
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	face.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			TapModel.down(tap, os.clock())
		end
	end)
	face.InputEnded:Connect(function(input: InputObject)
		if isPress(input) and TapModel.up(tap, os.clock()) then
			fire()
		end
	end)
	face.MouseLeave:Connect(function()
		TapModel.cancel(tap)
	end)
	return face
end

------------------------------------------------------------------------ chip, progress, badge
-- Pill with an optional icon on the left. Returns holder, label.
function Ui.chip(props: { [string]: any }, parent: Instance?): (any, any)
	local w: number = props.width or 120
	local h: number = props.height or 40
	local variant: any = props.variant or "surface"
	local holder, face = buildSurface({
		Name = props.Name or "Chip", Size = UDim2.fromOffset(w, h), Position = props.Position, AnchorPoint = props.AnchorPoint,
		ZIndex = props.ZIndex, LayoutOrder = props.LayoutOrder, radius = 999, elevation = 1, fill = variant,
		stroke = props.stroke or Theme.stroke.normal,
	}, "Frame", parent)
	local fill = resolveFill(variant)
	local pad: number = props.pad or 10
	local textX = pad
	if props.icon then
		local iconSize = props.iconSize or math.min(28, h - 10)
		local icon = Ui.icon(props.icon, iconSize, props.iconTint, face)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, pad, 0.5, 0)
		icon.ZIndex = 5
		textX = pad + iconSize + 6
	end
	local label = Ui.text({
		Name = "Label", text = props.text or "", font = "heavy", size = props.size or Theme.type("label", Ui.form(), Ui.scale()),
		colour = props.colour or Theme.textOn(fill.flat), Size = UDim2.new(1, -(textX + pad), 1, 0), Position = UDim2.fromOffset(textX, 0),
		align = if props.icon then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center, fit = true, ZIndex = 5,
	}, face)
	return holder, label
end

export type Progress = {
	frame: Frame,
	fill: Frame,
	set: (ratio: number, animate: boolean?) -> (),
	flashSegment: (i: number) -> (),
	setVariant: (key: string) -> (),
	setSegments: (n: number) -> (),
}

-- Pill bar on a `sunk` track. props: ratio, variant (gradient key, default good), height (14), stripes, segments, stroke.
function Ui.progress(parent: Instance, props: { [string]: any }): Progress
	local height: number = props.height or 14
	local track = Ui.make("Frame", { Name = "Progress", Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Ui.rgb(C.sunk), BorderSizePixel = 0 }, parent)
	Ui.pill(track)
	local strokeT: number = props.stroke or (if height >= 16 then Theme.stroke.thick elseif height >= 12 then Theme.stroke.normal else 0)
	if strokeT > 0 then
		borderStroke(track, strokeT)
	end
	local fill = Ui.make("Frame", {
		Name = "Fill", Size = UDim2.fromScale(math.clamp(props.ratio or 0, 0, 1), 1), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2,
	}, track)
	Ui.pill(fill)
	Ui.gradientFor(fill, props.variant or "good")

	local ratio = math.clamp(props.ratio or 0, 0, 1)
	local stripes: ImageLabel? = nil
	local stripeLoop: any = nil
	local wantStripes: boolean = props.stripes == true
	local function updateStripes()
		if not wantStripes then
			return
		end
		local entry = Assets.get("stripes_tile")
		if not (entry and Assets.isReal(entry.id)) then
			return -- no fallback: the bar simply stays plain
		end
		local active = ratio > 0 and ratio < 1
		if active and not stripes then
			local tile = Theme.recipes.barStripes.tile
			stripes = Ui.make("ImageLabel", {
				Name = "Stripes", BackgroundTransparency = 1, Image = entry.id, ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(tile, tile), ImageTransparency = Theme.recipes.barStripes.transparency,
				Size = UDim2.new(1, tile, 1, 0), Position = UDim2.fromOffset(-tile, 0), ZIndex = 3, Active = false,
			}, fill)
			stripeLoop = Motion.loop(stripes :: Instance, Theme.recipes.barStripes.scrollSeconds, "linear", { Position = UDim2.fromOffset(0, 0) }, false)
		elseif not active and stripes then
			if stripeLoop then
				stripeLoop:cancel(false)
				stripeLoop = nil
			end
			stripes:Destroy()
			stripes = nil
		end
	end
	updateStripes()

	local segHolder = Ui.make("Frame", { Name = "Segments", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Active = false }, track)
	local segCount = 0
	local function setSegments(n: number)
		segHolder:ClearAllChildren()
		segCount = math.max(0, math.floor(n))
		for i = 1, segCount - 1 do
			Ui.make("Frame", {
				Name = "Divider", Size = UDim2.new(0, 2, 1, 0), Position = UDim2.new(i / segCount, -1, 0, 0),
				BackgroundColor3 = Ui.rgb(C.ink), BorderSizePixel = 0, Active = false,
			}, segHolder)
		end
	end
	if props.segments then
		setSegments(props.segments)
	end

	local api: any = { frame = track, fill = fill }
	function api.set(r: number, animate: boolean?)
		ratio = math.clamp(r, 0, 1)
		local goal = UDim2.fromScale(ratio, 1)
		if animate then
			Motion.tween(fill, 0.3, "decel", { Size = goal })
		else
			Motion.cancelAll(fill)
			fill.Size = goal
		end
		updateStripes()
	end
	function api.flashSegment(i: number)
		local n = math.max(segCount, 1)
		local f = Ui.make("Frame", {
			Name = "SegFlash", Position = UDim2.fromScale((i - 1) / n, 0), Size = UDim2.fromScale(1 / n, 1),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Active = false,
		}, segHolder)
		Motion.tween(f, 0.08, "snap", { BackgroundTransparency = 0.1 }):onDone(function()
			Motion.tween(f, 0.12, "standard", { BackgroundTransparency = 1 }):onDone(function()
				f:Destroy()
			end)
		end)
	end
	function api.setVariant(key: string)
		local old = fill:FindFirstChild("Gradient")
		if old then
			Motion.cancelAll(old)
			old:Destroy()
		end
		Ui.gradientFor(fill, key)
	end
	api.setSegments = setSegments
	return api :: Progress
end

export type BadgeApi = { frame: Frame, set: (count: number?) -> (), show: (on: boolean) -> () }

-- 22 px red circle at the parent's top-right, outside the corner. set(count): nil is a plain dot, 0 hides it.
function Ui.badge(parent: GuiObject, count: number?): BadgeApi
	local dot = Ui.make("Frame", {
		Name = "Badge", Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -5, 0, 5),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 8,
	}, parent)
	Ui.pill(dot)
	Ui.gradientFor(dot, "bad")
	borderStroke(dot, 2)
	Ui.text({ Name = "Count", text = "", font = "heavy", type = "micro", Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 9 }, dot)
	local current = count
	local api: any = { frame = dot }
	local function widen(n: number?)
		dot.Size = UDim2.fromOffset(if n and n > 9 then 30 else 22, 22)
	end
	function api.set(n: number?)
		current = n
		widen(n)
		if n == 0 then
			Motion.badgeHide(dot)
		else
			Motion.badge(dot, n)
		end
	end
	function api.show(on: boolean)
		if on then
			widen(current)
			Motion.badge(dot, current)
		else
			Motion.badgeHide(dot)
		end
	end
	return api :: BadgeApi
end

------------------------------------------------------------------------ toggle, tabs
export type ToggleApi = { frame: TextButton, set: (on: boolean, animate: boolean?) -> () }

function Ui.toggle(parent: Instance, props: { on: boolean, onChange: (boolean) -> () }): ToggleApi
	local track = Ui.make("TextButton", {
		Name = "Toggle", Size = UDim2.fromOffset(64, 34), BackgroundColor3 = Ui.rgb(C.sunk), BorderSizePixel = 0,
		AutoButtonColor = false, Text = "",
	}, parent)
	Ui.pill(track)
	borderStroke(track, Theme.stroke.thin)
	local onLayer = Ui.make("Frame", { Name = "On", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Active = false }, track)
	Ui.pill(onLayer)
	Ui.gradientFor(onLayer, "good")
	local knob = Ui.make("Frame", {
		Name = "Knob", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 17, 0.5, 0),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Active = false,
	}, track)
	Ui.pill(knob)
	borderStroke(knob, Theme.stroke.thin)
	local state = props.on
	local function apply(on: boolean, animate: boolean?)
		state = on
		local pos = UDim2.new(0, if on then 47 else 17, 0.5, 0)
		local alpha = if on then 0 else 1
		if animate then
			Motion.tween(knob, 0.16, "decel", { Position = pos })
			Motion.tween(onLayer, 0.16, "standard", { BackgroundTransparency = alpha })
			-- squash mid-move (UIScale cannot squash one axis, so the knob's size does it)
			Motion.tween(knob, 0.08, "standard", { Size = UDim2.fromOffset(34, 24) }):onDone(function()
				Motion.tween(knob, 0.08, "standard", { Size = UDim2.fromOffset(28, 28) })
			end)
		else
			Motion.cancelAll(knob)
			Motion.cancelAll(onLayer)
			knob.Position = pos
			knob.Size = UDim2.fromOffset(28, 28)
			onLayer.BackgroundTransparency = alpha
		end
	end
	apply(props.on, false)
	track.Activated:Connect(function()
		apply(not state, true)
		props.onChange(state)
	end)
	return { frame = track, set = apply }
end

export type TabsApi = { frame: Frame, select: (i: number, animate: boolean?) -> () }

-- Segmented pills in a `sunk` track. A single white face slides to the chosen tab.
function Ui.tabs(parent: Instance, labels: { string }, onSelect: (number) -> ()): TabsApi
	local n = math.max(#labels, 1)
	local h = Ui.minTouch()
	local track = Ui.make("Frame", { Name = "Tabs", Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Ui.rgb(C.sunk), BorderSizePixel = 0 }, parent)
	Ui.pill(track)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, track)
	local active = Ui.make("Frame", {
		Name = "Active", Size = UDim2.fromScale(1 / n, 1), Position = UDim2.fromScale(0, 0), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0, ZIndex = 2, Active = false,
	}, track)
	Ui.pill(active)
	borderStroke(active, Theme.stroke.thin)
	local labelsOut: { TextLabel } = {}
	local selected = 1
	local function select(i: number, animate: boolean?)
		selected = math.clamp(i, 1, n)
		local pos = UDim2.fromScale((selected - 1) / n, 0)
		if animate then
			Motion.tween(active, 0.2, "decel", { Position = pos })
		else
			Motion.cancelAll(active)
			active.Position = pos
		end
		for k, l in labelsOut do
			local col = Ui.rgb(if k == selected then C.inkText else C.muted)
			if animate then
				Motion.tween(l, 0.15, "standard", { TextColor3 = col })
			else
				l.TextColor3 = col
			end
		end
	end
	for i, text in labels do
		local btn = Ui.make("TextButton", {
			Name = "Tab" .. i, Size = UDim2.fromScale(1 / n, 1), Position = UDim2.fromScale((i - 1) / n, 0),
			BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 3,
		}, track)
		local l = Ui.text({
			Name = "Label", text = text, font = "heavy", size = Theme.type("label", Ui.form(), Ui.scale()) + 2, colour = C.muted,
			Size = UDim2.new(1, -8, 1, -4), Position = UDim2.fromOffset(4, 2), fit = true, outline = false, ZIndex = 4,
		}, btn)
		table.insert(labelsOut, l)
		btn.Activated:Connect(function()
			if selected ~= i then
				select(i, true)
				onSelect(i)
			end
		end)
	end
	select(1, false)
	return { frame = track, select = select }
end

------------------------------------------------------------------------ prompts and anchors (unchanged)
-- Client-side ProximityPrompt (touch-friendly: short hold, no line of sight needed).
function Ui.prompt(parent: Instance, props: { action: string, object: string?, distance: number?, hold: number? }): any
	return Ui.make("ProximityPrompt", {
		ActionText = props.action,
		ObjectText = props.object or "",
		HoldDuration = props.hold or 0.15,
		MaxActivationDistance = props.distance or 12,
		RequiresLineOfSight = false,
		KeyboardKeyCode = Enum.KeyCode.E,
		GamepadKeyCode = Enum.KeyCode.ButtonX,
		ClickablePrompt = true,
		Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton,
	}, parent)
end

-- Invisible anchored part at a world position, parented under `parent`; hosts billboards and prompts.
function Ui.anchor(parent: Instance, position: Vector3, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = position
	p.Parent = parent
	return p
end

return Ui
