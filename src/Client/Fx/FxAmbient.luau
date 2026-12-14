--!strict
-- Camera-local island ambience (pass 4 layers, pass 9 additions): Meadow pollen, fireflies at dusk and petals;
-- Candy sugar sparkles and floating sprinkles; Crystal snow glints, drifting ice motes and floating shards; Storm
-- rain sheets, wind streaks and distant lightning; the hub's fireflies (a few by day, the swarm at dusk). Everything spawns in one box that follows the camera, so nothing is
-- simulated away from the player. Each layer is a standing load in the shared budget (ambient is the lowest
-- priority and is squeezed first). Islands crossfade; Low effects drops lowOff layers and cuts the rest.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxAmbientModel = require(script.Parent.FxAmbientModel)

local Cfg = FxKit.cfg
local A = Cfg.ambient
local player = Players.LocalPlayer

local FxAmbient = {}

type Layer = { island: string, spec: any, stream: any, weight: number }

local box: Part? = nil
local layers: { Layer } = {}
local current: string? = nil

local function ensureBox(): Part
	if box and box.Parent then
		return box
	end
	local p = FxKit.quietPart("FxAmbientBox")
	p.Size = Vector3.new(A.box.x, A.box.y, A.box.z)
	p.Parent = FxKit.folder()
	box = p
	return p
end

local function build()
	local b = ensureBox()
	for island, list in A.islands do
		for _, spec in list do
			local s = table.clone(spec)
			if spec.dir then
				-- directional layers (rain sheets, wind) blow along `dir`: aim the box face that way
				s.spread = 4
			end
			local key = "ambient:" .. island .. ":" .. spec.id
			local stream = FxKit.stream(b, s, 0, key, "ambient", nil)
			local e = stream.emitter
			e.Name = "FxAmb_" .. island .. "_" .. spec.id
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			if spec.dir then
				-- EmissionDirection is a face of the box; velocity direction comes from the acceleration-free
				-- speed along it. Rain falls from the top face downwards, wind blows along the box's X.
				e.EmissionDirection = if spec.dir[2] < -0.5 then Enum.NormalId.Bottom else Enum.NormalId.Right
				local sp = (spec.speed[1] + spec.speed[2]) * 0.5
				e.Acceleration = Vector3.new(spec.dir[1] * sp * 0.4, 0, spec.dir[3] * sp * 0.4)
			end
			table.insert(layers, { island = island, spec = spec, stream = stream, weight = 0 })
		end
	end
end

local function legacyRunning(): boolean
	return Workspace:FindFirstChild("AmbientBox") ~= nil
end

-- The island the CAMERA is on (shared rule with the older Ambient layer: Ambient/IslandResolve.particleIsland),
-- never a stale CurrentStage: nothing from an island leaks onto another, the hub gets only its own "Home"
-- layers and open sky between islands gets none.
local AmbientFolder = script.Parent.Parent:WaitForChild("Ambient")
local IslandResolve = require(AmbientFolder:WaitForChild("IslandResolve")) :: any
local AmbientZone = require(AmbientFolder:WaitForChild("AmbientZone")) :: any

local function islandNow(): string?
	local cam = Workspace.CurrentCamera
	local p = if cam then cam.CFrame.Position else Vector3.zero
	local id = IslandResolve.particleIsland(player:GetAttribute("CurrentStage"), p.X, p.Y, p.Z, AmbientZone.islands,
		AmbientZone.stagesById)
	return if id and A.islands[id] then id else nil
end

---------------------------------------------------------------- distant lightning
local rng = Random.new()
local nextStrikeAt = 0
local glowPart: Part? = nil
local glowLight: PointLight? = nil

