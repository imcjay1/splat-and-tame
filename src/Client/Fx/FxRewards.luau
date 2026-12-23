--!strict
-- Rewards and player progression in the world:
--   coins          a burst of coin billboards that pop out, then magnet into the player, and (pass 9) a "+n"
--                  float over the player as they land when the value is known
--   chestOpen      a gold burst, ring and lid-pop sparkles, then the coins
--   offlineShower  coins rain down round the player in waves on join, then magnet in
--   levelUp        a light pillar plus a ring burst at the player
--   nodeUnlock     stat-tree node sparks at the player
--   stageGate      a burst, ring and confetti where a stage gate opens
-- Coins are presentation only: the server already paid them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)
local FxCoinFloat = require(script.Parent.FxCoinFloat)

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World")) :: any

local Cfg = FxKit.cfg
local player = Players.LocalPlayer

local FxRewards = {}

local function playerPos(): Vector3?
	local r = FxKit.root(player)
	return if r then r.Position else nil
end

---------------------------------------------------------------- coins
-- One coin: pops out with velocity v, falls for burstTime, then homes on the player and vanishes on arrival.
local function flyCoin(start: Vector3, v: Vector3, delay: number)
	local C = Cfg.coins
	local coin = FxKit.coin(start)
	local px, py, pz = start.X, start.Y, start.Z
	local vx, vy, vz = v.X, v.Y, v.Z
	local spin = math.random() * 360
	local done = false
	FxKit.every(function(dt, age)
		if done then
			return false
		end
		local t = age - delay
		if t < 0 then
			coin.gui.Enabled = false
			return true
		end
		coin.gui.Enabled = true
		local target = playerPos()
		if t < C.burstTime or not target then
			vy -= C.gravity * dt
			px, py, pz = px + vx * dt, py + vy * dt, pz + vz * dt
		else
			local tp = target :: Vector3
			px, py, pz, vx, vy, vz = FxRarity.magnetStep(px, py, pz, vx, vy, vz, tp.X, tp.Y + 1, tp.Z, C.magnetAccel, C.magnetMax, dt)
			local d = Vector3.new(tp.X - px, tp.Y + 1 - py, tp.Z - pz).Magnitude
			if d <= C.arriveDist then
				done = true
				-- pickup sparkle: a pinch of gold where the coin meets the player
				FxKit.burst(Vector3.new(px, py, pz), { tex = "sparkle_4pt", size = { 0.6, 0 }, life = { 0.2, 0.35 }, speed = { 3, 7 },
					spread = 120, light = 1 }, 3, { priority = "reward", colour = { 0xFFF6C8, 0xFFE680 } })
			end
		end
		spin += dt * 540
		coin.image.Rotation = spin % 360
		coin.part.CFrame = CFrame.new(px, py, pz)
		if done or t > C.maxTime then
			FxKit.releaseCoin(coin)
			return false
		end
		return true
	end)
end

-- Fx.play("coins", { pos, count? | coins? }): count billboards, or a count derived from a coin amount.
function FxRewards.coins(opts: any)
	local pos: Vector3? = opts.pos or playerPos()
	if not pos then
		return
	end
	local n = opts.count or FxRarity.coinCount(Cfg, opts.coins or 50, FxKit.form(), FxKit.low())
	n = math.min(n, Cfg.coins.max[FxKit.form()] or 9)
	-- coins count against the budget as reward particles (they are drawn like big ones)
	n = FxKit.budget:request("reward", n, Cfg.coins.maxTime, os.clock())
	local C = Cfg.coins
	for i = 1, n do
		local ang = math.random() * math.pi * 2
		local sp = C.burstSpeed[1] + math.random() * (C.burstSpeed[2] - C.burstSpeed[1])
		local v = Vector3.new(math.cos(ang) * sp * 0.45, sp, math.sin(ang) * sp * 0.45)
		flyCoin(pos :: Vector3, v, (i - 1) * 0.03)
	end
	FxKit.burst(pos :: Vector3, { tex = "sparkle_4pt", size = { 0.7, 0 }, life = { 0.3, 0.5 }, speed = { 6, 12 }, light = 1 }, 10,
		{ priority = "reward", colour = { 0xFFF0A8, 0xFFC93C } })
	-- the value floats over the player as the first coins arrive (only when the caller said what it was worth)
	if type(opts.coins) == "number" and opts.coins > 0 and opts.float ~= false then
		local value = opts.coins
		task.delay(C.burstTime + 0.3, function()
			local r = FxKit.root(player)
			if r then
				FxCoinFloat.float(r, value)
			end
		end)
	end
