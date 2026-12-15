--!strict
-- Pass 9: the gate opening. World/Gates calls onBarrierOpening when a barrier this player was blocked by opens:
--   1. shatter: the barrier breaks into paint shards (the player's paint colour and the island's palette) that fly
--      out, tumble and splat flat where they land, then fade;
--   2. path: as the gate card comes up (Present "gate:<stageId>", or after presentWait), the way into the stage
--      lights up marker by marker from the gate, each with a ring and a few sparkles;
--   3. confetti falls over the gateway.
-- Each beat fires Events.client GateFxBeat { stageId, beat } so the audio layer can sit on it. UI/FeedbackFx's
-- paint spray and fanfare hang off the same hook. Counts per quality tier (Config.Fx.gateOpen). Cosmetic only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxPool = require(script.Parent.FxPool)
local FxGateModel = require(script.Parent.FxGateModel)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared:WaitForChild("Contracts"):WaitForChild("Events")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local Cfg = FxKit.cfg
local G = Cfg.gateOpen
local player = Players.LocalPlayer

local FxGate = {}

local opened: { [string]: number } = {} -- stageId -> os.clock() its barrier opened here

-- Present is optional (the UI may be missing in a test place): without it the path waits presentWait.
local Present: any = nil
do
	local ui = script.Parent.Parent:FindFirstChild("UI")
	local mod = ui and ui:FindFirstChild("Present")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			Present = m
		end
	end
end

local function beat(stageId: string, name: string)
	Events.client:emit(Events.Names.GateFxBeat, { stageId = stageId, beat = name })
end

local function rand(r: { number }): number
	return r[1] + math.random() * (r[2] - r[1])
end

local function colours(stageId: string): { number }
	local out: { number } = {}
	local mine = player:GetAttribute(World.PlayerAttributes.PaintColour)
	if type(mine) == "number" then
		table.insert(out, mine)
	end
	local stage = Config.StageById and Config.StageById[stageId]
	local isl = stage and Config.IslandById and Config.IslandById[stage.island]
	if isl and isl.palette then
		for i = 1, math.min(3, #isl.palette) do
			table.insert(out, isl.palette[i])
		end
	end
	if #out == 0 then
		out = { 0xFF78BE, 0xFFC93C, 0x86CCFF }
	end
	return out
end

local function rayParams(): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { FxKit.folder() }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local barriers = Workspace:FindFirstChild("WorldClientBarriers")
	if barriers then
		table.insert(ignore, barriers)
	end
	rp.FilterDescendantsInstances = ignore
	return rp
end

local function groundBelow(p: Vector3, depth: number, rp: RaycastParams): number?
	local hit = Workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -(depth + 2), 0), rp)
	return if hit then hit.Position.Y else nil
end

---------------------------------------------------------------- pools
local shards: any = FxPool.new(function(): Part
	local p = FxKit.quietPart("FxGateShard")
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = FxKit.folder()
	return p
end, function(p: Part)
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -10000, 0)
end, function(p: Part)
	p:Destroy()
end, 18)

type Decor = { part: Part, decal: Decal }
local function decorPool(name: string, tex: string, max: number): any
	return FxPool.new(function(): Decor
		local p = FxKit.quietPart(name)
		p.Size = Vector3.new(1, 0.05, 1)
		local d = Instance.new("Decal")
		d.Face = Enum.NormalId.Top
		d.Texture = FxKit.texture(tex)
		d.Transparency = 1
		d.Parent = p
		p.Parent = FxKit.folder()
		return { part = p, decal = d }
	end, function(o: Decor)
		o.decal.Transparency = 1
		o.part.CFrame = CFrame.new(0, -10000, 0)
	end, function(o: Decor)
		o.part:Destroy()
	end, max)
end
local splats: any = decorPool("FxGateSplat", "vfx_splat_burst", 18)
local markers: any = decorPool("FxGateMarker", "glow_soft", 12)

