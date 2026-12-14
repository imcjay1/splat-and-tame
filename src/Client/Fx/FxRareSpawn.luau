--!strict
-- Pass 9: rare spawn moments. The first time this client sees a Rare+ wild creature within range (Config.Fx.rareSpawn):
--   * a rarity-coloured flare shoots up from it to the sky and fades, with a ground ring and a sparkle burst
--     (the long-lived beam and aura are FxAura's; this is the "something rare just appeared" beat);
--   * Events.client RareSpawnSeen { uid, creatureId, rarity, position, distance } fires, for the audio cue;
--   * while it is off screen, a soft glint on the screen edge points at it for a few seconds (the rarest, nearest
--     one only), hidden while a centre card is up.
-- "First time" is by Uid, so a creature that streams back in does not flare twice. Creatures reserved for another
-- player and revealed (tamed) ones are skipped. Client-only and cosmetic.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)
local FxEdgeModel = require(script.Parent.FxEdgeModel)

local Contracts = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any

local Cfg = FxKit.cfg
local R = Cfg.rareSpawn
local E = R.edge
local A = World.CreatureAttributes
local player = Players.LocalPlayer

local FxRareSpawn = {}

local seen = { order = {}, set = {} }
type Glint = { model: Model, rank: number, colour: Color3, armedAt: number }
local glints: { [Model]: Glint } = {}

-- Present (the centre-card door) is optional: without it the glint simply never hides for a card.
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

local function camPos(): Vector3
	local cam = Workspace.CurrentCamera
	return if cam then cam.CFrame.Position else Vector3.zero
end

---------------------------------------------------------------- the flare
-- Fx.play("rareFlare", { model | pos, rarity }): the spawn flare on its own (also used by FxRareSpawn itself).
function FxRareSpawn.flare(opts: any)
	local rarity = opts.rarity
	local pos: Vector3? = opts.pos
	local model: Model? = if typeof(opts.model) == "Instance" and opts.model:IsA("Model") then opts.model else nil
	if not pos and model then
		local c = FxKit.centrePart(model)
		pos = if c then c.Position else nil
	end
	if not pos then
		return
	end
	local p = FxRarity.profile(Cfg, rarity)
	local spec = FxRarity.aura(Cfg, rarity)
	local k = if spec and spec.beamScale then spec.beamScale else 0.6
	local main, light, deep = FxKit.c3(p.colours[1]), FxKit.c3(p.colours[2]), FxKit.c3(p.colours[3])
	local base = pos :: Vector3
	local col = if p.prism then FxKit.prism else ColorSequence.new(light, main)
	local width = R.width * (0.6 + 0.4 * k)
	local height = R.height * (0.6 + 0.4 * k)
	local rig = FxKit.beam(base, base, "fx_sky_beam", col, width, width * 0.3, 1)
	rig.beam.TextureSpeed = 1.2
	FxKit.every(function(_dt, age)
		if model and not model.Parent then
			FxKit.releaseBeam(rig)
			return false
		end
		local here = base
		if model then
			local c = FxKit.centrePart(model)
			here = if c then c.Position else base
		end
		local up = math.clamp(age / R.rise, 0, 1)
		up = 1 - (1 - up) ^ 3
		rig.a.CFrame = CFrame.new(here)
		rig.b.CFrame = CFrame.new(here + Vector3.new(0, height * up, 0))
		local fade = math.clamp((age - R.time * 0.45) / (R.time * 0.55), 0, 1)
		rig.beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05 + 0.95 * fade),
			NumberSequenceKeypoint.new(0.8, 0.45 + 0.55 * fade),
			NumberSequenceKeypoint.new(1, 1),
		})
		rig.beam.Width0 = width * (1 - 0.5 * fade)
		if age >= R.time then
			FxKit.releaseBeam(rig)
			return false
		end
		return true
	end)
	local ext = if model then FxKit.extent(model) else Vector3.new(4, 4, 4)
	local ground = base - Vector3.new(0, ext.Y * 0.5, 0)
	FxKit.ring(ground + Vector3.new(0, 0.15, 0), light, 2, R.ring * (0.7 + 0.3 * k), 0.8)
	FxKit.burst(base, { tex = "sparkle_4pt", size = { 0.7, 0 }, life = { 0.7, 1.2 }, speed = { 6, 14 }, spread = 40, drag = 1.5,
		accel = { 0, 6, 0 }, light = 1 }, R.sparkles, { priority = "reward", colour = { p.colours[2], p.colours[1], 0xFFFFFF },
		perParticle = true, scale = 0.6 + 0.4 * k })
	FxKit.flash(base + Vector3.new(0, 3, 0), deep, 3 * k, 30, 0.7)
