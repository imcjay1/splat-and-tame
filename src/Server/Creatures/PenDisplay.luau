--!strict
-- Shows each player's owned creatures wandering on their pen floor (Workspace.PenCreatures.<userId>).
-- Display only: the pen contents live in DataService; this reads them and mirrors up to MAX_SHOWN.

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local Zones = require(script.Parent.Zones)
local Steering = require(script.Parent.Steering)
local CreatureModels = require(script.Parent.CreatureModels)
local VoxelKitAdapter = require(script.Parent.VoxelKitAdapter)
local MotionLogic = require(script.Parent.MotionLogic)
local Placement = require(script.Parent.Placement)
local PenFootprint = require(script.Parent.PenFootprint)

local MAX_SHOWN = 24
local BUCKETS = 6 -- each pen creature updates every 6th frame (about 10 Hz)
local ADD_PER_SYNC = 4 -- clone a few per pass so a big pen does not hitch
local PEN_SCALE = 0.6
local PEN_SCALE_CAP = 1.6

local PenDisplay = {}

type Entity = {
	uid: string,
	model: Model,
	root: BasePart,
	st: Steering.State,
	params: Steering.Params,
	zones: { Zones.Zone },
	baseY: number,
	footOffset: number,
	pivotToRoot: CFrame, -- Root.CFrame = pivotCF * pivotToRoot (see Placement)
	airborne: boolean,
	phase: number,
	lastT: number,
	motion: string?,
	motionSpeed: number,
}

type PlayerPen = { folder: Folder, entities: { [string]: Entity }, list: { Entity }, zones: { Zones.Zone }, topY: number }

local pens: { [number]: PlayerPen } = {}
local rng = Random.new()
local noThreats: { Steering.Threat } = {}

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

local function getPen(player: Player, penPart: BasePart): PlayerPen
	local pen = pens[player.UserId]
	if pen and pen.folder.Parent then
		return pen
	end
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = penFolder()
	local _, yaw = penPart.CFrame:ToEulerAnglesYXZ()
	local top = penPart.Position.Y + penPart.Size.Y * 0.5
	pen = {
		folder = folder,
		entities = {},
		list = {},
		zones = { Zones.make(penPart.Position.X, top, penPart.Position.Z, penPart.Size.X, 0, penPart.Size.Z, yaw) },
		topY = top,
	}
	pens[player.UserId] = pen
	return pen :: PlayerPen
end

local function value(owned: any): number
	local def = Config.CreatureById[owned.creatureId]
	local fin = Config.FinishById[owned.finish]
	if not def then
		return 0
	end
	return def.incomePerSecond * (if fin then fin.incomeMultiplier else 1)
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
end

