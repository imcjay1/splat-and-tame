--!strict
-- Shows each player's owned creatures wandering on their pen floor (Workspace.PenCreatures.<userId>).
-- Display only: the pen contents live in DataService; this reads them and mirrors up to PenShowcase.MAX_SHOWN.
--
-- Showcase layout (PenShowcase): near wild size, best in the front row, resting overflow on a back bench,
-- Epic+ and luck-tier pets stand still on a glowing plinth facing the visitors. Layout attributes:
--   PenCell (Vector3 wander box), PenStill, PenRest, PenPedestal, PenFaceYaw, PenScale, PenLayoutRev
-- Placement only. Models are put at a home position once and left anchored there; the server never
-- moves them again. All wandering, hopping and arrival effects run on each client (src/Client/Pen)
-- as a local offset from that home, so there is nothing to replicate per frame and nothing to fight.
-- The client reads these attributes (set before parenting, so they arrive with the model):
--   model: PenHome (Vector3, pivot at home), PenRadius, PenHeight, PenFoot (pivot above the lowest
--          point), PenValue (income per second before global multipliers), PenAirborne,
--          PenArrivedAt (server time, only for a creature added after the pen first filled)
--          LuckTier (pass 11: "Gold" | "Rainbow" | "Cosmic", absent for Normal)
--   pen folder: PenCenter (Vector3, floor top centre), PenSize (Vector3), PenYaw, PenValueTotal

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local Income = require(Shared:WaitForChild("Logic"):WaitForChild("Income")) :: any

local Zones = require(script.Parent.Zones)
local CreatureModels = require(script.Parent.CreatureModels)
local VoxelKitAdapter = require(script.Parent.VoxelKitAdapter)
local Placement = require(script.Parent.Placement)
local PenFootprint = require(script.Parent.PenFootprint)

local PenShowcase = require(script.Parent.PenShowcase)

local ADD_PER_SYNC = 4 -- clone a few per pass so a big pen does not hitch
local PLINTH_H = 0.35

local PenDisplay = {}

type Entity = {
	uid: string,
	model: Model,
	rank: number,
	tier: string?,
	rarityColour: number,
	scale0: number, -- model scale after the extent cap, before any layout shrink
	radius0: number, -- any-yaw radius at scale0
	foot0: number,
	height0: number,
	root: BasePart,
	airborne: boolean,
	airLift: number,
	restHover: number?,
	rest: boolean,
	pedestal: boolean,
	home: Vector3?,
	cellSx: number,
	cellSz: number,
	plinth: { BasePart },
}

type PlayerPen = {
	folder: Folder,
	entities: { [string]: Entity },
	list: { Entity },
	zones: { Zones.Zone },
	topY: number,
	primed: boolean, -- true once the first fill has finished; later adds are arrivals
	centre: Vector3,
	size: Vector3,
	yaw: number,
	plinths: Folder?,
	rev: number,
	dirty: boolean,
}

local pens: { [number]: PlayerPen } = {}
local rng = Random.new()

local function rand(): number
	return rng:NextNumber()
end

local function penFolder(): Folder
	local f = Workspace:FindFirstChild(World.Folders.PenCreatures)
	if not f then
		f = Instance.new("Folder")
		f.Name = World.Folders.PenCreatures
		f.Parent = Workspace
	end
	return f :: Folder
end

-- The way from the pen's middle to its gate arch: the pen fence art looks at it (P_PenFence_Duo: the arch and its name
-- board are on its front, -z, side); with no fence art, away from the spawn pad, which is always at the back.
local function gateDirection(penPart: BasePart): Vector3
	local plot: Instance? = penPart.Parent
	while plot and plot.Parent and plot.Parent.Name ~= World.Folders.Plots do
		plot = plot.Parent
	end
	if plot and plot.Parent then
		for _, d in plot:GetDescendants() do
			if d:IsA("Model") and string.sub(d.Name, 1, 10) == "P_PenFence" then
				local look = d:GetPivot().LookVector
				return Vector3.new(look.X, 0, look.Z)
			end
		end
		local spawnPad = plot:FindFirstChild(World.PlotParts.SpawnLocation, true)
		if spawnPad and spawnPad:IsA("BasePart") then
			local away = penPart.Position - spawnPad.Position
			return Vector3.new(away.X, 0, away.Z)
		end
	end
	return Vector3.zero
