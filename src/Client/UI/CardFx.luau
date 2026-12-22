--!strict
-- The living background of a pet card (Cameron 21 Dec: "animated cards ... it should animate the background card to feel
-- rare"). PetCard.block calls attach, so the Index, the Pets grid, the detail card, the Fuse slots and the unlock card
-- are all the same thing. What moves is CardFxSpec's; this file owns the Instances and one loop.
--   * Built the first time a card is really on the screen, never for one far down a list.
--   * One 30 Hz loop for every card, connected only while there are cards; at most CardFxSpec.cap move, rarest first.
--     (AGENTS.md: UI motion goes through Motion. Its switches are obeyed here; a tween per spark would be hundreds.)
--   * Reduced motion or low effects: the same picture, standing still, with fewer pieces.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Assets = require(script.Parent.Assets) :: any
local Motion = require(script.Parent.Motion)
local Spec = require(script.Parent.CardFxSpec)
local TierArt = require(script.Parent.TierArt)
local Ui: any = require(script.Parent.UiKit)

local CardFx = {}

type Spark = { img: ImageLabel, i: number, size: number }
type Entry = {
	id: number, face: GuiObject, icon: GuiObject?, look: Spec.Look, seed: number, radius: number, z: number,
	built: boolean, moving: boolean, small: boolean, full: boolean,
	rays: { { img: ImageLabel, spin: number } }, motes: { Spark }, twinkles: { Spark }, blobs: { Spark },
	sheen: Frame?, wash: UIGradient?, rim: UIGradient?, glow: ImageLabel?, shoot: Frame?, petScale: UIScale?,
}

local entries: { Entry } = {}
local conn: RBXScriptConnection? = nil
local nextId, acc, sinceLook = 0, 0, 1
local STEP, LOOK_EVERY = 1 / 30, 0.25

local function still(): boolean
	return Motion.isReduced() or Motion.isLowEffects()
end

-- A picture that keeps its shape whatever the card's: sized by the card's width.
local function image(key: string, parent: Instance, size: number, tint: number, alpha: number, z: number): ImageLabel?
	local img = TierArt.image(key, parent, size, tint, z, alpha)
	if img then
		img.SizeConstraint = Enum.SizeConstraint.RelativeXX
	end
	return img
end

local function sheet(parent: Instance, name: string, colours: { number }, rotation: number, radius: number, z: number): (Frame, UIGradient)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.Active = false
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = z
	Ui.corner(f, radius)
	local g = Instance.new("UIGradient")
	g.Color = TierArt.sequence(colours)
	g.Rotation = rotation
	g.Parent = f
	f.Parent = parent
	return f, g
end

local function pose(e: Entry, t: number)
	local s, seed = e.look, e.seed
	for i, r in e.rays do
		r.img.Rotation = (t * r.spin + seed * 23 + i * 15) % 360
	end
	for _, m in e.motes do
		local x, y, a = Spec.mote(t, seed, m.i)
		m.img.Position = UDim2.fromScale(x, y)
		m.img.ImageTransparency = 1 - 0.9 * a
		m.img.Rotation = (t * 60 + m.i * 40) % 360
	end
	for _, w in e.twinkles do
		local k = Spec.twinkle(t, w.i + seed)
		w.img.ImageTransparency = 0.88 - 0.88 * k
		local d = w.size * (0.55 + 0.6 * k)
		w.img.Size = UDim2.fromScale(d, d)
		if s.sky then
			local x, y = Spec.scatter(seed, w.i)
			w.img.Position = UDim2.fromScale((x + t * 0.008 * (1 + w.i % 3)) % 1, 0.04 + 0.9 * y)
		end
	end
	for _, b in e.blobs do
		local x, y, a = Spec.mote(t * 0.55, seed + 5, b.i)
		b.img.Position = UDim2.fromScale(x, y)
		b.img.ImageTransparency = 1 - 0.42 * a
		b.img.Rotation = (t * 14 * (if b.i % 2 == 0 then 1 else -1) + b.i * 80) % 360
	end
	if e.wash then
		e.wash.Offset = Vector2.new(0, 0.5 * math.sin(t * 0.7 + seed))
		e.wash.Rotation = 90 + 24 * math.sin(t * 0.45 + seed)
	end
	if e.rim then
		e.rim.Rotation = (t / math.max(s.rimSeconds, 0.1) * 360 + seed * 40) % 360
	end
	if e.glow then
		e.glow.ImageTransparency = s.glowAlpha + (1 - s.glowAlpha) * 0.22 * (1 + math.sin(t * 1.9 + seed))
	end
	if e.sheen then
		local x = Spec.sheenAt(t, s.sheen, (seed * 0.31) % 1)
		e.sheen.Visible = x ~= nil
		if x then
			e.sheen.Position = UDim2.fromScale(x, 0.5)
		end
	end
	if e.shoot then
		local u = Spec.shoot(t, (seed * 0.57) % 1)
		e.shoot.Visible = u ~= nil
		if u then
			e.shoot.Position = UDim2.fromScale(1.1 - 1.3 * u, 0.02 + 0.5 * u)
			e.shoot.BackgroundTransparency = u * u
		end
	end
	local icon = e.icon
	if icon and e.petScale and s.pet > 0 then
		e.petScale.Scale = 1 + 0.045 * s.pet * math.sin(t * 2.1 + seed)
		icon.Rotation = 2.6 * s.pet * math.sin(t * 1.3 + seed * 1.7)
	end
end

local function build(e: Entry)
	e.built = true
	local s, face, z = e.look, e.face, e.z
	local width = face.AbsoluteSize.X
	e.small = not e.full and width > 0 and width < Spec.SMALL
	local calm = still()
	local layer = Instance.new("Frame")
	layer.Name = "Living"
	layer.BackgroundTransparency = 1
	layer.Active = false
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = z
	if not e.small then
		if s.sky then
			local f = sheet(layer, "Sky", Spec.SKY, 90, e.radius, z)
			f.BackgroundTransparency = 0.06 -- the aurora under it glows through
		elseif s.wash then
			local _, g = sheet(layer, "Wash", s.wash, 90, e.radius, z)
			e.wash = g
		end
		e.glow = if s.glowAlpha < 1 then image("glow_soft", layer, 1.25, s.glow, s.glowAlpha, z) else nil
		for i, r in s.rays do
			if calm and i > 1 then
				break
			end
			local img = image("rays_12", layer, r.size, r.colour, r.alpha, z)
			if img then
				table.insert(e.rays, { img = img, spin = r.spin })
			end
		end
		if s.sky then
			local halo = image("glow_ring", layer, 1.02, 0xB79BFF, 0.5, z)
			if halo then
				table.insert(e.rays, { img = halo, spin = -20 })
			end
		end
		if Assets.isReal(Assets.splat.id) then
			for i = 1, if calm then 0 else s.blobs do
				local c = Assets.cell(Assets.splat, (i + e.seed) % Assets.splat.count + 1)
				local size = 0.3 + 0.12 * (i % 3)
				local b = Instance.new("ImageLabel")
				b.Name = "Blob"
				b.BackgroundTransparency = 1
				b.Active = false
				b.AnchorPoint = Vector2.new(0.5, 0.5)
				b.Image = Assets.splat.id
				b.ImageRectOffset = Vector2.new(c[1], c[2])
				b.ImageRectSize = Vector2.new(c[3], c[4])
				b.ImageColor3 = Ui.rgb(if i % 2 == 0 then 0xFFD0EC else 0x8F6BFF)
				b.SizeConstraint = Enum.SizeConstraint.RelativeXX
				b.Size = UDim2.fromScale(size, size)
				b.ZIndex = z
				b.Parent = layer
				table.insert(e.blobs, { img = b, i = i, size = size })
			end
		end
		local function sparks(n: number, into: { Spark }, base: number)
			for i = 1, n do
				local size = base * (0.7 + 0.25 * (i % 3))
				local img = image("sparkle_4pt", layer, size, s.spark[(i - 1) % #s.spark + 1], 0.2, z)
				if img then
					local x, y = Spec.scatter(e.seed, i)
					img.Position = UDim2.fromScale(0.08 + 0.84 * x, 0.06 + 0.8 * y)
					table.insert(into, { img = img, i = i, size = size })
				end
			end
		end
		sparks(if calm then 0 else s.motes, e.motes, 0.1)
		sparks(if calm then math.ceil(s.twinkles / 2) else s.twinkles, e.twinkles, if s.sky then 0.1 else 0.17)
		if s.sky and not calm then
			local f, g = sheet(layer, "ShootingStar", { 0xFFFFFF, 0xCDBBFF }, 0, 2, z)
			f.AnchorPoint = Vector2.new(0, 0.5)
			f.Size = UDim2.new(0.42, 0, 0, 2)
			f.Rotation = -21
			g.Transparency = NumberSequence.new(0, 1)
			e.shoot = f
		end
	end
	if s.sheen > 0 and not calm then
		local f = Instance.new("Frame")
		f.Name = "Sheen"
		f.BorderSizePixel = 0
		f.Active = false
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.Size = UDim2.fromScale(0.34, 1.7)
		f.Rotation = 18
		f.Visible = false
		f.ZIndex = z + 2 -- over the pet: light passes across the whole card
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = f
		f.Parent = face
		e.sheen = f
	end
	if s.rim then
		-- inside the ink outline, which stays what it is on every card
		local f = Instance.new("Frame")
		f.Name = "Rim"
		f.BackgroundTransparency = 1
		f.Active = false
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(1, -7, 1, -7)
		f.ZIndex = z + 3
		Ui.corner(f, math.max(e.radius - 3, 2))
		local st = Ui.stroke(f, if e.small then 2 elseif s.rank >= 6 then 4 else 3, 0xFFFFFF)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local g = Instance.new("UIGradient")
		g.Color = TierArt.sequence(s.rim)
		g.Parent = st
		e.rim = g
		f.Parent = face
	end
	if e.icon and s.pet > 0 and not calm then
		local u = Instance.new("UIScale")
		u.Name = "Living"
		u.Parent = e.icon
		e.petScale = u
	end
	layer.Parent = face
	pose(e, e.seed * 3.7)
end

-- On the screen, and inside whatever scrolls it.
local function onScreen(face: GuiObject, view: Vector2): boolean
	local p, s = face.AbsolutePosition, face.AbsoluteSize
	if s.X < 2 or p.X > view.X or p.Y > view.Y or p.X + s.X < 0 or p.Y + s.Y < -60 then
		return false
	end
	local scroll = face:FindFirstAncestorWhichIsA("ScrollingFrame")
	if scroll then
		local sp, ss = scroll.AbsolutePosition, scroll.AbsoluteSize
		if p.Y > sp.Y + ss.Y or p.Y + s.Y < sp.Y or p.X > sp.X + ss.X or p.X + s.X < sp.X then
			return false
		end
	end
	return Motion.isShown(face)
end

local function form(view: Vector2): string
	local short = math.min(view.X, view.Y)
	return if short < 500 then "phone" elseif short < 900 and game:GetService("UserInputService").TouchEnabled then "tablet" else "desktop"
end

local function lookAgain()
	for i = #entries, 1, -1 do
		if entries[i].face.Parent == nil then
			entries[i] = entries[#entries]
			entries[#entries] = nil
		end
	end
	local cam = Workspace.CurrentCamera
	local view = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local seen: { { id: number, rank: number, entry: Entry } } = {}
	for _, e in entries do
		e.moving = false
		if onScreen(e.face, view) then
			table.insert(seen, { id = e.id, rank = e.look.rank, entry = e })
		end
	end
	local go = Spec.pick(seen :: any, Spec.cap(form(view)))
	local calm = still()
	for _, v in seen do
		local e = v.entry
		if not e.built then
			build(e)
		end
		e.moving = go[e.id] == true and not calm
	end
end

local function step(dt: number)
	sinceLook += dt
	if sinceLook >= LOOK_EVERY then
		sinceLook = 0
		lookAgain()
		if #entries == 0 and conn then
			conn:Disconnect()
			conn = nil
			return
		end
	end
	acc += dt
	if acc < STEP then
		return
	end
	acc = 0
	local t = os.clock()
	for _, e in entries do
		if e.moving and e.face.Parent then
			pose(e, t)
		end
	end
end

-- face: the card's clipped face. icon: the pet's picture on it. z: the layer the background art belongs on.
-- full: draw everything however small it is now (a card that is still growing).
function CardFx.attach(face: GuiObject, icon: GuiObject?, rarity: string, z: number, radius: number, full: boolean?)
	local look = Spec.look(rarity)
	if look.rank <= 1 then
		return
	end
	nextId += 1
	table.insert(entries, {
		id = nextId, face = face, icon = icon, look = look, seed = nextId % 97, radius = radius, z = z,
		built = false, moving = false, small = false, full = full == true, rays = {}, motes = {}, twinkles = {}, blobs = {},
	} :: Entry)
	sinceLook = LOOK_EVERY -- drawn on the next frame, not a quarter of a second later
	if not conn then
		conn = RunService.Heartbeat:Connect(step)
	end
end

-- For checks: how many cards are known and how many are moving.
function CardFx.stats(): (number, number)
	local n = 0
	for _, e in entries do
		if e.moving then
			n += 1
		end
	end
	return #entries, n
end

return CardFx
