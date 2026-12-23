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

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = Shared:WaitForChild("Logic")
local PetMath = require(Logic:WaitForChild("PetMath")) :: any
local Design4 = require(Logic:WaitForChild("Design4")) :: any

local ClientRoot = script.Parent.Parent
local FxSettings = require(ClientRoot:WaitForChild("Blaster"):WaitForChild("FxSettings")) :: any
-- The pen's own pose curves, so a pet bobs, hops and hovers exactly like a pen creature.
local PenPose = require(ClientRoot:WaitForChild("Pen"):WaitForChild("PenPose")) :: any

local FormationMath = require(script.Parent.FormationMath)
local RenderBudget = require(script.Parent.RenderBudget)
local PetAttr = require(script.Parent.PetAttr)
local PetDress = require(script.Parent.PetDress)
local PetLunge = require(script.Parent.PetLunge)
local PetChase = require(script.Parent.PetChase)
local VariantSpec = require(script.Parent.VariantSpec)
local PetModel = require(script.Parent.PetModel)
local PetKit = require(script.Parent.PetKit)

local PetController = {}

local PETS = Config.Pets
local PET_CTX = PetMath.context(Design4, Config)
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

-- the animal a player's team is on: set by each PetShotFx, let go PetChase.LINGER after the last one
type Fight = { uid: string, model: Model, last: number, radius: number, x: number, y: number, z: number, alive: boolean }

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
	fight: Fight?,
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
	star: number,
	islandId: string,
	dressScale: number, -- FuseTier scale currently applied (offsets in `built` are measured at this scale)
	lungeAt: number?, -- os.clock() the current lunge started
	lungeTarget: Vector3?,
	lastLunge: number,
	lod: string,
	slowAcc: number,
	placed: boolean, -- false until the first update snaps it to its slot
	away: boolean, -- out at an animal or on its way home: it walks, it never jumps to its slot
}

type Ring = { part: Part, t: number, baseSize: number }

type Shot = { uid: string, at: number, from: Vector3, model: Model }
local owners: { [number]: Owner } = {}
local lastShot: { [number]: Shot } = {} -- owner -> the shot being drawn (takeShot)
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

-- Pass 4: PetMath.lookAttributes on the model (PetUid, PetVariant, FuseTier, FuseScale, Star, PetPower), then PetDress swaps the atlas or applies the
-- fallback, adds the tier add-ons and scales. Offsets measured by PetModel scale with it.
local function stamp(p: Pet)
	local model = p.built.model
	-- the server's look attributes (PetMath.lookAttributes): the Fx library and PetDress read the same names
	local okLook, attrs = pcall(PetMath.lookAttributes, PET_CTX, {
		uid = p.look.uid or "", creatureId = p.look.creatureId, rarity = p.look.rarity, finish = p.look.finish,
		islandId = p.islandId, petLevel = p.level, star = p.star,
	})
	if okLook and type(attrs) == "table" then
		for name, value in attrs do
			model:SetAttribute(name, value)
		end
	else
		model:SetAttribute("PetVariant", if VariantSpec.variantOf(p.look.finish) == "Shiny" then "Shiny" else (if p.look.finish == "None" then "None" else "Gold"))
		model:SetAttribute("FuseTier", VariantSpec.fuseTier(p.star))
	end
end