end

-- Fx.play("chestOpen", { pos, coins? }).
function FxRewards.chestOpen(opts: any)
	local pos: Vector3? = opts.pos or playerPos()
	if not pos then
		return
	end
	local K = Cfg.chest
	local col = FxKit.c3(K.colour)
	FxKit.burst(pos, { tex = "sparkle_4pt", size = { 0.9, 0 }, life = { 0.5, 0.9 }, speed = { 8, 18 }, spread = 50, drag = 2,
		accel = { 0, -10, 0 }, light = 1 }, K.burst, { priority = "reward", colour = { 0xFFF0A8, K.colour }, perParticle = true })
	FxKit.burst(pos + Vector3.new(0, 1.5, 0), { tex = "glow_soft", size = { 5, 0 }, alpha = { 0.2, 1 }, life = { 0.35, 0.4 }, light = 1 },
		1, { priority = "reward", colour = col })
	FxKit.ring(pos - Vector3.new(0, 0.8, 0), col, 1, K.ringSize, 0.6)
	FxKit.flash(pos + Vector3.new(0, 2, 0), col, 3, 16, 0.5)
	task.delay(0.12, function()
		FxRewards.coins({ pos = pos + Vector3.new(0, 1.5, 0), count = opts.count,
			coins = opts.coins or K.coins * Cfg.coins.perCoin, float = type(opts.coins) == "number" })
	end)
end

-- Fx.play("offlineShower", { coins }): coins rain round the player in waves, then fly in.
function FxRewards.offlineShower(opts: any)
	local O = Cfg.offline
	local form = FxKit.form()
	local per = O.coinsPerWave[form] or 4
	if FxKit.low() then
		per = math.max(2, math.floor(per * Cfg.budget.lowScale))
	end
	local waves = math.clamp(math.floor(math.log10(math.max(10, opts.coins or 100))), 1, O.waves)
	if type(opts.coins) == "number" and opts.coins > 0 then
		local total = opts.coins
		task.delay((waves - 1) * O.waveGap + Cfg.coins.burstTime + 0.6, function()
			local r = FxKit.root(player)
			if r then
				FxCoinFloat.float(r, total)
			end
		end)
	end
	for w = 1, waves do
		task.delay((w - 1) * O.waveGap, function()
			local centre = playerPos()
			if not centre then
				return
			end
			local n = FxKit.budget:request("reward", per, Cfg.coins.maxTime + 1, os.clock())
			for i = 1, n do
				local ang = math.random() * math.pi * 2
				local r = math.random() * O.spread
				local start = (centre :: Vector3) + Vector3.new(math.cos(ang) * r, O.height + math.random() * 4, math.sin(ang) * r)
				flyCoin(start, Vector3.new(0, -4, 0), (i - 1) * 0.05)
			end
			FxKit.burst((centre :: Vector3) + Vector3.new(0, O.height, 0), { tex = "sparkle_4pt", size = { 0.8, 0 }, life = { 0.8, 1.4 },
				speed = { 1, 3 }, accel = { 0, -8, 0 }, light = 1, shape = "Sphere" }, 14,
				{ priority = "reward", radius = O.spread, colour = { 0xFFF0A8, 0xFFC93C } })
		end)
	end
end