local function strike()
	local L = A.lightning
	local cam = Workspace.CurrentCamera
	if not cam or FxKit.reduced() then
		return
	end
	local ang = rng:NextNumber(0, math.pi * 2)
	local dist = rng:NextNumber(L.distance[1], L.distance[2])
	local camPos = cam.CFrame.Position
	local top = camPos + Vector3.new(math.cos(ang) * dist, rng:NextNumber(L.height[1], L.height[2]), math.sin(ang) * dist)
	local len = rng:NextNumber(L.length[1], L.length[2])
	local bottom = top + Vector3.new(rng:NextNumber(-20, 20), -len, rng:NextNumber(-20, 20))
	local bolt: FxKit.BeamRig? = nil
	if not FxKit.low() then
		bolt = FxKit.beam(top, bottom, "amb_lightning_bolt", ColorSequence.new(Color3.fromRGB(235, 242, 255)), L.width, L.width * 0.6, 1)
		local b = bolt :: FxKit.BeamRig
		b.beam.Segments = 6
		b.beam.CurveSize0 = rng:NextNumber(-20, 20)
		b.beam.CurveSize1 = rng:NextNumber(-20, 20)
	end
	-- a soft glow in the clouds (no screen flash: the older Ambient owns the close strike)
	local gp = glowPart
	if not gp then
		gp = FxKit.quietPart("FxCloudGlow")
		local l = Instance.new("PointLight")
		l.Shadows = false
		l.Color = Color3.fromRGB(200, 215, 255)
		l.Parent = gp
		gp.Parent = FxKit.folder()
		glowPart = gp
		glowLight = l
	end
	(gp :: Part).CFrame = CFrame.new(top)
	local light = glowLight :: PointLight
	light.Range = L.glowRange
	FxKit.every(function(_dt, age)
		local g = FxAmbientModel.strikeGlow(age, L, FxKit.reduced())
		light.Brightness = L.glow * g
		if bolt then
			bolt.beam.Enabled = g > 0.3
		end
		if age > L.time + L.flickerAt + 0.05 then
			light.Brightness = 0
			if bolt then
				FxKit.releaseBeam(bolt)
			end
			return false
		end
		return true
	end)
end

---------------------------------------------------------------- loops
local function followCamera()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local b = ensureBox()
	local cf = cam.CFrame
	local look = cf.LookVector
	local x, y, z = FxAmbientModel.boxCentre(cf.Position.X, cf.Position.Y, cf.Position.Z, look.X, look.Z, A.box)
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local centre = Vector3.new(x, y, z)
	b.CFrame = CFrame.lookAt(centre, centre + flat)
end

local function updateRates(dt: number)
	local now = islandNow()
	current = now
	local form = FxKit.form()
	local low = FxKit.low()
	local dusk = FxAmbientModel.duskWeight(Lighting.ClockTime, A.dusk)
	local legacy = legacyRunning()
	for _, l in layers do
		-- leaving islands stop at once (the box already hangs over the new place); arriving ones fade in
		l.weight = if l.island == now then FxAmbientModel.fade(l.weight, 1, dt, A.crossfade) else 0
		local rate = FxAmbientModel.layerRate(A, l.spec, form, low, 1, dusk, legacy, l.weight)
		-- FxKit.stream applies the Low-effects ambient scale itself, so pass lowAmbient = 1 above
		l.stream.setRate(rate)
	end
end

function FxAmbient.island(): string?
	return current
end

function FxAmbient.start()
	build()
	task.spawn(function()
		local acc = 0
		while true do
			local dt = task.wait(A.follow)
			local ok, err = pcall(followCamera)
			if not ok then
				warn("Fx ambient follow: " .. tostring(err))
			end
			acc += dt
			if acc >= 0.25 then
				pcall(updateRates, acc)
				acc = 0
				if current == "Storm" then
					local t = os.clock()
					if nextStrikeAt == 0 then
						nextStrikeAt = t + FxAmbientModel.nextStrike(function()
							return rng:NextNumber()
						end, A.lightning)
					elseif t >= nextStrikeAt then
						pcall(strike)
						nextStrikeAt = t + FxAmbientModel.nextStrike(function()
							return rng:NextNumber()
						end, A.lightning)
					end
				else
					nextStrikeAt = 0
				end
			end
		end
	end)
end

return FxAmbient
