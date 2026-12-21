--!strict
-- Pen life, on this client only. The server places each pen creature once at a home position and
-- never moves it again (see Server/Creatures/PenDisplay). This module reads the home from the
-- model's PenHome attribute and writes the creature's root CFrame every frame as
-- home + a local offset (wander, hops, bounce, spin, arrival), so there is no replication to fight.
-- It never reads the root CFrame back, which is also why Blaster's PoseSmoother (which treats any
-- change to the root as a new target and eases towards it) cannot loop with us.
--
-- Budget: at most PenBudget.MAX_FULL creatures animate every frame; the rest of the nearby ones
-- update at 10 Hz with a light behaviour (wander and bob, no hops, bounces or shimmer); anything
-- beyond PenBudget.NEAR_RADIUS of the camera is skipped. lowEffects: bob only. reducedMotion: no
-- hops, bounces, spins or arrival drop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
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
local PenPose = require(script.Parent.PenPose)
local PenBudget = require(script.Parent.PenBudget)
local PenFx = require(script.Parent.PenFx)

local PenController = {}

local player = Players.LocalPlayer
local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

-- Ordered before Blaster's PoseSmoother (Camera - 1) so it eases our writes, 10 Hz ones included.
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value - 2
local SLOW_PASS = 0.25
local STRIDE = 1.6 -- studs per hop
local HOP_HEIGHT = 0.35
local BOB_AMP = 0.1
local MAX_SCALED = 2 -- creatures being uniformly squashed at once (ScaleTo is not free)
local ATTENTION_RADIUS = 30
local SQUASH_STRENGTH = 0.7

type Action = { kind: string, t: number, dur: number }

type Creature = {
	id: number,
	model: Model,
	root: BasePart,
	userId: number,
	mine: boolean,
	home: Vector3,
	rect: PenWander.Rect,
	params: PenWander.Params,
	state: PenWander.State,
	pivotRot: CFrame, -- root pose in pivot space, rotation only
	pivotPos: Vector3, -- root position in pivot space at baseScale
	baseScale: number,
	scale: number,
	foot: number,
	radius: number,
	height: number,
	airborne: boolean,
	value: number,
	rank: number,
	rarityColour: Color3,
	phase: number,
	travelled: number,
	tier: string,
	slowAcc: number,
	looking: boolean,
	attentionX: number?,
	attentionZ: number?,
	attentionUntil: number,
	action: Action?,
	arrivalT: number?,
	nextHappyAt: number,
	nextShimmerAt: number?,
	shimmerLeft: number,
	dead: boolean,
	still: boolean, -- showcase pedestal or bench pet: holds its pose on its cell, no wandering
}

type PenView = { folder: Folder, userId: number, mine: boolean, rect: PenWander.Rect?, list: { Creature } }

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
local applyPose: (Creature, number, number, number, number) -> ()

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function numberAttr(inst: Instance, name: string, default: number): number
	local v = inst:GetAttribute(name)
	return if type(v) == "number" then v else default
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

