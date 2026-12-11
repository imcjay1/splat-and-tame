--!strict
-- Follow rendering for every player's equipped pets, on this client only (world spec 5.1).
--
-- Input is the Player attribute EquippedPets (see PetAttr), nothing else: no remote, no Instance
-- from the server, no physics. Each pet is a client-only clone whose root CFrame is written every
-- frame (the same technique as the pen creatures in Client/Pen), so the server only ever stores the
-- equipped list and there is no network ownership to pay for.
--
-- Where the pets live: Workspace.PenCreatures.LocalPets, a Model (not a Folder, so PenController
-- does not mistake it for somebody's pen). Pets carry PenUid, InPen and AuraStrength, which is all
-- Blaster's CreatureFx needs to give them their rarity aura inside its own aura budget; PoseSmoother
-- also eases them, which is welcome here.
--
-- Budget (Config.Pets.renderCap): phone 12 / tablet 20 / desktop 32 pets, lowEffects halves it; own
-- pets first, then the nearest others within renderRadius, at most 3 per other player. Others'
-- pets beyond 35 studs update at 10 Hz. A pet further than FormationMath.TELEPORT_DISTANCE from its
-- slot jumps to it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local ClientRoot = script.Parent.Parent
local FxSettings = require(ClientRoot:WaitForChild("Blaster"):WaitForChild("FxSettings")) :: any
-- The pen's own pose curves, so a pet bobs, hops and hovers exactly like a pen creature.
local PenPose = require(ClientRoot:WaitForChild("Pen"):WaitForChild("PenPose")) :: any

local FormationMath = require(script.Parent.FormationMath)
local RenderBudget = require(script.Parent.RenderBudget)
local PetAttr = require(script.Parent.PetAttr)
local PetModel = require(script.Parent.PetModel)
local PetKit = require(script.Parent.PetKit)

local PetController = {}

local PETS = Config.Pets
local localPlayer = Players.LocalPlayer
local rng = Random.new()

local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value - 3 -- before Pen (-2) and PoseSmoother (-1)
local SLOW_PASS = 0.25 -- budget and ground-filter refresh
local SLOW_INTERVAL = 0.1 -- update period of far pets
local BUILDS_PER_PASS = 2 -- clones per slow pass, so a crowded join never hitches
local STRIDE = 1.6 -- studs per hop, as the pen
local HOP_HEIGHT = 0.35
local BOB_AMP = 0.1
local OWN_AURA = 0.5 -- AuraStrength: a pet is a flex, but not a searchlight; pen copies use 0.25
local OTHER_AURA = 0.25
local GROUND_RAY = 40
local TURN_RATE = 7 -- rad/s a pet turns to face where it is going

type Owner = {
	player: Player,
	userId: number,
	mine: boolean,
	wanted: { PetAttr.Pet },
	heading: number,
	haveHeading: boolean,
	lastPos: Vector3?,
	pos: Vector3?, -- character root this frame
	feetY: number,
	vx: number,
	vz: number,
	conn: RBXScriptConnection?,
}

type Pet = {
	key: string,
	owner: Owner,
	order: number,
	look: PetAttr.Pet,
	built: PetModel.Built,
	movement: string,
	rank: number,
	colour: Color3,
	x: number,
	z: number,
	y: number, -- smoothed ground height under the pet
	groundTarget: number,
	nextGroundAt: number,
	yaw: number,
	speed: number,
	motion: string,
	travelled: number,
	phase: number,
	level: number,
	lod: string,
	slowAcc: number,
	placed: boolean, -- false until the first update snaps it to its slot
}

type Ring = { part: Part, t: number, baseSize: number }

local owners: { [number]: Owner } = {}
local pets: { [string]: Pet } = {}
local rings: { Ring } = {}
local selected: { [string]: boolean } = {}
local container: Model? = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local slowAcc = 0
local started = false

------------------------------------------------------------------------ container
local function ensureContainer(): Model
	if container and container.Parent then
		return container
	end
	local m = Instance.new("Model")
	m.Name = "LocalPets"
	local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
	m.Parent = if pens then pens else Workspace
	container = m
	return m
end

local function refreshRayFilter()
	local list: { Instance } = { ensureContainer() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures, "BlasterEffects", "SplatGuide" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

------------------------------------------------------------------------ pets
local function destroyPet(key: string)
	local p = pets[key]
	if not p then
		return
	end
	pets[key] = nil
	p.built.model:Destroy()
end

local function spawnRing(p: Pet)
	if FxSettings.low() or FxSettings.reduced() then
		return
	end
	local part = Instance.new("Part")
	part.Name = "PetLevelRing"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = p.colour
	part.Transparency = 0.15
	local base = math.max(2, p.built.radius * 2)
	part.Size = Vector3.new(0.12, base, base)
	part.CFrame = CFrame.new(p.x, p.y + 0.15, p.z) * CFrame.Angles(0, 0, math.pi / 2)
	part.Parent = ensureContainer()
	table.insert(rings, { part = part, t = 0, baseSize = base })
end

local function stepRings(dt: number)
	local i = 1
	while i <= #rings do
		local r = rings[i]
		r.t += dt
		local scale, transparency, done = FormationMath.ring(r.t)
		if done then
			r.part:Destroy()
			rings[i] = rings[#rings]
			rings[#rings] = nil
		else
			local size = r.baseSize * scale
			r.part.Size = Vector3.new(0.12, size, size)
			r.part.Transparency = transparency
			i += 1
		end
	end
end

local function buildPet(owner: Owner, order: number, look: PetAttr.Pet): Pet?
	local def = Config.CreatureById[look.creatureId]
	local rarity = Config.RarityById[look.rarity]
	if not def or not rarity then
		return nil
	end
	local built = PetModel.build(def, rarity, PETS.heightCap[look.rarity] or 3.5)
	if not built then
		return nil
	end
	local model = built.model
	local key = owner.userId .. ":" .. order
	-- Attributes before parenting, so CreatureFx sees them when it tracks the model.
	model:SetAttribute("PenUid", "pet:" .. key) -- CreatureFx's cue to give the model its aura
	model:SetAttribute("Rarity", look.rarity)
	model:SetAttribute("Finish", look.finish)
	model:SetAttribute("InPen", true) -- a display copy: footprint and aura are budgeted like a pen copy
	model:SetAttribute("AuraStrength", if owner.mine then OWN_AURA else OTHER_AURA)
	model:SetAttribute("PetClone", true)
	-- Hidden until its first placement so it never shows for a frame at the origin.
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		end
	end
	model.Parent = ensureContainer()
	local pos = owner.pos or Vector3.zero
	local p: Pet = {
		key = key,
		owner = owner,
		order = order,
		look = look,
		built = built,
		movement = def.movement,
		rank = rarity.rank,
		colour = Color3.fromRGB(bit32.extract(rarity.colour, 16, 8), bit32.extract(rarity.colour, 8, 8), bit32.extract(rarity.colour, 0, 8)),
		x = pos.X,
		z = pos.Z,
		y = owner.feetY,
		groundTarget = owner.feetY,
		nextGroundAt = 0,
		yaw = owner.heading,
		speed = 0,
		motion = "idle",
		travelled = rng:NextNumber() * STRIDE,
		phase = rng:NextNumber() * 6.28,
		level = look.level,
		lod = "full",
		slowAcc = 0,
		placed = false,
	}
	pets[key] = p
	PetKit.setMotion(model, "idle", 0)
	return p
end

------------------------------------------------------------------------ owners
local function readOwner(owner: Owner)
	owner.wanted = PetAttr.parse(owner.player:GetAttribute(World.PlayerAttributes.EquippedPets))
	-- same slot, same look: keep the model, note the level (a level-up gets a ring); anything else
	-- is torn down and rebuilt by the next slow pass
	for key, p in pets do
		if p.owner == owner then
			local look = owner.wanted[p.order]
			if not look or not PetAttr.sameLook(look, p.look) then
				destroyPet(key)
			elseif look.level ~= p.level then
				if owner.mine and look.level > p.level then
					spawnRing(p)
				end
				p.level = look.level
				p.look = look
			end
		end
	end
end

local function addOwner(player: Player)
	if owners[player.UserId] then
		return
	end
	local owner: Owner = {
		player = player,
		userId = player.UserId,
		mine = player == localPlayer,
		wanted = {},
		heading = 0,
		haveHeading = false,
		lastPos = nil,
		pos = nil,
		feetY = 0,
		vx = 0,
		vz = 0,
		conn = nil,
	}
	owners[player.UserId] = owner
	owner.conn = player:GetAttributeChangedSignal(World.PlayerAttributes.EquippedPets):Connect(function()
		readOwner(owner)
	end)
	readOwner(owner)
end

local function removeOwner(player: Player)
	local owner = owners[player.UserId]
	if not owner then
		return
	end
	for key, p in pets do
		if p.owner == owner then
			destroyPet(key)
		end
	end
	if owner.conn then
		owner.conn:Disconnect()
	end
	owners[player.UserId] = nil
end

-- Character root, feet height and velocity from position deltas (works the same for remote players,
-- whose replicated velocity is coarse). A jump over 20 studs in one frame is a teleport: no velocity.
local function updateOwner(owner: Owner, dt: number)
	local char = owner.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		owner.pos = nil
		owner.lastPos = nil
		return
	end
	local pos = hrp.Position
	local last = owner.lastPos
	owner.pos = pos
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hip = if hum then hum.HipHeight else 2
	owner.feetY = pos.Y - hrp.Size.Y * 0.5 - hip
	if last and dt > 0 then
		local dx, dz = pos.X - last.X, pos.Z - last.Z
		if dx * dx + dz * dz > 400 then
			owner.vx, owner.vz = 0, 0
		else
			owner.vx, owner.vz = dx / dt, dz / dt
		end
	else
		owner.vx, owner.vz = 0, 0
	end
	owner.lastPos = pos
	if not owner.haveHeading then
		local look = hrp.CFrame.LookVector
		owner.heading = FormationMath.yawTo(look.X, look.Z)
		owner.haveHeading = true
	end
	owner.heading = FormationMath.stepHeading(owner.heading, owner.vx, owner.vz, dt)
end

------------------------------------------------------------------------ ground
local function sampleGround(p: Pet, tx: number, tz: number, now: number)
	p.nextGroundAt = now + PETS.groundSampleSeconds * (0.9 + rng:NextNumber() * 0.2) -- staggered
	local feet = p.owner.feetY
	local origin = Vector3.new(tx, feet + 6, tz)
	local result = Workspace:Raycast(origin, Vector3.new(0, -GROUND_RAY, 0), rayParams)
	-- WorldProp (trees, rocks) is not ground: skip past it once, as a prop is never the walkable floor
	if result and result.Instance.CollisionGroup == World.CollisionGroups.WorldProp then
		local filter = rayParams.FilterDescendantsInstances
		local extended = table.clone(filter)
		table.insert(extended, result.Instance)
		rayParams.FilterDescendantsInstances = extended
		result = Workspace:Raycast(origin, Vector3.new(0, -GROUND_RAY, 0), rayParams)
		rayParams.FilterDescendantsInstances = filter
	end
	p.groundTarget = if result then result.Position.Y else feet -- no floor under the slot: stay level with the owner
end

------------------------------------------------------------------------ frame update
-- Formation offsets depend only on how many pets an owner has (at most 7), so they are built once.
local layouts: { [number]: { FormationMath.Offset } } = {}
local function layoutFor(count: number): { FormationMath.Offset }
	local layout = layouts[count]
	if not layout then
		layout = FormationMath.offsets(count, PETS.followRadius, PETS.followSpacing, FormationMath.PER_ROW)
		layouts[count] = layout
	end
	return layout
end

local function updatePet(p: Pet, dt: number, now: number, full: boolean, offset: FormationMath.Offset, low: boolean, reduced: boolean)
	local owner = p.owner
	local pos = owner.pos :: Vector3
	local tx, tz = FormationMath.toWorld(offset.x, offset.z, owner.heading, pos.X, pos.Z)

	-- a new pet starts in its slot; a pet too far behind jumps to it. Both re-sample the ground at
	-- once, so a teleport never leaves a pet at the old height for a fifth of a second.
	local px, pz = p.x, p.z
	local snap = not p.placed
	if snap then
		p.x, p.z = tx, tz
		px, pz = tx, tz
	else
		p.x, p.z, snap = FormationMath.follow(p.x, p.z, tx, tz, dt)
	end
	if snap or now >= p.nextGroundAt then
		sampleGround(p, p.x, p.z, now)
	end
	if snap then
		p.y = p.groundTarget
		px, pz = p.x, p.z
	else
		p.y = FormationMath.approach(p.y, p.groundTarget, dt, FormationMath.GROUND_RATE)
	end

	local dx, dz = p.x - px, p.z - pz
	local moved = math.sqrt(dx * dx + dz * dz)
	local instant = if dt > 0 then moved / dt else 0
	p.speed = FormationMath.approach(p.speed, instant, dt, 10)
	p.travelled += moved

	-- face where it is going; at rest, the way the formation faces
	local want = if p.speed > 1 then FormationMath.yawTo(dx, dz) else owner.heading
	p.yaw = FormationMath.turnToward(p.yaw, want, TURN_RATE * dt)

	local motion = FormationMath.motionFor(p.speed, p.motion, PETS.walkClipSpeed)
	if motion ~= p.motion then
		p.motion = motion
		PetKit.setMotion(p.built.model, motion, p.speed)
	end

	local lift = FormationMath.lift(p.movement, p.built.restHoverLift, PETS.floatHeight)
	local bob = PenPose.breathe(now, p.phase, BOB_AMP)
	lift += bob
	local roll = 0
	if p.movement ~= "Walk" then
		lift += PenPose.hover(now, p.phase, 0.6)
	elseif full and not low and not reduced and p.motion == "walk" then
		local hop, wob = PenPose.stepHop(p.travelled, STRIDE, HOP_HEIGHT)
		lift += hop
		roll = wob
	end

	local pivot = CFrame.new(p.x, p.y + p.built.footOffset + lift, p.z) * CFrame.Angles(0, p.yaw, 0) * CFrame.Angles(0, 0, roll)
	p.built.root.CFrame = pivot * p.built.pivotToRoot

	if not p.placed then
		p.placed = true
		for _, d in p.built.model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			end
		end
	end
end

local function step(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local now = os.clock()
	dt = math.min(dt, 0.1)
	local low, reduced = FxSettings.low(), FxSettings.reduced()

	for _, owner in owners do
		updateOwner(owner, dt)
	end

	-- slow pass: who is drawn, then build and drop models to match
	slowAcc += dt
	if slowAcc >= SLOW_PASS then
		slowAcc = 0
		refreshRayFilter()
		local camPos = cam.CFrame.Position
		local cands: { RenderBudget.Cand } = {}
		for _, owner in owners do
			if owner.pos then
				local dist = (owner.pos - camPos).Magnitude
				for order, look in owner.wanted do
					local rarity = Config.RarityById[look.rarity]
					table.insert(cands, {
						key = owner.userId .. ":" .. order,
						owner = owner.userId,
						mine = owner.mine,
						dist = dist,
						rank = if rarity then rarity.rank else 1,
						order = order,
					})
				end
			end
		end
		selected = RenderBudget.select(cands, RenderBudget.cap(FxSettings.form(), low, PETS.renderCap), RenderBudget.PER_OTHER, PETS.renderRadius, selected)
		for key in pets do
			if not selected[key] then
				destroyPet(key)
			end
		end
		local builds = 0
		for _, c in cands do
			if selected[c.key] and not pets[c.key] and builds < BUILDS_PER_PASS then
				local owner = owners[c.owner]
				local look = owner and owner.wanted[c.order]
				if owner and look then
					builds += 1
					buildPet(owner, c.order, look)
				end
			end
		end
		for _, p in pets do
			local at = p.owner.pos
			p.lod = RenderBudget.lod(if at then (at - camPos).Magnitude else 0, p.owner.mine)
		end
	end

	for _, p in pets do
		local owner = p.owner
		if owner.pos then
			local offset = layoutFor(#owner.wanted)[p.order]
			if offset then
				if p.lod == "full" then
					updatePet(p, dt, now, true, offset, low, reduced)
				else
					p.slowAcc += dt
					if p.slowAcc >= SLOW_INTERVAL then
						updatePet(p, p.slowAcc, now, false, offset, low, reduced)
						p.slowAcc = 0
					end
				end
			end
		else
			-- owner's character is gone (respawning or streamed out): park the pet, its next update snaps it
			p.placed = false
			for _, d in p.built.model:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1
				end
			end
		end
	end
	stepRings(dt)
end

------------------------------------------------------------------------ API for other client modules
function PetController.start()
	if started then
		return
	end
	started = true
	for _, player in Players:GetPlayers() do
		addOwner(player)
	end
	Players.PlayerAdded:Connect(addOwner)
	Players.PlayerRemoving:Connect(removeOwner)
	task.spawn(function()
		-- the server creates PenCreatures at start; wait for it so the aura hook finds our container
		Workspace:WaitForChild(World.Folders.PenCreatures, 30)
		ensureContainer()
	end)
	RunService:BindToRenderStep("PetFollow", RENDER_PRIORITY, step)
end

return PetController