end

---------------------------------------------------------------- spotting
-- the edge glint's frame step (below) and its state, declared here because spotting starts it
local stepGlint: (number, number) -> boolean
local shown = false
local looping = false

local function consider(model: Model)
	if not model.Parent or model:GetAttribute("Revealed") == true then
		return
	end
	local rarity = model:GetAttribute(A.Rarity)
	if type(rarity) ~= "string" then
		return
	end
	local rank = FxRarity.rank(Cfg, rarity)
	if rank < E.minRank or not FxRarity.aura(Cfg, rarity) then
		return
	end
	local reserved = model:GetAttribute(A.ReservedFor)
	if type(reserved) == "number" and reserved ~= 0 and reserved ~= player.UserId then
		return
	end
	local uid = model:GetAttribute(A.Uid)
	if type(uid) ~= "string" then
		return
	end
	local c = FxKit.centrePart(model)
	if not c then
		return
	end
	local d = (c.Position - camPos()).Magnitude
	if d > R.range then
		return -- not seen yet: a later stream-in or approach may still count as the first sight
	end
	if not FxEdgeModel.firstSight(seen, uid, R.remember) then
		return
	end
	FxRareSpawn.flare({ model = model, rarity = rarity })
	local creatureId = model:GetAttribute(A.CreatureId)
	Events.client:emit(Events.Names.RareSpawnSeen, {
		uid = uid,
		creatureId = if type(creatureId) == "string" then creatureId else "",
		rarity = rarity,
		position = c.Position,
		distance = d,
	})
	if d <= E.range then
		local p = FxRarity.profile(Cfg, rarity)
		glints[model] = { model = model, rank = rank, colour = FxKit.c3(p.colours[2]), armedAt = os.clock() }
		if not looping then
			looping = true
			FxKit.every(stepGlint)
		end
	end
end

-- Creatures out of range when they appear are re-checked as the player moves.
local pending: { [Model]: boolean } = {}

-- Only Rare+ (or not yet known) creatures wait in `pending`; commoner ones are never looked at again.
local function queue(model: Model)
	local rarity = model:GetAttribute(A.Rarity)
	if type(rarity) == "string" and FxRarity.rank(Cfg, rarity) < E.minRank then
		pending[model] = nil
		return
	end
	pending[model] = true
	consider(model)
end

