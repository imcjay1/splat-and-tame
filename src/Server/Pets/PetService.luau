--!strict
-- ServerScriptService.Server.Pets.PetService (owner: Pets). Services.PetService in the contracts:
--   getEquipped(player) -> { CreatureUid }
--   recompute(player)   -- re-sums boosts, republishes the attributes and the hand-over
--   teamPower(player) -> number          -- summed power of the equipped pets
--   getBoosts(player) -> PetBuffs        -- Config.PetPower caps applied, tree PetBoost included
--   getPet(player, uid) / getTeam(player) -- read-only views: power, star, variant, fuse tier (extras)
--
-- Pass 4 (docs/pass4_design.md section 3). What the server does for pets:
--   * EquipPet / EquipBestPets: validate (slots, pen membership), persist through DataService. Best = by power.
--   * UpgradePet: pet levels bought with coins once the banked XP qualifies.
--   * FusePet: stars, Make Shiny, Make Gold from copies and coins, all-or-nothing (PetOps).
--   * XP: every tame banks rarity rank x island XP x (1 + tree PetXp) on each equipped pet.
--   * Boosts from power (Logic/PetMath over Config.PetPower), published through getBoosts, the
--     DataService hand-over and the "Pets" combat stat provider (damage.percent = the Damage boost).
--   * Auto-attack: equipped pets paint the creature their owner is painting, slower than the blaster,
--     through CombatService.applyDamage(owner, creature, amount, "pet", { fromPos }).
--   * Player attributes EquippedPets ("id:rarity:finish:level:star:uid;...") and TeamPower.
-- Following is rendered on each client from the attribute, so there is no pet Instance here.
--
-- An equipped creature never leaves the pen in Data: it keeps earning and counts for capacity; it
-- is only hidden from the pen DISPLAY (PenHide). DataService owns saving.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = Shared:WaitForChild("Logic")
local PetMath = require(Logic:WaitForChild("PetMath"))
local Design4 = require(Logic:WaitForChild("Design4")) :: any

local PetAttr = require(script.Parent.PetAttr)
local PetRules = require(script.Parent.PetRules)
local PetOps = require(script.Parent.PetOps)
local PetBatch = require(script.Parent.PetBatch)
local PetSweep = require(script.Parent.PetSweep)
local PetAttack = require(script.Parent.PetAttack)
local PetDeps = require(script.Parent.PetDeps)
local PenHide = require(script.Parent.PenHide)

local DataService = PetDeps.DataService

local PetService = {}

local CTX: PetMath.Ctx = PetMath.context(Design4, Config)
local PETS: any = Config.Pets -- slots, the pass, follow layout (unchanged in pass 4)
local ATTACK: any = Config.PetPower.attack
local COMBAT_PETS: any = Config.Combat.pets
local A = World.CreatureAttributes
local REFRESH_SECONDS = 2 -- catches releases, pass changes and anything changed outside this module
local ATTACK_TICK = 1 / (ATTACK.searchHz or 4) -- 4 Hz: the target search runs only when a pet is due, over one pass of the stage list

type Team = {
	attr: string,
	sig: string,
	uids: { string },
	byUid: { [string]: any }, -- uid -> the live pen entry (read only)
	boosts: { [string]: number },
	power: number,
}
local teams: { [Player]: Team } = {}
local attackStates: { [Player]: PetAttack.State } = {}
local locks = PetOps.newLocks()
local started = false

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
-- One pet request per player at a time (PetOps.withLock); an error inside is logged, never sent.
local function locked(player: Player, fn: () -> any): any
	local result, err = PetOps.withLock(locks, player, fn)
	if err then
		warn("PetService: request failed for " .. player.Name .. ": " .. err)
	end
	return result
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
	local pass = DataService.hasPass(player, PETS.passProductId or "PetSlots")
	return PetMath.slotTotal(data.pets.slots, visited, pass, PETS)
end

local function boostsSignature(boosts: { [string]: number }, power: number): string
	local parts: { string } = { tostring(power) }
	for _, trait in PETS.traits do
		table.insert(parts, string.format("%s=%.6f", trait, boosts[trait] or 0))
	end
	return table.concat(parts, ",")
