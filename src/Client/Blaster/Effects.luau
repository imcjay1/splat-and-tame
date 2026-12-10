--!strict
-- Client-only paint visuals: projectile, splat, tame pop and bubble sparkle. Pooled, cheap, and
-- halved in low-effects mode. No gameplay lives here.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local AimAssist = require(script.Parent.AimAssist)
local StateView = require(script.Parent.StateView)
local Sfx = require(script.Parent.Sfx)

local Effects = {}

local PROJECTILE_SPEED = 260 -- studs per second
local MAX_ACTIVE = 40
local POOL_CAP = 40

type Projectile = { part: Part, from: Vector3, to: Vector3, t0: number, dur: number, colour: Color3 }
type Puff = { part: Part, emitter: ParticleEmitter, t0: number }

local folder: Folder
local projectiles: { Projectile } = {}
local projectilePool: { Part } = {}
local puffs: { Puff } = {}
local puffPool: { Puff } = {}
local started = false

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end
Effects.colour3 = colour3

local function newProjectilePart(): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * 0.7
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

local function newPuff(): Puff
	local p = Instance.new("Part")
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.25, 0.5)
	e.Speed = NumberRange.new(8, 18)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -25, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	e.LightEmission = 0.6
	e.Parent = p
	return { part = p, emitter = e, t0 = 0 }
end

local function burst(at: Vector3, colour: Color3, count: number)
	local puff = table.remove(puffPool) or newPuff()
	puff.part.Position = at
	puff.emitter.Color = ColorSequence.new(colour)
	puff.part.Parent = folder
	puff.emitter:Emit(AimAssist.particleCount(count, StateView.lowEffects()))
	puff.t0 = os.clock()
	table.insert(puffs, puff)
end

-- Fired locally at once (prediction) and from ShotFx for other players.
function Effects.shoot(origin: Vector3, hitPos: Vector3, colourHex: number)
	if #projectiles >= MAX_ACTIVE then
		return
	end
	local part = table.remove(projectilePool) or newProjectilePart()
	local colour = colour3(colourHex)
	part.Color = colour
	part.Position = origin
	part.Parent = folder
	local dist = (hitPos - origin).Magnitude
	table.insert(projectiles, { part = part, from = origin, to = hitPos, t0 = os.clock(), dur = math.max(0.04, dist / PROJECTILE_SPEED), colour = colour })
end

-- Celebration burst when no UI cinematic exists. rank is the rarity rank (1..7).
function Effects.pop(at: Vector3, colourHex: number, rank: number)
	burst(at, colour3(colourHex), 10 + rank * 8)
end

local function sparkle(bubble: BasePart)
	local colour = bubble:GetAttribute("Colour")
	local e = Instance.new("ParticleEmitter")
	e.Rate = if StateView.lowEffects() then 12 else 28
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(1, 4)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	e.LightEmission = 0.7
	e.Color = ColorSequence.new(if type(colour) == "number" then colour3(colour) else Color3.new(1, 1, 1))
	e.Parent = bubble
end

local function step()
	local now = os.clock()
	local i = 1
	while i <= #projectiles do
		local p = projectiles[i]
		local a = (now - p.t0) / p.dur
		if a >= 1 then
			burst(p.to, p.colour, 10)
			p.part.Parent = nil
			if #projectilePool < POOL_CAP then
				table.insert(projectilePool, p.part)
			else
				p.part:Destroy()
			end
			projectiles[i] = projectiles[#projectiles]
			projectiles[#projectiles] = nil
		else
			p.part.Position = p.from:Lerp(p.to, a)
			i += 1
		end
	end
	-- emitters finish on their own; recycle the part once its particles are gone
	i = 1
	while i <= #puffs do
		local p = puffs[i]
		if now - p.t0 > 0.8 then
			p.part.Parent = nil
			if #puffPool < POOL_CAP then
				table.insert(puffPool, p)
			else
				p.part:Destroy()
			end
			puffs[i] = puffs[#puffs]
			puffs[#puffs] = nil
		else
			i += 1
		end
	end
end

function Effects.start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "BlasterEffects"
	folder.Parent = Workspace
	RunService.RenderStepped:Connect(step)

	-- bubble sparkle on the server's tame bubbles
	task.spawn(function()
		local bubbles = Workspace:WaitForChild("CreatureBubbles", 60)
		if not bubbles then
			return
		end
		local function check(d: Instance)
			if d:IsA("BasePart") and d.Name == "TameBubble" then
				sparkle(d)
				Sfx.play("bubbleLaunch", d.Position, 0.8, 0)
			end
		end
		for _, d in bubbles:GetDescendants() do
			check(d)
		end
		bubbles.DescendantAdded:Connect(check)
	end)
end

return Effects