local function dress(p: Pet)
	local model = p.built.model
	stamp(p)
	local ok, factor = pcall(PetDress.apply, model, p.look.creatureId, p.islandId, {
		highlight = p.owner.mine, -- the Shiny fallback Highlight: own pets only (31-Highlight limit)
		phone = FxSettings.form() == "phone",
		low = FxSettings.low(),
	})
	if not ok then
		warn("PetDress failed: " .. tostring(factor))
		return
	end
	if not p.placed then
		-- new add-on parts stay hidden until the first placement, like the rest of the model
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
			end
		end
	end
	local ratio = (factor :: number) / p.dressScale
	if math.abs(ratio - 1) > 1e-6 then
		local b = p.built
		b.footOffset *= ratio
		b.restHoverLift *= ratio
		b.height *= ratio
		b.radius *= ratio
		b.pivotToRoot = CFrame.new(b.pivotToRoot.Position * ratio) * b.pivotToRoot.Rotation
		p.dressScale = factor :: number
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
	model:SetAttribute("PetCreatureId", look.creatureId) -- UI/LuckAura reskins it once its luck tier is known
	-- pass 4: who owns it and which pen entry it is, for VFX and the attack lunge (World.Tags.FollowerPet)
	model:SetAttribute("OwnerUserId", owner.userId)
	model:SetAttribute("Slot", order)
	CollectionService:AddTag(model, World.Tags.FollowerPet or "FollowerPet")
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
		star = look.star or 0,
		islandId = def.island or "Meadow",
		dressScale = 1,
		lungeAt = nil,
		lungeTarget = nil,
		lastLunge = 0,
		lod = "full",
		slowAcc = 0,
		placed = false,
		away = false,
	}
	pets[key] = p
	dress(p)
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
				stamp(p) -- PetPower follows the level
			end
			if look and PetAttr.sameLook(look, p.look) and (look.star or 0) ~= p.star then
				-- fused while equipped: re-dress in place (new tier add-ons and scale), with the level ring as a cue
				if owner.mine and (look.star or 0) > p.star then
					spawnRing(p)
				end
				p.star = look.star or 0
				p.look = look
				dress(p)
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
		fight = nil,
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
	lastShot[player.UserId] = nil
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
	local f = owner.fight
	if f then
		-- tamed, gone or out of range (the server has stopped shooting): the team comes home
		local root = f.model.PrimaryPart
		f.alive = f.model.Parent ~= nil and root ~= nil and f.model:GetAttribute("Revealed") ~= true and f.model:GetAttribute(World.CreatureAttributes.Uid) == f.uid
		if f.alive and root then
			f.x, f.y, f.z = root.Position.X, root.Position.Y, root.Position.Z
		end
		if not PetChase.fighting(os.clock(), f.last, f.alive) then
			owner.fight = nil
		end
	end
end

------------------------------------------------------------------------ ground
local function sampleGround(p: Pet, tx: number, tz: number, now: number)
	p.nextGroundAt = now + PETS.groundSampleSeconds * (0.9 + rng:NextNumber() * 0.2) -- staggered
	local feet = p.owner.feetY
	if p.away then
		feet = math.max(p.y, if p.owner.fight then math.min(p.owner.fight.y, p.y + 12) else feet) -- out in the field the ground is not the owner's
	end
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
		local f = owner.fight
		local gx, gz = p.x - pos.X, p.z - pos.Z
		if gx * gx + gz * gz > PetChase.LOST * PetChase.LOST then
			p.away = false
			p.x, p.z, snap = tx, tz, true
		elseif f and not reduced then
			p.away = true
			local sx, sz = PetChase.spot(p.order, f.x, f.z, pos.X, pos.Z, f.radius, p.built.radius)
			p.x, p.z = PetChase.step(p.x, p.z, sx, sz, dt, PetChase.RUN)
		elseif p.away then
			local left: number
			p.x, p.z, left = PetChase.step(p.x, p.z, tx, tz, dt, PetChase.HOME + math.sqrt(owner.vx * owner.vx + owner.vz * owner.vz))
			p.away = left > PetChase.HOME_NEAR
		else
			p.x, p.z, snap = FormationMath.follow(p.x, p.z, tx, tz, dt)
		end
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
	if owner.fight and p.speed <= 3 then
		want = FormationMath.yawTo(owner.fight.x - p.x, owner.fight.z - p.z) -- at the animal: eyes on it
	end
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

	-- attack lunge (PetShotFx): an offset towards the target on top of the follow position, never a new position
	local ox, oz, pitch = 0, 0, 0
	local lungeStart = p.lungeAt
	local target = p.lungeTarget
	if lungeStart and target then
		local tdx, tdz = target.X - p.x, target.Z - p.z
		local dist = math.sqrt(tdx * tdx + tdz * tdz)
		local fwd, hop, tilt, done = PetLunge.sample(now - lungeStart, dist)
		if done or reduced then
			p.lungeAt, p.lungeTarget = nil, nil
		elseif dist > 1e-3 then
			ox, oz = tdx / dist * fwd, tdz / dist * fwd
			lift += hop
			pitch = tilt
			p.yaw = FormationMath.turnToward(p.yaw, FormationMath.yawTo(tdx, tdz), TURN_RATE * 3 * dt)
		end
	end
	local pivot = CFrame.new(p.x + ox, p.y + p.built.footOffset + lift, p.z + oz) * CFrame.Angles(0, p.yaw, 0) * CFrame.Angles(-pitch, 0, roll)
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
			p.placed, p.away, owner.fight = false, false, nil
			for _, d in p.built.model:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1
				end
			end
		end
	end
	stepRings(dt)
