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
local Theme7 = require(script.Parent.Theme7)
local LockModel = require(script.Parent.LockModel)
local Kit7 = require(script.Parent.Kit7)
local CreatureIcon = require(script.Parent.CreatureIcon)
local IconShapes = require(script.Parent.IconShapes)
local ShinePlacement = require(script.Parent.ShinePlacement)

local Ui = {}

-- UI pass 7 ("Paintbox", docs/ui_brand.md): every helper here now draws the block from Theme7 through Kit7:
-- an ink outline, a face gradient with a bevel, and a hard block edge under it. The function names and arguments are
-- the ones screens already call, and the old variant keys still work (Kit7.LEGACY), so a screen that has not been
-- moved over yet picks up the new look without edits. `Theme` is read only for the legacy tokens old screens pass.
Kit7.use(Theme7)
Ui.theme = Theme7

-- The uploaded ui7 icon ids live in ReplicatedStorage.Shared.Ui.Icons7 (generated from the manifest). Assets is pure
-- data, so the ids are poured into its ui7 table here, once, before anything draws an icon.
do
	local ok, Icons7 = pcall(function()
		local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		return require(shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any
	end)
	if ok and type(Icons7) == "table" then
		for key in Assets.ui7 do
			local id = if type(Icons7.ids) == "table" then Icons7.ids[key] else nil
			if type(id) == "string" then
				Assets.setUi7(key, id)
			end
		end
		for key, file in Assets.UI7_TILES do
			local okT, id = pcall(Icons7.get, "tiles", file)
			if okT and type(id) == "string" then
				Assets.setUi7(key, id)
			end
		end
	else
		warn("UiKit: Icons7 not found; ui7 icons fall back to the old glyphs")
	end
end

local C = Theme.colours
local P = Theme7.colours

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
	-- Paintbox faces first (hero, display, bodyBold, body); "heavy" was the old name for the bold body face
	local def = (Theme7.fontFaces :: any)[if token == "heavy" then "bodyBold" else token] or (Theme.fontFaces :: any)[token] or Theme7.fontFaces.body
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
-- Kit rule (QA ui7 round 2, N24: thin scroll tracks on wells whose content fits): a scroller shows its bar only when
-- there is something to scroll to. Every ScrollingFrame made with Ui.make follows it; the bar's own thickness is
-- remembered and put back when the content outgrows the frame. Kit7.needsScrollBar is the test (16 px of slack,
-- because layouts round: a 227.4 px canvas in a 225.6 px frame is not a scroll).
-- A list slot (owner's spacing rule): a transparent frame that takes the room an item DRAWS in (its box plus its
-- outline and block edge, Kit7.slot), so the list's padding is the gap you see. Build the item inside the returned
-- frame at Size (1, 0, 0, h) and Position (0, 0): the slot's padding puts it `bleed.top` down. `sidePad` also
-- insets it by its side outline, for a list that clips.
function Ui.slot(parent: Instance, h: number, bleed: { top: number, side: number, bottom: number }, order: number?, name: string?): Frame
	local s = Kit7.slot(h, bleed)
	local slot = Ui.make("Frame", { Name = name or "Slot", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, s.h), LayoutOrder = order or 0 }, parent)
	Ui.make("UIPadding", { PaddingTop = UDim.new(0, s.top), PaddingBottom = UDim.new(0, bleed.bottom) }, slot)
	slot:SetAttribute("UiSlot", true)
	return slot
end

function Ui.autoScrollBar(scroller: ScrollingFrame)
	if scroller:GetAttribute("AutoBar") == true then
		return -- already following the rule (Ui.make and the PlayerGui watcher can both see the same scroller)
	end
	scroller:SetAttribute("AutoBar", true)
	local thickness: number? = nil
	local applying = false
	local function apply()
		if applying then
			return
		end
		applying = true
		if thickness == nil or scroller.ScrollBarThickness > 0 then
			thickness = scroller.ScrollBarThickness
		end
		local need = Kit7.needsScrollBar(scroller.AbsoluteCanvasSize.Y, scroller.AbsoluteSize.Y)
			or Kit7.needsScrollBar(scroller.AbsoluteCanvasSize.X, scroller.AbsoluteSize.X)
		scroller.ScrollBarThickness = if need then (thickness :: number) else 0
		applying = false
	end
	scroller:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(apply)
	scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(apply)
	task.defer(apply)
end

-- The same rule for scrollers that were not made with Ui.make (QA ui7 round 3, m3: the Shop shelf builds its own with
-- Instance.new, so its track still showed). Called once by the panel host: every ScrollingFrame under the player's
-- gui, now or later, follows Ui.autoScrollBar.
local watchingScrollers = false
function Ui.watchScrollers(root: Instance)
	if watchingScrollers then
		return
	end
	watchingScrollers = true
	for _, d in root:GetDescendants() do
		if d:IsA("ScrollingFrame") then
			Ui.autoScrollBar(d)
		end
	end
	root.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("ScrollingFrame") then
			Ui.autoScrollBar(d)
		end
	end)
end

