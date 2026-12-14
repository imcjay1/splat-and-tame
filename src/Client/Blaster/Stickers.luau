--!strict
-- Paint stickers (spec 6.1): a flat splat laid on a creature where it was hit (at most 6 per creature,
-- the oldest recycled, fading 2.5 s after the last hit, cleared when the creature is tamed or flees) and on
-- terrain where a shot missed (lasts 6 s, fades over 1 s). One global cap per device class (phone 30,
-- tablet 50, desktop 80, lowEffects 12). Pooled: a sticker is a 0.05-stud Part with a Decal; with no decal
-- image uploaded yet it falls back to a flat round Part in the paint colour.
--
-- Creature stickers follow their hit part with a stored offset each frame instead of a weld, so there is
-- no client physics on a part the server moves by CFrame.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local VfxMath = require(script.Parent.VfxMath)
local JuiceMath = require(script.Parent.JuiceMath)

local ReplicatedStorageS = game:GetService("ReplicatedStorage")
local FB = (require(ReplicatedStorageS:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any).feedback

-- Pass 9: splats build up as the paint bar fills (JuiceMath.stickersFor: 2 on a fresh creature up to 6 on a phone,
-- 10 on PC), grow with it, and stay while the creature still carries paint.
local function paintOf(model: Model?): number
	if not model then
		return 0
	end
	return JuiceMath.clamp01(model:GetAttribute("Paint"))
end

local Stickers = {}

local MAX_PER_CREATURE = 10 -- pass 9: hard ceiling; the live cap follows paint and device (JuiceMath.stickersFor)
local THICK = 0.05

type Sticker = {
	part: Part,
	decal: Decal,
	kind: string, -- "creature" | "ground"
	born: number,
	size: number,
	host: BasePart?,
	offset: CFrame?,
	model: Model?,
}

local folder: Folder
local live: { Sticker } = {}
local pool: { Sticker } = {}
local byModel: { [Model]: { Sticker } } = {}
local lastHit: { [Model]: number } = {}
local started = false

local DECAL_KEYS = { "vfx_splat_decal_1", "vfx_splat_decal_2", "vfx_splat_decal_3", "vfx_splat_decal_4" }

local function make(): Sticker
	local p = Instance.new("Part")
	p.Name = "Sticker"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Front
	d.Parent = p
	return { part = p, decal = d, kind = "ground", born = 0, size = 1 }
end

local function recycle(s: Sticker)
	s.part.Parent = nil
	s.host, s.offset, s.model = nil, nil, nil
	if #pool < 100 then
		table.insert(pool, s)
	else
		s.part:Destroy()
	end
end

local function remove(s: Sticker)
	local i = table.find(live, s)
	if i then
		live[i] = live[#live]
		live[#live] = nil
	end
	local m = s.model
	if m then
		local list = byModel[m]
		if list then
			local j = table.find(list, s)
			if j then
				table.remove(list, j)
			end
			if #list == 0 then
				byModel[m] = nil
			end
		end
	end
	recycle(s)
end

local function evictOldest(count: number)
	for _ = 1, count do
		local stamps: { number } = {}
		for _, s in live do
			table.insert(stamps, s.born)
		end
		local idx = VfxMath.oldest(stamps)
		if not idx then
			return
		end
		remove(live[idx])
	end
end

local function place(s: Sticker, pos: Vector3, normal: Vector3, colour: Color3, size: number, rotation: number, rng01: number)
	-- Front face (-Z) looks along the normal; the fallback disc is a cylinder whose axis is X
	local useDecal = false
	local key = DECAL_KEYS[1 + math.floor(rng01 * #DECAL_KEYS * 0.9999)]
	local id = (FxAssets :: any)[key]
	if type(id) == "string" and id ~= "" then
		useDecal = true
	end
	local base = CFrame.lookAt(pos + normal * 0.03, pos + normal * 1.03) * CFrame.Angles(0, 0, rotation)
	if useDecal then
		s.part.Shape = Enum.PartType.Block
		s.part.Transparency = 1
		s.decal.Texture = id
		s.decal.Color3 = colour
		s.decal.Transparency = 0
		s.part.Size = Vector3.new(size, size, THICK)
		s.decal.Parent = s.part
	else
		s.part.Shape = Enum.PartType.Cylinder
		s.part.Color = colour
		s.part.Transparency = 0.05
		s.part.Size = Vector3.new(THICK, size, size)
		s.decal.Parent = nil
		base = base * CFrame.Angles(0, math.rad(90), 0)
	end
	s.part.CFrame = base
	s.size = size
end

local function setAlpha(s: Sticker, a: number)
	if s.decal.Parent then
		s.decal.Transparency = a
	else
		s.part.Transparency = 0.05 + 0.95 * a
	end
end

local function setSize(s: Sticker, k: number)
	local v = s.size * k
	if s.decal.Parent then
		s.part.Size = Vector3.new(v, v, THICK)
	else
		s.part.Size = Vector3.new(THICK, v, v)
	end
end

local function acquire(): Sticker
	local cap = VfxMath.stickerCap(FxSettings.form(), FxSettings.low())
	evictOldest(VfxMath.evictCount(#live, 1, cap))
	local s = table.remove(pool) or make()
	s.born = os.clock()
	return s
end

-- A splat stuck to a creature at the hit point. model: the creature's model (for the per-creature cap,
-- the fade timer and clearing); scale from the model attribute or 1.
function Stickers.onCreature(hitPart: BasePart, pos: Vector3, normal: Vector3, colour: Color3, model: Model?, rng01: number)
	if FxSettings.low() and model == nil then
		return
	end
	local scale = 1
	if model then
		local ok, sc = pcall(function()
			return model:GetScale()
		end)
		if ok and type(sc) == "number" then
			scale = sc
		end
		lastHit[model] = os.clock()
		local list = byModel[model]
		local perCreature = math.min(MAX_PER_CREATURE, JuiceMath.stickersFor(paintOf(model), FxSettings.form(), FB))
		while list and #list >= perCreature and #list > 0 do
			local stamps: { number } = {}
			for _, s in list do
				table.insert(stamps, s.born)
			end
			local idx = VfxMath.oldest(stamps)
			if not idx then
				break
			end
			remove(list[idx])
		end
	end
	local s = acquire()
	s.kind = "creature"
	s.model = model
	s.host = hitPart
	place(s, pos, normal, colour, VfxMath.stickerSize(rng01, scale) * JuiceMath.stickerScale(paintOf(model), FB.stickerGrowth), (rng01 * 7.13) % (math.pi * 2), rng01)
	s.offset = hitPart.CFrame:ToObjectSpace(s.part.CFrame)
	setSize(s, 0.4)
	s.part.Parent = folder
	table.insert(live, s)
	if model then
		local list = byModel[model]
		if not list then
			list = {}
			byModel[model] = list
		end
		table.insert(list, s)
	end
end

-- A splat on terrain or a world part where a shot missed.
function Stickers.onGround(pos: Vector3, normal: Vector3, colour: Color3, rng01: number)
	local s = acquire()
	s.kind = "ground"
	s.model = nil
	s.host, s.offset = nil, nil
	place(s, pos, normal, colour, VfxMath.groundStickerSize(rng01), (rng01 * 5.31) % (math.pi * 2), rng01)
	setSize(s, 0.4)
	s.part.Parent = folder
	table.insert(live, s)
end

-- Cleared when the creature is tamed or flees.
function Stickers.clearCreature(model: Model)
	local list = byModel[model]
	if list then
		for _, s in table.clone(list) do
			remove(s)
		end
	end
	lastHit[model] = nil
end

local function step()
	local now = os.clock()
	local i = 1
	while i <= #live do
		local s = live[i]
		local age = now - s.born
		local dead = false
		if s.kind == "ground" then
			setAlpha(s, VfxMath.groundFade(age))
			dead = VfxMath.groundDead(age)
		else
			local host = s.host
			local m = s.model
			if not host or not host.Parent or (m ~= nil and not m.Parent) then
				dead = true
			else
				local since = JuiceMath.stickerAge(now - (if m then (lastHit[m] or s.born) else s.born), paintOf(m))
				local a = VfxMath.stickerFade(since)
				setAlpha(s, a)
				dead = a >= 1
				if s.offset then
					s.part.CFrame = host.CFrame * s.offset
				end
			end
		end
		if age < 0.13 then
			setSize(s, VfxMath.stickerPop(age))
		end
		if dead then
			remove(s) -- swaps the last element into slot i, so do not advance
		else
			i += 1
		end
	end
end

function Stickers.start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "BlasterStickers"
	folder.Parent = Workspace
	RunService.RenderStepped:Connect(step)
end

return Stickers
