--!strict
-- Pen life, on this client only. The server places each pen creature once per layout at a home position and
-- never animates it (see Server/Creatures/PenDisplay). This module reads the home and layout from the model's
-- attributes and writes the creature's root CFrame itself: walkers roam the whole pen and meet each other,
-- anything with wings flies loops over it, and the plinth pets take turns to leave their plinth or show off.
-- It never reads the root CFrame back, which is also why Blaster's PoseSmoother (which treats any change to
-- the root as a new target and eases towards it) cannot loop with us.
--
-- isle5: the pen is a stage of steps (Logic/PetStage). A walker roams its own step and never leaves it; the giant on
-- the top step keeps to its place; a flyer hovers over its place facing the street, so everyone's pets stay in view,
-- and the plinth flyers take their turns to tour the whole plot high over the others.
--
-- Budget: at most PenBudget.MAX_FULL creatures update every frame with effects; the rest of the nearby ones
-- move at 10 Hz without effects; anything beyond PenBudget.NEAR_RADIUS of the camera is skipped.
-- lowEffects: no effects, no chases or swoops. reducedMotion: slower, and no chases, swoops, banking,
-- hops, spins or arrival drop. Pets still walk and fly in both: standing still is what the pen used to do.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local ClipLib = require(Shared:WaitForChild("Clips"):WaitForChild("ClipLib")) :: any
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Blaster = script.Parent.Parent:WaitForChild("Blaster")
local FxSettings = require(Blaster:WaitForChild("FxSettings")) :: any

-- UI.Audio is optional and respects the sfx setting itself; a missing or failing module is silent.
local audio: any = nil
local audioTried = false
local function playSound(key: string, volume: number?)
	if not audioTried then
		audioTried = true
		local ui = script.Parent.Parent:FindFirstChild("UI")
		local mod = ui and ui:FindFirstChild("Audio")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok then
				audio = m
			end
		end
	end
	if audio and type(audio.play) == "function" then
		pcall(audio.play, key, volume)
	end
end

local PenWander = require(script.Parent.PenWander)
local PenFlight = require(script.Parent.PenFlight)
local PenPose = require(script.Parent.PenPose)
local PenBudget = require(script.Parent.PenBudget)
local PenFx = require(script.Parent.PenFx)
local Fx = script.Parent.Parent:WaitForChild("Fx")
local TrickLogic = require(Fx:WaitForChild("TrickLogic"))
local Veil = require(Fx:WaitForChild("Veil"))

local PenController = {}

local player = Players.LocalPlayer
local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

-- Ordered before Blaster's PoseSmoother (Camera - 1) so it eases our writes, 10 Hz ones included.
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value - 2
local SLOW_PASS = 0.25
local STRIDE = 1.6 -- studs per hop or footstep
local HOP_HEIGHT = 0.35
local BOB_AMP = 0.1
local MAX_SCALED = 2 -- creatures being uniformly squashed at once (ScaleTo is not free)
local ATTENTION_RADIUS = 30
local SQUASH_STRENGTH = 0.7
local PLINTH_H = 0.35 -- mirrors Server/Creatures/PenDisplay
local BODY_FRACTION = 0.72 -- PenRadius is half the footprint diagonal, so pets may come closer than that
local PARTNER_RANGE = 14
local ARRIVE = 0.5

type Action = { kind: string, t: number, dur: number }

type Creature = {
	id: number,
	model: Model,
	root: BasePart,
	view: PenView,
	home: Vector3,
	pivotRot: CFrame, -- root pose in pivot space, rotation only
	pivotPos: Vector3, -- root position in pivot space at baseScale
	baseScale: number,
	scale: number,
	foot: number,
	restLift: number, -- pack hover models rest a little off the ground
	radius: number,
	height: number,
	value: number,
	rank: number,
	rarityColour: Color3,
	phase: number,
	walkSpeed: number,
	flies: boolean,
	floats: boolean, -- drifts low and slowly (Hover without wings)
	star: boolean, -- has a plinth
	resting: boolean, -- overflow on the bench: potters in its own cell
	hidden: boolean, -- did not fit the layout
	placed: boolean, -- false until PenHome has arrived
	cell: PenWander.Rect?,
	step: PenWander.Rect?, -- the whole step it lives on
	floor: number?, -- top of that step
	hero: boolean, -- the giant in the middle of the top step
	lane: number,

	state: PenWander.State, -- x, z and yaw for walkers and flyers alike
	h: number, -- height above the resting ground level
	mode: string,
	modeT: number,
	modeDur: number,
	blockedT: number,
	legs: number,
	partner: Creature?,
	path: PenFlight.Path?,
	theta: number,
	replanAt: number,
	bank: number,
	pitch: number,
	speed: number, -- level speed this update, for clips and effects
	travelled: number,
	stepAcc: number,
	trailAcc: number,
	shadow: Part?,

	clips: { [string]: number }, -- clip name to seconds, 0 when the model has no such clip
	loopKey: string,
	clipSerial: number,
	onceUntil: number,
	veil: Veil.Veil?, -- only while a Trick with one plays (Blendle)
	trickFrom: number,

	tier: string,
	slowAcc: number,
	looking: boolean,
	attentionX: number?,
	attentionZ: number?,
	attentionUntil: number,
	action: Action?,
	arrivalT: number?,
	nextShimmerAt: number?,
	shimmerLeft: number,
	dead: boolean,
}

type PenView = {
	folder: Folder,
	mine: boolean,
	rect: PenWander.Rect?,
	list: { Creature },
	bodies: { PenWander.Body },
	stars: PenBudget.Stars,
	tall: number, -- top of the tallest pet on the ground (world height), so a touring flyer passes over it
	flyers: number,
}

local pens: { [Folder]: PenView } = {}
local byModel: { [Model]: Creature } = {}
local nextId = 0
local fullSet: { [number]: boolean } = {}
local started = false
local slowAcc = 0
local scaledNow = 0
local tickCount = 0
local lastCamPos = Vector3.zero

local low, reduced = false, false

-- robux12: the bought animals' Trick. Only this player's own, only the nearest one, and only as its plinth turn, so the
-- pen never has more going on than its budget (PenBudget.nextStar) already allows.
local trickster: number? = nil -- the id of the one that may
local nextTrickAt = 0

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function numberAttr(inst: Instance, name: string, default: number): number
	local v = inst:GetAttribute(name)
	return if type(v) == "number" then v else default
end

------------------------------------------------------------------------ clips
-- The licensed kit is looked up at runtime (its code never enters git) and every call may quietly do nothing.
local kit: any = nil
local kitAt = -10
local function animationKit(): any
	if not kit and os.clock() - kitAt > 10 then
		kitAt = os.clock()
		local mod = ClipLib.kitModule()
		if mod then
			local ok, result = pcall(require, mod)
			if ok and type(result) == "table" then
				kit = result
			end
		end
	end
	return kit