-- A scroll area that never clips what its children draw past their boxes (outline, block edge): the ScrollingFrame
-- is grown by `pad` (Kit7.SCROLL_PAD) on every side and ONE UIPadding puts the content box back exactly where the
-- caller asked, so children keep their coordinates and widths. `pad` may be { x, y }: a scroller inside a well grows
-- only across its scroll direction (x = 0 for a sideways carousel keeps the cards off the well's sides). `extra` is
-- the caller's own content padding (a ScrollingFrame takes one UIPadding), added on top. Manual canvases go through
-- Ui.setCanvasHeight / Ui.setCanvasWidth, which add the padding.
function Ui.scrollArea(props: { [string]: any }, parent: Instance?, pad: any?, extra: { left: number?, right: number?, top: number?, bottom: number? }?): ScrollingFrame
	local mx: number, my: number
	if type(pad) == "table" then
		mx, my = pad.x or 0, pad.y or 0
	else
		mx = if type(pad) == "number" then pad else Kit7.SCROLL_PAD
		my = mx
	end
	local e = extra or {}
	local p = table.clone(props)
	p.Position = (props.Position or UDim2.new()) + UDim2.fromOffset(-mx, -my)
	p.Size = (props.Size or UDim2.fromScale(1, 1)) + UDim2.fromOffset(2 * mx, 2 * my)
	local s = Ui.make("ScrollingFrame", p, parent)
	Ui.make("UIPadding", {
		Name = "ScrollPad", PaddingLeft = UDim.new(0, mx + (e.left or 0)), PaddingRight = UDim.new(0, mx + (e.right or 0)),
		PaddingTop = UDim.new(0, my + (e.top or 0)), PaddingBottom = UDim.new(0, my + (e.bottom or 0)),
	}, s)
	s:SetAttribute("ScrollPad", my)
	s:SetAttribute("ScrollPadX", mx)
	if props.CanvasSize then
		local c = props.CanvasSize :: UDim2
		s.CanvasSize = UDim2.new(c.X.Scale, if c.X.Offset > 0 then c.X.Offset + 2 * mx else c.X.Offset, c.Y.Scale, if c.Y.Offset > 0 then c.Y.Offset + 2 * my else c.Y.Offset)
	end
	return s
end

-- The canvas for `h` px of content in a Ui.scrollArea (its padding added).
function Ui.setCanvasHeight(s: ScrollingFrame, h: number)
	local m = s:GetAttribute("ScrollPad")
	s.CanvasSize = UDim2.fromOffset(0, h + 2 * (if type(m) == "number" then m else 0))
end

-- The canvas for `w` px of content in a sideways Ui.scrollArea.
function Ui.setCanvasWidth(s: ScrollingFrame, w: number)
	local m = s:GetAttribute("ScrollPadX")
	s.CanvasSize = UDim2.fromOffset(w + 2 * (if type(m) == "number" then m else 0), 0)
end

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
	if className == "ScrollingFrame" then
		Ui.autoScrollBar(inst)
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
		Thickness = thickness or Theme7.outline.normal,
		Color = Ui.rgb(hex or P.ink),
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
	local fill = Kit7.fill(key)
	if fill and fill.animated == "mythic" then
		local g = Ui.make("UIGradient", { Name = "Gradient", Color = colourSeq(Theme7.recipes.mythic.stops), Rotation = 0 }, parent)
		Motion.loop(g, Theme7.recipes.mythic.spinSeconds, "linear", { Rotation = 360 }, false)
		return g
	elseif fill and fill.animated == "aurora" then
		local g = Ui.make("UIGradient", { Name = "Gradient", Color = colourSeq(Theme7.recipes.aurora.stops), Rotation = 0, Offset = Vector2.new(-1, 0) }, parent)
		Motion.loop(g, Theme7.recipes.aurora.sweepSeconds, "sine", { Offset = Vector2.new(1, 0) }, true)
		return g
	end
	if fill then
		return Ui.gradient(parent, fill.top, fill.bottom, 90)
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

-- The bevel: a white highlight just inside the top of a face (Theme7.bevel). Sits under the label: callers give
-- text a higher ZIndex. Kept under the old name "Gloss" because other modules look it up.
function Ui.gloss(face: GuiObject, radius: number): Frame
	local bv = Theme7.bevel
	local g = Ui.make("Frame", {
		Name = "Gloss",
		Position = UDim2.fromOffset(bv.inset, bv.inset),
		Size = UDim2.new(1, -bv.inset * 2, bv.height, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 1,
	}, face)
	Ui.corner(g, math.max(0, math.min(radius, 999) - bv.inset))
	-- solid at the top edge, gone by the bottom of the band: a hard-ish highlight, not a glassy sheen
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, bv.transparency), NumberSequenceKeypoint.new(0.6, 0.86), NumberSequenceKeypoint.new(1, 1),
	}) }, g)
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
		-- uncut while it is measured: a cut line reports only what is left of it, so it always "fitted" at full size
		-- ("Glass..." in the Index pop-up: seen in Studio)
		label.TextTruncate = Enum.TextTruncate.None
		label.TextSize = hi
		local tb = label.TextBounds.X
		label.TextTruncate = Enum.TextTruncate.AtEnd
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
	local seven = token ~= nil and Theme7.typeScale[token] ~= nil
	local size: number = props.size or (if seven then Theme7.type(token :: string, Ui.form(), Ui.scale()) elseif token then Theme.type(token, Ui.form(), Ui.scale()) else 22)
	size = math.max(size, Theme.readableFloor(Ui.scale()))
	-- Paintbox text is one of two things: ink on paper (props.ink = true, "soft" or "faint"; never outlined) or
	-- white on colour with the ink outline (the default, and what a light `colour` gets).
	local inkTone: any = props.ink
	local colour: number = props.colour or (if inkTone == "soft" then P.inkSoft elseif inkTone == "faint" then P.inkFaint elseif inkTone then P.ink else P.white)
	local fontToken: string = props.font or (if seven then Theme7.typeFont(token :: string) elseif token then Theme.typeFont(token) else "display")
	local label: any = Ui.make("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Ui.fontFace(fontToken),
		TextSize = size,
		TextColor3 = Ui.rgb(colour),
		TextXAlignment = props.align or Enum.TextXAlignment.Center,
		TextYAlignment = props.alignY or Enum.TextYAlignment.Center,
		TextWrapped = props.wrapped or false,
		TextScaled = props.scaled or false,
		Text = Kit7.heroCase(props.text or "", fontToken, props.keepCase),
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		ZIndex = props.ZIndex or 1,
		Name = props.Name or "Text",
		RichText = false,
		Active = false,
	}, parent)
	if fontToken == "hero" and not props.keepCase then
		-- text written later (count-ups, beat titles, setButtonText) stays upper case too
		label:GetPropertyChangedSignal("Text"):Connect(function()
			local up = string.upper(label.Text)
			if up ~= label.Text then
				label.Text = up
			end
		end)
	end
	if props.fit then
		Ui.fitLine(label, props.minSize or 10, size, fontToken)
	elseif props.scaled then
		Ui.make("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = math.min(size, Theme.readableFloor(Ui.scale())) }, label)
	end
	-- an ink outline on dark glyphs blots them into a smear, so dark text never gets one
	local thickness: number = props.strokeThickness or Theme7.strokeFor(size)
	if props.outline ~= false and thickness > 0 and Kit7.textStroked(colour) then
		Ui.stroke(label, thickness, P.ink)
	end
	return label
end

------------------------------------------------------------------------ surfaces
-- shadow is the block edge colour (the old name: other code reads fill.shadow). label and stroked: the text on it.
type Fill = { flat: number, top: number?, bottom: number?, shadow: number, key: string?, label: number, stroked: boolean }

-- Flat accent hexes old callers pass instead of a key, so they get the Paintbox ramp too.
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
		local f = Kit7.fill(fill)
		if f then
			return { flat = f.flat, top = f.top, bottom = f.bottom, shadow = f.edge, key = fill, label = f.label, stroked = f.stroked }
		end
		fill = (P :: any)[fill] or (C :: any)[fill] or P.paper
	end
	local f = Kit7.flatFill(fill)
	return { flat = f.flat, top = nil, bottom = nil, shadow = f.edge, key = nil, label = f.label, stroked = f.stroked }
end
Ui.resolveFill = resolveFill

-- Holder -> Shadow + Face. `faceClass` is Frame, CanvasGroup or TextButton. Returns holder, face.
local function buildSurface(props: { [string]: any }, faceClass: string, parent: Instance?): (any, any)
	local elev: number = props.elevation or 0
	-- e.shadowY and e.press keep their old names: the block edge height and the press travel (Kit7.block)
	local blk = Kit7.block(elev)
	local e = { shadowY = if props.edge ~= nil then props.edge else blk.edge, press = if props.press ~= nil then props.press else blk.press }
	local radius: number = props.radius or Theme7.radius.button
	local fill = resolveFill(props.fill)
	local strokeThickness: number = if props.stroke ~= nil then props.stroke else blk.outline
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

	-- Panels and popups only: a flat ink shadow straight down, no blur (brand book 4.1).
	if blk.shadow and props.flatShadow ~= false then
		local fs = Ui.make("Frame", {
			Name = "FlatShadow", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(P.shadow), BackgroundTransparency = Theme7.shadow.transparency,
			Size = UDim2.new(1, 0, 1, e.shadowY), Position = UDim2.fromOffset(0, Theme7.shadow.offsetY), ZIndex = 0, Active = false,
		}, holder)
		Ui.corner(fs, radius)
	end
	-- The block: one frame in the edge colour, as tall as the face plus the edge, carrying the ONE ink outline. The
	-- face sits on top of it and has no outline of its own, so the outline runs round face and edge together and
	-- pressing slides the face down into the edge. It keeps the old name "Shadow" (Banners, Kit.holder, setVariant
	-- and the toast rows look it up).
	local block = Ui.make("Frame", {
		Name = "Shadow", BorderSizePixel = 0, BackgroundColor3 = Ui.rgb(fill.shadow),
		Size = UDim2.new(1, 0, 1, e.shadowY), Position = UDim2.fromOffset(0, 0), ZIndex = 1, Active = false,
	}, holder)
	Ui.corner(block, radius)
	if strokeThickness > 0 then
		borderStroke(block, strokeThickness, P.ink)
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
	local wantGloss = if props.gloss == nil then elev >= 1 else props.gloss
	if wantGloss and fill.key ~= "sunk" and fill.key ~= "well" and fill.key ~= "paperWell" then
		Ui.gloss(face, radius)
	end
	face:SetAttribute("UiFace", true)
	face:SetAttribute("RestPosition", UDim2.fromScale(0.5, 0.5))
	-- A4: a button's face drops by its edge less 2; anything else keeps the block's own press travel
	face:SetAttribute("PressDepth", if faceClass == "TextButton" and props.press == nil and e.shadowY > 0 then Kit7.pressSink(e.shadowY) else e.press)
	-- Polish 8, item 1 (the real bug): a face never recorded the colour it was BUILT with. Only Ui.setVariant wrote
	-- "Variant", so a HUD tile that had never been re-coloured had none, Locks saved "" when it greyed the tile,
	-- and on unlock there was nothing to put back: Quests, Pets, Skills, Index and Map stayed grey for good.
	local built = if type(props.fill) == "string" then props.fill else fill.key
	if built then
		face:SetAttribute("Variant", built)
		face:SetAttribute("BuiltVariant", built) -- never overwritten: the last resort for an unlock
	end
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
			label.TextColor3 = Ui.rgb(fill.label)
			local st = label:FindFirstChildOfClass("UIStroke")
			if st then
				st.Enabled = fill.stroked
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
		radius = props.radius or Theme7.radius.button, elevation = props.elevation or 2, fill = fillSpec,
		stroke = props.stroke or Theme7.outline.normal,
	}, "TextButton", parent)
	face.AutoButtonColor = false
	face.Text = ""
	face.Active = true

	local textColour = fill.label
	local labelText: string = props.label or props.text or ""
	local textSize: number = props.size or Theme7.type("button", Ui.form(), Ui.scale())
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
function Ui.closeButton(parent: Instance, onClick: () -> (), sizeIn: number?): TextButton
	local size = sizeIn or math.max(Theme7.pick(Theme7.component.panel.close.size, Ui.form()), Ui.minTouch())
	-- Closes on Activated or on its own press-and-release, whichever comes first, once (TapModel, QA pass 4 B4).
	local tap = TapModel.new()
	local function fire()
		local ok, err = pcall(onClick)
		if not ok then
			warn("Ui.closeButton: " .. tostring(err))
		end
	end
	local face = Ui.button({
		Name = "Close", variant = Theme7.component.panel.close.variant, width = size, height = size - Theme7.edge.button, minSize = 1,
		radius = Theme7.radius.button, elevation = 2,
		onClick = function()
			if TapModel.activated(tap, os.clock()) then
				fire()
			end
		end,
		sound = false, -- the host plays uiClose itself (a backdrop tap closes too), so no second click
	}, parent)
	if Assets.has("close") and (Assets.get("close") :: any).colour then
		local ic = Ui.icon("close", math.floor(size * 0.62), nil, face)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 6
	else
		for _, rot in { 45, -45 } do
			local bar = Ui.make("Frame", {
				Name = "X", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.6, 0.14), Rotation = rot, BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0, ZIndex = 6, Active = false,
			}, face)
			Ui.corner(bar, 4)
			Ui.stroke(bar, Theme7.outline.thin, P.ink)
		end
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
		ZIndex = props.ZIndex, LayoutOrder = props.LayoutOrder, radius = props.radius or Theme7.radius.chip, elevation = 1, fill = variant,
		stroke = props.stroke or Theme7.outline.thin,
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
		colour = props.colour or fill.label, Size = UDim2.new(1, -(textX + pad), 1, 0), Position = UDim2.fromOffset(textX, 0),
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
	-- paperWell track on paper; an ink track on HUD plates (props.onPlate)
	local track = Ui.make("Frame", { Name = "Progress", Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = Ui.rgb(if props.onPlate then P.plateEdge else P.paperWell), BorderSizePixel = 0 }, parent)
	Ui.pill(track)
	local strokeT: number = props.stroke or (if height >= 12 then Theme7.outline.normal else Theme7.outline.thin)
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
	Ui.gradientFor(dot, "red")
	borderStroke(dot, Theme7.component.badge.outline, P.ink)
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

