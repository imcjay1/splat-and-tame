--!strict
-- ServerScriptService.Server.Pets.PetService (owner: Pets). Services.PetService in the contracts:
--   getEquipped(player) -> { CreatureUid }
--   recompute(player)   -- re-sums buffs and calls DataService.setPetBuffs
--
-- What the server does for pets, and only this:
--   * EquipPet / EquipBestPets: validate (slots, pen membership), persist through DataService.
--   * XP: every tame by the owner gives each equipped pet XP = the tamed creature's rarity rank.
--   * Buffs: sum the equipped pets' trait values, cap them, hand them to DataService.setPetBuffs.
--   * The Player attribute EquippedPets, which is all a client needs to draw a player's pets.
-- Following is rendered entirely on each client from that attribute, so there is no pet Instance,
-- no network ownership and no physics here.
--
-- An equipped creature never leaves the pen in Data: it keeps earning and counts for capacity; it
-- is only hidden from the pen DISPLAY (PenHide). DataService owns saving, level-ups and the XP split.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local DataService = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService")
) :: any

local PetMath = require(script.Parent.PetMathLocal)
local PetAttr = require(script.Parent.PetAttr)
local PetRules = require(script.Parent.PetRules)
local PenHide = require(script.Parent.PenHide)

local PetService = {}

local PETS: PetMath.Cfg = Config.Pets
local PET_CONFIG: any = Config.Pets -- the fields PetMath.Cfg does not declare (passProductId)
local REFRESH_SECONDS = 2 -- catches releases, pass changes and any level change made outside a tame

type Cache = { attr: string, buffs: string }
local cache: { [Player]: Cache } = {}
local started = false
local warned: { [string]: boolean } = {}

-- Stage ids that grant a pet slot on first entry, from Config.Stages (built once).
local slotStageIds: { string } = {}
for _, stage in Config.Stages do
	for _, reward in stage.firstEntry do
		if reward.kind == "PetSlot" then
			table.insert(slotStageIds, stage.id)
		end
	end
end

------------------------------------------------------------------------ helpers
-- DataService's pet functions land with Economy's v2 work. Until then a missing one must not take
-- the whole role down: warn once and report Busy to the caller.
local function dsHas(name: string): boolean
	if type(DataService[name]) == "function" then
		return true
	end
	if not warned[name] then
		warned[name] = true
		warn("PetService: DataService." .. name .. " is not available yet")
	end
	return false
end

local function penIndex(data: any): { [string]: any }
	local byUid: { [string]: any } = {}
	for _, owned in data.pen do
		byUid[owned.uid] = owned
	end
	return byUid
end

