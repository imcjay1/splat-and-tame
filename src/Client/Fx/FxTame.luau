--!strict
-- The tame moment in the world, scaled by rarity (Common to Secret):
--   1. paint-splat burst where the creature was caught, with a shock ring;
--   2. capture swirl: trails spiral into the bubble while sparkles are drawn inward;
--   3. flight trail to the pen (wider, longer and brighter by rarity; Legendary up adds a sparkle stream);
--   4. a landing burst at the pen.
-- Started by the server's tame bubble (Workspace.CreatureBubbles, part "TameBubble" with Rarity and Colour
-- attributes), so other players' tames show too, at Config.Fx.othersScale. The local player's own tame is
-- recognised by the TameResult uid. This layers on top of Blaster/BubbleFx (glass look, base trail, pop).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)

-- Which animals are getting their own unlock moment right now (UI/CinematicState, plain state with no requires).
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("CinematicState"))

local Cfg = FxKit.cfg
local player = Players.LocalPlayer

local FxTame = {}

local mine: { [string]: number } = {} -- uid -> os.clock() of the TameResult

-- Called from Fx for every TameResult (the payload is Types.TameResult).
function FxTame.noteResult(result: any)
	if type(result) == "table" and type(result.uid) == "string" then
		mine[result.uid] = os.clock()
		if type(result.wildUid) == "string" then
			mine[result.wildUid] = os.clock() -- the bubble carries the wild creature's uid (live11)
		end
	end
end

local function isMine(uid: any): boolean
	if type(uid) ~= "string" then
		return false
	end
	local at = mine[uid]
	return at ~= nil and os.clock() - at < Cfg.tame.myWindow + 2
end

local function colours(p: FxRarity.Profile): (Color3, Color3, Color3)
	return FxKit.c3(p.colours[1]), FxKit.c3(p.colours[2]), FxKit.c3(p.colours[3])
end

---------------------------------------------------------------- 1. splat
function FxTame.splat(pos: Vector3, rarity: string?, scale: number?, paint: Color3?)
	local p = FxRarity.profile(Cfg, rarity, scale)
	local main, light, deep = colours(p)
	local priority = if p.rank >= 6 then "cinematic" else "tame"
	-- paint globs fly out and fall
	FxKit.burst(pos, {
		tex = "vfx_paint_droplet", size = { 0.6, 0.15 }, alpha = { 0, 0.4 }, life = Cfg.tame.splatLife,
		speed = Cfg.tame.splatSpeed, accel = { 0, -40, 0 }, drag = 1.5, spread = 180,
	}, p.splat, { priority = priority, colour = { paint or main, deep } , perParticle = true })
	-- splat flipbook-free core: one big soft splat that fades fast
	FxKit.burst(pos, { tex = "vfx_splat_burst", size = { 2.2 + p.rank * 0.35, 3.2 + p.rank * 0.5 }, alpha = { 0, 1 },
		life = { 0.3, 0.35 }, speed = { 0, 0 }, rot = { 0, 360 }, light = 0.3 }, 1, { priority = priority, colour = paint or main })
	-- sparkles in the rarity colour, rainbow for Mythic and Secret
	FxKit.burst(pos, { tex = "sparkle_4pt", size = { 0.9, 0 }, life = { 0.4, 0.8 }, speed = { 6, 16 }, drag = 3, light = 1 },
		math.floor(p.splat * 0.5), { priority = priority, colour = if p.prism then FxKit.prism else { light, main } })
	FxKit.ring(pos - Vector3.new(0, 1, 0), light, 1, p.ring, Cfg.tame.ringTime)
	if p.rank >= 5 then
		-- a vertical shock ring facing the camera for the big ones
		local cam = Workspace.CurrentCamera
		if cam then
			local look = (cam.CFrame.Position - pos).Unit
			local cf = CFrame.lookAt(pos, pos + look) * CFrame.Angles(math.rad(90), 0, 0)
			FxKit.ring(pos, main, 1, p.ring * 0.8, Cfg.tame.ringTime * 1.3, cf, 0.2)
		end
	end
	if p.light > 0 then
		FxKit.flash(pos, light, p.light, 16 + p.rank * 2, 0.35)
	end
end