---------------------------------------------------------------- progression
-- Fx.play("levelUp", { pos? }): a light pillar from the ground with a ring burst and rising sparkles.
function FxRewards.levelUp(opts: any)
	local L = Cfg.levelUp
	local base: Vector3? = opts.pos
	if not base then
		local r = FxKit.root(player)
		base = if r then r.Position - Vector3.new(0, 2.8, 0) else nil
	end
	if not base then
		return
	end
	local b = base :: Vector3
	local col, col2 = FxKit.c3(L.colour), FxKit.c3(L.colour2)
	local rig = FxKit.beam(b, b + Vector3.new(0, L.pillarHeight, 0), "fx_sky_beam", ColorSequence.new(col2, col), L.pillarWidth, L.pillarWidth * 0.4, 1)
	rig.beam.TextureSpeed = 1.5
	FxKit.every(function(_dt, age)
		local a = age / L.pillarTime
		-- grows up fast, holds, then thins and fades
		local grow = math.min(1, age / 0.18)
		local fade = math.clamp((a - 0.45) / 0.55, 0, 1)
		rig.b.CFrame = CFrame.new(b + Vector3.new(0, L.pillarHeight * grow, 0))
		rig.beam.Width0 = L.pillarWidth * (1 - 0.6 * fade)
		rig.beam.Width1 = L.pillarWidth * 0.4 * (1 - fade)
		rig.beam.Transparency = FxKit.seq(0.1 + 0.9 * fade, 0.6 + 0.4 * fade)
		if a >= 1 then
			FxKit.releaseBeam(rig)
			return false
		end
		return true
	end)
	FxKit.ring(b + Vector3.new(0, 0.2, 0), col, 2, L.ringSize, L.ringTime)
	task.delay(0.12, function()
		FxKit.ring(b + Vector3.new(0, 0.25, 0), col2, 2, L.ringSize * 0.65, L.ringTime)
	end)
	FxKit.burst(b + Vector3.new(0, 2, 0), { tex = "sparkle_4pt", size = { 0.8, 0 }, life = { 0.8, 1.3 }, speed = { 8, 18 }, spread = 25,
		drag = 1.5, light = 1 }, L.sparkles, { priority = "cinematic", colour = { L.colour, L.colour2 }, perParticle = true })
	FxKit.flash(b + Vector3.new(0, 4, 0), col, 4, 24, 0.7)
end

-- Fx.play("nodeUnlock", { colour?, pos? }): sparks round the player when a stat-tree node is bought.
function FxRewards.nodeUnlock(opts: any)
	local N = Cfg.nodeUnlock
	local pos: Vector3? = opts.pos
	if not pos then
		local r = FxKit.root(player)
		pos = if r then r.Position else nil
	end
	if not pos then
		return
	end
	local hex = if type(opts.colour) == "number" then opts.colour else N.colour
	local col = FxKit.c3(hex)
	FxKit.burst(pos :: Vector3, { tex = "sparkle_4pt", size = { 0.55, 0 }, life = N.life, speed = { 6, 12 }, spread = 60, drag = 3,
		accel = { 0, 4, 0 }, light = 1, shape = "Sphere", surface = true }, N.sparks, { priority = "reward", radius = 1.5,
		colour = { hex, 0xFFFFFF } })
	FxKit.ring((pos :: Vector3) - Vector3.new(0, 2.8, 0), col, 1, N.ringSize, 0.5)
end

-- Position of the StageGate part for a stage, or nil.
local function gatePos(stageId: string): Vector3?
	for _, inst in CollectionService:GetTagged(World.Tags.StageGate) do
		if inst:GetAttribute("StageId") == stageId then
			if inst:IsA("BasePart") then
				return inst.Position
			elseif inst:IsA("Model") then
				return inst:GetPivot().Position
			end
		end
	end
	return nil
end

-- Fx.play("stageGate", { stageId? | pos? }): burst, ring and confetti where the gate opens.
function FxRewards.stageGate(opts: any)
	local S = Cfg.stageGate
	local pos: Vector3? = opts.pos
	if not pos and type(opts.stageId) == "string" then
		pos = gatePos(opts.stageId)
	end
	if not pos then
		pos = playerPos()
	end
	if not pos then
		return
	end
	local p = pos :: Vector3
	FxKit.burst(p, { tex = "sparkle_4pt", size = { 1, 0 }, life = { 0.6, 1 }, speed = { 10, 22 }, drag = 2, light = 1 }, S.burst,
		{ priority = "cinematic", colour = { 0xFFFFFF, 0xFFE36B } })
	FxKit.burst(p + Vector3.new(0, S.height, 0), { tex = "fx_confetti", size = { 0.5, 0.4 }, life = S.life, speed = { 14, 26 },
		spread = 55, accel = { 0, -18, 0 }, drag = 1.2, rot = { 0, 360 }, rotSpeed = { -360, 360 } }, S.confetti,
		{ priority = "cinematic", colour = S.confettiColours, perParticle = true })
	FxKit.ring(p - Vector3.new(0, 2, 0), FxKit.c3(0xFFE36B), 2, S.ringSize, 0.8)
	FxKit.flash(p + Vector3.new(0, 3, 0), FxKit.c3(0xFFF3B0), 4, 30, 0.6)