end

local function clipLength(c: Creature, name: string): number
	local cached = c.clips[name]
	if cached then
		return cached
	end
	local folder = ClipLib.source(c.model)
	local best = if ClipLib.find(c.model, name) then math.max(ClipLib.length(c.model, name), 0.1) else 0
	-- not cached while the folder is missing: it may still be on its way
	if folder then
		c.clips[name] = best
	end
	return best
end

local function writeClip(c: Creature, name: string, looped: boolean, speed: number)
	c.clipSerial += 1
	local m = c.model
	if c.veil then
		c.veil.clear() -- whatever cut the Trick short, he is whole in the next clip
		c.veil = nil
	end
	m:SetAttribute("Clip", name)
	m:SetAttribute("ClipLooped", looped)
	m:SetAttribute("ClipSpeed", speed)
	-- far above anything the server or kit hands out, so it always reads as a new play
	m:SetAttribute("ClipId", 200000 + c.clipSerial)
end

local FALLBACK: { [string]: { string } } = {
	Idle = { "Idle" },
	Walk = { "Walk" },
	Run = { "Run", "Walk" },
	Fly = { "Fly", "Walk", "Idle" },
}

-- Keeps the right loop running, with the playback speed matched to how fast the pet is going.
local function setLoop(c: Creature, kind: string, studsPerSecond: number, now: number)
	if now < c.onceUntil then
		return
	end
	local natural = 2.2 * math.clamp(c.height / 3.5, 0.7, 2.2) * (if kind == "Run" then 1.8 elseif kind == "Fly" then 2.2 else 1)
	local speed = if kind == "Idle" then 1 else math.clamp(studsPerSecond / natural, 0.7, 1.8)
	speed = math.floor(speed * 4 + 0.5) / 4
	local key = kind .. tostring(speed)
	if key == c.loopKey then
		return
	end
	c.loopKey = key
	local motion = if kind == "Idle" then "idle" elseif kind == "Run" then "run" else "walk"
	local k = animationKit()
	if k and type(k.setMotion) == "function" and c.model:GetAttribute("AnimalId") ~= nil then
		pcall(k.setMotion, c.model, motion, if kind == "Idle" then 0 else studsPerSecond)
	else
		c.model:SetAttribute("Motion", motion)
	end
	for _, name in FALLBACK[kind] do
		if clipLength(c, name) > 0 then
			writeClip(c, name, true, speed)
			return
		end
	end
end

-- A one-off (Eat, Celebrate). Returns its length, 0 when the model cannot play it.
local function playOnce(c: Creature, name: string, now: number): number
	local seconds = clipLength(c, name)
	if seconds > 0 then
		writeClip(c, name, false, 1)
	else
		local k = animationKit()
		if k and type(k.play) == "function" and c.model:GetAttribute("AnimalId") ~= nil then
			local ok, result = pcall(k.play, c.model, name, { looped = false })
			if ok and type(result) == "number" then
				seconds = result
			end
		end
	end
	if seconds > 0 then
		c.onceUntil = now + seconds
		c.loopKey = ""
	end
	return seconds
end

------------------------------------------------------------------------ tracking
local function penRect(folder: Folder): PenWander.Rect?
	local centre = folder:GetAttribute("PenCenter")
	local size = folder:GetAttribute("PenSize")
	if typeof(centre) == "Vector3" and typeof(size) == "Vector3" then
		return PenWander.rect(centre.X, centre.Z, size.X, size.Z, numberAttr(folder, "PenYaw", 0))
	end
	return nil
end

local function rectOf(c: Creature): PenWander.Rect
	-- without a pen rectangle (attribute missing) roam a small square round the home
	return (if c.hero or c.resting then c.cell else c.step) or c.view.rect or PenWander.rect(c.home.X, c.home.Z, 12, 12, 0)
end

local function floorY(c: Creature): number
	if c.floor then
		return c.floor
	end
	local centre = c.view.folder:GetAttribute("PenCenter")
	return if typeof(centre) == "Vector3" then centre.Y else c.home.Y - c.foot - c.restLift
end

local function plinthRadius(c: Creature): number
	return math.clamp(c.radius * 0.9, 1.4, 6)
end

local function homeDistance(c: Creature): number
	local dx, dz = c.state.x - c.home.X, c.state.z - c.home.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function faceFront(c: Creature): number
	return numberAttr(c.model, "PenFaceYaw", c.state.yaw)
end

local function worldY(c: Creature): number
	return floorY(c) + c.foot + c.restLift + 0.05 + c.h
end

local function feetPos(c: Creature): Vector3
	return Vector3.new(c.state.x, worldY(c) - c.foot, c.state.z)
end

-- The ground a path is drawn on: the whole stage on tour, otherwise the pet's own step.
local function pathRect(c: Creature): PenWander.Rect
	return if c.mode == "tour" and c.view.rect then c.view.rect else rectOf(c)
end

local function planPath(c: Creature, tour: boolean, now: number)
	local speed = (if c.floats then 2.8 else 5.5) * (if c.rank >= 6 then 0.8 else 1) * (if reduced then 0.6 else 1)
	local r = c.view.rect
	if tour and r then
		-- round the whole plot, over the top of everyone
		local height = math.max(c.view.tall - floorY(c), 6) + 3 + (c.lane % 4) * 1.8
		c.path = PenFlight.plan(r.hx, r.hz, math.min(c.radius, r.hx * 0.5), height, speed * 2.2, 1, 0, 0, rand)
	else
		-- in the air over its own place: big enough a loop to look alive, small enough to stay clear of its neighbours
		local own = rectOf(c)
		local cx, cz = PenWander.toLocal(own, c.home.X, c.home.Z)
		local loop = math.clamp(c.radius * 0.25, 0.5, 1.4)
		c.path = {
			cx = cx, cz = cz, ax = loop, az = loop * 0.7, eight = rand() < 0.5, dir = if rand() < 0.5 then -1 else 1,
			height = (if c.floats then 0.8 else 1.6) + (c.lane % 3) * 0.5, wave = 0.4, speed = speed * 0.3,
		}
	end
	c.replanAt = now + 18 + rand() * 14
end

