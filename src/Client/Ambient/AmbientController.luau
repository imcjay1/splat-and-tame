--!strict
-- Island ambience (spec 6.3): one invisible box follows the camera and carries a small set of emitters whose
-- rates crossfade as the player moves between islands (AmbientZone: the CurrentStage attribute, with
-- Config.Islands bounds as the fallback; never model bounding boxes, which stream); Storm adds lightning; the home plot adds soft sparkles
-- over the pen and coin glints above pen creatures while the pen earns. All cosmetic, rates clamped to the
-- ambient particle budget, lowEffects and reduced motion respected.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Blaster = script.Parent.Parent:WaitForChild("Blaster")
local FxAssets = require(Blaster:WaitForChild("FxAssets"))
local FxSettings = require(Blaster:WaitForChild("FxSettings"))
local Sfx = require(Blaster:WaitForChild("Sfx"))
local StateView = require(Blaster:WaitForChild("StateView"))
local VfxMath = require(Blaster:WaitForChild("VfxMath"))
local AmbientAssets = require(script.Parent.AmbientAssets)
local AmbientModel = require(script.Parent.AmbientModel)
local AmbientZone = require(script.Parent.AmbientZone)
local LightingCfg = require(Shared:WaitForChild("Config"):WaitForChild("Lighting")) :: any
-- pass 9: the quality tier (device form stepped down by a low manual graphics quality) is the Fx layer's, so both
-- ambience layers cap themselves the same way
local FxKit = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any

-- Reduced motion from either the saved setting or the UI's Motion toggle (FxKit.reduced reads both).
local function reduced(): boolean
	local ok, v = pcall(FxKit.reduced)
	return if ok then v == true else FxSettings.reduced()
end

local function tier(): string
	local ok, v = pcall(FxKit.form)
	return if ok and type(v) == "string" then v else FxSettings.form()
end

local AmbientController = {}

local FADE = 1.0 -- short crossfade between islands (review 3)
local player = Players.LocalPlayer
local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

-- Reduced motion: strikes come half as often (fewer flashes) and no bolt is drawn.
local function strikeGap(): number
	local g = AmbientModel.nextStrike(rand)
	return if reduced() then g * 2 else g
end

local box: Part
local emitters: { [string]: ParticleEmitter } = {}
local weights: { [string]: number } = { Home = 1 }
local activeIsland = "Home"
local stageScale: { [string]: number }? = nil -- Config.Lighting.stageAmbience for the current stage
local headingX, headingZ = 0, 0
local started = false
local tickAcc = 0
local islandAcc = 0

-- lightning
local lightningCC: ColorCorrectionEffect? = nil
local nextStrikeAt = 0
local lastStrikeAt = -100
local strikeT0 = -1
local boltRig: { a: Part, b: Part, beam: Beam }? = nil
local boltOffAt = 0

-- pen
local penSparkle: ParticleEmitter? = nil
local penSparklePart: Part? = nil
local glintPart: Part? = nil
local glintEmitter: ParticleEmitter? = nil
local nextGlintAt = 0

local function hex(c: number): Color3
	return Color3.fromRGB(bit32.extract(c, 16, 8), bit32.extract(c, 8, 8), bit32.extract(c, 0, 8))
end

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local function tex(e: ParticleEmitter, id: string)
	if id ~= "" then
		e.Texture = id
	end
end

-------------------------------------------------------------------------------- emitters
local function newEmitter(key: string, make: (ParticleEmitter) -> ())
	local e = Instance.new("ParticleEmitter")
	e.Name = key
	e.Rate = 0
	e.Enabled = false
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	make(e)
	e.Parent = box
	emitters[key] = e
end