end

------------------------------------------------------------------------ refresh
-- Brings everything derived from the equipped list in line with Data: trims stale or surplus
-- entries, recomputes boosts and team power, and writes the attributes. Writes only what changed,
-- so the 2 s poll costs a few table reads per player. force re-sends the hand-over.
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
		local r = DataService.setPetEquipped(player, clean)
		if not r.ok then
			return
		end
		data = DataService.get(player)
		if not data then
			return
		end
	end

	local byUid = penIndex(data)
	local owned: { any } = {}
	local uids: { string } = {}
	local kept: { [string]: any } = {}
	local attrPets: { PetAttr.Pet } = {}
	for _, uid in data.pets.equipped do
		local o = byUid[uid]
		if o and PetMath.traitOf(CTX, o) then
			table.insert(owned, o)
			table.insert(uids, uid)
			kept[uid] = o
			table.insert(attrPets, {
				creatureId = o.creatureId, rarity = o.rarity, finish = o.finish,
				level = PetMath.petLevel(CTX, o), star = PetMath.starOf(CTX, o), uid = uid,
			})
		end
	end
	local boosts = PetMath.teamBoosts(CTX, owned, PetDeps.treeStat(player, "PetBoost"))
	local power = PetMath.teamPower(CTX, owned)
	local attr = PetAttr.encode(attrPets)

	local team = teams[player]
	if not team then
		team = { attr = "\0", sig = "", uids = {}, byUid = {}, boosts = PetMath.zeroBoosts(CTX), power = -1 }
		teams[player] = team
	end
	team.uids, team.byUid, team.boosts = uids, kept, boosts
	if attr ~= team.attr then
		team.attr = attr
		player:SetAttribute(World.PlayerAttributes.EquippedPets, if attr == "" then nil else attr)
	end
	if power ~= team.power then
		team.power = power
		player:SetAttribute(World.PlayerAttributes.TeamPower, power)
	end
	local sig = boostsSignature(boosts, power)
	if force or sig ~= team.sig then
		team.sig = sig
		-- Economy reads Coins and Luck, World reads Speed, the blaster reads Reach from this hand-over.
		DataService.setPetBuffs(player, table.clone(boosts))
	end
end

local function teamOf(player: Player): Team?
	if not teams[player] then
		refresh(player, false)
	end
	return teams[player]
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

function PetService.getBoosts(player: Player): { [string]: number }
	local team = teamOf(player)
	return if team then table.clone(team.boosts) else PetMath.zeroBoosts(CTX)
end

function PetService.teamPower(player: Player): number
	local team = teamOf(player)
	return if team then math.max(0, team.power) else 0
end

-- Read-only view of one owned creature as a pet: power, level, star, variant, fuse tier. nil = not in the pen.
function PetService.getPet(player: Player, uid: string): { [string]: any }?
	local data = DataService.get(player)
	if not data or type(data.pen) ~= "table" then
		return nil
	end
	for _, owned in data.pen do
		if owned.uid == uid then
			return PetMath.petView(CTX, owned)
		end
	end
	return nil
end

function PetService.getTeam(player: Player): { { [string]: any } }
	local out = {}
	local team = teamOf(player)
	if team then
		for _, uid in team.uids do
			table.insert(out, PetMath.petView(CTX, team.byUid[uid]))
		end
	end
	return out
end

------------------------------------------------------------------------ equip
local function applyEquipped(player: Player, data: any, nextList: { string }): any
	if PetRules.sameList(nextList, data.pets.equipped) then
		return { ok = true, code = "Ok" }
	end
	local before = table.clone(data.pets.equipped)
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
	return { ok = true, code = "Ok", data = { equipped = PetService.getEquipped(player), teamPower = PetService.teamPower(player) } }
end

local function onEquipPet(player: Player, uid: string, equip: boolean): any
	local data = DataService.get(player)
	if not data or not data.pets then
		return { ok = false, code = "Busy" }
	end
	-- Unequip is never locked: a pet must always be removable.
	if equip and not PetDeps.isUnlocked(player, "Pets") then
		return { ok = false, code = "Locked" }
	end
	return locked(player, function()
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
	end)