-- Polish 8 (A10): "off" is a switch, never an "Off" button and never grey. Track 64 x 36; off track paperWell with
-- the ink outline, on track green; knob 28, white with its own outline, on the left when off and the right when on.
function Ui.toggle(parent: Instance, props: { on: boolean, onChange: (boolean) -> () }): ToggleApi
	local track = Ui.make("TextButton", {
		Name = "Toggle", Size = UDim2.fromOffset(64, 36), BackgroundColor3 = Ui.rgb(P.paperWell), BorderSizePixel = 0,
		AutoButtonColor = false, Text = "",
	}, parent)
	Ui.pill(track)
	borderStroke(track, Theme7.outline.normal, P.ink)
	local onLayer = Ui.make("Frame", { Name = "On", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Active = false }, track)
	Ui.pill(onLayer)
	Ui.gradientFor(onLayer, "green")
	local knob = Ui.make("Frame", {
		Name = "Knob", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 18, 0.5, 0),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Active = false,
	}, track)
	Ui.pill(knob)
	borderStroke(knob, Theme7.outline.normal, P.ink)
	local state = props.on
	local function apply(on: boolean, animate: boolean?)
		state = on
		local pos = UDim2.new(0, if on then 46 else 18, 0.5, 0)
		local alpha = if on then 0 else 1
		track:SetAttribute("On", on)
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