local function build()
	box = Instance.new("Part")
	box.Name = "AmbientBox"
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.CanQuery = false
	box.CastShadow = false
	box.Transparency = 1
	box.Size = Vector3.new(60, 30, AmbientModel.BOX_HALF_DEPTH * 2)
	box.Parent = Workspace

	newEmitter("pollen", function(e)
		tex(e, FxAssets.glow_soft)
		e.Color = ColorSequence.new(hex(0xFFF3B0))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(1, 0.15) })
		e.Lifetime = NumberRange.new(5, 8)
		e.Speed = NumberRange.new(0.3)
		e.LightEmission = 0.5
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
		e.SpreadAngle = Vector2.new(180, 180)
	end)
	for i, c in { 0xFFC09A, 0xFFE9A0, 0xFFFFFF } do
		newEmitter("petal" .. i, function(e)
			tex(e, AmbientAssets.amb_petal)
			e.Color = ColorSequence.new(hex(c))
			-- 0.35 to 0.59 across the three petal colours
			e.Size = NumberSequence.new(0.35 + (i - 1) * 0.12)
			e.Lifetime = NumberRange.new(6, 9)
			e.Speed = NumberRange.new(1, 2)
			e.Acceleration = Vector3.new(0.6, -0.5, 0.3)
			e.Rotation = NumberRange.new(0, 360)
			e.RotSpeed = NumberRange.new(-90, 90)
			e.SpreadAngle = Vector2.new(180, 180)
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) })
		end)
	end
	for i, c in { 0xFF8FC7, 0x8FF0D0, 0xFFF1A8, 0x9AD8FF } do
		newEmitter("sprinkle" .. i, function(e)
			tex(e, AmbientAssets.amb_sprinkle)
			e.Color = ColorSequence.new(hex(c))
			e.Size = seq(0.25, 0.4)
			e.Lifetime = NumberRange.new(4, 6)
			e.Speed = NumberRange.new(0.5, 1)
			e.Acceleration = Vector3.new(0, -3, 0)
			e.Rotation = NumberRange.new(0, 360)
			e.RotSpeed = NumberRange.new(-180, 180)
			e.SpreadAngle = Vector2.new(180, 180)
		end)
	end
	newEmitter("twinkle", function(e)
		tex(e, FxAssets.sparkle_4pt)
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.Size = seq(0.3, 0)
		e.Lifetime = NumberRange.new(0.6)
		e.Speed = NumberRange.new(0)
		e.LightEmission = 1
	end)
	newEmitter("snow", function(e)
		tex(e, AmbientAssets.amb_snowflake)
		-- a cool blue with no emission: near-white flakes vanished against Crystal's pale floor (QA retest 2 polish)
		e.Color = ColorSequence.new(hex(0x8FBFF5))
		e.LightEmission = 0
		e.Size = seq(0.25, 0.5)
		e.Lifetime = NumberRange.new(6, 9)
		e.Speed = NumberRange.new(1.5)
		e.Acceleration = Vector3.new(0.3, -1.2, 0)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-45, 45)
		e.SpreadAngle = Vector2.new(180, 180)
	end)
	newEmitter("glint", function(e)
		tex(e, FxAssets.sparkle_4pt)
		e.Color = ColorSequence.new(hex(0xC9B6FF))
		e.LightEmission = 1
		e.Size = seq(0.5, 0)
		e.Lifetime = NumberRange.new(0.5)
		e.Speed = NumberRange.new(0)
	end)
	newEmitter("rain", function(e)
		tex(e, AmbientAssets.amb_rain_streak)
		e.Color = ColorSequence.new(hex(AmbientModel.RAIN.colour))
		e.LightEmission = AmbientModel.RAIN.lightEmission
		e.Transparency = NumberSequence.new(AmbientModel.RAIN.transparency)
		e.Size = NumberSequence.new(AmbientModel.RAIN.size)
		e.Squash = NumberSequence.new(AmbientModel.RAIN.squash) -- negative: tall streak in Studio (positive drew flat hairlines)
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Lifetime = NumberRange.new(0.55)
		e.Speed = NumberRange.new(60, 70)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Acceleration = Vector3.new(4, 0, 0)
		e.SpreadAngle = Vector2.new(0, 0)
	end)
end

-------------------------------------------------------------------------------- islands
local IslandResolve = require(script.Parent.IslandResolve)

-- Particles follow the island the CAMERA is on (IslandResolve.particleIsland), not the possibly stale
-- CurrentStage; open sky between islands has none ("None" fades everything out). Lighting and music keep
-- AmbientZone's rules. The stage tweak applies only when the stage is on that same island.
local function detectIsland()
	local place = AmbientZone.get()
	local cam = Workspace.CurrentCamera
	local p = if cam then cam.CFrame.Position else Vector3.zero
	local attr = player:GetAttribute(World.PlayerAttributes.CurrentStage)
	local nextIsland = IslandResolve.particleIsland(attr, p.X, p.Y, p.Z, AmbientZone.islands, AmbientZone.stagesById) or "None"
	if nextIsland ~= activeIsland then
		-- the box is already over the new place: the old island's emitters stop at once (they would spawn
		-- petals in Storm while fading); only the arriving island fades in
		for id in weights do
			if id ~= nextIsland then
				weights[id] = 0
			end
		end
	end
	activeIsland = nextIsland
	stageScale = if place.stageId and place.island == activeIsland then LightingCfg.stageAmbience[place.stageId] else nil
