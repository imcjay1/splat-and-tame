--!strict
-- Pen visual effects: the floating coin, footstep puffs, wing trails, rarity sparkles, hearts and paint splats
-- when two pets meet, and the soft shadow under a flyer. Particles all go through FxKit, so they share the
-- game's live-particle budget and simply do not show when it is full. Local to this client and cosmetic.

local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any
local PenPose = require(script.Parent.PenPose)

local Icons7 = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local PenFx = {}

local MAX_COINS = 14
local MAX_HEARTS = 3
local MAX_SHADOWS = 10
local HEART_TIME = 1.1
local INK = Color3.fromRGB(27, 27, 47)
local DUST = Color3.fromRGB(232, 220, 192)
local PINK = Color3.fromRGB(255, 105, 160)

local DUST_SPEC = { tex = "vfx_smoke_puff", size = { 0.45, 1.3 }, alpha = { 0.4, 1 }, life = { 0.3, 0.5 }, speed = { 1, 3 }, spread = 80, drag = 4 }
local TRAIL_SPEC = { tex = "sparkle_4pt", size = { 0.45, 0 }, alpha = { 0.15, 1 }, life = { 0.4, 0.7 }, speed = { 0.2, 0.8 }, light = 0.8 }
local SPARK_SPEC = { tex = "sparkle_4pt", size = { 0.6, 0 }, alpha = { 0, 1 }, life = { 0.5, 0.9 }, speed = { 2, 5 }, light = 1 }
local SPLAT_SPEC = { tex = "vfx_splat_burst", size = { 0.6, 1.2 }, alpha = { 0, 1 }, life = { 0.35, 0.55 }, speed = { 1, 3 }, spread = 70 }
local DROP_SPEC = { tex = "vfx_paint_droplet", size = { 0.4, 0.1 }, alpha = { 0, 0.6 }, life = { 0.4, 0.7 }, speed = { 5, 9 }, spread = 60, accel = { 0, -30, 0 } }

local function anchorPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	return p
end

------------------------------------------------------------------------ coins
-- A coin and the pet's rate ("+3/s"), sized in studs so a far pen reads as a patter of small coins, not a wall of
-- text. The number takes the pet's luck tier colour, so better pets are seen to pay more.
type Coin = { part: Part, label: TextLabel, stroke: UIStroke, icon: ImageLabel, tint: UIGradient, scale: UIScale, gui: BillboardGui, t: number, base: Vector3, busy: boolean }
local coins: { Coin } = {}
local NEAR = 24 -- studs
local COIN_RATE = 0.6 -- the curve is 0.9 s long: up for 1.5 s, long enough to read
local COIN_W, COIN_H = 7, 2 -- studs