local function inPenSet(byUid: { [string]: any }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for uid in byUid do
		set[uid] = true
	end
	return set
end

local function slotTotal(player: Player, data: any): number
	local visited = 0
	for _, id in slotStageIds do
		if data.stageVisited and data.stageVisited[id] then
			visited += 1
		end
	end
	local pass = DataService.hasPass(player, PET_CONFIG.passProductId or "PetSlots")
	return PetMath.slotTotal(data.pets.slots, visited, pass, PETS)
end

-- Level of one owned creature, from its lifetime pet XP.
local function levelOf(owned: any): number
	local level = PetMath.levelFromXp(owned.petXp or 0, PETS)
	return level
end

local function levelsOf(data: any, uids: { string }): { [string]: number }
	local byUid = penIndex(data)
	local out: { [string]: number } = {}
	for _, uid in uids do
		local owned = byUid[uid]
		if owned then
			out[uid] = levelOf(owned)
		end
	end
	return out
end

local function valueOf(owned: any): (string, number)
	local def = Config.CreatureById[owned.creatureId]
	if not def then
		return "", 0
	end
	return def.petTrait, PetMath.traitValue(owned.rarity, owned.finish, levelOf(owned), PETS, owned.islandId)
end

-- Equipped pets as sums-and-attribute input, in slot order.
local function equippedView(data: any): ({ PetMath.Entry }, { PetAttr.Pet })
	local byUid = penIndex(data)
	local entries: { PetMath.Entry } = {}
	local pets: { PetAttr.Pet } = {}
	for _, uid in data.pets.equipped do
		local owned = byUid[uid]
		if owned and Config.CreatureById[owned.creatureId] then
			local trait, value = valueOf(owned)
			table.insert(entries, { trait = trait, value = value })
			table.insert(pets, { creatureId = owned.creatureId, rarity = owned.rarity, finish = owned.finish, level = levelOf(owned) })
		end
	end
	return entries, pets
end

local function buffsSignature(buffs: { [string]: number }): string
	local parts: { string } = {}
	for _, trait in PETS.traits do
		table.insert(parts, string.format("%s=%.6f", trait, buffs[trait] or 0))
	end
	return table.concat(parts, ",")
end

------------------------------------------------------------------------ refresh
-- Brings everything derived from the equipped list in line with Data: trims stale or surplus
-- entries, recomputes and publishes the buffs, and writes the EquippedPets attribute. Writes only
-- what changed, so the 2 s poll costs a few table reads per player. force re-sends the buffs.
local function refresh(player: Player, force: boolean)
	local data = DataService.get(player)
	if not data or not data.pets then
		return
	end

	-- Trim to the most slots anyone can ever have, NOT to this player's current total: the PetSlots
	-- pass is confirmed by Commerce a moment after the profile loads, and trimming against the
	-- not-yet-confirmed total would unequip pets 6 and 7 for good.
	local clean = PetRules.sanitize(data.pets.equipped, inPenSet(penIndex(data)), PETS.slotsMax + PETS.passSlots)
	if not PetRules.sameList(clean, data.pets.equipped) then
		if not dsHas("setPetEquipped") then
			return -- Economy not ready: leave it, the next pass retries
		end
		local r = DataService.setPetEquipped(player, clean)
		if not r.ok then
			return
		end
		data = DataService.get(player)
		if not data then
			return
		end
	end

	local entries, pets = equippedView(data)
	local buffs = PetMath.sumBuffs(entries, PETS)
	local attr = PetAttr.encode(pets)
	local mine = cache[player]
	if not mine then
		mine = { attr = "\0", buffs = "" }
		cache[player] = mine
	end

	if attr ~= mine.attr then
		mine.attr = attr
		player:SetAttribute(World.PlayerAttributes.EquippedPets, if attr == "" then nil else attr)
	end
	local sig = buffsSignature(buffs)
	if (force or sig ~= mine.buffs) and dsHas("setPetBuffs") then
		DataService.setPetBuffs(player, buffs)
		mine.buffs = sig
	end
end

------------------------------------------------------------------------ public API
function PetService.getEquipped(player: Player): { string }
	local data = DataService.get(player)
	if not data or not data.pets then
		return {}
	end
	return table.clone(data.pets.equipped)
end

function PetService.recompute(player: Player)
	refresh(player, true)
end

------------------------------------------------------------------------ equip
local function applyEquipped(player: Player, data: any, nextList: { string }): any
	if PetRules.sameList(nextList, data.pets.equipped) then
		return { ok = true, code = "Ok" }
	end
	local before = table.clone(data.pets.equipped)
	if not dsHas("setPetEquipped") then
		return { ok = false, code = "Busy" }
	end
	local result = DataService.setPetEquipped(player, nextList)
	if not result.ok then
		return result
	end
	local was: { [string]: boolean } = {}
	for _, uid in before do
		was[uid] = true
	end
	local now: { [string]: boolean } = {}
	for _, uid in nextList do
		now[uid] = true
		if not was[uid] then
			Events.server:emit(Events.Names.PetEquipped, { player = player, uid = uid, equipped = true })
		end
	end
	for _, uid in before do
		if not now[uid] then
			Events.server:emit(Events.Names.PetEquipped, { player = player, uid = uid, equipped = false })
		end
	end
	return { ok = true, code = "Ok" }
end

local function equippedResult(player: Player): any
	return { ok = true, code = "Ok", data = { equipped = PetService.getEquipped(player) } }
end

local function onEquipPet(player: Player, uid: string, equip: boolean): any
	local data = DataService.get(player)
	if not data or not data.pets then
		return { ok = false, code = "Busy" }
	end
	local decision = PetRules.decide(data.pets.equipped, inPenSet(penIndex(data)), uid, equip, slotTotal(player, data))
	if not decision.ok then
		return { ok = false, code = decision.code }
	end
	local applied = applyEquipped(player, data, decision.equipped :: { string })
	if not applied.ok then
		return applied
	end
	refresh(player, true)
	return equippedResult(player)
end

local function onEquipBest(player: Player): any
	local data = DataService.get(player)
	if not data or not data.pets then
		return { ok = false, code = "Busy" }
	end
	local cands: { PetMath.Candidate } = {}
	for _, owned in data.pen do
		local trait, value = valueOf(owned)
		local rarity = Config.RarityById[owned.rarity]
		if trait ~= "" and rarity then
			table.insert(cands, { uid = owned.uid, trait = trait, value = value, rank = rarity.rank })
		end
	end
	local best = PetMath.bestSet(cands, slotTotal(player, data), PETS)
	local applied = applyEquipped(player, data, best)
	if not applied.ok then
		return applied
	end
	refresh(player, true)
	return equippedResult(player)
end

------------------------------------------------------------------------ xp
-- Spec 5.1: each tame by the owner gives EVERY equipped pet XP equal to the tamed creature's rarity
-- rank. Economy applies and levels it (addPetXp); this side only works out the level-ups afterwards
-- so the toast and the PetLevelUp event fire, then refreshes the buffs (a level raises trait value).
local function onTamed(payload: any)
	local player: Player = payload.player
	local result = payload.result
	if not player or not result or player.Parent ~= Players then
		return
	end
	local data = DataService.get(player)
	if not data or not data.pets or #data.pets.equipped == 0 then
		return
	end
	local rarity = Config.RarityById[result.rarity]
	if not rarity then
		return
	end
	local order = table.clone(data.pets.equipped)
	local before = levelsOf(data, order)
	if not dsHas("addPetXp") then
		return
	end
	DataService.addPetXp(player, rarity.rank)
	data = DataService.get(player)
	if not data then
		return
	end
	for _, up in PetRules.levelUps(before, levelsOf(data, order), order) do
		Events.server:emit(Events.Names.PetLevelUp, { player = player, uid = up.uid, level = up.level })
		Net.fire("Notify", player, "PetLevelUp", { uid = up.uid, level = up.level })
	end
	refresh(player, true)
end

------------------------------------------------------------------------ start
function PetService.start()
	if started then
		return
	end
	started = true

	if not PenHide.install(PetService.getEquipped) then
		warn("PetService: Creatures.PenDisplay not found; equipped pets will also show in the pen")
	end

	Net.onInvoke("EquipPet", onEquipPet)
	Net.onInvoke("EquipBestPets", onEquipBest)
	Events.server:on(Events.Names.CreatureTamed, onTamed)
	Events.server:on(Events.Names.PlayerDataLoaded, function(payload: any)
		refresh(payload.player, true)
	end)
	Players.PlayerRemoving:Connect(function(player)
		cache[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(refresh, player, true)
	end
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			for _, player in Players:GetPlayers() do
				refresh(player, false)
			end
		end
	end)
end

return PetService
