--!strict
-- Pass 9: gentle cloud wisps under the islands. Between an island's underside and the voxel cloud bank far below
-- (Ambient/IslandLighting), big soft puffs drift slowly, so the islands sit in cloud instead of over a gap. Only the
-- nearest islands to the camera carry them (Config.Fx.underClouds), each a standing ambient load in the shared
-- budget; off on Low effects. Client-only and cosmetic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxAmbientModel = require(script.Parent.FxAmbientModel)

local Islands = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Islands")) :: any

local U = FxKit.cfg.underClouds
local HUB = "Home"

local FxClouds = {}

type Bank = { id: string, centre: Vector3, half: number, part: Part?, stream: any? }

local banks: { Bank } = {}

local function rate(): number
	if U.lowOff and FxKit.low() then
		return 0
	end
	return U.rate[FxKit.form()] or U.rate.phone
end

local function stop(b: Bank)
	if b.stream then
		b.stream.stop()
		b.stream = nil
	end
	local p = b.part
	if p then
		b.part = nil
		task.delay(U.spec.life[2], function()
			p:Destroy()
		end)
	end
end

local function start(b: Bank, sx: number, sz: number)
	local p = FxKit.quietPart("FxUnderCloud_" .. b.id)
	p.Size = Vector3.new(sx, U.height, sz)
	p.CFrame = CFrame.new(b.centre)
	p.Parent = FxKit.folder()
	local s = FxKit.stream(p, U.spec, rate(), "under:" .. b.id, "ambient")
	s.emitter.Shape = Enum.ParticleEmitterShape.Box
	s.emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	s.emitter.LightInfluence = 1 -- the island's own light tints them (gold at Candy's dusk, grey under Storm)
	b.part = p
	b.stream = s
end

local sizes: { [string]: { number } } = {}

local function step()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local cp = cam.CFrame.Position
	local cands = {}
	for i, b in banks do
		-- distance from the camera to the bank's footprint edge, flat
		local flat = Vector3.new(cp.X - b.centre.X, 0, cp.Z - b.centre.Z).Magnitude
		table.insert(cands, { key = i, d = math.max(0, flat - b.half) })
	end
	local keep: { [number]: boolean } = {}
	if rate() > 0 then
		for _, i in FxAmbientModel.nearest(cands, U.range, U.islands) do
			keep[i] = true
		end
	end
	for i, b in banks do
		if keep[i] and not b.stream then
			local sz = sizes[b.id]
			start(b, sz[1], sz[2])
		elseif keep[i] and b.stream then
			b.stream.setRate(rate())
		elseif not keep[i] and b.stream then
			stop(b)
		end
	end
end

function FxClouds.start()
	for _, isl in Islands do
		local x, y, z, sx, sz = FxAmbientModel.underCloudBox(isl, U, isl.id == HUB)
		table.insert(banks, { id = isl.id, centre = Vector3.new(x, y, z), half = math.max(sx, sz) * 0.5, part = nil, stream = nil })
		sizes[isl.id] = { sx, sz }
	end
	task.spawn(function()
		while true do
			local ok, err = pcall(step)
			if not ok then
				warn("Fx under-clouds: " .. tostring(err))
			end
			task.wait(1)
		end
	end)
end

return FxClouds