end

---------------------------------------------------------------- unlock and guide beams
-- Fx.play("unlockBeam", { target? | pos? }): a beam of light drops from the sky onto what just unlocked,
-- then a ring and a sparkle fountain. target: a Model, BasePart or Vector3 (default: the player).
function FxRewards.unlockBeam(opts: any)
	local U = Cfg.unlockBeam
	local pos: Vector3? = opts.pos
	local target = opts.target
	if not pos and typeof(target) == "Instance" then
		if target:IsA("Model") then
			local cf, size = target:GetBoundingBox()
			pos = cf.Position - Vector3.new(0, size.Y * 0.5, 0)
		elseif target:IsA("BasePart") then
			pos = target.Position - Vector3.new(0, target.Size.Y * 0.5, 0)
		end
	elseif not pos and typeof(target) == "Vector3" then
		pos = target
	end
	if not pos then
		local r = FxKit.root(player)
		pos = if r then r.Position - Vector3.new(0, 2.8, 0) else nil
	end
	if not pos then
		return
	end
	local b = pos :: Vector3
	local col, col2 = FxKit.c3(U.colour), FxKit.c3(U.colour2)
	local top = b + Vector3.new(0, U.height, 0)
	local rig = FxKit.beam(top, top, "fx_sky_beam", ColorSequence.new(col, col2), U.width * 0.4, U.width, 1)
	rig.beam.TextureSpeed = -1.5
	local landed = false
	FxKit.every(function(_dt, age)
		local drop = math.clamp(age / U.drop, 0, 1)
		rig.b.CFrame = CFrame.new(top:Lerp(b, 1 - (1 - drop) ^ 3))
		if drop >= 1 and not landed then
			landed = true
			FxKit.ring(b + Vector3.new(0, 0.2, 0), col, 2, U.ringSize, 0.7)
			FxKit.burst(b + Vector3.new(0, 1, 0), { tex = "sparkle_4pt", size = { 0.8, 0 }, life = { 0.8, 1.3 }, speed = { 8, 16 },
				spread = 30, accel = { 0, -8, 0 }, light = 1 }, U.sparkles, { priority = "cinematic", colour = { U.colour, U.colour2 },
				perParticle = true })
			FxKit.flash(b + Vector3.new(0, 3, 0), col, 4, 24, 0.6)
		end
		local fade = math.clamp((age - U.time * 0.5) / (U.time * 0.5), 0, 1)
		rig.beam.Transparency = FxKit.seq(0.05 + 0.95 * fade, 0.3 + 0.7 * fade)
		rig.beam.Width1 = U.width * (1 - 0.5 * fade)
		if age >= U.time then
			FxKit.releaseBeam(rig)
			return false
		end
		return true
	end)
end

-- The world object for a Config.Unlocks feature, when one is near (FusionForge, SkillShrine, or anything
-- tagged FeatureLock with that FeatureId); nil means the beam lands on the player.
function FxRewards.unlockTarget(featureId: string): Instance?
	local me = playerPos()
	local tags = { World.Tags.FeatureLock or "FeatureLock" }
	if featureId == "Fusion" then
		table.insert(tags, World.Tags.FusionForge or "FusionForge")
	elseif featureId == "StatTree" then
		table.insert(tags, World.Tags.SkillShrine or "SkillShrine")
	end
	for _, tag in tags do
		for _, inst in CollectionService:GetTagged(tag) do
			if tag ~= (World.Tags.FeatureLock or "FeatureLock") or inst:GetAttribute("FeatureId") == featureId then
				local p = if inst:IsA("BasePart") then inst.Position elseif inst:IsA("Model") then inst:GetPivot().Position else nil
				if p and me and (p - me).Magnitude < 200 then
					return inst
				end
			end
		end
	end
	return nil