end

local function applyRates()
	local low = FxSettings.low()
	local form = tier()
	local rates = AmbientModel.blend(weights, form, low)
	rates = AmbientModel.scaleGroups(rates, stageScale)
	rates = AmbientModel.fitBudget(rates, VfxMath.budget(form, "ambient", low))
	for key, e in emitters do
		local r = rates[key] or 0
		e.Rate = r
		local on = r > 0.01
		if e.Enabled ~= on then
			e.Enabled = on
		end
	end
end

-------------------------------------------------------------------------------- lightning
local function ensureCC(): ColorCorrectionEffect
	local cc = lightningCC
	if cc and cc.Parent then
		return cc
	end
	local n = Instance.new("ColorCorrectionEffect")
	n.Name = "SplatLightning"
	n.Brightness = 0
	n.Parent = Lighting
	lightningCC = n
	return n
end

local function ensureBolt()
	if boltRig then
		return boltRig :: any
	end
	local function anchor(): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Transparency = 1
		p.Size = Vector3.one
		local a = Instance.new("Attachment")
		a.Parent = p
		return p
	end
	local a, b = anchor(), anchor()
	local beam = Instance.new("Beam")
	beam.Attachment0 = a:FindFirstChildOfClass("Attachment")
	beam.Attachment1 = b:FindFirstChildOfClass("Attachment")
	beam.Width0 = 18
	beam.Width1 = 18
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(Color3.fromRGB(0xE8, 0xF2, 0xFF))
	beam.Transparency = NumberSequence.new(0.1)
	if AmbientAssets.amb_lightning_bolt ~= "" then
		beam.Texture = AmbientAssets.amb_lightning_bolt
	end
	beam.Parent = a
	boltRig = { a = a, b = b, beam = beam }
	return boltRig :: any
end

local function strike(camPos: Vector3)
	local now = os.clock()
	if not AmbientModel.canStrike(now, lastStrikeAt) then
		return
	end
	lastStrikeAt = now
	strikeT0 = now
	ensureCC()
	local form, low = tier(), FxSettings.low()
	if AmbientModel.allowBolt(form, low) and not reduced() then
		local rig = ensureBolt()
		local x1, y1, z1 = AmbientModel.boltPoint(camPos.X, camPos.Y, camPos.Z, rand)
		rig.a.Position = Vector3.new(x1, y1, z1)
		rig.b.Position = Vector3.new(x1 + (rand() - 0.5) * 60, camPos.Y + 20, z1 + (rand() - 0.5) * 60)
		rig.a.Parent = Workspace
		rig.b.Parent = Workspace
		boltOffAt = now + AmbientModel.BOLT_VISIBLE
	end
	task.delay(AmbientModel.thunderDelay(rand), function()
		Sfx.play("thunder", nil, 0.8, 0.05)
	end)
end

local function stepLightning(now: number, camPos: Vector3)
	if activeIsland == "Storm" and (weights.Storm or 0) > 0.5 then
		if nextStrikeAt == 0 then
			nextStrikeAt = now + strikeGap()
		elseif now >= nextStrikeAt then
			strike(camPos)
			nextStrikeAt = now + strikeGap()
		end
	else
		nextStrikeAt = 0
	end
	if strikeT0 >= 0 then
		local t = now - strikeT0
		local cc = ensureCC()
		cc.Brightness = AmbientModel.lightningBrightness(t, reduced())
		if t > AmbientModel.STRIKE_LENGTH then
			cc.Brightness = 0
			strikeT0 = -1
		end
	end
	if boltRig and boltRig.a.Parent and now >= boltOffAt then
		boltRig.a.Parent = nil
		boltRig.b.Parent = nil
	end
end

-------------------------------------------------------------------------------- pen
local function myPen(): BasePart?
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local plot = if type(idx) == "number" and plots then plots:FindFirstChild("Plot" .. idx) else nil
	local pen = plot and plot:FindFirstChild(World.PlotParts.Pen, true)
	if pen and pen:IsA("BasePart") then
		return pen
	end
	return nil
end