-- A segmented control (pass 9; the Settings "UI size" option): one choice of a few, side by side. The chosen
-- segment is the secondary blue block, raised; the others are flat paper wells with ink labels (never grey: grey
-- means locked). Each segment is a button, so the gamepad walks them. props: options ({ id, label }), selected
-- (id), width, height, onChange(id). Returns { frame, set(id) }.
function Ui.segmented(parent: Instance, props: { [string]: any }): { frame: Frame, set: (id: string) -> () }
	local w: number, h: number = props.width or 300, props.height or 44
	local frame = Ui.make("Frame", { Name = props.Name or "Segmented", BackgroundTransparency = 1, Size = UDim2.fromOffset(w, h + Theme7.edge.chip), Position = props.Position, AnchorPoint = props.AnchorPoint, ZIndex = props.ZIndex or 5 }, parent)
	local options: { { id: string, label: string } } = props.options
	local rects = Kit7.segments(w, h, #options)
	local faces: { [string]: any } = {}
	local selected: string = props.selected
	local function paint()
		for id, face in faces do
			local on = id == selected
			Ui.setVariant(face, if on then "blue" else "well")
			local label = face:FindFirstChild("Label")
			if label and label:IsA("TextLabel") and not on then
				label.TextColor3 = Ui.rgb(P.ink)
			end
			face:SetAttribute("Selected", on)
		end
	end
	for i, opt in options do
		local r = rects[i]
		local _, face = buildSurface({
			Name = "Segment_" .. opt.id, Position = UDim2.fromOffset(r.x, 0), Size = UDim2.fromOffset(r.w, r.h),
			radius = Theme7.radius.button, elevation = 1, fill = "well", stroke = Theme7.outline.normal, ZIndex = (props.ZIndex or 5) + 1,
		}, "TextButton", frame)
		face.AutoButtonColor = false
		face.Text = ""
		local size = Theme7.type("label", Ui.form(), Ui.scale())
		local l = Ui.text({ Name = "Label", text = opt.label, font = "display", size = size + 2, colour = P.ink, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), fit = true, ZIndex = (props.ZIndex or 5) + 2 }, face)
		if not l:FindFirstChildOfClass("UIStroke") then
			Ui.stroke(l, Theme7.strokeFor(size), P.ink).Enabled = false
		end
		faces[opt.id] = face
		Motion.press(face, { face = face })
		face.Activated:Connect(function()
			if selected ~= opt.id then
				selected = opt.id
				paint()
				if props.onChange then
					props.onChange(opt.id)
				end
			end
		end)
	end
	paint()
	return {
		frame = frame,
		set = function(id: string)
			selected = id
			paint()
		end,
	}
end

-- Polish 8 (A4): the two button states that replace every grey "not yet" slab.
--   state = "waiting": paper face, ink label, the clock, the timer in `value`. For timers and "come back later".
--   state = "progress": a grey face that fills from the left in `ramp` as the requirement fills, a padlock on the
--     left and the count as its label ("3.1M / 10B"). At 100 percent it becomes the primary button and shines.
-- props: state, width, height, text, ratio (progress), ramp (progress; default "green"), icon (waiting; default
-- "clock"), onClick (called when tapped; a progress button passes whether it is complete), Position, AnchorPoint,
-- ZIndex, LayoutOrder, Name. Returns { holder, face, set(ratio, text?), setText(text), complete() }.
export type StateButton = { holder: GuiObject, face: GuiObject, set: (ratio: number, text: string?) -> (), setText: (text: string) -> (), complete: () -> boolean }