end

local function getPen(player: Player, penPart: BasePart): PlayerPen
	local pen = pens[player.UserId]
	if pen and pen.folder.Parent then
		return pen
	end
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = penFolder()
	local _, floorYaw = penPart.CFrame:ToEulerAnglesYXZ()
	local gate = gateDirection(penPart)
	local yaw, swap = PenShowcase.frontYaw(floorYaw, gate.X, gate.Z)
	local size = if swap then Vector3.new(penPart.Size.Z, penPart.Size.Y, penPart.Size.X) else penPart.Size
	local top = penPart.Position.Y + penPart.Size.Y * 0.5
	pen = {
		folder = folder,
		entities = {},
		list = {},
		zones = { Zones.make(penPart.Position.X, top, penPart.Position.Z, size.X, 0, size.Z, yaw) },
		topY = top,
		primed = false,
		centre = Vector3.new(penPart.Position.X, top, penPart.Position.Z),
		size = size,
		yaw = yaw,
		plinths = nil,
		rev = 0,
		dirty = false,
	}
	folder:SetAttribute("PenCenter", Vector3.new(penPart.Position.X, top, penPart.Position.Z))
	folder:SetAttribute("PenSize", size)
	folder:SetAttribute("PenYaw", yaw)
	pens[player.UserId] = pen
	return pen :: PlayerPen
end

-- What the pet really earns before the pen-wide multipliers: the same Logic/Income rule the server pays by (rarity,
-- stage, finish, luck tier, level, stars), so the coins above each pet and the front row are never a guess.
local incomeScales: { number } = {}
for _, st in Config.Stages do
	incomeScales[st.order] = st.incomeScale
end
local function value(owned: any): number
	return Income.ownedIncome(owned, Config.CreatureById, Config.FinishById, nil, incomeScales)
end

-- Everything on the model that changes when a pet is upgraded in place (level, star, Shiny, Gold). The client reads
-- these (Pets/PetDress, Pen/PenController), so an upgrade shows on the animal without rebuilding it.
local function stampUpgrades(model: Model, owned: any)
	model:SetAttribute("PenValue", value(owned))
	model:SetAttribute("Finish", owned.finish)
	model:SetAttribute("Star", owned.star or 0)
	model:SetAttribute("PetLevel", owned.petLevel or 1)
end

local function remove(pen: PlayerPen, uid: string)
	local e = pen.entities[uid]
	if not e then
		return
	end
	pen.entities[uid] = nil
	local i = table.find(pen.list, e)
	if i then
		local last = #pen.list
		pen.list[i] = pen.list[last]
		pen.list[last] = nil
	end
	e.model:Destroy()
	for _, part in e.plinth do
		part:Destroy()
	end
	pen.dirty = true
end

local function rarityOf(owned: any, def: any): any
	return Config.RarityById[owned.rarity] or Config.RarityById[def.rarity]
end

local function tierOf(owned: any): string?
	if type(owned.tier) == "string" and owned.tier ~= "Normal" then
		return owned.tier
	end
	return nil
end

