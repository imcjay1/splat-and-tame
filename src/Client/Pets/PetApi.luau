--!strict
-- The small client API the Pets tab, the equip buttons and the HUD chip (Interface) call. Pure
-- reads come from ClientState (the server's PlayerData.toClientState copy); actions go through the
-- EquipPet and EquipBestPets remotes and always return an ActionResult, never throw.
--
-- ClientState fields it reads (all already in the snapshot and kept fresh by StatePatch):
--   pets.equipped    { CreatureUid }   equipped pets, slot order
--   pets.slots       number            slots earned from stage rewards (0..5)
--   passes.PetSlots  boolean           the +2 Pet Slots pass (adds Config.Pets.passSlots)
--   petBuffs         { Paint, Coins, Luck, Speed, Reach }  summed, capped (0.25 = +25%)
--   pen[i].petXp     number            lifetime XP of that creature; level derives from it
-- A patch can lag a tap by one round trip: after equip/unequip the next StatePatch carries
-- pets.equipped, so the UI should redraw from onChanged, not from the invoke result alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local PetMath = require(script.Parent.PetMathLocal)

local PetApi = {}

local PETS: PetMath.Cfg = Config.Pets
local PET_CONFIG: any = Config.Pets -- the fields PetMath.Cfg does not declare (passProductId)

export type SlotInfo = {
	used: number, -- equipped now
	stage: number, -- slots from stage rewards
	pass: number, -- extra slots from the pass (0 or Config.Pets.passSlots)
	total: number, -- stage + pass
	max: number, -- slotsMax + passSlots: what the player could ever have
	free: number, -- total - used, never negative
}

export type PetInfo = {
	uid: string,
	creatureId: string,
	rarity: string,
	finish: string,
	trait: string, -- "Paint" | "Coins" | "Luck" | "Speed" | "Reach"
	level: number,
	maxLevel: number,
	isMax: boolean,
	xpInto: number, -- XP gathered inside the current level
	xpNeed: number, -- XP the current level needs (0 at max); progress = xpInto / xpNeed
	value: number, -- this pet's trait bonus now (0.12 = +12%), before the trait cap
	valueAtMax: number, -- the same pet at max level, for "grows to" lines
	equipped: boolean,
}

-- Interface owns ClientState; it starts itself on first require, so this is a plain lookup.
local function stateModule(): any?
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ClientState")) :: any
	end)
	return if ok then mod else nil
end

local function clientState(): any?
	local ClientState = stateModule()
	return if ClientState then ClientState.get() else nil
end

local function stageSlotStages(): { string }
	local ids: { string } = {}
	for _, stage in Config.Stages do
		for _, reward in stage.firstEntry do
			if reward.kind == "PetSlot" then
				table.insert(ids, stage.id)
			end
		end
	end
	return ids
end
local SLOT_STAGES = stageSlotStages()

------------------------------------------------------------------------ reads
function PetApi.equippedUids(): { string }
	local s = clientState()
	return if s and s.pets then table.clone(s.pets.equipped) else {}
end

function PetApi.isEquipped(uid: string): boolean
	return table.find(PetApi.equippedUids(), uid) ~= nil
end

function PetApi.slots(): SlotInfo
	local s = clientState()
	if not s or not s.pets then
		return { used = 0, stage = 0, pass = 0, total = 0, max = PETS.slotsMax + PETS.passSlots, free = 0 }
	end
	local visited = 0
	for _, id in SLOT_STAGES do
		if s.stageVisited and s.stageVisited[id] then
			visited += 1
		end
	end
	local passOwned = s.passes ~= nil and s.passes[PET_CONFIG.passProductId or "PetSlots"] == true
	local total = PetMath.slotTotal(s.pets.slots, visited, passOwned, PETS)
	local pass = if passOwned then PETS.passSlots else 0
	local used = #s.pets.equipped
	return { used = used, stage = total - pass, pass = pass, total = total, max = PETS.slotsMax + PETS.passSlots, free = math.max(0, total - used) }
end

-- Everything a pet card needs for one pen entry (an OwnedCreature from ClientState.pen).
function PetApi.info(owned: any): PetInfo?
	local def = Config.CreatureById[owned.creatureId]
	if not def then
		return nil
	end
	local level, into, need = PetMath.levelFromXp(owned.petXp or 0, PETS)
	return {
		uid = owned.uid,
		creatureId = owned.creatureId,
		rarity = owned.rarity,
		finish = owned.finish,
		trait = def.petTrait,
		level = level,
		maxLevel = PETS.maxLevel,
		isMax = level >= PETS.maxLevel,
		xpInto = into,
		xpNeed = need,
		value = PetMath.traitValue(owned.rarity, owned.finish, level, PETS, owned.islandId),
		valueAtMax = PetMath.traitValue(owned.rarity, owned.finish, PETS.maxLevel, PETS, owned.islandId),
		equipped = PetApi.isEquipped(owned.uid),
	}
end

-- Summed buffs the server applies (capped). Missing traits read 0.
function PetApi.buffs(): { [string]: number }
	local s = clientState()
	local b = if s and s.petBuffs then s.petBuffs else {}
	local out: { [string]: number } = {}
	for _, trait in PETS.traits do
		out[trait] = b[trait] or 0
	end
	return out
end

-- The uids EquipBestPets would pick right now, for a "Best" badge or a preview. Same maths as the server.
function PetApi.bestPreview(): { string }
	local s = clientState()
	if not s then
		return {}
	end
	local cands: { PetMath.Candidate } = {}
	for _, owned in s.pen do
		local info = PetApi.info(owned)
		local rarity = Config.RarityById[owned.rarity]
		if info and rarity then
			table.insert(cands, { uid = owned.uid, trait = info.trait, value = info.value, rank = rarity.rank })
		end
	end
	return PetMath.bestSet(cands, PetApi.slots().total, PETS)
end

-- Calls fn whenever the equipped list, slots, buffs, pass or a pet's XP changes. Returns a disconnect.
function PetApi.onChanged(fn: () -> ()): () -> ()
	local ClientState = stateModule()
	if not ClientState then
		return function() end
	end
	local disconnects: { () -> () } = {}
	for _, path in { "pets", "petBuffs", "passes", "pen", "stageVisited" } do
		table.insert(disconnects, ClientState.onChanged(path, fn))
	end
	return function()
		for _, d in disconnects do
			d()
		end
	end
end

------------------------------------------------------------------------ actions
-- All return an ActionResult { ok, code, data }. Codes: Ok, NoSlot, Invalid, RateLimited, Busy.
function PetApi.equip(uid: string): any
	return Net.invoke("EquipPet", uid, true)
end

function PetApi.unequip(uid: string): any
	return Net.invoke("EquipPet", uid, false)
end

function PetApi.equipBest(): any
	return Net.invoke("EquipBestPets")
end

return PetApi