local function watch(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	queue(model)
	-- the server may set Rarity after tagging
	model:GetAttributeChangedSignal(A.Rarity):Connect(function()
		queue(model)
	end)
end

---------------------------------------------------------------- the edge glint
local gui: ScreenGui? = nil
local glow: ImageLabel? = nil
local streak: ImageLabel? = nil
local spark: ImageLabel? = nil

-- Runs inside the frame loop, so it never waits: no PlayerGui yet means no glint this frame.
local function ensureGui(): (ScreenGui?, ImageLabel, ImageLabel, ImageLabel)
	if gui and gui.Parent and glow and streak and spark then
		return gui, glow, streak, spark
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local g = Instance.new("ScreenGui")
	g.Name = "FxRareEdge"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 2 -- over the reticle (1), under the touch buttons (9) and the HUD (10)
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local function img(name: string, tex: string, z: number): ImageLabel
		local i = Instance.new("ImageLabel")
		i.Name = name
		i.BackgroundTransparency = 1
		i.AnchorPoint = Vector2.new(0.5, 0.5)
		i.Image = FxKit.texture(tex)
		i.ImageTransparency = 1
		i.Active = false
		i.Interactable = false
		i.ZIndex = z
		i.Parent = g
		return i
	end
	local gl = img("Glow", "glow_soft", 1)
	local st = img("Streak", "glow_soft", 2)
	local sp = img("Spark", "sparkle_4pt", 3)
	if not playerGui then
		g:Destroy()
		return nil, gl, st, sp
	end
	g.Parent = playerGui
	gui, glow, streak, spark = g, gl, st, sp
	return g, gl, st, sp
end

local function hideGlint()
	if not shown then
		return
	end
	shown = false
	if glow and streak and spark then
		glow.ImageTransparency = 1
		streak.ImageTransparency = 1
		spark.ImageTransparency = 1
	end
end

-- Runs on FxKit's frame loop only while a glint is armed (transient: nothing per frame at rest).
function stepGlint(_dt: number, age: number): boolean
	if next(glints) == nil then
		hideGlint()
		looping = false
		return false
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return true
	end
	local now = os.clock()
	local cp = cam.CFrame.Position
	local list = {}
	for model, g in glints do
		local c = if model.Parent and model:GetAttribute("Revealed") ~= true then FxKit.centrePart(model) else nil
		if not c or now - g.armedAt >= E.seconds then
			glints[model] = nil
		else
			table.insert(list, { key = model, rank = g.rank, d = (c.Position - cp).Magnitude })
		end
	end
	local busy = Present ~= nil and Present.isBusy() == true
	local pick: Model? = if busy then nil else FxEdgeModel.pick(list)
	if not pick then
		hideGlint()
		return true
	end
	local g = glints[pick]
	local c = FxKit.centrePart(pick)
	if not g or not c then
		hideGlint()
		return true
	end
	local made, gl, st, sp = ensureGui()
	if not made then
		return true
	end
	local vp = cam.ViewportSize
	local sp3 = cam:WorldToViewportPoint(c.Position)
	local tier = FxKit.form()
	local size = E.size[tier] or E.size.phone
	local topInset = GuiService:GetGuiInset().Y
	local edge = FxEdgeModel.place(sp3.X, sp3.Y, sp3.Z, vp.X, vp.Y, E.inset, size, topInset)
	if edge.onScreen then
		hideGlint()
		return true
	end
	shown = true
	local reduced = FxKit.reduced()
	-- reduced motion: a steady glint (no breathing, no spin), still fading in and out
	local a = if reduced then FxEdgeModel.steadyAlpha(now - g.armedAt, E) else FxEdgeModel.alpha(now - g.armedAt, E)
	local deg = math.deg(edge.angle)
	gl.Size = UDim2.fromOffset(size, size)
	gl.Position = UDim2.fromOffset(edge.x, edge.y)
	gl.ImageColor3 = g.colour
	gl.ImageTransparency = a
	-- a soft streak along the direction, nudged towards the edge, reads as "over there"
	st.Size = UDim2.fromOffset(size * 1.1, size * 0.34)
	st.Position = UDim2.fromOffset(edge.x + math.cos(edge.angle) * size * 0.18, edge.y + math.sin(edge.angle) * size * 0.18)
	st.Rotation = deg
	st.ImageColor3 = Color3.new(1, 1, 1)
	st.ImageTransparency = 1 - (1 - a) * 0.8
	sp.Size = UDim2.fromOffset(size * 0.55, size * 0.55)
	sp.Position = gl.Position
	sp.Rotation = if reduced then 0 else (age * 40) % 360
	sp.ImageColor3 = Color3.new(1, 1, 1)
	sp.ImageTransparency = a
	return true
end

function FxRareSpawn.start()
	local tag = World.Tags.LiveCreature
	for _, inst in CollectionService:GetTagged(tag) do
		watch(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		if inst:IsA("Model") then
			pending[inst] = nil
			glints[inst] = nil
		end
	end)
	-- creatures that were out of range when they appeared: re-check twice a second as the player moves
	task.spawn(function()
		while true do
			task.wait(0.5)
			for model in pending do
				if not model.Parent then
					pending[model] = nil
				else
					local uid = model:GetAttribute(A.Uid)
					if type(uid) == "string" and seen.set[uid] then
						pending[model] = nil
					else
						pcall(consider, model)
					end
				end
			end
		end
	end)
end

return FxRareSpawn