local function add(pen: PlayerPen, owned: any, rest: boolean)
	local def = Config.CreatureById[owned.creatureId]
	if not def then
		return
	end
	local rarity = rarityOf(owned, def)
	-- near wild size; rarer is a bit bigger (PenShowcase.RARITY_PEN_FACTOR)
	local scale = PenShowcase.penScale(rarity.rank, rarity.scale * VoxelKitAdapter.defaultScale(def.id))
	local model = CreatureModels.build(def, rarity, scale)
	model:SetAttribute("PenUid", owned.uid)
	model:SetAttribute("Rarity", owned.rarity)
	model:SetAttribute("Finish", owned.finish)
	local tier = tierOf(owned)
	-- pass 11 QA1: the luck tier rides on the model (LuckAura dresses it; absent for Normal)
	if tier then
		model:SetAttribute(World.CreatureAttributes.LuckTier, tier)
	end
	-- Pen copies only: cap the footprint per rarity so a Secret (20 studs wild) does not fill the pen. The
	-- wild model is a separate clone and keeps full size. Measured on the oriented box and capped at its
	-- diagonal, so the cap holds at every yaw. A second pass catches any rounding or a clamped ScaleTo.
	local maxExtent = PenShowcase.maxExtent(rarity.rank)
	for _ = 1, 2 do
		local m = CreatureModels.measure(model)
		local fit = PenFootprint.orientedFactor(m.extentX, m.extentZ, maxExtent)
		if fit >= 1 then
			break
		end
		pcall(function()
			model:ScaleTo(model:GetScale() * fit)
		end)
	end
	model:SetAttribute("InPen", true)
	local pedestal = PenShowcase.isPedestal(rarity.rank, tier)
	local aura = PenFootprint.AURA_STRENGTH
	if tier then
		aura = 0.5
	elseif rarity.rank >= 5 then
		aura = 0.35
	end
	model:SetAttribute("AuraStrength", aura)
	local prepared = CreatureModels.measure(model)
	local airborne = def.movement ~= "Walk" and not VoxelKitAdapter.isPackModel(model)
	local restHover = model:GetAttribute("RestHover")
	local e: Entity = {
		uid = owned.uid,
		model = model,
		rank = rarity.rank,
		tier = tier,
		rarityColour = rarity.colour,
		scale0 = model:GetScale(),
		radius0 = PenFootprint.safeRadius(prepared.extentX, prepared.extentZ),
		foot0 = prepared.footOffset,
		height0 = prepared.height,
		root = prepared.root,
		airborne = airborne,
		airLift = if airborne then 4 + rand() * 3 else 0,
		restHover = if VoxelKitAdapter.isPackModel(model) and type(restHover) == "number" then restHover else nil,
		rest = rest,
		pedestal = pedestal and not rest,
		home = nil,
		cellSx = 0,
		cellSz = 0,
		plinth = {},
	}
	stampUpgrades(model, owned)
	model:SetAttribute("PenCreatureId", def.id)
	model:SetAttribute("PenAirborne", airborne)
	model:SetAttribute("PenFaceYaw", PenShowcase.faceYaw(pen.yaw))
	-- hidden below the pen until relayout puts it on its cell, so it never flashes at the origin
	model:PivotTo(CFrame.new(pen.centre.X, pen.topY, pen.centre.Z))
	if pen.primed then
		model:SetAttribute("PenArrivedAt", Workspace:GetServerTimeNow())
	end
	model.Parent = pen.folder
	CreatureModels.rig(model, prepared.root)
	VoxelKitAdapter.setMotion(model, "idle", 0) -- the client animates the walk itself; the rig just idles
	pen.entities[owned.uid] = e
	table.insert(pen.list, e)
	pen.dirty = true
end

local function plinthFolder(pen: PlayerPen): Folder
	local f = pen.plinths
	if f and f.Parent then
		return f
	end
	f = Instance.new("Folder")
	f.Name = "Plinths"
	f.Parent = pen.folder
	pen.plinths = f
	return f :: Folder
end