---------------------------------------------------------------- 2. swirl
function FxTame.swirl(part: BasePart, rarity: string?, scale: number?)
	local p = FxRarity.profile(Cfg, rarity, scale)
	local main, light, _deep = colours(p)
	local radius = math.max(1.5, part.Size.X * 0.5) * Cfg.tame.swirlRadius
	local priority = if p.rank >= 6 then "cinematic" else "tame"
	-- sparkles drawn inward from a sphere around the bubble
	FxKit.burst(part.Position, {
		tex = "sparkle_4pt", size = { 0.5, 0.15 }, life = { 0.45, 0.6 }, speed = { radius * 1.6, radius * 2 },
		light = 1, inward = true, surface = true, shape = "Sphere",
	}, p.swirl, { priority = priority, radius = radius, colour = if p.prism then FxKit.prism else { light, main } })
	-- orbiting heads with trails spiral into the bubble
	local n = p.swirlTrails
	local heads: { FxKit.Orb } = {}
	for i = 1, n do
		local col = if p.prism then FxKit.c3(p.colours[((i - 1) % 3) + 1]) else (if i % 2 == 0 then light else main)
		heads[i] = FxKit.orb(part.Position, 0.35, col, Color3.new(1, 1, 1), 0.35 + p.trailWidth * 0.15, 0.3, 0)
	end
	local dur = Cfg.tame.swirlTime
	local tilt = math.random() * math.pi
	FxKit.every(function(_dt, age)
		local a = age / dur
		local centre = if part.Parent then part.Position else heads[1].part.Position
		for i, h in heads do
			local r, ang = FxRarity.swirl(a, i, n, Cfg.tame.swirlTurns)
			local off = Vector3.new(math.cos(ang) * radius * r, math.sin(ang + tilt) * radius * r * 0.45, math.sin(ang) * radius * r)
			h.part.CFrame = CFrame.new(centre + off)
		end
		if a >= 1 then
			for _, h in heads do
				FxKit.releaseOrb(h)
			end
			return false
		end
		return true
	end)
end

---------------------------------------------------------------- 3. flight trail
-- Adds a rarity trail (and a sparkle stream from Epic up) to the flying bubble; removes itself when the
-- bubble is gone. Returns a stop function.
local trailsLive = 0
local streamSeq = 0

function FxTame.trail(part: BasePart, rarity: string?, scale: number?): () -> ()
	local p = FxRarity.profile(Cfg, rarity, scale)
	local main, light, deep = colours(p)
	local cap = Cfg.caps.trails[FxKit.form()] or 6
	local parts: { Instance } = {}
	local stopped = false
	if trailsLive < cap then
		trailsLive += 1
		local half = p.trailWidth * 0.5 * math.max(1, part.Size.X * 0.25)
		local a0 = Instance.new("Attachment")
		a0.Name = "FxTrailA"
		a0.Position = Vector3.new(0, half, 0)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Name = "FxTrailB"
		a1.Position = Vector3.new(0, -half, 0)
		a1.Parent = part
		local tr = Instance.new("Trail")
		tr.Name = "FxFlightTrail"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.FaceCamera = true
		tr.Lifetime = p.trailLife
		tr.LightEmission = 0.5 + p.rank * 0.05
		tr.Color = if p.prism then FxKit.prism else ColorSequence.new(light, deep)
		tr.Transparency = FxKit.seq(0.15, 1)
		tr.WidthScale = FxKit.seq(1, 0)
		tr.Texture = FxKit.texture("vfx_paint_streak")
		tr.TextureMode = Enum.TextureMode.Stretch
		tr.Parent = part
		table.insert(parts, a0)
		table.insert(parts, a1)
		table.insert(parts, tr)
	end
	local stream: any = nil
	if p.stream > 0 then
		streamSeq += 1
		local key = "tameStream:" .. streamSeq
		stream = FxKit.stream(part, { tex = "sparkle_4pt", size = { 0.55, 0 }, life = { 0.5, 0.8 }, speed = { 0.5, 2 },
			light = 1, accel = { 0, 2, 0 } }, p.stream, key, if p.rank >= 6 then "cinematic" else "tame",
			if p.prism then FxKit.prism else ColorSequence.new(light, main))
	end
	local function stop()
		if stopped then
			return
		end
		stopped = true
		if #parts > 0 then
			trailsLive = math.max(0, trailsLive - 1)
		end
		for _, inst in parts do
			inst:Destroy()
		end
		if stream then
			stream.stop()
		end
	end
	return stop