function Ui.stateButton(parent: Instance, props: { [string]: any }): StateButton
	local waiting = props.state == "waiting"
	local form = Ui.form()
	local spec = Kit7.buttonSpec(props.size or "medium", form)
	local w: number = props.width or 200
	local h: number = (props.height or spec.height) - spec.edge
	local holder, face = buildSurface({
		Name = props.Name or (if waiting then "Waiting" else "Progress"), Size = UDim2.fromOffset(w, h), Position = props.Position,
		AnchorPoint = props.AnchorPoint, ZIndex = props.ZIndex or 5, LayoutOrder = props.LayoutOrder,
		fill = if waiting then "paper" else "grey", radius = spec.radius, elevation = 2, edge = spec.edge, stroke = spec.outline,
		gloss = not waiting, press = if waiting then 0 else nil,
	}, "TextButton", parent)
	face.AutoButtonColor = false
	face.Text = ""
	face.ClipsDescendants = true
	local z = (props.ZIndex or 5) + 1
	local iconSize = math.floor(math.min(h - 14, 30))
	-- a narrow button (the phone Pets fuse button, QA pass 9: "1/5" got 9 pt and showed "1..."): a smaller padlock and
	-- tighter sides, so the count keeps at least LABEL_MIN px
	local padL, gapL, padR = 10, 6, 10
	local LABEL_MIN = 40
	if w - iconSize - padL - gapL - padR < LABEL_MIN then
		padL, gapL, padR = 6, 4, 6
		iconSize = math.max(16, math.min(iconSize, w - padL - gapL - padR - LABEL_MIN))
	end
	local fillFrame: Frame? = nil
	if not waiting then
		local f = Ui.make("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromOffset(0, h), ZIndex = z, Active = false, Visible = false }, face)
		Ui.corner(f, spec.radius)
		Ui.gradientFor(f, props.ramp or "green")
		fillFrame = f
	end
	local icon = Ui.icon(if waiting then (props.icon or "clock") else "lock", iconSize, if waiting then nil else P.white, face)
	icon.Name = "StateIcon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, padL, 0.5, 0)
	icon.ZIndex = z + 1
	local label = Ui.text({
		Name = "Label", text = props.text or "", type = "value", colour = if waiting then P.ink else P.white, ink = waiting or nil,
		align = Enum.TextXAlignment.Center, Size = UDim2.new(1, -(padL + iconSize + gapL + padR), 1, -4), Position = UDim2.fromOffset(padL + iconSize + gapL, 2),
		fit = true, ZIndex = z + 1,
	}, face)
	label.TextTruncate = Enum.TextTruncate.None -- a count never shows dots; the fit shrinks it instead
	local st = label:FindFirstChildOfClass("UIStroke")
	if waiting and st then
		st.Enabled = false -- A3: ink text on paper never has a stroke
	end
	local done = false
	local api = {} :: any
	api.holder, api.face = holder, face
	function api.setText(text: string)
		label.Text = text
	end
	function api.complete(): boolean
		return done
	end
	function api.set(ratio: number, text: string?)
		if text then
			label.Text = text
		end
		if waiting or not fillFrame then
			return
		end
		local s = Kit7.progressState(ratio, 1, w, h)
		if s.complete and not done then
			-- 100 percent: it IS the primary button now
			done = true
			fillFrame.Visible = false
			icon.Visible = false
			label.Position = UDim2.fromOffset(8, 2)
			label.Size = UDim2.new(1, -16, 1, -4)
			Ui.setVariant(face, "green")
			pcall(Motion.shine, face, { once = true })
			return
		end
		fillFrame.Visible = s.fillW > 0
		Motion.tween(fillFrame, 0.28, "decel", { Size = UDim2.fromOffset(s.fillW, h) })
	end
	if not waiting then
		api.set(props.ratio or 0)
		Motion.press(face, { face = face, sound = "" })
	end
	face.Activated:Connect(function()
		if props.onClick then
			props.onClick(done)
		end
	end)
	return api :: StateButton
end

-- Width in design px of one line of `text` in the display face at `size`: measured with TextService, with a
-- generous estimate when that is not available. Tabs are sized from this, so a label always fits its tab.
local function textWidth(text: string, size: number): number
	local ok, bounds = pcall(function()
		return game:GetService("TextService"):GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(4000, 200))
	end)
	if ok and bounds and bounds.X > 0 then
		return math.ceil(bounds.X) + 4
	end
	return math.ceil(#text * size * 0.66) + 4
end

export type TabsApi = { frame: Frame, select: (i: number, animate: boolean?) -> (), right: Frame? }
export type TabSpec = string | { label: string, icon: string?, accent: string? } -- accent: this tab's own colour when active

-- Paintbox tabs (brand book 4.3). A row of blocks at their natural width, left-aligned: the active tab is raised in
-- `opts.accent` (a variant key, default blue) with its label in the ramp's label colour; idle tabs are flat wells with
-- soft ink labels and sit lower by the edge height. `labels` rows are a string or { label, icon }.
-- opts.rail = true: a vertical rail of icon tiles (phones with four or more tabs); labels are then not drawn.
-- The returned `right` frame is the free end of the row, for context chips (a count, a sort).
function Ui.tabs(parent: Instance, labels: { TabSpec }, onSelect: (number) -> (), opts: { accent: string?, rail: boolean?, height: number? }?): TabsApi
	local o = opts or {}
	local n = math.max(#labels, 1)
	local accent: string = o.accent or "blue"
	local edge = Theme7.edge.card
	local rail = o.rail == true
	local track = Ui.make("Frame", { Name = "Tabs", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0 }, parent)
	local size = Theme7.type("label", Ui.form(), Ui.scale()) + 2
	-- 8 px between DRAWN tabs: each draws a 3 px outline outside its box (QA round 8: tabs were 2 px apart)
	local padX, gap = Theme7.component.chip.padX + 2, Kit7.pad(Kit7.space("sibling"), Kit7.bleed("tab"), Kit7.bleed("tab"), "x")
	local available = if parent:IsA("GuiObject") then (parent :: GuiObject).Size.X.Offset else 0
	local rowH = o.height or (if parent:IsA("GuiObject") and (parent :: GuiObject).Size.Y.Offset > 0 then (parent :: GuiObject).Size.Y.Offset else Theme7.pick(Theme7.component.panel.tabs.height, Ui.form()))
	local faceH = rowH - edge
	local iconSize = math.max(18, math.min(Kit7.iconSize("tab", Ui.form()), faceH - 8)) -- A7: 26 / 28 / 32
	local widths: { number } = {}
	local specs: { { label: string, icon: string? } } = {}
	for i, l in labels do
		local spec = if type(l) == "table" then l else { label = l :: string }
		specs[i] = spec :: any
		widths[i] = textWidth(specs[i].label, size) -- the real glyphs: an estimate cut "Blaster" to "Bla..." (QA ui7 B4)
	end
	local cells: { { x: number, w: number } }
	if rail then
		cells = {}
		local side = if available > 0 then available else rowH
		-- the column fits its band (QA pass 9, phone Stage Map: the fourth island tab ran off the bottom): the tiles
		-- shrink to share the height, never under the touch minimum, centred in the rail
		local tall = if parent:IsA("GuiObject") then (parent :: GuiObject).Size.Y.Offset else 0
		side = Kit7.railSide(side, tall, n, gap, math.ceil(44 / Ui.scale())) -- 44 pt, the platform touch floor
		for i = 1, n do
			cells[i] = { x = math.max(0, math.floor((available - side) / 2)), w = side }
		end
	else
		local withIcon = false
		for _, sp in specs do
			withIcon = withIcon or sp.icon ~= nil
		end
		cells = Kit7.tabRow(widths, if available > 0 then available else 9999, gap, padX, if withIcon then iconSize + 6 else 0)
	end
	local tabs: { { holder: GuiObject, face: GuiObject, block: GuiObject?, rest: UDim2 } } = {}
	local selected = 1
	local function select(i: number, animate: boolean?)
		selected = math.clamp(i, 1, n)
		for k, t in tabs do
			local on = k == selected
			-- brand book: a locked tab is grey, selected or not (spec.locked, or a Locks overlay bound to the tab)
			local locked = (specs[k] :: any).locked == true or t.face:FindFirstChild("LockOverlay") ~= nil
			Ui.setVariant(t.face, if locked then "grey" elseif on then ((specs[k] :: any).accent or accent) else "well")
			local label = t.face:FindFirstChild("Label")
			if label and label:IsA("TextLabel") and not on and not locked then
				label.TextColor3 = Ui.rgb(P.inkSoft)
			end
			-- raised when active, flat and lower when idle: the block edge shows only under the active tab
			local pos = if on then t.rest else UDim2.new(t.rest.X.Scale, t.rest.X.Offset, t.rest.Y.Scale, t.rest.Y.Offset + edge)
			if t.block then
				t.block.Size = UDim2.new(1, 0, 1, if on then edge else 0)
			end
			if animate then
				Motion.tween(t.holder, 0.16, "back", { Position = pos })
			else
				Motion.cancelAll(t.holder)
				t.holder.Position = pos
			end
		end
	end
	local lastRight = 0
	for i, sp in specs do
		local c = cells[i]
		local side = c.w
		local rest = if rail then UDim2.fromOffset(c.x, (i - 1) * (side + gap)) else UDim2.fromOffset(c.x, 0)
		local holder, face = buildSurface({
			Name = "Tab" .. i, Size = UDim2.fromOffset(c.w, if rail then side - edge else faceH), Position = rest,
			radius = Theme7.radius.button, elevation = 2, edge = edge, fill = "well", stroke = Theme7.outline.normal, ZIndex = 3,
		}, "TextButton", track)
		face.AutoButtonColor = false
		face.Text = ""
		local x = padX
		if sp.icon then
			local ic = Ui.icon(sp.icon, if rail then math.floor(side * 0.62) else iconSize, nil, face)
			ic.AnchorPoint = if rail then Vector2.new(0.5, 0.5) else Vector2.new(0, 0.5)
			ic.Position = if rail then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, padX - 2, 0.5, 0)
			ic.ZIndex = 5
			x = padX + iconSize + 4
		end
		local l = Ui.text({
			Name = "Label", text = sp.label, font = "display", size = size, colour = P.inkSoft, align = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -(x + padX - 4), 1, 0), Position = UDim2.fromOffset(x, 0), fit = true, minSize = 10, ZIndex = 5,
		}, face)
		l.TextTruncate = Enum.TextTruncate.None -- a narrowed tab shrinks its label (down to 10 px); it never shows dots
		-- the label carries a stroke that setVariant switches on for a white label and off for an ink one
		if not l:FindFirstChildOfClass("UIStroke") then
			Ui.stroke(l, Theme7.strokeFor(size), P.ink).Enabled = false
		end
		l.Visible = not rail or sp.icon == nil
		if (sp :: any).locked == true then
			-- the small padlock on the top-right corner, clear of the label; the tab's own icon is muted
			local lock = Ui.icon("lock", 18, P.white, face)
			lock.Name = "Padlock"
			lock.AnchorPoint = Vector2.new(1, 0)
			lock.Position = UDim2.new(1, 4, 0, -4)
			lock.ZIndex = 7
			local own = face:FindFirstChild("Icon")
			if own and own:IsA("ImageLabel") then
				own.ImageTransparency = 0.5
			end
		end
		Motion.press(face, { face = face, sound = "" })
		face.Activated:Connect(function()
			if selected ~= i then
				select(i, true)
				onSelect(i)
			end
		end)
		local block = holder:FindFirstChild("Shadow")
		tabs[i] = { holder = holder, face = face, block = if block and block:IsA("GuiObject") then block else nil, rest = rest }
		lastRight = c.x + c.w
	end
	local right: Frame? = nil
	if not rail then
		right = Ui.make("Frame", { Name = "Right", BackgroundTransparency = 1, Position = UDim2.fromOffset(lastRight + gap, 0), Size = UDim2.new(1, -(lastRight + gap), 1, 0), ZIndex = 3 }, track)
	end
	select(1, false)
	return { frame = track, select = select, right = right }