local function add(pen: PlayerPen, owned: any)
	local def = Config.CreatureById[owned.creatureId]
	if not def then
		return
	end
	local rarity = Config.RarityById[owned.rarity] or Config.RarityById[def.rarity]
	local scale = math.min(PEN_SCALE_CAP, PEN_SCALE * rarity.scale * VoxelKitAdapter.defaultScale(def.id))
	local model = CreatureModels.build(def, rarity, scale)
	model:SetAttribute("PenUid", owned.uid)
	model:SetAttribute("Rarity", owned.rarity)
	model:SetAttribute("Finish", owned.finish)
	-- Pen copies only: cap the footprint so a Secret (20 studs wild) does not fill the pen. The wild
	-- model is a separate clone and keeps full size.
	local fit = PenFootprint.factor(CreatureModels.measure(model).radius * 2, 0, PenFootprint.MAX_EXTENT)
	if fit < 1 then
		pcall(function()
			model:ScaleTo(model:GetScale() * fit)
		end)
	end
	-- Client reads these: the aura/FX on a pen rare runs at AuraStrength (about 25%) instead of full.
	-- Contract request pending, so the names are literal strings for now (see hand-back report).
	model:SetAttribute("InPen", true)
	model:SetAttribute("AuraStrength", PenFootprint.AURA_STRENGTH)
	local prepared = CreatureModels.measure(model)
	local x, _, z = Zones.sample(pen.zones, rand, prepared.radius + 1)
	-- pack models hover by their own RestHover; only other non-walkers are lifted here
	local airborne = def.movement ~= "Walk" and not VoxelKitAdapter.isPackModel(model)
	local restHover = model:GetAttribute("RestHover")
	local lift = if VoxelKitAdapter.isPackModel(model) and type(restHover) == "number" then Placement.hoverLift(restHover, model:GetScale()) else 0
	local y = Placement.pivotY(pen.topY, prepared.footOffset, lift) + (if airborne then 4 + rand() * 3 else 0.05)
	model:PivotTo(CFrame.new(x, y, z))
	model.Parent = pen.folder
	CreatureModels.rig(model, prepared.root)
	local e: Entity = {
		uid = owned.uid,
		model = model,
		root = prepared.root,
		st = Steering.newState(x, y, z, rand() * math.pi * 2),
		params = {
			walkSpeed = def.walkSpeed * 0.5,
			fleeSpeed = 0,
			fleeRadius = 0,
			margin = prepared.radius + 0.5,
			turnRate = 4,
		},
		zones = pen.zones,
		baseY = y,
		footOffset = prepared.footOffset,
		pivotToRoot = prepared.pivotToRoot,
		airborne = airborne,
		phase = rand() * 6.28,
		lastT = os.clock(),
		motion = nil,
		motionSpeed = 0,
	}
	e.st.mode = "Idle"
	e.st.wait = rand() * 2
	pen.entities[owned.uid] = e
	table.insert(pen.list, e)
end

-- Mirror the pen contents. Cheap to call every couple of seconds.
function PenDisplay.sync(player: Player, penList: { any }, penPart: BasePart?)
	if not penPart then
		return
	end
	local pen = getPen(player, penPart)
	local ranked = table.clone(penList)
	table.sort(ranked, function(a, b)
		return value(a) > value(b)
	end)
	local wanted: { [string]: any } = {}
	for i = 1, math.min(MAX_SHOWN, #ranked) do
		wanted[ranked[i].uid] = ranked[i]
	end
	for uid in pen.entities do
		if not wanted[uid] then
			remove(pen, uid)
		end
	end
	local added = 0
	for i = 1, math.min(MAX_SHOWN, #ranked) do
		local owned = ranked[i]
		if not pen.entities[owned.uid] then
			add(pen, owned)
			added += 1
			if added >= ADD_PER_SYNC then
				break
			end
		end
	end
end

function PenDisplay.clear(player: Player)
	local pen = pens[player.UserId]
	if pen then
		pen.folder:Destroy()
		pens[player.UserId] = nil
	end
end

-- Call from the single Heartbeat loop.
function PenDisplay.step(frame: number)
	local now = os.clock()
	for _, pen in pens do
		local list = pen.list
		local i = (frame % BUCKETS) + 1
		while i <= #list do
			local e = list[i]
			i += BUCKETS
			local dt = math.min(now - e.lastT, 0.5)
			e.lastT = now
			local px, pz = e.st.x, e.st.z
			local moved = Steering.step(e.st, dt, e.params, noThreats, 0, e.zones, rand, Zones)
			if dt > 0 then
				local mx, mz = e.st.x - px, e.st.z - pz
				local speed = math.sqrt(mx * mx + mz * mz) / dt
				local motion = MotionLogic.motionFor(speed, e.params.walkSpeed)
				if MotionLogic.needsUpdate(e.motion, e.motionSpeed, motion, speed) then
					e.motion, e.motionSpeed = motion, speed
					VoxelKitAdapter.setMotion(e.model, motion, speed)
				end
			end
			local y = e.baseY
			if e.airborne then
				y += math.sin(now * 1.5 + e.phase) * 0.6
			end
			if moved or e.airborne then
				-- placed by pivot, like wild creatures (feet on the pen floor)
				e.root.CFrame = (CFrame.new(e.st.x, y, e.st.z) * CFrame.Angles(0, e.st.yaw, 0)) * e.pivotToRoot
			end
		end
	end
end

return PenDisplay