local function trackModel(view: PenView, model: Model)
	if byModel[model] or not model:IsA("Model") then
		return
	end
	local root = model.PrimaryPart
	if not root then
		-- PrimaryPart can replicate a moment after the model; try once more shortly
		task.defer(function()
			if model.Parent and model.PrimaryPart and not byModel[model] then
				trackModel(view, model)
			end
		end)
		return
	end
	local homeAttr = model:GetAttribute("PenHome")
	local pivot = model:GetPivot()
	local home = if typeof(homeAttr) == "Vector3" then homeAttr else pivot.Position
	local pivotCF = CFrame.new(home)
	local toRoot = pivotCF:ToObjectSpace(root.CFrame)
	local radius = numberAttr(model, "PenRadius", 2)
	-- without a pen rectangle (attribute missing) wander in a small square round the home
	local rect = view.rect or PenWander.rect(home.X, home.Z, 12, 12, 0)
	local cellAttr = model:GetAttribute("PenCell")
	if typeof(cellAttr) == "Vector3" and view.folder then
		-- showcase layout: wander only inside this pet's own cell, so pets never overlap
		rect = PenWander.rect(home.X, home.Z, cellAttr.X, cellAttr.Z, numberAttr(view.folder, "PenYaw", 0))
	end
	local rarityId = model:GetAttribute("Rarity")
	local rdef = if type(rarityId) == "string" then Config.RarityById[rarityId] else nil
	local rank = if rdef then rdef.rank else 1
	local now = os.clock()
	nextId += 1
	local params = PenWander.params(radius + 0.5)
	local c: Creature = {
		id = nextId,
		model = model,
		root = root,
		userId = view.userId,
		mine = view.mine,
		home = home,
		rect = rect,
		params = params,
		state = PenWander.new(home.X, home.Z, rand() * math.pi * 2, rand, params),
		pivotRot = toRoot.Rotation,
		pivotPos = toRoot.Position,
		baseScale = model:GetScale(),
		scale = model:GetScale(),
		foot = numberAttr(model, "PenFoot", 0),
		radius = radius,
		height = numberAttr(model, "PenHeight", 3),
		airborne = model:GetAttribute("PenAirborne") == true,
		value = numberAttr(model, "PenValue", 0),
		rank = rank,
		rarityColour = if rdef then colour3(rdef.colour) else Color3.new(1, 1, 1),
		phase = rand() * 6.28,
		travelled = rand() * STRIDE,
		tier = "skip",
		slowAcc = 0,
		looking = false,
		attentionX = nil,
		attentionZ = nil,
		attentionUntil = 0,
		action = nil,
		arrivalT = nil,
		nextHappyAt = now + 2 + rand() * 10,
		nextShimmerAt = nil,
		shimmerLeft = 0,
		dead = false,
		still = model:GetAttribute("PenStill") == true,
	}
	local faceYaw = model:GetAttribute("PenFaceYaw")
	if type(faceYaw) == "number" then
		-- face outward toward visitors
		c.state.yaw = faceYaw
		c.state.faceYaw = faceYaw
	end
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
	-- the server moves a pet to a new cell when the pen changes (new tame, rank change): follow it
	model:GetAttributeChangedSignal("PenLayoutRev"):Connect(function()
		local h = model:GetAttribute("PenHome")
		if typeof(h) ~= "Vector3" or c.dead then
			return
		end
		c.home = h
		c.radius = numberAttr(model, "PenRadius", c.radius)
		c.height = numberAttr(model, "PenHeight", c.height)
		c.foot = numberAttr(model, "PenFoot", c.foot)
		c.still = model:GetAttribute("PenStill") == true
		local ns = numberAttr(model, "PenScale", c.baseScale)
		if math.abs(ns - c.baseScale) > 1e-4 then
			c.pivotPos = c.pivotPos * (ns / c.baseScale)
			c.scale = ns
			c.baseScale = ns
		end
		local cell = model:GetAttribute("PenCell")
		if typeof(cell) == "Vector3" then
			c.rect = PenWander.rect(h.X, h.Z, cell.X, cell.Z, numberAttr(view.folder, "PenYaw", 0))
		end
		c.params = PenWander.params(c.radius + 0.5)
		c.state.x, c.state.z, c.state.tx, c.state.tz = h.X, h.Z, h.X, h.Z
	end)
	model.Destroying:Connect(function()
		c.dead = true
		byModel[model] = nil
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
		applyPose(c, PenPose.arrival(-1), 0, 0, c.baseScale)
		-- the others turn to look at the newcomer
		local at = os.clock()
		for _, o in view.list do
			if o ~= c then
				local dx, dz = o.state.x - c.state.x, o.state.z - c.state.z
				if dx * dx + dz * dz <= ATTENTION_RADIUS * ATTENTION_RADIUS then
					o.attentionX, o.attentionZ = c.state.x, c.state.z
					o.attentionUntil = at + 1.6 + rand() * 1.2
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
		userId = tonumber(folder.Name) or 0,
		mine = folder.Name == tostring(player.UserId),
		rect = penRect(folder),
		list = {},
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
		pens[folder] = nil
	end)
end

------------------------------------------------------------------------ pose
applyPose = function(c: Creature, lift: number, roll: number, yawAdd: number, scale: number)
	local s = c.state
	local k = scale / c.baseScale
	-- ScaleTo scales about the pivot, so the feet move by foot * (k - 1); put them back
	local y = c.home.Y + lift + c.foot * (k - 1)
	local pivot = CFrame.new(s.x, y, s.z) * CFrame.Angles(0, s.yaw + yawAdd, 0) * CFrame.Angles(0, 0, roll)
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
	if c.action or c.arrivalT then
		return
	end
	local dur = if kind == "spin" then PenPose.SPIN_TOTAL else PenPose.BOUNCE_TOTAL
	c.action = { kind = kind, t = 0, dur = dur }
end

local function feetPos(c: Creature): Vector3
	return Vector3.new(c.state.x, c.home.Y - c.foot, c.state.z)
end