end

local function onEquipBest(player: Player): any
	local data = DataService.get(player)
	if not data or not data.pets then
		return { ok = false, code = "Busy" }
	end
	if not PetDeps.isUnlocked(player, "Pets") then
		return { ok = false, code = "Locked" }
	end
	return locked(player, function()
		local best = PetMath.bestByPower(CTX, data.pen, slotTotal(player, data))
		local applied = applyEquipped(player, data, best)
		if not applied.ok then
			return applied
		end
		refresh(player, true)
		return equippedResult(player)
	end)
end

------------------------------------------------------------------------ upgrade and fuse
local function findOwned(data: any, uid: any): any?
	if type(uid) ~= "string" or uid == "" or #uid > 64 or type(data.pen) ~= "table" then
		return nil
	end
	for _, owned in data.pen do
		if owned.uid == uid then
			return owned
		end
	end
	return nil
end

local function failed(player: Player, what: string, r: PetOps.Result): any
	if r.step and string.find(r.step, ":refund", 1, true) then
		warn(string.format("PetService: %s for %s failed at %s and a refund call errored", what, player.Name, r.step))
	end
	return { ok = false, code = r.code }
end

-- The UpgradePet rules for one pet. The caller holds the per-player lock (one request at a time).
-- quiet: part of a sweep, which refreshes the team once at its end.
local function upgradeOne(player: Player, uid: string, levels: number, quiet: boolean?): any
	do
		local data = DataService.get(player)
		local owned = if data then findOwned(data, uid) else nil
		if not data or not owned then
			return { ok = false, code = "Invalid" }
		end
		local plan = PetMath.planUpgrade(CTX, owned, levels, data.coins, PetDeps.treeStat(player, "PetUpgradeDiscount"))
		if not plan.ok then
			return { ok = false, code = plan.code, data = plan.data }
		end
		local r = PetOps.commit(PetDeps.store(player), { uid = uid, coins = plan.cost, reason = Events.CoinReason.PetUpgrade, patch = { petLevel = plan.toLevel } })
		if not r.ok then
			return failed(player, "UpgradePet", r)
		end
		Events.server:emit(Events.Names.PetUpgraded, { player = player, uid = uid, level = plan.toLevel, cost = plan.cost })
		Events.server:emit(Events.Names.PetLevelUp, { player = player, uid = uid, level = plan.toLevel })
		-- No Notify here: the caller gets the result of its own invoke, which is all the panel needs.
		if not quiet then
			refresh(player, true)
		end
		local after = DataService.get(player)
		return { ok = true, code = "Ok", data = {
			uid = uid, petLevel = plan.toLevel, coins = if after then after.coins else 0,
			levels = plan.levels, cost = plan.cost, power = PetMath.powerOf(CTX, owned),
		} }
	end
end

local function onUpgradePet(player: Player, uid: string, levels: number): any
	if not PetDeps.isUnlocked(player, "PetUpgrade") then
		return { ok = false, code = "Locked" }
	end
	return locked(player, function()
		return upgradeOne(player, uid, levels)
	end)
end

local FUSE_FEATURE = { Star = "Fusion", Shiny = "MakeShiny", Gold = "MakeGold" }