local function seq(...: number): ColorSequence
	local pts = {}
	local hexes = { ... }
	for i, h in hexes do
		table.insert(pts, ColorSequenceKeypoint.new((i - 1) / (#hexes - 1), Color3.fromHex(string.format("%06x", h))))
	end
	return ColorSequence.new(pts)
end
local TIER_TEXT: { [string]: ColorSequence } = {
	Normal = seq(0xFFFFFF, 0xFFE9A0),
	Gold = seq(0xFFF6B8, 0xFFB800),
	Rainbow = seq(0xFF6B6B, 0xFFD84D, 0x5BE58A, 0x59B8FF, 0xC67BFF),
	Cosmic = seq(0xE9DDFF, 0x9A7BFF),
}

local function newCoin(): Coin
	local part = anchorPart("PenCoin")
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(COIN_W, COIN_H)
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Enabled = false
	gui.Adornee = part
	gui.Parent = part
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.Position = UDim2.fromScale(0.5, 0.5)
	row.Size = UDim2.fromScale(0.86, 0.8)
	row.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = row
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Image = Icons7.ids.coin
	icon.Size = UDim2.fromScale(1, 1)
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Parent = row
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.3, 0.04)
	label.Size = UDim2.fromScale(0.7, 0.92)
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = row
	local tint = Instance.new("UIGradient")
	tint.Rotation = 90
	tint.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = INK
	stroke.Parent = label
	return { part = part, label = label, stroke = stroke, icon = icon, tint = tint, scale = scale, gui = gui, t = 0, base = Vector3.zero, busy = false }
end

-- Shows a floating coin and `text` above worldPos. Returns false when every slot is busy (the cap).
function PenFx.coin(worldPos: Vector3, text: string, tier: string?): boolean
	local c: Coin? = nil
	for _, k in coins do
		if not k.busy then
			c = k
			break
		end
	end
	if not c and #coins < MAX_COINS then
		c = newCoin()
		table.insert(coins, c)
	end
	if not c then
		return false
	end
	c.busy, c.t, c.base = true, 0, worldPos
	c.label.Text = text
	c.tint.Color = TIER_TEXT[tier or "Normal"] or TIER_TEXT.Normal
	c.tint.Rotation = if tier == "Rainbow" then 0 else 90
	c.part.CFrame = CFrame.new(worldPos)
	c.part.Parent = Workspace
	c.gui.Enabled = true
	return true
end

------------------------------------------------------------------------ particles
-- Footsteps and trails are the first thing to give way (ambient); the one-off moments rank with rewards.
function PenFx.puff(feet: Vector3)
	FxKit.burst(feet + Vector3.new(0, 0.2, 0), DUST_SPEC, 2, { colour = DUST, priority = "ambient" })
end

function PenFx.trail(at: Vector3, tint: Color3, count: number)
	FxKit.burst(at, TRAIL_SPEC, count, { colour = tint, priority = "ambient" })
end

function PenFx.sparkle(at: Vector3, tint: Color3, count: number)
	FxKit.burst(at, SPARK_SPEC, count, { colour = tint, priority = "reward" })
end

-- Landing: a dust ring at the feet and a small sparkle above.
function PenFx.land(feet: Vector3, radius: number, height: number, tint: Color3?, low: boolean)
	FxKit.burst(feet + Vector3.new(0, 0.3, 0), DUST_SPEC, if low then 5 else 12, { colour = DUST, priority = "reward", radius = radius * 0.7 })
	if not low then
		PenFx.sparkle(feet + Vector3.new(0, height * 0.5, 0), tint or Color3.fromRGB(255, 243, 176), 6)
	end
end

function PenFx.splat(at: Vector3, paint: Color3)
	FxKit.burst(at, SPLAT_SPEC, 3, { colour = paint, priority = "reward" })
	FxKit.burst(at, DROP_SPEC, 6, { colour = paint, priority = "reward" })
end

------------------------------------------------------------------------ hearts
-- Drawn from two circles and a turned square: there is no heart texture, and a text glyph can render as an emoji.
type Heart = { part: Part, gui: BillboardGui, pieces: { Frame }, t: number, base: Vector3, busy: boolean }
local hearts: { Heart } = {}

local function newHeart(): Heart
	local part = anchorPart("PenHeart")
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Adornee = part
	gui.Parent = part
	local pieces: { Frame } = {}
	local function piece(x: number, y: number, size: number, round: boolean, turn: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(size, size)
		f.Rotation = turn
		f.BorderSizePixel = 0
		f.BackgroundColor3 = PINK
		f.Parent = gui
		if round then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = f
		end
		table.insert(pieces, f)
	end
	piece(0.5, 0.56, 0.5, false, 45)
	piece(0.32, 0.38, 0.5, true, 0)
	piece(0.68, 0.38, 0.5, true, 0)
	return { part = part, gui = gui, pieces = pieces, t = 0, base = Vector3.zero, busy = false }
end

function PenFx.heart(at: Vector3)
	local h: Heart? = nil
	for _, k in hearts do
		if not k.busy then
			h = k
			break
		end
	end
	if not h and #hearts < MAX_HEARTS then
		h = newHeart()
		table.insert(hearts, h)
	end
	if h then
		h.busy, h.t, h.base = true, 0, at
		h.part.CFrame = CFrame.new(at)
		h.gui.Size = UDim2.fromScale(0.1, 0.1)
		h.part.Parent = Workspace
		h.gui.Enabled = true
	end
end

------------------------------------------------------------------------ shadows
local shadowCount = 0

-- A flat dark disc for under a flyer, or nil when enough are out.
function PenFx.newShadow(): Part?
	if shadowCount >= MAX_SHADOWS then
		return nil
	end
	shadowCount += 1
	local p = anchorPart("PenShadow")
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.SmoothPlastic
	p.Color = INK
	p.Parent = FxKit.folder()
	return p
end

-- Higher up, the shadow is smaller and fainter.
function PenFx.placeShadow(p: Part, ground: Vector3, radius: number, height: number)
	local k = math.clamp(1 - height / 18, 0.3, 1)
	local d = radius * 1.5 * k
	p.Size = Vector3.new(0.05, d, d)
	p.Transparency = 0.9 - 0.25 * k
	p.CFrame = CFrame.new(ground + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.pi / 2)
end

function PenFx.freeShadow(p: Part)
	shadowCount = math.max(0, shadowCount - 1)
	p:Destroy()
end

------------------------------------------------------------------------ frame step
function PenFx.step(dt: number)
	local cam = Workspace.CurrentCamera
	for _, c in coins do
		if c.busy then
			c.t += dt * COIN_RATE
			if c.t >= PenPose.COIN_TOTAL then
				c.busy = false
				c.gui.Enabled = false
				c.part.Parent = nil
			else
				local rise, alpha, scale = PenPose.coin(c.t)
				c.part.CFrame = CFrame.new(c.base + Vector3.new(0, rise * 0.7, 0))
				c.label.TextTransparency = alpha
				c.stroke.Transparency = alpha
				c.icon.ImageTransparency = alpha
				c.scale.Scale = scale
				-- never bigger on screen than it is at NEAR studs: up close it would cover the pet
				local k = if cam then math.min(1, (cam.CFrame.Position - c.base).Magnitude / NEAR) else 1
				c.gui.Size = UDim2.fromScale(COIN_W * k, COIN_H * k)
			end
		end
	end
	for _, h in hearts do
		if h.busy then
			h.t += dt
			local u = h.t / HEART_TIME
			if u >= 1 then
				h.busy = false
				h.gui.Enabled = false
				h.part.Parent = nil
			else
				local size = 1.4 * math.min(1, u * 5)
				h.gui.Size = UDim2.fromScale(size, size)
				h.part.CFrame = CFrame.new(h.base + Vector3.new(math.sin(u * 9) * 0.25, u * 2.2, 0))
				local fade = math.clamp((u - 0.6) / 0.4, 0, 1)
				for _, f in h.pieces do
					f.BackgroundTransparency = fade
				end
			end
		end
	end
end

return PenFx