end

------------------------------------------------------------------------ attack lunge
local function creatureByUid(uid: string): Model?
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		if inst:IsA("Model") and inst:GetAttribute(World.CreatureAttributes.Uid) == uid then
			return inst
		end
	end
	return nil
end

-- PetShotFx(ownerUserId, fromPos, uid, drops): the whole team goes to that animal (PetChase) and the pet that has waited
-- longest lunges and fires. The server's fromPos is the pet's place in the formation; the pet itself may be 80 studs away
-- by now, so whoever draws or sounds the shot asks shotFrom where it really leaves from. One answer per shot, whichever
-- listener asks first.
local function takeShot(ownerUserId: number, uid: string): Shot?
	local now = os.clock()
	local seen = lastShot[ownerUserId]
	if seen and seen.uid == uid and now - seen.at < 0.05 then
		return seen
	end
	local owner = owners[ownerUserId]
	if not owner or not owner.pos then
		return nil
	end
	local f = owner.fight
	if not f or f.uid ~= uid then
		local creature = creatureByUid(uid)
		local root = creature and creature.PrimaryPart
		if not creature or not root then
			return nil
		end
		local ok, size = pcall(function()
			return creature:GetExtentsSize()
		end)
		local radius = if ok then math.clamp(math.max(size.X, size.Z) * 0.5, 1, 12) else 2
		f = { uid = uid, model = creature, last = now, radius = radius, x = root.Position.X, y = root.Position.Y, z = root.Position.Z, alive = true }
		owner.fight = f
	end
	local fight = f :: Fight
	fight.last = now
	local best: Pet? = nil
	for _, p in pets do
		if p.owner == owner and p.placed and now - p.lastLunge >= PetLunge.config.cooldown and (best == nil or p.lastLunge < (best :: Pet).lastLunge) then
			best = p
		end
	end
	if not best then
		return nil
	end
	best.lungeAt = now
	best.lastLunge = now
	best.lungeTarget = Vector3.new(fight.x, fight.y, fight.z)
	local shot: Shot = { uid = uid, at = now, from = Vector3.new(best.x, best.y + best.built.height * 0.6, best.z), model = best.built.model }
	lastShot[ownerUserId] = shot
	return shot
end

function PetController.onPetShot(ownerUserId: number, _fromPos: Vector3, uid: string)
	takeShot(ownerUserId, uid)
end

-- Where this shot leaves from, and the pet that fires it (nil when that player's pets are not drawn here).
function PetController.shotFrom(ownerUserId: number, uid: string): (Vector3?, Model?)
	local s = takeShot(ownerUserId, uid)
	if s then
		return s.from, s.model
	end
	return nil, nil
end

function PetController.findPet(ownerUserId: number, uid: string): Model?
	for _, p in pets do
		if p.owner.userId == ownerUserId and uid ~= "" and p.look.uid == uid then
			return p.built.model
		end
	end
	return nil
end

local function listenPetShots()
	local function handler(owner: any, fromPos: any, uid: any)
		if type(owner) == "number" and typeof(fromPos) == "Vector3" and type(uid) == "string" then
			PetController.onPetShot(owner, fromPos, uid)
		end
	end
	task.spawn(function()
		local ok, err = pcall(function()
			local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
			Net.onEvent("PetShotFx", handler)
		end)
		if not ok then
			warn("PetController: PetShotFx via Net unavailable: " .. tostring(err))
		end
	end)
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
	listenPetShots()
end

return PetController