-- The FusePet rules for one pet. The caller holds the per-player lock and has checked the unlocks.
local function fuseOne(player: Player, uid: string, action: string, substitute: boolean, quiet: boolean?): any
	do
		local data = DataService.get(player)
		local owned = if data then findOwned(data, uid) else nil
		if not data or not owned then
			return { ok = false, code = "Invalid" }
		end
		if owned.exclusive == true then
			return { ok = false, code = "Exclusive" } -- robux12: a bought animal is never changed by fusing
		end
		local plan = PetMath.planFuse(CTX, owned, action, substitute == true, data.copies, data.coins, PetDeps.treeStat(player, "FuseDiscount"))
		if not plan.ok then
			return { ok = false, code = plan.code, data = plan.data }
		end
		local patch: { [string]: any } = if action == "Star" then { star = plan.star } else { finish = plan.finish }
		local r = PetOps.commit(PetDeps.store(player), { uid = uid, coins = plan.cost, reason = Events.CoinReason.Fuse, spend = plan.spend, patch = patch })
		if not r.ok then
			return failed(player, "FusePet", r)
		end
		Events.server:emit(Events.Names.PetFused, { player = player, uid = uid, action = action, star = plan.star, finish = plan.finish })
		if not quiet then
			refresh(player, true)
		end
		local after = DataService.get(player) or data
		local copies: { [string]: number } = {}
		for id in plan.spend do
			copies[id] = if type(after.copies) == "table" and type(after.copies[id]) == "number" then after.copies[id] else 0
		end
		local view = PetMath.petView(CTX, owned)
		return { ok = true, code = "Ok", data = {
			uid = uid, star = view.star, finish = view.finish, copies = copies, coins = after.coins, power = view.power,
			variant = view.variant, fuseTier = view.fuseTier, cost = plan.cost,
		} }
	end
end

local function fuseUnlocked(player: Player, action: string): boolean
	local feature = FUSE_FEATURE[action]
	return feature ~= nil and PetDeps.isUnlocked(player, "Fusion") and PetDeps.isUnlocked(player, feature)
end

local function onFusePet(player: Player, uid: string, action: string, substitute: boolean): any
	local feature = FUSE_FEATURE[action]
	if not feature then
		return { ok = false, code = "Invalid" }
	end
	if not fuseUnlocked(player, action) then
		return { ok = false, code = "Locked" }
	end
	return locked(player, function()
		return fuseOne(player, uid, action, substitute)
	end)
end