---------------------------------------------------------------- 1. shatter
local function splatAt(pos: Vector3, colour: Color3)
	local o: Decor = splats:acquire()
	local s = rand(G.splat.size)
	o.part.Size = Vector3.new(s, 0.05, s)
	o.part.CFrame = CFrame.new(pos + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	o.decal.Color3 = colour
	FxKit.every(function(_dt, age)
		local grow = math.clamp(age / 0.1, 0, 1)
		local sz = s * (0.4 + 0.6 * grow)
		o.part.Size = Vector3.new(sz, 0.05, sz)
		local fade = math.clamp((age - G.splat.hold) / G.splat.fade, 0, 1)
		o.decal.Transparency = 0.05 + 0.95 * fade
		if fade >= 1 then
			splats:release(o)
			return false
		end
		return true
	end)
end

local function shatter(barrier: Part, stageId: string, dirX: number, dirZ: number)
	local n = FxKit.pick(G.shards)
	local cols = colours(stageId)
	local cf = barrier.CFrame
	local size = barrier.Size
	local wide = math.max(size.X, size.Z)
	local right = if size.X >= size.Z then cf.RightVector else cf.LookVector
	local rp = rayParams()
	local fwd = Vector3.new(dirX, 0, dirZ)
	for i = 1, n do
		local p: Part = shards:acquire()
		local hex = cols[(i - 1) % #cols + 1]
		local colour = FxKit.c3(hex)
		local sx, sy = rand(G.shardSize), rand(G.shardSize)
		p.Size = Vector3.new(sx, sy, 0.18)
		p.Color = colour
		p.Transparency = 0
		local start = cf.Position + right * ((math.random() - 0.5) * wide * 0.9) + Vector3.new(0, (math.random() - 0.5) * size.Y * 0.8, 0)
		-- most shards burst into the stage, some back over the player: a splash both ways
		local side = if math.random() < 0.7 then 1 else -0.6
		local v = fwd * rand(G.shardSpeed) * side + right * ((math.random() - 0.5) * 12) + Vector3.new(0, rand(G.shardUp), 0)
		local groundY = groundBelow(start, size.Y + 30, rp)
		-- reduced motion: shards fly and land but do not tumble
		local spin = if FxKit.reduced() then Vector3.zero
			else Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 18
		FxKit.every(function(_dt, age)
			local x, y, z, landed = FxGateModel.shardAt(start.X, start.Y, start.Z, v.X, v.Y, v.Z, G.gravity, age, groundY)
			local here = Vector3.new(x, y, z)
			if landed then
				splatAt(here, colour)
				FxKit.burst(here + Vector3.new(0, 0.3, 0), { tex = "vfx_paint_droplet", size = { 0.4, 0 }, life = { 0.25, 0.45 },
					speed = { 4, 8 }, spread = 70, accel = { 0, -20, 0 } }, 2, { priority = "cinematic", colour = hex })
				shards:release(p)
				return false
			end
			p.CFrame = CFrame.new(here) * CFrame.Angles(spin.X * age, spin.Y * age, spin.Z * age)
			if age >= G.shardLife then
				shards:release(p)
				return false
			end
			return true
		end)
	end
end

---------------------------------------------------------------- 2. path
local function lightPath(barrier: Part, stageId: string, dirX: number, dirZ: number)
	local P = G.path
	local n = FxKit.pick(P.markers)
	local cols = colours(stageId)
	local tint = FxKit.c3(cols[2] or cols[1])
	local glowCol = FxKit.c3(0xFFF3B0)
	local base = barrier.Position - Vector3.new(0, barrier.Size.Y * 0.5, 0)
	local dir = Vector3.new(dirX, 0, dirZ)
	local rp = rayParams()
	local spots: { Vector3 } = {}
	for i = 1, n do
		local dist = FxGateModel.marker(i, P)
		local probe = base + dir * dist + Vector3.new(0, P.probe, 0)
		local hit = Workspace:Raycast(probe, Vector3.new(0, -P.probe * 2, 0), rp)
		if not hit then
			break -- the path runs out over a gap: stop there rather than light the air
		end
		table.insert(spots, hit.Position)
	end
	for i, spot in spots do
		local _, delay = FxGateModel.marker(i, P)
		task.delay(delay, function()
			local o: Decor = markers:acquire()
			o.part.Size = Vector3.new(P.size, 0.05, P.size)
			o.part.CFrame = CFrame.new(spot + Vector3.new(0, 0.08, 0))
			o.decal.Color3 = glowCol
			FxKit.every(function(_dt, age)
				o.decal.Transparency = FxGateModel.markerAlpha(age, P)
				if age >= P.hold + P.fade then
					markers:release(o)
					return false
				end
				return true
			end)
			FxKit.ring(spot + Vector3.new(0, 0.12, 0), tint, 1, P.size * 1.4, 0.5)
			FxKit.burst(spot + Vector3.new(0, 0.6, 0), { tex = "sparkle_4pt", size = { 0.5, 0 }, life = { 0.5, 0.9 }, speed = { 2, 5 },
				spread = 25, accel = { 0, 4, 0 }, light = 1 }, P.sparkles, { priority = "cinematic", colour = { 0xFFFFFF, cols[1] } })
		end)
	end
end

---------------------------------------------------------------- 3. confetti
local function confetti(barrier: Part, dirX: number, dirZ: number)
	local n = FxKit.pick(G.confetti)
	local centre = barrier.Position + Vector3.new(dirX, 0, dirZ) * (G.confettiArea * 0.3)
		+ Vector3.new(0, G.confettiHeight - barrier.Size.Y * 0.5, 0)
	FxKit.burst(centre, G.confettiSpec, n, { priority = "cinematic", colour = Cfg.stageGate.confettiColours, perParticle = true,
		box = Vector3.new(G.confettiArea, 1, G.confettiArea), cframe = CFrame.new(centre) })
end

---------------------------------------------------------------- hooks
-- Gates.onBarrierOpening(fn(part, stageId, secs)): the barrier still has its place and size here.
function FxGate.onBarrierOpening(barrier: Part, stageId: string, _secs: number)
	opened[stageId] = os.clock()
	local cf, size = barrier.CFrame, barrier.Size
	-- the barrier's normal is its thinnest horizontal axis
	local normal = if size.Z <= size.X then cf.LookVector else cf.RightVector
	local root = FxKit.root(player)
	local dx, dz = FxGateModel.pathDir(normal.X, normal.Z, cf.Position.X, cf.Position.Z,
		if root then root.Position.X else nil, if root then root.Position.Z else nil)
	-- a stand-in part: the real barrier is tweened and destroyed under us
	local ghost = { CFrame = cf, Size = size, Position = cf.Position } :: any
	beat(stageId, "shatter")
	pcall(shatter, ghost, stageId, dx, dz)
	task.spawn(function()
		local waited = 0
		local B = G.beats or { pathAfter = 0.7, confettiAfter = 0.6 }
		while not FxGateModel.pathReady(if Present then Present.current() else nil, stageId, waited, G.presentWait, B.pathAfter) do
			waited += task.wait(0.05)
		end
		beat(stageId, "path")
		pcall(lightPath, ghost, stageId, dx, dz)
		task.wait(B.confettiAfter)
		beat(stageId, "confetti")
		pcall(confetti, ghost, dx, dz)
	end)
end

-- Notify StageUnlocked: when no barrier opened for it (the gate was streamed out, or the barrier never drew), the
-- older burst plays at the gate instead, once.
function FxGate.noteUnlocked(stageId: string, fallback: (string) -> ())
	task.delay(G.fallbackDelay, function()
		local at = opened[stageId]
		if at and os.clock() - at < 10 then
			return
		end
		fallback(stageId)
	end)
end

function FxGate.recentlyOpened(stageId: string, within: number): boolean
	local at = opened[stageId]
	return at ~= nil and os.clock() - at <= within
end

local running = false

-- True once the gate sequence is hooked to World/Gates: UI/FeedbackFx then keeps only its sounds.
function FxGate.isRunning(): boolean
	return running
end

function FxGate.start()
	local worldFolder = script.Parent.Parent:WaitForChild("World", 30)
	local mod = worldFolder and worldFolder:WaitForChild("Gates", 30)
	if not mod or not mod:IsA("ModuleScript") then
		warn("Fx: World/Gates not found, the gate-opening sequence only plays from StageUnlocked")
		return
	end
	local ok, Gates = pcall(require, mod)
	if ok and type(Gates) == "table" and Gates.onBarrierOpening then
		running = true
		Gates.onBarrierOpening(function(part: Part, stageId: string, secs: number)
			local ok2, err = pcall(FxGate.onBarrierOpening, part, stageId, secs)
			if not ok2 then
				warn("Fx gate opening failed: " .. tostring(err))
			end
		end)
	end
end

return FxGate