-- Re-reads the layout. The pet is not moved: it walks or flies to wherever its new home is.
local function readAttributes(c: Creature)
	local model = c.model
	c.hidden = model:GetAttribute("PenHidden") == true
	local h = model:GetAttribute("PenHome")
	if typeof(h) ~= "Vector3" then
		return
	end
	local changed = not c.placed or (h - c.home).Magnitude > 0.05
	local oldFloor = c.floor
	c.home = h
	c.radius = numberAttr(model, "PenRadius", c.radius)
	c.height = numberAttr(model, "PenHeight", c.height)
	c.foot = numberAttr(model, "PenFoot", c.foot)
	c.value = numberAttr(model, "PenValue", c.value)
	c.star = model:GetAttribute("PenPedestal") == true
	c.resting = model:GetAttribute("PenRest") == true
	local ns = numberAttr(model, "PenScale", c.baseScale)
	if math.abs(ns - c.baseScale) > 1e-4 then
		c.pivotPos = c.pivotPos * (ns / c.baseScale)
		c.scale = ns
		c.baseScale = ns
	end
	c.restLift = numberAttr(model, "RestHover", 0) * c.baseScale
	local size = model:GetAttribute("PenCell")
	local yaw = numberAttr(c.view.folder, "PenYaw", 0)
	c.cell = if typeof(size) == "Vector3" then PenWander.rect(h.X, h.Z, size.X, size.Z, yaw) else nil
	c.hero = model:GetAttribute("PenHero") == true
	local floor = model:GetAttribute("PenFloorY")
	c.floor = if type(floor) == "number" then floor else nil
	local whole = c.view.rect
	if whole and c.floor and typeof(size) == "Vector3" then
		local _, lz = PenWander.toLocal(whole, h.X, h.Z)
		local mx, mz = PenWander.toWorld(whole, 0, lz)
		c.step = PenWander.rect(mx, mz, whole.hx * 2, size.Z, yaw)
	end
	if not c.placed then
		c.placed = true
		c.state.x, c.state.z, c.state.tx, c.state.tz = h.X, h.Z, h.X, h.Z
		c.state.yaw = faceFront(c)
		c.state.faceYaw = c.state.yaw
		c.h = if c.star then PLINTH_H else 0
	elseif changed then
		c.path = nil
		if c.floor ~= oldFloor and not c.flies then
			-- moved to another step (it earned a better one, or the stage grew): it hops there, it cannot walk through
			c.state.x, c.state.z, c.state.tx, c.state.tz = h.X, h.Z, h.X, h.Z
			c.mode, c.modeT, c.modeDur = "idle", 0, 1 + rand()
			c.h = if c.star then PLINTH_H else 0
		end
	end
end

local function freeShadow(c: Creature)
	if c.shadow then
		PenFx.freeShadow(c.shadow)
		c.shadow = nil
	end
end

local function setMode(c: Creature, mode: string, duration: number)
	c.mode, c.modeT, c.modeDur, c.blockedT = mode, 0, duration, 0
end

-- Frees a pet (and whoever it was playing with) to choose again.
local function toIdle(c: Creature, wait: number)
	local p = c.partner
	c.partner = nil
	setMode(c, "idle", wait)
	if p and p.partner == c then
		p.partner = nil
		setMode(p, "idle", wait + rand())
	end
	local stars = c.view.stars
	if stars.current == c.id then
		PenBudget.endTurn(stars, os.clock(), rand)
	end
end

-- Asked of the template, which is always whole: a pet that has only just replicated may not have its wings yet, and
-- was then taken for a walker for good.
local function hasWings(pet: Model): boolean
	local templates = ReplicatedStorage:FindFirstChild("CreatureModels")
	local model = (templates and templates:FindFirstChild(pet.Name)) or pet
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and string.find(d.Name, "Wing", 1, true) then
			return true
		end
	end
	return false
end

local applyPose: (Creature, number, number, number, number, number) -> ()

local function trackModel(view: PenView, model: Model)
	if byModel[model] or not model:IsA("Model") then
		return
	end
	local root = model.PrimaryPart
	if not root then
		-- PrimaryPart can replicate some time after the model: wait for it, or the pet stands still for good
		task.spawn(function()
			for _ = 1, 100 do
				task.wait(0.1)
				if model.Parent ~= view.folder or byModel[model] then
					return
				end
				if model.PrimaryPart then
					trackModel(view, model)
					return
				end
			end
		end)
		return
	end
	local homeAttr = model:GetAttribute("PenHome")
	local pivot = model:GetPivot()
	local home = if typeof(homeAttr) == "Vector3" then homeAttr else pivot.Position
	local toRoot = CFrame.new(pivot.Position):ToObjectSpace(root.CFrame)
	local rarityId = model:GetAttribute("Rarity")
	local rdef = if type(rarityId) == "string" then Config.RarityById[rarityId] else nil
	local rank = if rdef then rdef.rank else 1
	local def = Config.CreatureById[model.Name]
	-- robux12: a bought animal goes by its row: Swatchtail has little wings and walks
	local winged = hasWings(model) and not (def ~= nil and def.exclusive == true and def.movement == "Walk")
	local flies = winged or (def ~= nil and def.movement ~= "Walk")
	local now = os.clock()
	nextId += 1
	local params = PenWander.params(1)
	local c: Creature = {
		id = nextId,
		model = model,
		root = root,
		view = view,
		home = home,
		pivotRot = toRoot.Rotation,
		pivotPos = toRoot.Position,
		baseScale = model:GetScale(),
		scale = model:GetScale(),
		foot = 0,
		restLift = 0,
		radius = 2,
		height = 3,
		value = 0,
		rank = rank,
		rarityColour = if rdef then colour3(rdef.colour) else Color3.new(1, 1, 1),
		phase = rand() * 6.28,
		walkSpeed = math.clamp((if def then def.walkSpeed else 4) * 0.45, 1.4, 3.2),
		flies = flies,
		floats = not winged and def ~= nil and def.movement == "Hover",
		star = false,
		resting = false,
		hidden = false,
		placed = false,
		cell = nil,
		step = nil,
		floor = nil,
		hero = false,
		lane = 0,
		state = PenWander.new(home.X, home.Z, 0, rand, params),
		h = 0,
		mode = if flies then "fly" else "idle",
		modeT = 0,
		modeDur = 0.5 + rand() * 2.5,
		blockedT = 0,
		legs = 0,
		partner = nil,
		path = nil,
		theta = rand() * 12.56,
		replanAt = 0,
		bank = 0,
		pitch = 0,
		speed = 0,
		travelled = rand() * STRIDE,
		stepAcc = 0,
		trailAcc = 0,
		shadow = nil,
		clips = {},
		loopKey = "",
		clipSerial = 0,
		onceUntil = 0,
		veil = nil,
		trickFrom = 0,
		tier = "skip",
		slowAcc = 0,
		looking = false,
		attentionX = nil,
		attentionZ = nil,
		attentionUntil = 0,
		action = nil,
		arrivalT = nil,
		nextShimmerAt = nil,
		shimmerLeft = 0,
		dead = false,
	}
	if flies then
		c.lane = view.flyers
		view.flyers += 1
	end
	-- tells Fx/RareSetMotion to leave this copy's clips to us
	model:SetAttribute("PenDriven", true)
	readAttributes(c)
	local delay = PenBudget.nextShimmerDelay(rank, rand)
	if delay then
		c.nextShimmerAt = now + delay
	end
	-- a creature added after the pen first filled carries the server time it arrived
	local arrivedAt = model:GetAttribute("PenArrivedAt")
	if type(arrivedAt) == "number" then
		local age = Workspace:GetServerTimeNow() - arrivedAt
		if PenBudget.isFreshArrival(age, PenBudget.ARRIVAL_WINDOW) then
			c.arrivalT = age
		end
	end
	byModel[model] = c
	table.insert(view.list, c)
	-- the server moves a pet's home when the pen changes (new tame, rank change)
	model:GetAttributeChangedSignal("PenLayoutRev"):Connect(function()
		if not c.dead then
			readAttributes(c)
		end
	end)
	model.Destroying:Connect(function()
		c.dead = true
		byModel[model] = nil
		toIdle(c, 0.5)
		freeShadow(c)
		local i = table.find(view.list, c)
		if i then
			table.remove(view.list, i)
		end
		if c.scale ~= c.baseScale then
			scaledNow = math.max(0, scaledNow - 1)
		end
	end)
	slowAcc = SLOW_PASS -- classify the newcomer on the next frame
	if c.arrivalT then
		-- start it in the air at once so it never shows at home for a frame before dropping
		c.tier = "full"
		applyPose(c, PenPose.arrival(-1), 0, 0, 0, c.baseScale)
		-- the others turn to look at the newcomer
		for _, o in view.list do
			if o ~= c then
				local dx, dz = o.state.x - c.state.x, o.state.z - c.state.z
				if dx * dx + dz * dz <= ATTENTION_RADIUS * ATTENTION_RADIUS then
					o.attentionX, o.attentionZ = c.state.x, c.state.z
					o.attentionUntil = now + 1.6 + rand() * 1.2
				end
			end
		end
	end
