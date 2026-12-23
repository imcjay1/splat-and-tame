--!strict
-- Feedback moments on the client: gate-open fanfare and barrier splat-burst, chest open VFX and SFX, pet level-up
-- sound, glider whoosh, bounce pad boing. Each is cosmetic (the server already decided the outcome) and respects the
-- sfx and lowEffects settings through Audio and Motion. Roblox runtime; the rules are FeedbackLogic (Lune-tested).
--
-- The barrier burst hangs off World's Gates.onBarrierOpening hook, so it can sit alongside any look Ambient adds:
-- this one is a short paint-coloured spray, named SplatBurst, with no dependency on Ambient.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local FeedbackLogic = require(script.Parent.FeedbackLogic)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local FeedbackFx = {}

local player = Players.LocalPlayer
local World = Deps.World
local Config = Deps.Config
local PARTICLE = "rbxasset://textures/particles/sparkles_main.dmp"

local function rootPos(): Vector3?
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function fxFolder(): Folder
	local f = Workspace:FindFirstChild("SplatFeedbackFx")
	if f and f:IsA("Folder") then
		return f
	end
	local n = Instance.new("Folder")
	n.Name = "SplatFeedbackFx"
	n.Parent = Workspace
	return n
end

-- An invisible anchored part carrying one burst emitter; removed after `life` seconds.
local function burst(cf: CFrame, colours: { number }, count: number, speed: NumberRange, size: number, life: number, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = cf
	p.Parent = fxFolder()
	local keys: { ColorSequenceKeypoint } = {}
	for i, c in colours do
		table.insert(keys, ColorSequenceKeypoint.new(if #colours == 1 then (if i == 1 then 0 else 1) else (i - 1) / (#colours - 1), Ui.rgb(c)))
	end
	if #keys == 1 then
		table.insert(keys, ColorSequenceKeypoint.new(1, keys[1].Value))
	end
	local e = Instance.new("ParticleEmitter")
	e.Texture = PARTICLE
	e.Color = ColorSequence.new(keys)
	e.LightEmission = 0.6
	e.Lifetime = NumberRange.new(0.5, 1.0)
	e.Speed = speed
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Rate = 0
	e.Enabled = false
	e.Parent = p
	e:Emit(count)
	Debris:AddItem(p, life)
	return p
end

-- A ring that grows and fades: reads as a shockwave under the sparks.
local function ring(cf: CFrame, colour: number, endSize: number, secs: number)
	local r = Instance.new("Part")
	r.Name = "FeedbackRing"
	r.Anchored = true
	r.CanCollide = false
	r.CanQuery = false
	r.CanTouch = false
	r.CastShadow = false
	r.Material = Enum.Material.Neon
	r.Color = Ui.rgb(colour)
	r.Shape = Enum.PartType.Cylinder
	r.Size = Vector3.new(0.3, 2, 2)
	r.CFrame = cf * CFrame.Angles(0, 0, math.rad(90))
	r.Transparency = 0.2
	r.Parent = fxFolder()
	TweenService:Create(r, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.3, endSize, endSize), Transparency = 1 }):Play()
	Debris:AddItem(r, secs + 0.1)
end

local function lowEffects(): boolean
	return Motion.isLowEffects() or Motion.isReduced()
end

------------------------------------------------------------------------ gate open
local function islandColours(stageId: string): { number }
	local stage = Deps.stages.byId[stageId]
	local isl = if stage then Config.IslandById[stage.island] else nil
	local pal = if isl then isl.palette else nil
	local out: { number } = {}
	for i = 1, 3 do
		if pal and pal[i] then
			table.insert(out, pal[i])
		end
	end
	if #out == 0 then
		out = { 0xFF78BE, 0xFFC93C }
	end
	table.insert(out, 0xFFFFFF)
	return out
end

-- Pass 9: the world gate sequence (Fx/FxGate: shatter, lit path, confetti) owns the visuals when it runs; this
-- keeps only the sounds then. Required lazily, so UI never loads the FX layer at start.
local function fxGateRunning(): boolean
	local client = script.Parent.Parent
	local fx = client:FindFirstChild("Fx")
	local mod = fx and fx:FindFirstChild("FxGate")
	if not mod or not mod:IsA("ModuleScript") then
		return false
	end
	local ok, m = pcall(require, mod)
	return ok and type(m) == "table" and type(m.isRunning) == "function" and m.isRunning() == true
end

-- Called from World's barrier hook: the barrier part is about to swell and fade over `secs`.
function FeedbackFx.barrierOpening(barrier: Part, stageId: string, secs: number)
	-- the gate sounds stay here (the audio agent's hook); FxGate's GateFxBeat events mark the visual beats
	Audio.play("gateFanfare", 0.9)
	Audio.play("splatPop", 0.8)
	if lowEffects() or fxGateRunning() then
		return
	end
	local cf = barrier.CFrame
	local colours = islandColours(stageId)
	local wide = math.max(barrier.Size.X, barrier.Size.Z)
	burst(cf, colours, 46, NumberRange.new(14, 34), 1.4, secs + 1, "SplatBurst")
	-- a second pair of sprays from the two sides of the arch, so the opening reads as a splash across the width
	for _, dx in { -1, 1 } do
		burst(cf * CFrame.new(dx * wide * 0.35, 0, 0), colours, 14, NumberRange.new(10, 22), 1.0, secs + 1, "SplatBurstSide")
	end
	ring(cf, colours[1], math.max(barrier.Size.Y, wide) * 1.2, secs * 0.8)
end

------------------------------------------------------------------------ chests
local function chestList(): ({ { stageId: string, x: number, y: number, z: number } }, { Instance })
	local list: { { stageId: string, x: number, y: number, z: number } } = {}
	local insts: { Instance } = {}
	local all = CollectionService:GetTagged(World.Tags.StageChest)
	table.move(CollectionService:GetTagged(World.Tags.BonusChest), 1, 200, #all + 1, all)
	for _, c in all do
		local id = c:GetAttribute(World.StageAttributes.StageId)
		if type(id) == "string" and c:IsA("PVInstance") then
			local at = c:GetPivot().Position
			table.insert(list, { stageId = id, x = at.X, y = at.Y, z = at.Z })
			table.insert(insts, c)
		end
	end
	return list, insts
end

-- Notify "ChestFound" { stageId, coins }: sparks and a ring at the chest, a coin burst on the HUD and the open sound.
function FeedbackFx.chestOpened(params: any)
	Audio.play("chestOpen", 0.9)
	local stageId = if type(params) == "table" then params.stageId else nil
	local coins = if type(params) == "table" and type(params.coins) == "number" then params.coins else 0
	if lowEffects() or type(stageId) ~= "string" then
		return
	end
	local here = rootPos()
	if not here then
		return
	end
	local list, insts = chestList()
	local i = FeedbackLogic.pickChest(list, stageId, { x = here.X, y = here.Y, z = here.Z })
	local chest = if i then insts[i] else nil
	if not chest or not chest:IsA("PVInstance") then
		return
	end
	local state = ClientState.get()
	local n = FeedbackLogic.chestSparks(coins, if state then state.coins or 0 else 0)
	local cf = CFrame.new(chest:GetPivot().Position + Vector3.new(0, 2.5, 0))
	burst(cf, { Theme.grad.gold.top, 0xFFFFFF, 0xFFE27A }, n, NumberRange.new(10, 26), 1.2, 2, "ChestBurst")
	ring(CFrame.new(cf.Position - Vector3.new(0, 1.5, 0)), Theme.grad.gold.top, 14, 0.6)
end

------------------------------------------------------------------------ pet level-up, glider, bounce pads
function FeedbackFx.petLevelUp()
	Audio.play("petLevelUp", 0.8)
end

local function watchGlide()
	local seen: number? = nil
	local function check()
		local v = player:GetAttribute(World.PlayerAttributes.GlideStart)
		if FeedbackLogic.isNewGlide(seen, v) then
			seen = v :: number
			Audio.play("gliderWhoosh", 0.9)
		end
	end
	player:GetAttributeChangedSignal(World.PlayerAttributes.GlideStart):Connect(check)
	check()
end

-- Bounce pads: poll the pads near the player (CanTouch is off on kit parts, and the server decides the launch). The
-- boing plays when the root is on a pad, at most once per cooldown, so it lines up with the server's launch.
local function watchPads()
	local cd = FeedbackLogic.newCooldown(0.7)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then
			return
		end
		acc = 0
		local here = rootPos()
		if not here then
			return
		end
		for _, pad in CollectionService:GetTagged(World.Tags.BouncePad) do
			if pad:IsA("BasePart") and (pad.Position - here).Magnitude < pad.Size.Magnitude + 8 then
				local l = pad.CFrame:PointToObjectSpace(here)
				if FeedbackLogic.onPadLocal(l.X, l.Y, l.Z, pad.Size.X, pad.Size.Y, pad.Size.Z) and FeedbackLogic.try(cd, "pad", os.clock()) then
					Audio.play("bounceBoing", 0.9)
				end
			end
		end
	end)
end

-- `gates` is World's Gates module (nil when the World client is not there: the fanfare then comes from StageActions).
function FeedbackFx.init(gates: any?)
	if gates and gates.onBarrierOpening then
		gates.onBarrierOpening(FeedbackFx.barrierOpening)
	end
	watchGlide()
	watchPads()
	Deps.Net.onEvent("Notify", function(key: string, params: any)
		if key == "ChestFound" then
			FeedbackFx.chestOpened(params)
		elseif key == "PetLevelUp" then
			FeedbackFx.petLevelUp()
		end
	end)
end

return FeedbackFx