end

------------------------------------------------------------------------ Paintbox pieces (UI pass 7)
-- A sunk well: paperWell, 3 px ink outline, no edge, a soft shade inside its top. For the one scrolling area of a
-- panel, empty slots and bar tracks. Returns holder, face (content goes in the face).
function Ui.well(props: { [string]: any }, parent: Instance?): (any, any)
	local w = Theme7.component.well
	local p = table.clone(props)
	p.fill = "well"
	p.elevation = 0
	p.radius = p.radius or w.radius
	p.stroke = if p.stroke ~= nil then p.stroke else w.outline
	p.gloss = false
	local holder, face = buildSurface(p, if props.canvas then "CanvasGroup" else "Frame", parent)
	local shade = Ui.make("Frame", {
		Name = "Shade", Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = Ui.rgb(P.ink), BorderSizePixel = 0, ZIndex = 1, Active = false,
	}, face)
	Ui.corner(shade, p.radius)
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.86, 1) }, shade)
	return holder, face
end

-- The HUD surface: an ink plate (white text goes on it). Returns holder, face.
function Ui.plate(props: { [string]: any }, parent: Instance?): (any, any)
	local hp = Theme7.component.hudPlate
	local p = table.clone(props)
	p.fill = "plate"
	p.elevation = 2
	p.edge = if p.edge ~= nil then p.edge else hp.edge
	p.radius = p.radius or hp.radius
	p.stroke = if p.stroke ~= nil then p.stroke else hp.outline
	return buildSurface(p, if props.canvas then "CanvasGroup" else "Frame", parent)