end

local function trackFolder(folder: Instance)
	if not folder:IsA("Folder") or pens[folder] then
		return
	end
	local view: PenView = {
		folder = folder,
		mine = folder.Name == tostring(player.UserId),
		rect = penRect(folder),
		list = {},
		bodies = {},
		stars = PenBudget.newStars(os.clock()),
		tall = 3,
		flyers = 0,
	}
	pens[folder] = view
	for _, m in folder:GetChildren() do
		trackModel(view, m :: Model)
	end
	folder.ChildAdded:Connect(function(m)
		if m:IsA("Model") then
			-- the rectangle attributes are set before the first model, but refresh once to be safe
			view.rect = view.rect or penRect(folder)
			trackModel(view, m)
		end
	end)
	folder.Destroying:Connect(function()
		for _, c in view.list do
			freeShadow(c)
		end
		pens[folder] = nil
	end)
end

------------------------------------------------------------------------ pose
applyPose = function(c: Creature, lift: number, roll: number, pitch: number, yawAdd: number, scale: number)
	local s = c.state
	local k = scale / c.baseScale
	-- ScaleTo scales about the pivot, so the feet move by foot * (k - 1); put them back
	local y = worldY(c) + lift + c.foot * (k - 1)
	local pivot = CFrame.new(s.x, y, s.z) * CFrame.Angles(0, s.yaw + yawAdd, 0) * CFrame.Angles(pitch, 0, roll)
	c.root.CFrame = pivot * (c.pivotRot + c.pivotPos * k)
end

local function setScale(c: Creature, target: number)
	if math.abs(target - c.scale) < 0.004 then
		return
	end
	if c.scale == c.baseScale and target ~= c.baseScale then
		if scaledNow >= MAX_SCALED then
			return
		end
		scaledNow += 1
	elseif target == c.baseScale and c.scale ~= c.baseScale then
		scaledNow = math.max(0, scaledNow - 1)
	end
	c.scale = target
	pcall(function()
		c.model:ScaleTo(target)
	end)
end

local function startAction(c: Creature, kind: string)
	if c.action or c.arrivalT or reduced then
		return
	end
	local dur = if kind == "spin" then PenPose.SPIN_TOTAL else PenPose.BOUNCE_TOTAL
	c.action = { kind = kind, t = 0, dur = dur }
end

-- Celebrate, or a bounce or spin for a model that has no such clip. Returns how long it takes.
local function celebrate(c: Creature, now: number): number
	local seconds = playOnce(c, "Celebrate", now)
	if seconds > 0 then
		return seconds
	end
	local kind = if rand() < 0.65 then "bounce" else "spin"
	startAction(c, kind)
	return PenPose.BOUNCE_TOTAL
end

local function mayTrick(c: Creature, now: number): boolean
	return c.id == trickster and now >= nextTrickAt and c.tier == "full" and not low and not reduced and clipLength(c, "Trick") > 0
end

-- What a plinth turn shows: a bought animal's Trick when it is due, else the ordinary Celebrate.
local function perform(c: Creature, now: number): number
	if mayTrick(c, now) then
		nextTrickAt = now + TrickLogic.penGap(rand())
		local seconds = playOnce(c, "Trick", now)
		c.veil, c.trickFrom = Veil.bind(c.model), now
		return seconds
	end
	return celebrate(c, now)
end

------------------------------------------------------------------------ walkers
local function turnTo(c: Creature, x: number, z: number, maxTurn: number)
	local dx, dz = x - c.state.x, z - c.state.z
	if dx * dx + dz * dz > 0.01 then
		c.state.yaw = PenWander.turnToward(c.state.yaw, PenWander.yawTo(dx, dz), maxTurn)
	end
end

local function findPartner(c: Creature): Creature?
	local best: Creature? = nil
	local bestD = PARTNER_RANGE * PARTNER_RANGE
	for _, o in c.view.list do
		if o ~= c and o.floor == c.floor and not o.hero and not o.flies and not o.star and not o.resting and not o.hidden and not o.partner and not o.arrivalT
			and o.tier ~= "skip" and (o.mode == "idle" or o.mode == "walk") then
			local dx, dz = o.state.x - c.state.x, o.state.z - c.state.z
			local d = dx * dx + dz * dz
			if d < bestD then
				best, bestD = o, d
			end
		end
	end
	return best
end

local function walkTo(c: Creature, mode: string, area: PenWander.Rect)
	local s = c.state
	s.tx, s.tz = PenWander.pickTarget(area, s.x, s.z, c.radius * 0.9 + 0.3, 2.5, if c.resting then 4 else 12, rand)
	setMode(c, mode, 9)
end