local function stepPen(now: number, camPos: Vector3)
	local pen = myPen()
	if not pen then
		return
	end
	local near = (pen.Position - camPos).Magnitude < 90
	local low, form = FxSettings.low(), tier()
	-- soft sparkles over the pen
	if not penSparklePart then
		local p = Instance.new("Part")
		p.Name = "PenSparkles"
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Transparency = 1
		p.Parent = Workspace
		local e = Instance.new("ParticleEmitter")
		FxSettings.texture(e, FxAssets.sparkle_4pt)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Color = ColorSequence.new(hex(0xFFF3B0))
		e.LightEmission = 1
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(0.3, 1)
		e.Size = seq(0.5, 0)
		e.Rate = 0
		e.Parent = p
		penSparklePart, penSparkle = p, e
	end
	local part = penSparklePart :: Part
	part.Size = Vector3.new(math.max(4, pen.Size.X * 0.8), 5, math.max(4, pen.Size.Z * 0.8))
	part.CFrame = CFrame.new(pen.Position + Vector3.new(0, pen.Size.Y * 0.5 + 3, 0))
	;(penSparkle :: ParticleEmitter).Rate = if near then AmbientModel.penSparkleRate(form, low) else 0

	-- coin glints above a pen creature while the pen earns
	local income = StateView.incomePerSecond()
	if near and income > 0 and now >= nextGlintAt then
		nextGlintAt = now + AmbientModel.coinGlintInterval(income, low)
		local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
		local mine = pens and pens:FindFirstChild(tostring(player.UserId))
		if mine then
			local models = mine:GetChildren()
			local pick = models[rng:NextInteger(1, math.max(1, #models))]
			if pick and pick:IsA("Model") then
				local ok, cf, size = pcall(function()
					local c, s = pick:GetBoundingBox()
					return c, s
				end)
				if ok then
					if not glintPart then
						local p = Instance.new("Part")
						p.Name = "CoinGlints"
						p.Anchored = true
						p.CanCollide = false
						p.CanTouch = false
						p.CanQuery = false
						p.Transparency = 1
						p.Size = Vector3.one
						p.Parent = Workspace
						local e = Instance.new("ParticleEmitter")
						FxSettings.texture(e, FxAssets.sparkle_4pt)
						e.Color = ColorSequence.new(hex(0xFFD54A), hex(0xFFF3B0))
						e.LightEmission = 1
						e.Lifetime = NumberRange.new(0.6)
						e.Speed = NumberRange.new(1, 3)
						e.Acceleration = Vector3.new(0, 4, 0)
						e.SpreadAngle = Vector2.new(60, 60)
						e.EmissionDirection = Enum.NormalId.Top
						e.Size = seq(0.6, 0)
						e.Rate = 0
						e.Parent = p
						glintPart, glintEmitter = p, e
					end
					;(glintPart :: Part).Position = cf.Position + Vector3.new(0, size.Y * 0.5 + 0.5, 0)
					;(glintEmitter :: ParticleEmitter):Emit(AmbientModel.coinGlintCount(low))
				end
			end
		end
	end
end

-------------------------------------------------------------------------------- loop
local rainLoop: any = nil
local function stepRain()
	local storm = (weights.Storm or 0) > 0.5
	if storm and not rainLoop then
		rainLoop = Sfx.loop("rainLoop", 0.25)
	elseif not storm and rainLoop then
		rainLoop.stop(2)
		rainLoop = nil
	end
end

local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local now = os.clock()
	tickAcc += dt
	islandAcc += dt
	-- the box follows the camera every 0.1 s, 12 studs up and ahead of it so nothing spawns on the lens
	if tickAcc >= 0.1 then
		local step10 = tickAcc
		tickAcc = 0
		local look = cam.CFrame.LookVector
		local bx, by, bz, hx, hz = AmbientModel.spawnCentre(camPos.X, camPos.Y, camPos.Z, look.X, look.Z, headingX, headingZ, 12)
		headingX, headingZ = hx, hz
		local centre = Vector3.new(bx, by, bz)
		box.CFrame = CFrame.lookAt(centre, centre + Vector3.new(hx, 0, hz))
		AmbientModel.stepWeights(weights, activeIsland, step10, FADE)
		applyRates()
		stepRain()
		stepPen(now, camPos)
	end
	if islandAcc >= 0.25 then
		islandAcc = 0
		detectIsland()
	end
	stepLightning(now, camPos)
end

function AmbientController.start()
	if started then
		return
	end
	started = true
	build()
	RunService.RenderStepped:Connect(step)
end

return AmbientController