end

-- Gives any Beam the guide-beam look (scrolling chevrons, teal to white, glowing). For onboarding's own
-- beams: Fx.styleGuideBeam(beam).
function FxRewards.styleGuideBeam(beam: Beam)
	local G = Cfg.guide
	beam.Texture = FxKit.texture(G.tex)
	beam.TextureMode = Enum.TextureMode.Static
	beam.TextureLength = G.textureLength
	beam.TextureSpeed = G.speed
	beam.Color = ColorSequence.new(FxKit.c3(G.colour2), FxKit.c3(G.colour))
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.08, G.alpha),
		NumberSequenceKeypoint.new(0.9, G.alpha),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Width0 = G.width
	beam.Width1 = G.width
	beam.LightEmission = G.light
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 12
	beam.CurveSize0 = G.curve
	beam.CurveSize1 = -G.curve * 0.5
end

-- Fx.guideBeam(target): a guide beam from the local player's feet to target (Model, BasePart, Attachment
-- or Vector3) with a pulsing ring at the end. Returns { setTarget(t), destroy() }.
function FxRewards.guideBeam(target: any)
	local G = Cfg.guide
	local current = target
	local pa, pb = FxKit.quietPart("FxGuideA"), FxKit.quietPart("FxGuideB")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = pa
	a1.Parent = pb
	local beam = Instance.new("Beam")
	beam.Name = "FxGuideBeam"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	FxRewards.styleGuideBeam(beam)
	beam.Parent = pa
	local ringPart = FxKit.quietPart("FxGuideRing")
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = FxKit.texture("vfx_ring")
	decal.Color3 = FxKit.c3(G.colour)
	decal.Parent = ringPart
	pa.Parent = FxKit.folder()
	pb.Parent = FxKit.folder()
	ringPart.Parent = FxKit.folder()
	local alive = true
	local function targetPos(): Vector3?
		local t = current
		if typeof(t) == "Vector3" then
			return t
		elseif typeof(t) == "Instance" then
			if t:IsA("Attachment") then
				return t.WorldPosition
			elseif t:IsA("BasePart") then
				return t.Position
			elseif t:IsA("Model") then
				return t:GetPivot().Position
			end
		end
		return nil
	end
	FxKit.every(function(_dt, age)
		if not alive then
			return false
		end
		local root = FxKit.root(player)
		local to = targetPos()
		beam.Enabled = root ~= nil and to ~= nil
		if root and to then
			pa.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.5, 0))
			pb.CFrame = CFrame.new(to)
			local pulse = 0.5 + 0.5 * math.sin(age * math.pi * 2 / G.endPulse)
			local s = G.endRing * (0.85 + 0.3 * pulse)
			ringPart.Size = Vector3.new(s, 0.05, s)
			ringPart.CFrame = CFrame.new(to + Vector3.new(0, 0.15, 0))
			decal.Transparency = 0.2 + 0.4 * pulse
		else
			decal.Transparency = 1
		end
		return true
	end)
	local handle = {}
	function handle.setTarget(t: any)
		current = t
	end
	function handle.destroy()
		alive = false
		pa:Destroy()
		pb:Destroy()
		ringPart:Destroy()
	end
	return handle
end

-- Fx.play("chestFound", { stageId, coins }): the nearest chest of that stage opens.
function FxRewards.chestFound(opts: any)
	local pos: Vector3? = nil
	local me = playerPos()
	local bestD = math.huge
	local all = CollectionService:GetTagged(World.Tags.StageChest)
	table.move(CollectionService:GetTagged(World.Tags.BonusChest), 1, 200, #all + 1, all)
	for _, inst in all do
		if opts.stageId == nil or inst:GetAttribute("StageId") == opts.stageId then
			local p = if inst:IsA("BasePart") then inst.Position elseif inst:IsA("Model") then inst:GetPivot().Position else nil
			if p then
				local d = if me then (p - me).Magnitude else 0
				if d < bestD then
					pos, bestD = p, d
				end
			end
		end
	end
	if pos and bestD > 80 then
		pos = nil -- streamed out or far: play it at the player instead
	end
	FxRewards.chestOpen({ pos = pos, coins = opts.coins })
end

return FxRewards