local function choose(c: Creature, now: number)
	local kind: string
	local partner: Creature? = nil
	if c.star then
		-- between turns it looks about, eats and goes for short strolls (Cameron: the animals should move around the pen)
		local r = rand()
		kind = if r < 0.25 then "eat" elseif r < 0.6 or c.hero then "look" else "stroll"
	elseif c.resting then
		local r = rand()
		kind = if r < 0.5 then "look" elseif r < 0.7 then "eat" else "walk"
	else
		partner = findPartner(c)
		kind = PenBudget.pickIdle(rand, low or reduced, partner ~= nil)
		if c.hero and kind ~= "eat" and kind ~= "play" then
			kind, partner = "look", nil
		end
	end
	if kind == "walk" then
		walkTo(c, "walk", if c.resting and c.cell then c.cell else rectOf(c))
	elseif kind == "stroll" then
		c.legs = 1 + math.floor(rand() * 2)
		walkTo(c, "patrol", rectOf(c))
	elseif kind == "eat" then
		local seconds = playOnce(c, "Eat", now)
		setMode(c, "eat", if seconds > 0 then seconds else 1.6)
	elseif kind == "play" then
		setMode(c, "play", celebrate(c, now))
	elseif kind == "meet" and partner then
		setMode(c, "meet", 8)
		setMode(partner, "wait", 9)
		c.partner, partner.partner = partner, c
	elseif kind == "chase" and partner then
		setMode(c, "chase", 4.5)
		setMode(partner, "flee", 5)
		c.partner, partner.partner = partner, c
		partner.state.tx, partner.state.tz = PenWander.randomPoint(rectOf(partner), partner.radius + 0.3, rand)
	else
		c.state.faceYaw = if c.star then faceFront(c) + (rand() - 0.5) * 1.4 else c.state.yaw + (rand() - 0.5) * 2.6
		setMode(c, "idle", 0.8 + rand() * 2.2)
	end
end

local function meetEffect(c: Creature, p: Creature, splat: boolean)
	if low or c.tier ~= "full" then
		return
	end
	local mid = (feetPos(c) + feetPos(p)) * 0.5 + Vector3.new(0, math.max(c.height, p.height) * 0.8, 0)
	if splat then
		PenFx.splat(mid, if rand() < 0.5 then c.rarityColour else Color3.fromHSV(rand(), 0.7, 1))
	else
		PenFx.heart(mid)
	end
end

-- Moves towards (state.tx, state.tz). Returns true on arrival.
local function advanceWalk(c: Creature, dt: number, speed: number, arrive: number, ghost: boolean): boolean
	local s = c.state
	local moved, arrived, blocked = PenWander.walk(s, dt, s.tx, s.tz, speed, if c.rank >= 6 then 2.6 else 3.4, rectOf(c),
		c.radius * 0.9 + 0.3, arrive, if ghost then nil else c.view.bodies, c.id, c.radius * BODY_FRACTION)
	local on = c.step
	if on then
		-- never over the edge of its step, however big it is
		local lx, lz = PenWander.toLocal(on, s.x, s.z)
		local mx, mz = math.max(0, on.hx - c.radius * 0.75), math.max(0.8, on.hz - c.radius * 0.75)
		s.x, s.z = PenWander.toWorld(on, math.clamp(lx, -mx, mx), math.clamp(lz, -mz, mz))
	end
	c.speed = moved / math.max(dt, 1e-3)
	c.travelled += moved
	c.blockedT = if blocked then c.blockedT + dt else 0
	return arrived
end

local function updateWalker(c: Creature, dt: number, now: number, full: boolean, playerPos: Vector3?)
	local s = c.state
	local slow = if reduced then 0.7 else 1
	local walk = c.walkSpeed * slow
	local gait = "Walk"
	c.modeT += dt
	c.speed = 0

	-- a plinth pet that has been left somewhere else (new layout) walks back to it
	if c.star and c.mode == "idle" and homeDistance(c) > 1 then
		s.tx, s.tz = c.home.X, c.home.Z
		setMode(c, "home", 12)
	end

	local mode = c.mode
	if mode == "idle" then
		local lx: number?, lz: number? = nil, nil
		if c.attentionX and now < c.attentionUntil then
			lx, lz = c.attentionX, c.attentionZ
		elseif playerPos then
			local dx, dz = playerPos.X - s.x, playerPos.Z - s.z
			c.looking = PenWander.wantsLook(math.sqrt(dx * dx + dz * dz), c.looking, PenBudget.LOOK_ENTER, PenBudget.LOOK_LEAVE)
			if c.looking then
				lx, lz = playerPos.X, playerPos.Z
			end
		end
		if lx ~= nil and lz ~= nil then
			turnTo(c, lx, lz, 4.5 * dt)
		else
			s.yaw = PenWander.turnToward(s.yaw, s.faceYaw, 2 * dt)
		end
		if c.modeT >= c.modeDur and now >= c.onceUntil then
			choose(c, now)
		end
	elseif mode == "walk" then
		if advanceWalk(c, dt, walk, ARRIVE, false) or c.blockedT > 1 or c.modeT > c.modeDur then
			toIdle(c, 0.6 + rand() * 2)
		end
	elseif mode == "eat" or mode == "play" then
		if c.modeT >= c.modeDur then
			toIdle(c, 0.4 + rand() * 1.5)
		end
	elseif mode == "meet" then
		local p = c.partner
		if not p or p.dead or p.partner ~= c or c.modeT > c.modeDur or c.blockedT > 2 then
			toIdle(c, 0.5)
		else
			s.tx, s.tz = p.state.x, p.state.z
			local near = (c.radius + p.radius) * BODY_FRACTION + 0.7
			if advanceWalk(c, dt, walk, near, false) then
				setMode(c, "greet", 1.8)
				setMode(p, "greet", 1.8)
				meetEffect(c, p, rand() < 0.4)
				celebrate(c, now)
				celebrate(p, now)
			end
		end
	elseif mode == "wait" or mode == "greet" then
		local p = c.partner
		if p then
			turnTo(c, p.state.x, p.state.z, 4 * dt)
		end
		if c.modeT >= c.modeDur then
			toIdle(c, 0.5 + rand())
		end
	elseif mode == "chase" then
		local p = c.partner
		if not p or p.dead or p.partner ~= c or c.modeT > c.modeDur then
			toIdle(c, 0.8)
		else
			gait = "Run"
			s.tx, s.tz = p.state.x, p.state.z
			local near = (c.radius + p.radius) * BODY_FRACTION + 0.7
			if advanceWalk(c, dt, walk * 1.9, near, false) then
				meetEffect(c, p, true)
				toIdle(c, 1.2)
			end
		end
	elseif mode == "flee" then
		local p = c.partner
		if not p or p.dead or p.partner ~= c or c.modeT > c.modeDur then
			toIdle(c, 0.8)
		else
			gait = "Run"
			if advanceWalk(c, dt, walk * 1.6, ARRIVE, false) or c.blockedT > 0.3 then
				s.tx, s.tz = PenWander.randomPoint(rectOf(c), c.radius + 0.3, rand)
				c.blockedT = 0
			end
		end
	elseif mode == "patrol" then
		if advanceWalk(c, dt, walk, ARRIVE, false) or c.blockedT > 1 or c.modeT > 7 then
			c.legs -= 1
			if c.legs > 0 then
				walkTo(c, "patrol", rectOf(c))
			else
				s.tx, s.tz = c.home.X, c.home.Z
				setMode(c, "home", 12)
			end
		end
	elseif mode == "home" then
		-- last resort: walk through whatever has parked in the way rather than never get back
		local ghost = c.modeT > c.modeDur
		if advanceWalk(c, dt, walk, ARRIVE, ghost) then
			s.faceYaw = faceFront(c)
			toIdle(c, 1 + rand() * 2)
		end
	elseif mode == "show" then
		s.yaw = PenWander.turnToward(s.yaw, faceFront(c), 4 * dt)
		if c.modeT >= c.modeDur then
			toIdle(c, 1 + rand() * 2)
		end
	else
		toIdle(c, 0.5)
	end

	-- step up on to the plinth when close to it, down when leaving
	local target = if c.star and homeDistance(c) < plinthRadius(c) then PLINTH_H else 0
	c.h += math.clamp(target - c.h, -2 * dt, 2 * dt)

	-- A pet on its way somewhere keeps its legs going while it pivots; one held up stands. The clip is paced by
	-- the gait's own speed, not this frame's movement, so it is not restarted every time the pet slows to turn.
	local doing = c.mode
	local going = (doing == "walk" or doing == "patrol" or doing == "home" or doing == "chase" or doing == "flee" or doing == "meet") and c.blockedT < 0.3
	if going then
		c.onceUntil = 0
		setLoop(c, gait, walk * (if gait == "Run" then 1.7 else 1), now)
		if full and not low and not reduced and c.speed > 0.05 then
			c.stepAcc += c.speed * dt
			local stride = STRIDE * math.clamp(c.radius / 1.5, 1, 2.5) * (if gait == "Run" then 1 else 2)
			if c.stepAcc >= stride then
				c.stepAcc = 0
				PenFx.puff(feetPos(c))
			end
		end
	else
		-- turning on the spot to look about uses the walk too
		local turning = doing == "idle" and not c.looking and math.abs(PenWander.angleDiff(s.yaw, s.faceYaw)) > 0.25
		setLoop(c, if turning then "Walk" else "Idle", if turning then walk * 0.6 else 0, now)
	end