-- One creature, one update. dt is the time this creature is being advanced by (a whole frame at
-- full rate, 0.1 s at 10 Hz). `full` enables the extras.
local function update(c: Creature, dt: number, now: number, full: boolean, playerPos: Vector3?)
	local s = c.state
	local lift, roll, yawAdd, sy = 0, 0, 0, 1

	-- look target: an arrival the others are watching, otherwise the player when close
	local lookX: number?, lookZ: number? = nil, nil
	if not low then
		if c.attentionX and now < c.attentionUntil then
			lookX, lookZ = c.attentionX, c.attentionZ
		elseif playerPos then
			local dx, dz = playerPos.X - s.x, playerPos.Z - s.z
			local dist = math.sqrt(dx * dx + dz * dz)
			c.looking = PenWander.wantsLook(dist, c.looking, PenBudget.LOOK_ENTER, PenBudget.LOOK_LEAVE)
			if c.looking then
				lookX, lookZ = playerPos.X, playerPos.Z
			end
		else
			c.looking = false
		end
	end

	local moved = 0
	if not low and not c.arrivalT and not c.still then
		moved = PenWander.step(s, dt, c.params, c.rect, rand, lookX, lookZ)
		c.travelled += moved
	end

	-- bob always; hops only on a full-rate creature that is walking
	local bob, breathe = PenPose.breathe(now, c.phase, BOB_AMP)
	lift += bob
	sy = breathe
	if c.airborne then
		lift += PenPose.hover(now, c.phase, 0.6)
	end
	if full and not low and not reduced and moved > 0 then
		local hop, wob = PenPose.stepHop(c.travelled, STRIDE, HOP_HEIGHT)
		lift += hop
		roll = wob
	end

	if full and not low and not reduced then
		-- arrival: drop, squash, dust and a sparkle on touchdown
		local at = c.arrivalT
		if at then
			local prev = at
			at += dt
			c.arrivalT = at
			local dy, asy, done = PenPose.arrival(at)
			lift += dy
			sy = asy
			if prev < 0.4 and at >= 0.4 then
				PenFx.land(feetPos(c), c.radius, c.height, c.rarityColour, low)
				if c.mine then
					playSound("tameCommon")
				end
			end
			if done then
				c.arrivalT = nil
			end
		end

		-- happy bounce or spin, now and then, never while looking at the player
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
		elseif not c.looking and now >= c.nextHappyAt then
			c.nextHappyAt = now + PenBudget.nextHappyDelay(rand)
			local kind = PenBudget.pickHappy(rand, reduced)
			if kind then
				startAction(c, kind)
			end
		end

		-- rare shimmer: a short sweep of sparkles up the body
		local ns = c.nextShimmerAt
		if ns and now >= ns and c.shimmerLeft <= 0 then
			c.shimmerLeft = 4
			c.nextShimmerAt = now + (PenBudget.nextShimmerDelay(c.rank, rand) or 10)
		end
		if c.shimmerLeft > 0 and rand() < dt * 7 then
			local f = (4 - c.shimmerLeft + 1) / 4
			local ang = rand() * 6.28
			local r = c.radius * 0.6
			PenFx.sparkle(Vector3.new(s.x + math.cos(ang) * r, c.home.Y - c.foot + c.height * f + lift, s.z + math.sin(ang) * r), c.rarityColour, 1)
			c.shimmerLeft -= 1
		end
	elseif c.arrivalT then
		-- reduced motion or low effects: no drop, just the dust and the sparkle
		local at = c.arrivalT
		c.arrivalT = nil
		if at < 0.4 then
			PenFx.land(feetPos(c), c.radius, c.height, c.rarityColour, low)
			if c.mine then
				playSound("tameCommon")
			end
		end
	end

	-- uniform squash only while an arrival or bounce is playing, and only on full-rate creatures
	local squashing = full and (c.arrivalT ~= nil or (c.action ~= nil and c.action.kind == "bounce"))
	local scale = if squashing then c.baseScale * (1 + (sy - 1) * SQUASH_STRENGTH) else c.baseScale
	setScale(c, scale)
	applyPose(c, lift, roll, yawAdd, c.scale)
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
		if c.model:GetAttribute("PenRest") ~= true and not c.arrivalT and c.tier ~= "skip" then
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
			local head = Vector3.new(c.state.x, c.home.Y - c.foot + c.height + 0.6, c.state.z)
			local t = c.model:GetAttribute("LuckTier")
			local popped = PenFx.coin(head, PenBudget.formatRate(share), if type(t) == "string" then t else nil)
			if popped and not low and not reduced and c.tier == "full" and rand() < 0.25 then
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
	for _, v in pens do
		for _, c in v.list do
			local d = (Vector3.new(c.state.x, c.home.Y, c.state.z) - camPos).Magnitude
			table.insert(all, c)
			if d <= PenBudget.NEAR_RADIUS then
				table.insert(cands, { id = c.id, dist = d, mine = c.mine })
			end
			c.tier = if d <= PenBudget.NEAR_RADIUS then "slow" else "skip"
		end
	end
	fullSet = PenBudget.selectFull(cands, if low then 0 else PenBudget.MAX_FULL, fullSet, 30, 6)
	for _, c in all do
		if c.tier ~= "skip" and fullSet[c.id] then
			c.tier = "full"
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