local function setPlinth(pen: PlayerPen, e: Entity, pos: Vector3?, radius: number)
	if not pos or not e.pedestal then
		for _, part in e.plinth do
			part:Destroy()
		end
		table.clear(e.plinth)
		return
	end
	local col = PenShowcase.plinthColour(e.tier, e.rarityColour)
	local colour = Color3.new(col[1], col[2], col[3])
	local r = math.clamp(radius * 0.9, 1.4, 6)
	if #e.plinth == 0 then
		local base = Instance.new("Part")
		base.Name = "PlinthBase"
		base.Shape = Enum.PartType.Cylinder
		base.Material = Enum.Material.SmoothPlastic
		base.Color = Color3.fromRGB(46, 42, 66)
		local glow = Instance.new("Part")
		glow.Name = "PlinthGlow"
		glow.Shape = Enum.PartType.Cylinder
		glow.Material = Enum.Material.Neon
		glow.Transparency = 0.25
		for _, part in { base, glow } do
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Parent = plinthFolder(pen)
			table.insert(e.plinth, part)
		end
	end
	local base, glow = e.plinth[1], e.plinth[2]
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	base.Size = Vector3.new(PLINTH_H, r * 2, r * 2)
	base.CFrame = CFrame.new(pos.X, pos.Y + PLINTH_H * 0.5, pos.Z) * flat
	glow.Color = colour
	glow.Size = Vector3.new(0.12, r * 2 + 0.7, r * 2 + 0.7)
	glow.CFrame = CFrame.new(pos.X, pos.Y + 0.06, pos.Z) * flat
end

-- Pen-local (lx, lz) to world, same convention as Zones: (lx*cos + lz*sin, -lx*sin + lz*cos)
local function toWorld(pen: PlayerPen, lx: number, lz: number): (number, number)
	local c, s = math.cos(pen.yaw), math.sin(pen.yaw)
	return pen.centre.X + lx * c + lz * s, pen.centre.Z - lx * s + lz * c
end

-- Place every pet on its showcase cell. Best income in the front row, resting overflow on the back bench.
-- Only pets whose cell changed get new attributes (PenLayoutRev bump), so a settled pen stays untouched.
local function relayout(pen: PlayerPen)
	pen.dirty = false
	local order = table.clone(pen.list)
	table.sort(order, function(a, b)
		if a.rest ~= b.rest then
			return not a.rest
		end
		local va = a.model:GetAttribute("PenValue") :: number
		local vb = b.model:GetAttribute("PenValue") :: number
		if va ~= vb then
			return va > vb
		end
		return a.uid < b.uid
	end)
	local items: { PenShowcase.Item } = {}
	local byId: { [string]: Entity } = {}
	for _, e in order do
		byId[e.uid] = e
		local r = e.radius0
		if e.rest then
			r = math.min(r * PenShowcase.REST_SCALE, PenShowcase.REST_RADIUS)
		end
		table.insert(items, { id = e.uid, radius = r, rank = e.rank, still = e.pedestal or e.rest, rest = e.rest })
	end
	local cells = PenShowcase.layout(items, pen.size.X, pen.size.Z)
	local placed: { [string]: boolean } = {}
	for _, cell in cells do
		local e = byId[cell.id]
		placed[cell.id] = true
		local f = cell.radius / math.max(e.radius0, 1e-3)
		local model = e.model
		local target = e.scale0 * f
		if math.abs(model:GetScale() - target) > 1e-3 then
			pcall(function()
				model:ScaleTo(target)
			end)
		end
		local foot = e.foot0 * f
		local lift = if e.restHover then Placement.hoverLift(e.restHover, model:GetScale()) else 0
		local plinthLift = if e.pedestal then PLINTH_H else 0
		local x, z = toWorld(pen, cell.lx, cell.lz)
		local y = Placement.pivotY(pen.topY, foot, lift) + (if e.airborne then e.airLift else 0.05) + plinthLift
		local home = Vector3.new(x, y, z)
		local changed = e.home == nil or (e.home - home).Magnitude > 0.05
		e.home = home
		e.cellSx, e.cellSz = cell.sx, cell.sz
		e.rest = cell.rest
		if changed then
			model:PivotTo(CFrame.new(home))
			model:SetAttribute("PenScale", model:GetScale())
			model:SetAttribute("PenHome", home)
			model:SetAttribute("PenRadius", cell.radius)
			model:SetAttribute("PenHeight", e.height0 * f)
			model:SetAttribute("PenFoot", foot)
			model:SetAttribute("PenCell", Vector3.new(cell.sx, 0, cell.sz))
			pen.rev += 1
			model:SetAttribute("PenLayoutRev", pen.rev)
		end
		model:SetAttribute("PenStill", cell.still)
		model:SetAttribute("PenRest", cell.rest)
		model:SetAttribute("PenPedestal", e.pedestal)
		setPlinth(pen, e, Vector3.new(x, pen.topY, z), cell.radius)
	end
	-- anything the layout could not fit stays hidden under the floor-level centre rather than overlapping
	for uid, e in pen.entities do
		if not placed[uid] then
			e.model:PivotTo(CFrame.new(pen.centre.X, pen.topY - 60, pen.centre.Z))
			setPlinth(pen, e, nil, 0)
		end
	end