end

------------------------------------------------------------------------ flyers
local function endOwnTurn(c: Creature, now: number)
	if c.view.stars.current == c.id then
		PenBudget.endTurn(c.view.stars, now, rand)
	end
end

local function perchHeight(c: Creature): number
	return if c.star then PLINTH_H else 0
end

local function spotFree(c: Creature): boolean
	-- measured as a move from far away, so anything within reach of the home counts
	return PenWander.clear(c.view.bodies, c.id, c.radius * BODY_FRACTION, 1e6, 1e6, c.home.X, c.home.Z)
end

local function updateFlyer(c: Creature, dt: number, now: number, full: boolean)
	local s = c.state
	local r = pathRect(c)
	if not c.path then
		planPath(c, false, now)
		if c.tier ~= "skip" and c.modeT == 0 and c.h == 0 then
			-- first sight: already up and flying, not all taking off from the floor together
			local lx, lz, ph = PenFlight.point(c.path :: PenFlight.Path, c.theta)
			s.x, s.z = PenWander.toWorld(r, lx, lz)
			c.h = ph
		end
	end
	local path = c.path :: PenFlight.Path
	c.modeT += dt
	if now >= c.replanAt and c.mode == "fly" then
		planPath(c, false, now)
		path = c.path :: PenFlight.Path
	end

	local tx: number, th: number, tz: number
	local landing = c.mode == "perch"
	if landing then
		tx, th, tz = c.home.X, perchHeight(c), c.home.Z
	else
		c.theta = PenFlight.advance(path, c.theta, path.speed * dt)
		local lx, lz, ph = PenFlight.point(path, c.theta)
		tx, tz = PenWander.toWorld(r, lx, lz)
		th = ph
		if c.mode == "swoop" then
			th = PenFlight.swoop(ph, c.modeT / PenFlight.SWOOP_TIME)
		end
		-- two big flyers crossing: the newer one goes over the top
		for _, o in c.view.list do
			if o ~= c and o.flies and o.id < c.id and not o.hidden and o.floor == c.floor and c.mode ~= "tour" and o.mode ~= "tour" then
				local dx, dz = o.state.x - s.x, o.state.z - s.z
				local reach = (o.radius + c.radius) * 0.7
				if dx * dx + dz * dz < reach * reach and math.abs(o.h - th) < 2.2 then
					th = o.h + 2.5
				end
			end
		end
	end

	local ox, oh, oz = s.x, c.h, s.z
	local dx, dz = tx - ox, tz - oz
	local far = dx * dx + dz * dz > 0.09
	local hovering = c.mode ~= "tour" and dx * dx + dz * dz < 16 -- over its own place: faces the street, drifting
	local ahead = if far and not hovering then (1 + math.cos(PenWander.angleDiff(s.yaw, PenWander.yawTo(dx, dz)))) * 0.5 else 1
	s.x, c.h, s.z = PenFlight.chase(ox, oh, oz, tx, th, tz, dt, if hovering then path.speed * 1.6 else math.max(path.speed * 1.6, 9), ahead)

	local vx, vz = (s.x - ox) / dt, (s.z - oz) / dt
	c.speed = math.sqrt(vx * vx + vz * vz)
	c.travelled += c.speed * dt
	local before = s.yaw
	if hovering then
		s.yaw = PenWander.turnToward(s.yaw, faceFront(c) + 0.35 * math.sin(now * 0.5 + c.phase), 2.5 * dt)
	elseif c.speed > 0.4 then
		s.yaw = PenWander.turnToward(s.yaw, PenWander.yawTo(vx, vz), 4.5 * dt)
	elseif far then
		turnTo(c, tx, tz, 4.5 * dt)
	elseif landing then
		s.yaw = PenWander.turnToward(s.yaw, faceFront(c), 3 * dt)
	end
	local ease = math.min(1, dt * 6)
	local wantBank = if reduced or landing or hovering then 0 else PenFlight.bank(PenWander.angleDiff(before, s.yaw) / dt)
	local wantPitch = if reduced then 0 else PenFlight.pitch((c.h - oh) / dt)
	c.bank += (wantBank - c.bank) * ease
	c.pitch += (wantPitch - c.pitch) * ease

	local mode = c.mode
	local down = landing and math.abs(c.h - th) < 0.1 and (tx - s.x) ^ 2 + (tz - s.z) ^ 2 < 0.09
	if mode == "fly" then
		-- modeDur is how long until it thinks about doing something else
		if c.modeT >= c.modeDur then
			local roll = rand()
			if not low and not reduced and roll < 0.1 and not c.resting then
				setMode(c, "swoop", PenFlight.SWOOP_TIME)
			elseif not c.star and roll < 0.6 and spotFree(c) then
				setMode(c, "perch", 3 + rand() * 3)
			else
				setMode(c, "fly", 4 + rand() * 7)
			end
		end
	elseif mode == "swoop" then
		if c.modeT >= c.modeDur then
			setMode(c, "fly", 5 + rand() * 7)
		end
	elseif mode == "tour" then
		if c.modeT >= c.modeDur then
			setMode(c, "fly", 4 + rand() * 6)
			planPath(c, false, now)
			endOwnTurn(c, now)
		end
	elseif mode == "perch" then
		if not down and c.modeT < 6 then
			c.modeDur = c.modeT + (if c.star then 2.5 else 3 + rand() * 3)
		elseif c.modeT >= c.modeDur then
			setMode(c, "fly", 5 + rand() * 7)
			endOwnTurn(c, now)
		elseif c.star and c.view.stars.current == c.id and c.legs == 1 then
			c.legs = 0
			c.modeDur = c.modeT + perform(c, now) + 0.4
			if full and not low then
				PenFx.land(feetPos(c), c.radius, c.height, c.rarityColour, false)
			end
		end
	end

	if down then
		setLoop(c, "Idle", 0, now)
	else
		c.onceUntil = 0
		-- the path's speed, not this frame's, so the wing beat is not restarted as it speeds up and slows down
		setLoop(c, "Fly", math.max(path.speed, 4), now)
	end

	if full and not low and not reduced and c.speed > 1 then
		c.trailAcc += dt
		if c.trailAcc >= math.max(0.14, 0.5 - c.rank * 0.06) then
			c.trailAcc = 0
			local back = c.radius * 0.7
			local at = Vector3.new(s.x + math.sin(s.yaw) * back, worldY(c) + c.height * 0.45, s.z + math.cos(s.yaw) * back)
			PenFx.trail(at, if c.rank >= 3 then c.rarityColour else Color3.new(1, 1, 1), if c.rank >= 6 then 2 else 1)
		end
	end
