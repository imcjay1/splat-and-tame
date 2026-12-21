--!strict
-- Shows each player's owned creatures wandering on their pen floor (Workspace.PenCreatures.<userId>).
-- Display only: the pen contents live in DataService; this reads them and mirrors up to MAX_SHOWN.
--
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

local Zones = require(script.Parent.Zones)
local CreatureModels = require(script.Parent.CreatureModels)
local VoxelKitAdapter = require(script.Parent.VoxelKitAdapter)
local Placement = require(script.Parent.Placement)
local PenFootprint = require(script.Parent.PenFootprint)

local MAX_SHOWN = 24
local ADD_PER_SYNC = 4 -- clone a few per pass so a big pen does not hitch
local PEN_SCALE = 0.6
local PEN_SCALE_CAP = 1.6

local PenDisplay = {}

type Entity = { uid: string, model: Model }

type PlayerPen = {
	folder: Folder,
	entities: { [string]: Entity },
	list: { Entity },
	zones: { Zones.Zone },
	topY: number,
	primed: boolean, -- true once the first fill has finished; later adds are arrivals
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
		primed = false,
	}
	folder:SetAttribute("PenCenter", Vector3.new(penPart.Position.X, top, penPart.Position.Z))
	folder:SetAttribute("PenSize", penPart.Size)
	folder:SetAttribute("PenYaw", yaw)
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
	-- pass 11 QA1: the luck tier rides on the model (LuckAura dresses it; absent for Normal)
	if type(owned.tier) == "string" and owned.tier ~= "Normal" then
		model:SetAttribute(World.CreatureAttributes.LuckTier, owned.tier)
	end
	-- Pen copies only: cap the footprint so a Secret (20 studs wild) does not fill the pen. The wild
	-- model is a separate clone and keeps full size.
	-- Measured on the oriented box and capped at its diagonal, so the cap holds at every yaw the pen
	-- wander turns it to. A second pass catches any rounding or a clamped ScaleTo.
	for _ = 1, 2 do
		local m = CreatureModels.measure(model)
		local fit = PenFootprint.orientedFactor(m.extentX, m.extentZ, PenFootprint.MAX_EXTENT)
		if fit >= 1 then
			break
		end
		pcall(function()
			model:ScaleTo(model:GetScale() * fit)
		end)
	end
	-- Client reads these: the aura/FX on a pen rare runs at AuraStrength (about 25%) instead of full.
	-- Contract request pending, so the names are literal strings for now (see hand-back report).
	model:SetAttribute("InPen", true)
	model:SetAttribute("AuraStrength", PenFootprint.AURA_STRENGTH)
	local prepared = CreatureModels.measure(model)
	-- the wander margin and spawn spot use the any-yaw radius, not half the longer side
	local penRadius = PenFootprint.safeRadius(prepared.extentX, prepared.extentZ)
	local x, _, z = Zones.sample(pen.zones, rand, penRadius + 1)
	-- pack models hover by their own RestHover; only other non-walkers are lifted here
	local airborne = def.movement ~= "Walk" and not VoxelKitAdapter.isPackModel(model)
	local restHover = model:GetAttribute("RestHover")
	local lift = if VoxelKitAdapter.isPackModel(model) and type(restHover) == "number" then Placement.hoverLift(restHover, model:GetScale()) else 0
	local y = Placement.pivotY(pen.topY, prepared.footOffset, lift) + (if airborne then 4 + rand() * 3 else 0.05)
	model:PivotTo(CFrame.new(x, y, z))
	model:SetAttribute("PenHome", Vector3.new(x, y, z))
	model:SetAttribute("PenRadius", penRadius)
	model:SetAttribute("PenHeight", prepared.height)
	model:SetAttribute("PenFoot", prepared.footOffset)
	model:SetAttribute("PenValue", value(owned))
	model:SetAttribute("PenAirborne", airborne)
	if pen.primed then
		model:SetAttribute("PenArrivedAt", Workspace:GetServerTimeNow())
	end
	model.Parent = pen.folder
	CreatureModels.rig(model, prepared.root)
	VoxelKitAdapter.setMotion(model, "idle", 0) -- the client animates the walk itself; the rig just idles
	local e: Entity = { uid = owned.uid, model = model }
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
	local total = 0
	for _, owned in penList do
		total += value(owned)
	end
	pen.folder:SetAttribute("PenValueTotal", total)
	local added = 0
	for i = 1, math.min(MAX_SHOWN, #ranked) do
		local owned = ranked[i]
		local have = pen.entities[owned.uid]
		if have then
			-- pass 11 QA1: a tier that changed after the copy was made (DevHooks forcetier) follows on the model
			local want = if type(owned.tier) == "string" and owned.tier ~= "Normal" then owned.tier else nil
			if have.model:GetAttribute(World.CreatureAttributes.LuckTier) ~= want then
				have.model:SetAttribute(World.CreatureAttributes.LuckTier, want)
			end
		else
			add(pen, owned)
			added += 1
			if added >= ADD_PER_SYNC then
				break
			end
		end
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