end

-- Mirror the pen contents. Cheap to call every couple of seconds. `resting` (optional) lists the uids
-- that are over capacity; they go to the bench instead of the showcase.
function PenDisplay.sync(player: Player, penList: { any }, penPart: BasePart?, resting: { string }?)
	if not penPart then
		return
	end
	local pen = getPen(player, penPart)
	local restSet: { [string]: boolean } = {}
	if resting then
		for _, uid in resting do
			restSet[uid] = true
		end
	end
	local ranked = table.clone(penList)
	table.sort(ranked, function(a, b)
		local va, vb = value(a), value(b)
		if va ~= vb then
			return va > vb
		end
		return a.uid < b.uid
	end)
	local wanted: { [string]: any } = {}
	local order: { any } = {}
	local nMain, nRest = 0, 0
	for _, owned in ranked do
		local isRest = restSet[owned.uid] == true
		if isRest and nRest < PenShowcase.MAX_REST then
			nRest += 1
			wanted[owned.uid] = owned
			table.insert(order, owned)
		elseif not isRest and nMain < PenShowcase.MAX_MAIN then
			nMain += 1
			wanted[owned.uid] = owned
			table.insert(order, owned)
		end
	end
	for uid in pen.entities do
		if not wanted[uid] then
			remove(pen, uid)
		end
	end
	local total = 0
	for _, owned in penList do
		if not restSet[owned.uid] then -- a resting pet earns nothing: counting it understated everyone else's share
			total += value(owned)
		end
	end
	pen.folder:SetAttribute("PenValueTotal", total)
	local added = 0
	for _, owned in order do
		local have = pen.entities[owned.uid]
		local isRest = restSet[owned.uid] == true
		if have then
			stampUpgrades(have.model, owned) -- a level, star or fuse since the copy was made
			-- pass 11 QA1: a tier that changed after the copy was made (DevHooks forcetier) follows on the model
			local want = tierOf(owned)
			if have.tier ~= want then
				have.tier = want
				have.model:SetAttribute(World.CreatureAttributes.LuckTier, want)
				have.pedestal = (PenShowcase.isPedestal(have.rank, want)) and not have.rest
				pen.dirty = true
			end
			if have.rest ~= isRest then
				have.rest = isRest
				have.pedestal = PenShowcase.isPedestal(have.rank, have.tier) and not isRest
				pen.dirty = true
			end
		else
			add(pen, owned, isRest)
			added += 1
			if added >= ADD_PER_SYNC then
				break
			end
		end
	end
	if pen.dirty then
		relayout(pen)
	end
	if added < ADD_PER_SYNC then
		pen.primed = true
	end
end

function PenDisplay.clear(player: Player)
	local pen = pens[player.UserId]
	if pen then
		pen.folder:Destroy()
		pens[player.UserId] = nil
	end
end

-- Kept so CreatureService's Heartbeat call stays valid. Pen creatures are no longer moved by the
-- server (see the header), so there is nothing to do per frame.
function PenDisplay.step(_frame: number) end

return PenDisplay