------------------------------------------------------------------------ batch (pass 10 multi-select)
local function setOf(list: { string }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, uid in list do
		set[uid] = true
	end
	return set
end

-- Upgrade or Fuse over the cleared list: each pet runs its single-pet rules; the first NotEnoughCoins ends the run and
-- is reported for the pets left, so a short purse never spends coins on a later pet out of order.
local function runEach(ids: { string }, skipped: { [string]: string }, one: (string) -> any): (number, number)
	local done, spent = 0, 0
	for i, uid in ids do
		local res = one(uid)
		if res.ok then
			done += 1
			spent += if type(res.data) == "table" and type(res.data.cost) == "number" then res.data.cost else 0
		else
			skipped[uid] = res.code
			if res.code == "NotEnoughCoins" then
				for j = i + 1, #ids do
					skipped[ids[j]] = "NotEnoughCoins"
				end
				break
			end
		end
	end
	return done, spent
end

-- One press, the whole pen (PetSweep). The client sends no list: the server knows what is in the pen.
local function onSweep(player: Player, op: string, substitute: boolean): any
	local tries: { (string) -> PetSweep.Step } = {}
	local function step(res: any): PetSweep.Step
		local d = if type(res.data) == "table" then res.data else {}
		return { ok = res.ok == true, code = res.code, cost = if res.ok and type(d.cost) == "number" then d.cost else 0, amount = if type(d.levels) == "number" then d.levels else 1 }
	end
	if op == "LevelAll" then
		if not PetDeps.isUnlocked(player, "PetUpgrade") then
			return { ok = false, code = "Locked" }
		end
		table.insert(tries, function(uid: string)
			return step(upgradeOne(player, uid, 10, true))
		end)
	else
		for _, action in { "Star", "Shiny", "Gold" } do
			if fuseUnlocked(player, action) then
				table.insert(tries, function(uid: string)
					return step(fuseOne(player, uid, action, substitute, true))
				end)
			end
		end
		if #tries == 0 then
			return { ok = false, code = "Locked" }
		end
	end
	return locked(player, function()
		local data = DataService.get(player)
		if not data or not data.pets then
			return { ok = false, code = "Busy" }
		end
		local team = setOf(data.pets.equipped)
		local pets: { PetSweep.Pet } = {}
		for _, owned in data.pen do
			table.insert(pets, { uid = owned.uid, power = PetMath.powerOf(CTX, owned), equipped = team[owned.uid] == true })
		end
		local out = PetSweep.run(PetSweep.order(pets), tries)
		if out.steps > 0 then
			refresh(player, true)
		end
		return { ok = true, code = "Ok", data = { op = op, done = out.steps, pets = out.pets, coins = out.spent, short = out.short, skipped = {} } }
	end)
end

local function onBatchPets(player: Player, op: string, uids: any, action: string, levels: number, substitute: boolean): any
	if PetSweep.OPS[op] then
		return onSweep(player, op, substitute == true)
	end
	if not PetBatch.OPS[op] then
		return { ok = false, code = "Invalid" }
	end
	local list = PetBatch.clean(uids)
	if not list then
		return { ok = false, code = "Invalid" }
	end
	if op == "Upgrade" and not PetDeps.isUnlocked(player, "PetUpgrade") then
		return { ok = false, code = "Locked" }
	elseif op == "Fuse" then
		if not PetBatch.FUSE_ACTIONS[action] then
			return { ok = false, code = "Invalid" }
		end
		if not fuseUnlocked(player, action) then
			return { ok = false, code = "Locked" }
		end
	elseif op == "Equip" and not PetDeps.isUnlocked(player, "Pets") then
		return { ok = false, code = "Locked" }
	end
	return locked(player, function()
		local data = DataService.get(player)
		if not data or not data.pets then
			return { ok = false, code = "Busy" }
		end
		local ids, skipped = PetBatch.classify(op, list, inPenSet(penIndex(data)), setOf(data.pets.equipped), setOf(data.pets.locked or {}))
		local done, coins = 0, 0
		if #ids > 0 then
			if op == "Release" then
				local r = DataService.releaseMany(player, ids)
				if not r.ok then
					return { ok = false, code = r.code }
				end
				done, coins = #r.data.released, r.data.coinsGained
				for uid, code in r.data.skipped do
					skipped[uid] = code
				end
			elseif op == "Upgrade" then
				done, coins = runEach(ids, skipped, function(uid: string): any
					return upgradeOne(player, uid, math.clamp(math.floor(levels), 1, 10))
				end)
			elseif op == "Fuse" then
				done, coins = runEach(ids, skipped, function(uid: string): any
					return fuseOne(player, uid, action, substitute == true)
				end)
			elseif op == "Favourite" or op == "Unfavourite" then
				for _, uid in ids do
					local r = DataService.setPetLocked(player, uid, op == "Favourite")
					if r.ok then
						done += 1
					else
						skipped[uid] = r.code
					end
				end
			elseif op == "Unequip" then
				local applied = applyEquipped(player, data, PetBatch.without(data.pets.equipped, ids))
				if not applied.ok then
					return applied
				end
				done = #ids
			else -- Equip: the strongest listed pets fill the free slots
				local entries: { any } = {}
				local byUid = penIndex(data)
				for _, uid in ids do
					table.insert(entries, byUid[uid])
				end
				local free = slotTotal(player, data) - #data.pets.equipped
				if free <= 0 then
					return { ok = false, code = "NoSlot" }
				end
				local picks = PetMath.bestByPower(CTX, entries, free)
				local nextList = table.clone(data.pets.equipped)
				for _, uid in picks do
					table.insert(nextList, uid)
				end
				local applied = applyEquipped(player, data, nextList)
				if not applied.ok then
					return applied
				end
				done = #picks
				local took = setOf(picks)
				for _, uid in ids do
					if not took[uid] then
						skipped[uid] = "NoSlot"
					end
				end
			end
			refresh(player, true)
		end
		local after = DataService.get(player)
		return { ok = true, code = "Ok", data = {
			op = op, done = done, skipped = skipped, coins = coins, equipped = if after and after.pets then table.clone(after.pets.equipped) else {},
		} }
	end)
end

------------------------------------------------------------------------ xp
-- The island a tame happened on: the stage saved on the new pen entry, else the stage the player is
-- standing on, else the species' home island.
local function tameIsland(player: Player, data: any, result: any): string?
	local owned = if type(result.uid) == "string" then findOwned(data, result.uid) else nil
	if owned then
		return PetMath.petInfo(CTX, owned).islandId
	end
	local stage = Config.StageById[player:GetAttribute(World.PlayerAttributes.CurrentStage) :: any]
	if stage then
		return stage.island
	end
	local def = Config.CreatureById[result.creatureId]
	return if def then def.island else nil
end

-- Every tame banks XP on each equipped pet. XP only QUALIFIES a level now (UpgradePet buys it), so
-- there is no level-up here; the refresh keeps the attribute and boosts in step with the profile.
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
	local xp = PetMath.tameXp(CTX, result.rarity, tameIsland(player, data, result), PetDeps.treeStat(player, "PetXp"))
	if xp <= 0 then
		return
	end
	DataService.addPetXp(player, xp)
	refresh(player, false)
end

------------------------------------------------------------------------ auto-attack
local creaturesFolder: Instance? = nil

-- Every live creature read once into plain rows (PetAttack.index buckets them by stage). Called at most
-- once per tick, and only when some player's pet is due.
local function scanCreatures(): PetAttack.Index
	local folder = creaturesFolder
	if not folder or folder.Parent ~= Workspace then
		folder = Workspace:FindFirstChild(World.Folders.Creatures)
		creaturesFolder = folder
	end
	local rows: { PetAttack.Creature } = {}
	if folder then
		for _, model in folder:GetChildren() do
			local uid = model:GetAttribute(A.Uid)
			if type(uid) == "string" and model:IsA("Model") then
				local p = model:GetPivot().Position
				local stageId = model:GetAttribute(A.StageId)
				local reserved = model:GetAttribute(A.ReservedFor)
				local paint = model:GetAttribute(A.Paint)
				table.insert(rows, {
					uid = uid, stageId = if type(stageId) == "string" then stageId else nil,
					x = p.X, y = p.Y, z = p.Z,
					reservedFor = if type(reserved) == "number" then reserved else 0,
					paint = if type(paint) == "number" then paint else 0,
					ref = model,
				})
			end
		end
	end
	return PetAttack.index(rows)
end

local function attackStep(player: Player, now: number, getIndex: () -> PetAttack.Index)
	local state = attackStates[player]
	local team = teams[player]
	if not state or not team or #team.uids == 0 or not PetAttack.active(state, now, ATTACK.targetMemorySeconds) then
		return
	end
	local interval = PetMath.attackSeconds(CTX, PetDeps.treeStat(player, "PetAttackSpeed"))
	PetAttack.sync(state, team.uids, now, interval)
	local petUid, slot = PetAttack.pick(state, team.uids, now, COMBAT_PETS.minIntervalPerOwner)
	local owned = if petUid then team.byUid[petUid] else nil
	if not petUid or not slot or not owned then
		return
	end
	local combat = PetDeps.combat()
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not combat or not root or not root:IsA("BasePart") then
		return
	end
	local range = PetMath.attackRange(CTX, owned, PetDeps.bonus(player, "PetRange"), COMBAT_PETS.rangeMax or COMBAT_PETS.range)
	local origin = root.Position
	local stageId = player:GetAttribute(World.PlayerAttributes.CurrentStage)
	local found = PetAttack.target(state, getIndex(), player.UserId, if type(stageId) == "string" then stageId else nil, origin.X, origin.Y, origin.Z, range)
	local target: Model? = if found then found.ref else nil
	if not found or not target or target.Parent == nil then
		PetAttack.missed(state, now)
		return
	end
	local stats = combat.getStats(player)
	local amount = PetAttack.clampDamage(
		PetMath.attackDamage(CTX, owned, stats.damage, PetDeps.bonus(player, "PetDamage")),
		target:GetAttribute(A.MaxHp), COMBAT_PETS.maxDamageFraction
	)
	if amount <= 0 then
		PetAttack.missed(state, now)
		return
	end
	local ox, oz = PetAttack.slotOffset(slot, #team.uids, PETS.followRadius, PETS.followSpacing)
	local fromPos = (root.CFrame * CFrame.new(ox, 0, oz)).Position
	local targetUid = found.uid
	local res = combat.applyDamage(player, target, amount, "pet", { fromPos = fromPos })
	if type(res) == "table" and res.ok then
		PetAttack.fired(state, petUid, now, interval)
		if res.code == "Ok" or res.code == "Tamed" then
			if res.tamed then
				PetAttack.clearTarget(state, targetUid)
			end
			Events.server:emit(Events.Names.PetHit, { player = player, petUid = petUid, targetUid = targetUid, paint = res.paint, tamed = res.tamed == true })
		end
		return
	end
	PetAttack.missed(state, now)
	local code = if type(res) == "table" then res.code else nil
	if code == "NoCreature" or code == "NotAllowed" or code == "TooFar" then
		PetAttack.clearTarget(state, targetUid)
	end
end

-- CombatService hooks: the owner's own hits pick the pets' target, and the Pets stat provider feeds the
-- Damage boost into the blaster. Tried again from the loop until CombatService is there.
local combatHooked = false
local function hookCombat(): boolean
	if combatHooked then
		return true
	end
	local combat = PetDeps.combat()
	if not combat or type(combat.onDamaged) ~= "function" or type(combat.registerStatProvider) ~= "function" then
		return false
	end
	combatHooked = true
	combat.onDamaged(function(info: any)
		local player = info.player
		if info.kind ~= "blaster" or typeof(player) ~= "Instance" or type(info.uid) ~= "string" then
			return
		end
		local state = attackStates[player]
		if not state then
			state = PetAttack.newState()
			attackStates[player] = state
		end
		PetAttack.noteOwnerHit(state, info.uid, os.clock(), info.tamed == true)
	end)
	combat.registerStatProvider("Pets", function(player: Player): any
		local team = teams[player]
		if not team then
			return nil
		end
		-- Economy's getUpgradeValue("PaintStrength") still multiplies the handed-over Paint buff in (held at
		-- the old Config.Pets cap), and that value is the base of the damage stat. Until Economy drops that
		-- and says so (DataService.petPaintInUpgradeValue = false), add only what it has not applied.
		local folded = 0
		if DataService.petPaintInUpgradeValue ~= false and type(DataService.getPetBuffs) == "function" then
			local ok, buffs = pcall(DataService.getPetBuffs, player)
			folded = if ok and type(buffs) == "table" then buffs.Paint else 0
		end
		local percent = PetMath.damagePercent(team.boosts.Paint, folded)
		return if percent > 1e-9 then { damage = { percent = percent } } else nil
	end)
	return true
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
	Net.onInvoke("UpgradePet", onUpgradePet)
	Net.onInvoke("FusePet", onFusePet)
	Net.onInvoke("BatchPets", onBatchPets)
	Events.server:on(Events.Names.CreatureTamed, onTamed)
	Events.server:on(Events.Names.PlayerDataLoaded, function(payload: any)
		refresh(payload.player, true)
	end)
	Events.server:on(Events.Names.TreeStatsChanged, function(payload: any)
		if payload and payload.player then
			refresh(payload.player, true) -- PetBoost multiplies every boost
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		teams[player] = nil
		attackStates[player] = nil
		locks[player] = nil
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
	task.spawn(function()
		while true do
			task.wait(ATTACK_TICK)
			if hookCombat() then
				local now = os.clock()
				local index: PetAttack.Index? = nil
				local function getIndex(): PetAttack.Index
					local i = index or scanCreatures()
					index = i
					return i
				end
				-- Only players who landed a hit in the last few seconds have a state that is active; the
				-- rest cost one table read each and never cause a scan.
				for player, state in attackStates do
					if PetAttack.active(state, now, ATTACK.targetMemorySeconds) then
						local ok, err = pcall(attackStep, player, now, getIndex)
						if not ok then
							warn("PetService: pet attack failed: " .. tostring(err))
						end
					end
				end
			end
		end
	end)
end

return PetService