end

------------------------------------------------------------------------ one creature
-- dt is the time this creature is being advanced by (a whole frame at full rate, 0.1 s at 10 Hz). `full`
-- enables the effects.
local function update(c: Creature, dt: number, now: number, full: boolean, playerPos: Vector3?)
	if not c.placed then
		return
	end
	dt = math.max(dt, 1e-3)
	if c.veil then
		if now < c.onceUntil then
			c.veil.at("Trick", now - c.trickFrom)
		else
			c.veil.clear()
			c.veil = nil
		end
	end
	local lift, roll, pitch, yawAdd, sy = 0, 0, 0, 0, 1

	local arriving = c.arrivalT ~= nil
	if not arriving then
		if c.flies then
			updateFlyer(c, dt, now, full)
		else
			updateWalker(c, dt, now, full, playerPos)
		end
	elseif c.flies and not c.path then
		planPath(c, false, now)
	end

	if c.flies then
		roll, pitch = c.bank, c.pitch
		if not reduced then
			lift += PenPose.hover(now, c.phase, if c.floats then 0.5 else 0.3)
		end
	else
		-- only models without their own loops need the code to breathe and hop for them
		if clipLength(c, "Idle") <= 0 and not reduced then
			local bob, breathe = PenPose.breathe(now, c.phase, BOB_AMP)
			lift += bob
			sy = breathe
			if c.speed > 0.05 and clipLength(c, "Walk") <= 0 then
				local hop, wob = PenPose.stepHop(c.travelled, STRIDE, HOP_HEIGHT)
				lift += hop
				roll = wob
			end
		end
		if c.mode == "eat" and clipLength(c, "Eat") <= 0 and not reduced then
			pitch = -0.3 * math.abs(math.sin(c.modeT * 4))
		end
	end

	-- arrival: drop, squash, dust and a sparkle on touchdown
	local at = c.arrivalT
	if at then
		local touchdown = false
		if reduced or low or not full then
			-- no drop, just the dust and the sparkle
			c.arrivalT = nil
			touchdown = at < 0.4
		else
			local t = at + dt
			local dy, asy, done = PenPose.arrival(t)
			lift += dy
			sy = asy
			touchdown = at < 0.4 and t >= 0.4
			c.arrivalT = if done then nil else t
		end
		if touchdown then
			PenFx.land(feetPos(c), c.radius, c.height, c.rarityColour, low)
			if c.view.mine then
				playSound("tameCommon")
			end
		end
	end

	local a = c.action
	if a then
		a.t += dt
		local u = a.t / a.dur
		if a.kind == "spin" then
			local yaw, hop = PenPose.spin(u, 0.7)
			yawAdd += yaw
			lift += hop
		else
			local dy, bsy = PenPose.bounce(u, 1.1)
			lift += dy
			sy = bsy
		end
		if u >= 1 then
			c.action = nil
		end
	end

	if full and not low then
		-- rare shimmer: a short sweep of sparkles up the body
		local ns = c.nextShimmerAt
		if ns and now >= ns and c.shimmerLeft <= 0 then
			c.shimmerLeft = 4
			c.nextShimmerAt = now + (PenBudget.nextShimmerDelay(c.rank, rand) or 10)
		end
		if c.shimmerLeft > 0 and not reduced and rand() < dt * 7 then
			local f = (4 - c.shimmerLeft + 1) / 4
			local ang = rand() * 6.28
			local rr = c.radius * 0.6
			PenFx.sparkle(Vector3.new(c.state.x + math.cos(ang) * rr, worldY(c) - c.foot + c.height * f + lift, c.state.z + math.sin(ang) * rr), c.rarityColour, 1)
			c.shimmerLeft -= 1
		end
	end

	if full and c.flies and not low then
		c.shadow = c.shadow or PenFx.newShadow()
		if c.shadow then
			PenFx.placeShadow(c.shadow, Vector3.new(c.state.x, floorY(c), c.state.z), c.radius, c.h)
		end
	else
		freeShadow(c)
	end

	-- uniform squash only while an arrival or bounce is playing, and only on full-rate creatures
	local squashing = full and (c.arrivalT ~= nil or (c.action ~= nil and c.action.kind == "bounce"))
	local scale = if squashing then c.baseScale * (1 + (sy - 1) * SQUASH_STRENGTH) else c.baseScale
	setScale(c, scale)
	applyPose(c, lift, roll, pitch, yawAdd, c.scale)
end