end

-- A corner ribbon on a card (MOST POPULAR, BEST VALUE, NEW): rotated, in `variant` (default red), top-left.
function Ui.tag(parent: Instance, text: string, variant: string?): Frame
	local t = Theme7.component.tag
	local size = Theme7.type(t.labelToken, Ui.form(), Ui.scale())
	local w = math.ceil(#text * size * Theme.glyphWidth.bodyBold) + 20
	local holder, face = buildSurface({
		Name = "Tag", Size = UDim2.fromOffset(w, t.height), Position = UDim2.fromOffset(-6, -8), radius = Theme7.radius.chip,
		elevation = 1, fill = variant or "red", stroke = t.outline, ZIndex = 9,
	}, "Frame", parent)
	holder.Rotation = t.rotate
	local fill = resolveFill(variant or "red")
	Ui.text({ Name = "Label", text = string.upper(text), font = "bodyBold", size = size, colour = fill.label, Size = UDim2.fromScale(1, 1), fit = true, ZIndex = 10 }, face)
	holder.Active = false
	return holder
end

-- The rays behind a pet or a shop item: the ui7 burst tile, or six soft bars until it is uploaded.
function Ui.burst(parent: Instance): Frame
	local holder = Ui.make("Frame", {
		Name = "Burst", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.5, 1.5), ZIndex = 1, Active = false, ClipsDescendants = false,
	}, parent)
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1 }, holder)
	local entry = Assets.get("ui7_burst")
	if entry and Assets.isReal(entry.id) then
		Ui.make("ImageLabel", { Name = "Rays", BackgroundTransparency = 1, Image = entry.id, ImageTransparency = 0.55, Size = UDim2.fromScale(1, 1), Active = false }, holder)
	else
		for i = 0, 5 do
			local bar = Ui.make("Frame", {
				Name = "Ray", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 0.12),
				Rotation = i * 30, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.72, BorderSizePixel = 0, Active = false,
			}, holder)
			Ui.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }) }, bar)
		end
	end
	return holder
end

-- The Robux glyph before a real-money price, in ink (it sits on a gold button).
function Ui.robux(parent: Instance, size: number): GuiObject
	local ic = Ui.icon("robux", size, P.ink, parent)
	ic.Name = "Robux"
	return ic
end

-- A locked tile: the feature's own icon, muted, with a padlock on the corner. `face` is the tile's face.
-- Returns { icon, lock }.
-- The corner padlock of a locked tile: 24 to 28 px ON SCREEN (brand book; QA ui7 round 2, N20 measured 13), so the
-- design size grows when the HUD's UIScale is under 1. Never more than 60 percent of the tile.
function Ui.padlockSize(side: number): number
	return Kit7.padlock(side, Ui.scale())
end

function Ui.lockTile(face: GuiObject, iconKey: string): { icon: GuiObject, lock: GuiObject }
	-- brand book: a locked tile is GREY (never its feature colour, never darkened), with its icon muted and a small
	-- padlock on the corner
	if face:GetAttribute("UiFace") == true and face:FindFirstChild("FaceGradient") then
		-- remember what it was, so whoever unlocks it (Locks) can bring the colour back
		local was = face:GetAttribute("Variant")
		if type(was) == "string" and was ~= "" and not LockModel.isLockedLook(was) then
			face:SetAttribute("WasVariant", was)
		end
		Ui.setVariant(face, "grey")
	end
	local side = math.max(24, math.min(face.Size.X.Offset, face.Size.Y.Offset))
	if side <= 24 and face.Parent and face.Parent:IsA("GuiObject") then
		local hs = (face.Parent :: GuiObject).Size
		side = math.max(24, math.min(hs.X.Offset, hs.Y.Offset))
	end
	local icon = Ui.icon(iconKey, math.floor(side * 0.62), Theme7.accent.grey.edge, face)
	icon.Name = "LockedIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.48)
	icon.ZIndex = 4
	if icon:IsA("ImageLabel") then
		icon.ImageTransparency = 0.45
		icon.ImageColor3 = Ui.rgb(Theme7.accent.grey.top) -- full-colour art is washed towards grey
	end
	local lock = Ui.icon("lock", Ui.padlockSize(side), P.white, face)
	lock.Name = "Padlock"
	lock.AnchorPoint = Vector2.new(1, 1)
	lock.Position = UDim2.new(1, -2, 1, -2)
	lock.ZIndex = 6
	return { icon = icon, lock = lock }
end