end

---------------------------------------------------------------- 4. arrival
function FxTame.arrive(pos: Vector3, rarity: string?, scale: number?)
	local p = FxRarity.profile(Cfg, rarity, scale)
	local main, light, _deep = colours(p)
	local priority = if p.rank >= 6 then "cinematic" else "tame"
	FxKit.burst(pos, { tex = "sparkle_4pt", size = { 0.8, 0 }, life = Cfg.tame.arriveLife, speed = { 5, 14 }, drag = 2,
		accel = { 0, 4, 0 }, light = 1 }, p.arrive, { priority = priority, colour = if p.prism then FxKit.prism else { light, main } })
	FxKit.burst(pos, { tex = "glow_soft", size = { 2 + p.rank * 0.4, 0 }, alpha = { 0.3, 1 }, life = { 0.4, 0.5 }, light = 0.8 },
		1, { priority = priority, colour = light })
	FxKit.ring(pos - Vector3.new(0, 3, 0), light, 2, p.ring * 0.8, 0.6)
end

---------------------------------------------------------------- the whole moment
-- Fx.play("tame", { pos?, part?, rarity, colour?, scale?, quiet? }): splat at pos (or the part), swirl and trail on
-- the part when given, the landing burst when the part goes away. quiet: the animal is having its unlock moment on
-- the spot (Fx/RareSetFx paints that), so nothing swirls round a bubble the player cannot see; only the landing plays.
function FxTame.play(opts: any)
	local part: BasePart? = if typeof(opts.part) == "Instance" and opts.part:IsA("BasePart") then opts.part else nil
	local pos: Vector3? = if typeof(opts.pos) == "Vector3" then opts.pos elseif part then part.Position else nil
	if not pos then
		return
	end
	local scale = opts.scale or 1
	local paint = if type(opts.colour) == "number" then FxKit.c3(opts.colour) elseif typeof(opts.colour) == "Color3" then opts.colour else nil
	local quiet = opts.quiet == true
	if not quiet then
		FxTame.splat(pos, opts.rarity, scale, paint)
	end
	if part then
		local stop = function() end
		if not quiet then
			FxTame.swirl(part, opts.rarity, scale)
			stop = FxTame.trail(part, opts.rarity, scale)
		end
		local last = part.Position
		FxKit.every(function(_dt, age)
			if part.Parent and part:IsDescendantOf(Workspace) and age < 12 then
				last = part.Position
				return true
			end
			stop()
			if age < 12 then
				FxTame.arrive(last, opts.rarity, scale)
			end
			return false
		end)
	end
end

---------------------------------------------------------------- bubble watcher
local function onBubbleModel(model: Instance)
	task.defer(function()
		local bubble = model:FindFirstChild("TameBubble", true)
		if not bubble or not bubble:IsA("BasePart") then
			return
		end
		local rarity = bubble:GetAttribute("Rarity")
		local uid = if model:IsA("Model") then model:GetAttribute("Uid") else nil
		-- the TameResult may land a moment after the bubble: give it a short window
		task.delay(0.08, function()
			if not bubble.Parent then
				return
			end
			local own = isMine(uid)
			if not own then
				local cam = Workspace.CurrentCamera
				if not cam or (cam.CFrame.Position - bubble.Position).Magnitude > Cfg.othersRange then
					return
				end
			end
			FxTame.play({
				part = bubble,
				rarity = if type(rarity) == "string" then rarity else "Common",
				scale = if own then 1 else Cfg.othersScale,
				quiet = own and State.covers(uid),
				colour = if own then player:GetAttribute("PaintColour") else nil,
			})
		end)
	end)
end

function FxTame.start()
	local folder = Workspace:WaitForChild("CreatureBubbles", 60)
	if not folder then
		warn("Fx: no CreatureBubbles folder; tame FX off")
		return
	end
	folder.ChildAdded:Connect(onBubbleModel)
	-- prune old uids now and then
	task.spawn(function()
		while true do
			task.wait(10)
			local now = os.clock()
			for uid, at in mine do
				if now - at > 10 then
					mine[uid] = nil
				end
			end
		end
	end)
end

return FxTame