------------------------------------------------------------------------ plinth turns
local function startTurn(c: Creature, now: number)
	if c.flies then
		if mayTrick(c, now) or rand() < 0.5 then
			c.legs = 1 -- celebrate (or do its Trick) once it has landed
			setMode(c, "perch", 8)
		else
			setMode(c, "tour", 14)
			planPath(c, true, now)
		end
	else
		if not c.hero and not mayTrick(c, now) and rand() < 0.55 then
			c.legs = 2
			walkTo(c, "patrol", rectOf(c))
		else
			setMode(c, "show", perform(c, now) + 0.4)
		end
		if not low and c.tier == "full" then
			PenFx.sparkle(feetPos(c) + Vector3.new(0, c.height, 0), c.rarityColour, 5)
		end
	end
end

local function stepStars(view: PenView, now: number)
	local ids: { number } = {}
	for _, c in view.list do
		-- one busy meeting a neighbour (it has only just earned its plinth) waits for the next round
		if c.star and c.placed and not c.hidden and not c.resting and not c.arrivalT and not c.partner and c.tier ~= "skip" then
			table.insert(ids, c.id)
		end
	end
	table.sort(ids)
	local pick = PenBudget.nextStar(view.stars, ids, now, rand)
	if pick then
		for _, c in view.list do
			if c.id == pick then
				startTurn(c, now)
			end
		end
	end
end

-- Everything a walker must not walk through, rebuilt each frame.
local function gatherBodies(view: PenView)
	table.clear(view.bodies)
	for _, c in view.list do
		if c.placed and not c.hidden then
			if c.star then
				table.insert(view.bodies, { id = -c.id, x = c.home.X, z = c.home.Z, r = plinthRadius(c) * 0.8 })
			end
			if not c.flies or c.h < 1 then
				table.insert(view.bodies, { id = c.id, x = c.state.x, z = c.state.z, r = c.radius * BODY_FRACTION })
			end
		end
	end
end

------------------------------------------------------------------------ income
-- look12 (Cameron: "see the coins pop above each pet in your pen as they earn, so you can see how much each
-- produces"): every earning pet of ours pops its own coin and rate, staggered so the pen patters instead of flashing.
-- Silent on purpose: a coin sound on passive income was reported as annoying. CoinsSync arrives once a second.
local function onIncome(_coins: number, incomePerSecond: number)
	if type(incomePerSecond) ~= "number" or incomePerSecond <= 0 then
		return
	end
	local mineView: PenView? = nil
	for _, v in pens do
		if v.mine then
			mineView = v
			break
		end
	end
	if not mineView then
		return
	end
	local earners: { Creature } = {}
	for _, c in mineView.list do
		if not c.hidden and c.model:GetAttribute("PenRest") ~= true and not c.arrivalT and c.tier ~= "skip" then
			table.insert(earners, c)
		end
	end
	local total = numberAttr(mineView.folder, "PenValueTotal", 0)
	local every = PenBudget.coinEvery(#earners)
	tickCount += 1
	for i, c in earners do
		if (tickCount + i) % every ~= 0 then
			continue
		end
		c.value = numberAttr(c.model, "PenValue", c.value) -- an upgrade since it arrived
		local share = PenBudget.coinShare(c.value, total, incomePerSecond)
		if share <= 0 then
			continue
		end
		task.delay(rand() * 0.8, function()
			if c.dead then
				return
			end
			local head = Vector3.new(c.state.x, worldY(c) - c.foot + c.height + 0.6, c.state.z)
			local t = c.model:GetAttribute("LuckTier")
			local popped = PenFx.coin(head, PenBudget.formatRate(share), if type(t) == "string" then t else nil)
			if popped and not low and not reduced and c.tier == "full" and not c.flies and c.mode == "idle" and rand() < 0.25 then
				startAction(c, "bounce")
			end
		end)
	end
end

------------------------------------------------------------------------ frame loop
local function slowPass(camPos: Vector3)
	low, reduced = FxSettings.low(), FxSettings.reduced()
	local cands: { PenBudget.Candidate } = {}
	local all: { Creature } = {}
	local nearest = math.huge
	trickster = nil
	for _, v in pens do
		v.rect = v.rect or penRect(v.folder)
		local tall = numberAttr(v.folder, "PenStageTop", 3)
		for _, c in v.list do
			readAttributes(c)
			if not c.flies and not c.hidden then
				tall = math.max(tall, floorY(c) + c.height)
			end
			local d = (Vector3.new(c.state.x, c.home.Y, c.state.z) - camPos).Magnitude
			table.insert(all, c)
			local near = d <= PenBudget.NEAR_RADIUS and c.placed and not c.hidden
			if near then
				table.insert(cands, { id = c.id, dist = d, mine = v.mine })
				if v.mine and d < nearest and c.model:GetAttribute("StoreAnimal") == true then
					trickster, nearest = c.id, d
				end
			end
			c.tier = if near then "slow" else "skip"
		end
		v.tall = tall
	end
	fullSet = PenBudget.selectFull(cands, if low then 0 else PenBudget.MAX_FULL, fullSet, 30, 6)
	for _, c in all do
		if c.tier ~= "skip" and fullSet[c.id] then
			c.tier = "full"
		end
		if c.tier ~= "full" then
			freeShadow(c)
		end
		if c.tier == "skip" and c.veil then
			c.veil.clear() -- nobody steps it any more
			c.veil = nil
		end
	end
end

local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	lastCamPos = cam.CFrame.Position
	slowAcc += dt
	if slowAcc >= SLOW_PASS then
		slowAcc = 0
		slowPass(lastCamPos)
	end
	PenFx.step(dt)

	local now = os.clock()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local playerPos = if hrp and hrp:IsA("BasePart") then hrp.Position else nil
	for _, v in pens do
		local near = false
		for _, c in v.list do
			near = near or c.tier ~= "skip"
		end
		if near then
			gatherBodies(v)
			stepStars(v, now)
			for _, c in v.list do
				if c.tier == "full" then
					update(c, math.min(dt, 0.1), now, true, playerPos)
				elseif c.tier == "slow" then
					local acc, run = PenBudget.slowDue(c.slowAcc, dt, PenBudget.SLOW_INTERVAL)
					c.slowAcc = acc
					if run > 0 then
						update(c, math.min(run, 0.25), now, false, playerPos)
					end
				end
			end
		end
	end
end

function PenController.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local root = Workspace:WaitForChild(World.Folders.PenCreatures, 60)
		if not root then
			return
		end
		for _, f in root:GetChildren() do
			trackFolder(f)
		end
		root.ChildAdded:Connect(trackFolder)
	end)
	Net.onEvent("CoinsSync", onIncome)
	RunService:BindToRenderStep("PenLife", RENDER_PRIORITY, step)
end

return PenController