-- A panel or popup header slab in a feature's colour: rounded top corners, a 4 px ink line and the voxel teeth along
-- its lower edge, the feature's 3D icon breaking out of the top, and the title. `parent` is the window face; the
-- slab fills its width. Returns { frame, right, title }: `right` holds a context plate (points, coins) and ends
-- where the close button starts.
-- opts: height, iconSize, closeSpace (px kept free at the right for the close button), variant (overrides the
-- feature's ramp, e.g. "island:Candy").
function Ui.header(parent: Instance, featureId: string, title: string, iconKey: string?, opts: { height: number?, iconSize: number?, closeSpace: number?, variant: string?, padding: number?, left: number? }?): { frame: Frame, right: Frame, title: TextLabel, icon: GuiObject? }
	local o = opts or {}
	local form = Ui.form()
	local pc = Theme7.component.panel
	local h = o.height or Theme7.pick(pc.header.height, form)
	local fill = resolveFill(o.variant or ("feature:" .. featureId))
	local top, bottom = fill.top or fill.flat, fill.bottom or fill.flat
	local frame = Ui.make("Frame", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h + 4), ZIndex = 2 }, parent)
	local band = Ui.make("Frame", { Name = "Band", Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false }, frame)
	Ui.corner(band, pc.radius - 2)
	Ui.gradient(band, top, bottom, 90)
	-- only the top corners are round: a square filler covers the lower half, continuing the same gradient
	local half = math.floor(h / 2)
	local filler = Ui.make("Frame", { Name = "Filler", Position = UDim2.fromOffset(0, half), Size = UDim2.new(1, 0, 0, h - half), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false }, frame)
	Ui.gradient(filler, Theme7.lerpHex(top, bottom, half / h), bottom, 90)
	local bevel = Ui.make("Frame", { Name = "Bevel", Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, math.floor(h * 0.3)), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false }, frame)
	Ui.corner(bevel, pc.radius - 6)
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.6, 1) }, bevel)
	-- voxel teeth: square notches in the edge colour along the bottom of the slab
	local teeth = Theme7.recipes.headerTeeth
	local entry = Assets.get("ui7_teeth")
	if entry and Assets.isReal(entry.id) then
		Ui.make("ImageLabel", {
			Name = "Teeth", BackgroundTransparency = 1, Image = entry.id, ImageColor3 = Ui.rgb(fill.shadow), ImageTransparency = 0.45,
			ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(teeth.tile * 2, teeth.height),
			Position = UDim2.new(0, 0, 0, h - teeth.height), Size = UDim2.new(1, 0, 0, teeth.height), Active = false,
		}, frame)
	else
		local row = Ui.make("Frame", { Name = "Teeth", BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.new(0, 0, 0, h - teeth.height), Size = UDim2.new(1, 0, 0, teeth.height), Active = false }, frame)
		for i = 0, 39 do
			Ui.make("Frame", {
				Name = "Tooth", Position = UDim2.fromOffset(i * teeth.tile * 2, 0), Size = UDim2.fromOffset(teeth.tile, teeth.height),
				BackgroundColor3 = Ui.rgb(fill.shadow), BackgroundTransparency = 0.45, BorderSizePixel = 0, Active = false,
			}, row)
		end
	end
	Ui.make("Frame", { Name = "Line", Position = UDim2.fromOffset(0, h), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = Ui.rgb(P.ink), BorderSizePixel = 0, Active = false }, frame)
	local pad = o.padding or Theme7.pick(pc.padding, form)
	local iconSize = o.iconSize or Theme7.pick(pc.header.iconSize, form)
	local icon: GuiObject? = nil
	local lead = math.max(pad, o.left or 0) -- onb2: past Roblox's own buttons when the header shares their row
	local x = lead
	if iconKey then
		local ic = Ui.icon(iconKey, iconSize, fill.label, frame)
		ic.Position = UDim2.fromOffset(lead, math.floor((h - iconSize) / 2) - 3)
		ic.ZIndex = 4
		icon = ic
		x = lead + iconSize + 8
	end
	local closeSpace = o.closeSpace or 0
	local headerGap = Kit7.pad(Kit7.space("header"), Kit7.bleed("button"), Kit7.bleed("button"), "x")
	-- The title takes all the room up to the close button (QA ui7 B4: it was given half the slab and showed
	-- "Get stron..."), shrinks to fit down to 12 px, and is never cut with dots. When something is put in `right`
	-- (a context plate), the title gives up exactly that much.
	local label = Ui.text({
		Name = "Title", text = title, type = pc.header.titleToken, colour = fill.label, align = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(x, 0), Size = UDim2.new(1, -(x + closeSpace + 12), 0, h), ZIndex = 4,
	}, frame)
	Ui.fitLine(label, 12, Theme7.type(pc.header.titleToken, form, Ui.scale()), "display")
	label.TextTruncate = Enum.TextTruncate.None
	local right = Ui.make("Frame", {
		-- header buttons are 12 px apart on their drawn edges (QA round 8: Map's Home was 6 px from Close)
		Name = "Right", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(closeSpace + headerGap), 0, 0),
		Size = UDim2.new(0.5, -(closeSpace + headerGap), 0, h), ZIndex = 4,
	}, frame)
	-- the slot keeps its size (panels anchor a plate to its right end); the title stops 8 px short of whatever is
	-- actually in it, measured on screen
	local function fitTitle()
		local scale = math.max(Ui.scale(), 0.01)
		local limit = frame.AbsolutePosition.X + frame.AbsoluteSize.X - (closeSpace + 12) * scale
		for _, child in right:GetChildren() do
			if child:IsA("GuiObject") and child.Visible and child.AbsoluteSize.X > 1 then
				limit = math.min(limit, child.AbsolutePosition.X - 8 * scale)
			end
		end
		local w = (limit - label.AbsolutePosition.X) / scale
		if w > 40 and frame.AbsoluteSize.X > 1 then
			label.Size = UDim2.fromOffset(math.floor(w), h)
		end
	end
	local function watch(child: Instance)
		if child:IsA("GuiObject") then
			child:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitTitle)
			child:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitTitle)
		end
		task.defer(fitTitle)
	end
	right.ChildAdded:Connect(watch)
	right.ChildRemoved:Connect(function()
		task.defer(fitTitle)
	end)
	Ui.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
	}, right)
	return { frame = frame, right = right, title = label, icon = icon }
end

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
