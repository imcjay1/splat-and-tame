--!strict
-- Validates the whole config. Pure: takes the config tables as arguments so Lune and Roblox can
-- both run it. Returns a list of error strings (empty = valid). Run by tests/config.spec.luau and
-- by Config/init.luau at server start (errors abort the server in Studio).

local Schema = {}

local RARITY_IDS = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
local UPGRADE_IDS = { "BlasterRange", "FireRate", "PaintStrength", "PenSpace", "PetRange", "PetPower" }
local MOVEMENTS = { Walk = true, Hover = true, Fly = true }
local PET_TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }
local SPECIES_RARITIES = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }
local GATE_KINDS = { Coins = true, Tames = true, IndexSpecies = true, Rebirths = true, Upgrade = true, PlayerLevel = true }
local REWARD_KINDS = { Coins = true, Egg = true, LuckBoost = true, PetSlot = true, Alpha = true, Badge = true, PetXp = true }
local MECHANICS = { Outpost = true, Alpha = true, Chest = true, FlockNest = true, BouncePads = true, Spotlight = true, Weather = true, Summit = true }
local STAGE_ISLANDS = { "Meadow", "Candy", "Crystal", "Storm" }
local STAGES_PER_ISLAND = 20
local PET_SLOT_REWARDS = 5
local LIGHTING_PRESETS = { Hub = true, Meadow = true, Candy = true, Crystal = true, Storm = true }

export type Config = {
	Rarities: { any },
	Finishes: { any },
	Creatures: { any },
	Islands: { any },
	Upgrades: { any },
	Eggs: { Eggs: { any }, Shop: any, StageEggs: { any }, StageShop: any, Hatch: any? },
	Economy: any,
	Products: { any },
	Stages: { any },
	Pets: any,
	Badges: { any },
	Quests: any?, -- 12 Dec quests (absent in configs built before it)
	-- pass 4 (absent in configs built before it; validated together when Combat is present)
	Combat: any?,
	RarityTables: any?,
	PetPower: any?,
	Progression: any?,
	StatTree: any?,
	Retention: any?,
	Unlocks: { any }?,
	Onboarding: any?,
	Rebalance: any?,
	Movement: any?, -- 14 Dec movement (absent in configs built before it)
	EconBudget: any?, -- pass 9 reward budget (absent in configs built before it)
	Sounds: any?, -- pass 9 audio (absent in configs built before it)
	PlotDecor: any?, -- pass 9 hub plot decoration tiers (absent in configs built before it)
	Sessions: any?, -- pass 9 session retention (absent in configs built before it)
	Boosts: any?, -- pass 9 retention boosts (absent in configs built before it)
	Codes: { any }?, -- pass 9 codes (validated with Boosts)
	Perf: any?, -- pass 9 performance budgets (absent in configs built before it)
}

local function relClose(a: number, b: number, tol: number): boolean
	return type(a) == "number" and math.abs(a - b) <= tol * math.max(1, math.abs(b))
end

-- robux12: the Robux store. What would sell something wrong or never deliver it is caught here, before a player pays.
function Schema.validateStore(store: any, animals: any, products: { any }, creatures: { any }, islands: { any }, err: (string, ...any) -> ())
	local byId: { [string]: any } = {}
	for _, p in products do
		byId[p.id] = p
		if p.kind == "Product" and p.id ~= "PetSlots" and store.grants[p.id] == nil then
			err("Store.grants.%s: a product nobody delivers", p.id)
		end
	end
	local function real(where: string, id: string)
		if byId[id] == nil then
			err("Store.%s: unknown product %s", where, tostring(id))
		end
	end
	for id, g in store.grants do
		real("grants", id)
		if g.kind == "Gift" and (byId[g.pass] == nil or byId[g.pass].kind ~= "Pass") then
			err("Store.grants.%s: %s is not a pass", id, tostring(g.pass))
		end
	end
	for _, section in store.sections do
		for _, id in section.items do
			real("sections." .. section.id, id)
		end
	end
	for _, id in store.hero do
		real("hero", id)
	end
	for _, id in store.paintbox do
		real("paintbox", id)
	end
	for moment, ids in store.offers.moments do
		for _, id in ids do
			real("offers.moments." .. moment, id)
		end
	end
	for id in store.random do
		real("random", id)
	end
	if store.offers.minMinutesPlayed < 8 then
		err("Store.offers: no pop-up before 8 minutes of play")
	end
	if store.dailyRobuxStop < 0 then
		err("Store.dailyRobuxStop: 0 (off) or more")
	end
	if not (store.exclusives.penShareCap > 0 and store.exclusives.penShareCap <= 1) then
		err("Store.exclusives.penShareCap: 0 to 1")
	end
	-- animals: unknown to every free pool, on a pretend island, and never a luck pet
	local known: { [string]: boolean }, free: { [string]: boolean } = {}, {}
	for _, cr in creatures do
		free[cr.id] = true
	end
	for _, a in animals do
		known[a.id] = true
		if free[a.id] then
			err("StoreAnimals.%s is also in Creatures: a paid animal must never be in a free pool", a.id)
		end
		if a.petTrait == "Luck" then
			err("StoreAnimals.%s: a bought animal must not change odds", a.id)
		end
		if not (a.coinShare > 0 and a.coinShare <= 3) then
			err("StoreAnimals.%s: coinShare", a.id)
		end
		for _, isle in islands do
			if isle.id == a.island then
				err("StoreAnimals.%s: island must not be a real one", a.id)
			end
		end
	end
	for pass, animal in store.passAnimals do
		real("passAnimals", pass)
		if not known[animal] then
			err("Store.passAnimals.%s: unknown animal %s", pass, tostring(animal))
		end
	end
	local sum = 0
	for _, id in store.pod.fixedOrder do
		local w = store.pod.weights[id]
		if not known[id] or type(w) ~= "number" or w <= 0 then
			err("Store.pod: %s needs an animal and a weight", tostring(id))
		else
			sum += w
		end
	end
	if math.abs(sum - 100) > 1e-6 then
		err("Store.pod.weights must add up to 100 (they are shown as percentages)")
	end
end

-- Pass 4 tables (docs/pass4_design.md). Called from validate when they are present.
local P4_RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
local P4_SPAWN = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local P4_RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }
function Schema.validatePass4(c: Config, err: (string, ...any) -> ())
	local combat, tables, pet, prog, tree, ret, unlocks, onb, reb =
		c.Combat :: any, c.RarityTables :: any, c.PetPower :: any, c.Progression :: any, c.StatTree :: any, c.Retention :: any, c.Unlocks :: any, c.Onboarding :: any, c.Rebalance :: any
	if not (combat and tables and pet and prog and tree and ret and unlocks and onb and reb) then
		err("Pass 4: Combat, RarityTables, PetPower, Progression, StatTree, Retention, Unlocks, Onboarding and Rebalance must all be present")
		return
	end
	local stageByOrder: { [number]: any } = {}
	local stageById: { [string]: any } = {}
	for _, st in c.Stages do
		stageByOrder[st.order] = st
		stageById[st.id] = st
	end
	local finishIds: { [string]: boolean } = {}
	for _, f in c.Finishes do
		finishIds[f.id] = true
	end
	-- Combat
	-- Combat.luau is owned by Creatures and combat (tests/combat_config.spec.luau pins its shape); here only what
	-- the design depends on: hits strictly rise with rarity, and the pets' own rate fits inside the combat limits.
	local lastHp = 0
	for _, r in c.Rarities do
		if P4_RANK[r.id] <= 5 then
			local hp = r.hitsToTame * (combat.hp.hpMultiplier[r.id] or 0)
			if hp <= lastHp then
				err("Combat.hp: %s must take more hits than the rarity below it", r.id)
			end
			lastHp = hp
		end
	end
	if combat.blaster.caps.fireRate > 12 then
		err("Combat.blaster.caps.fireRate: above the FireShot rate limit")
	end
	-- pass 9 Team Tame (absent in configs built before it)
	local assist = combat.assist
	if assist ~= nil then
		local function num(k: string, lo: number, hi: number)
			local v = assist[k]
			if type(v) ~= "number" or v ~= v or v < lo or v > hi then
				err("Combat.assist.%s: must be a number from %s to %s", k, tostring(lo), tostring(hi))
			end
		end
		if type(assist.enabled) ~= "boolean" then
			err("Combat.assist.enabled: must be a boolean")
		end
		-- below 0.1 a single stray shot could qualify; above 0.5 two helpers could never both qualify
		num("share", 0.1, 0.5)
		num("minPaint", 0, 0.5)
		num("minHits", 1, 50)
		num("recentSeconds", 1, 60)
		num("activeSeconds", 1, 120)
		num("graceSeconds", 0, 30)
		num("halfLifeSeconds", 0.5, 60)
		num("rangeStuds", 20, 1000)
		num("maxPlayers", 0, 7)
		num("maxPlayersRare", 0, 7)
		num("rareMinRank", 1, 7)
		num("flockCoinScale", 0, 1)
		if type(assist.maxPlayers) == "number" and type(assist.maxPlayersRare) == "number" and assist.maxPlayersRare < assist.maxPlayers then
			err("Combat.assist.maxPlayersRare: must be at least maxPlayers")
		end
	end
	local attack = pet.attack
	local slots = c.Pets.slotsMax + c.Pets.passSlots
	if not (attack.hitShare > 0 and attack.attackSeconds / (1 + attack.maxAttackSpeedBonus) / slots >= combat.pets.minIntervalPerOwner) then
		err("PetPower.attack: %d pets at full attack speed must fit the combat limit of one pet hit per %s s", slots, tostring(combat.pets.minIntervalPerOwner))
	end
	if attack.hitShare * slots / attack.attackSeconds >= 3.5 then
		err("PetPower.attack: pets together must stay under 3.5 player hits a second")
	end
	-- RarityTables: sums, monotone odds, ceilings
	local prev: any = nil
	for _, islandId in tables.islandOrder do
		local bands = tables.bands[islandId]
		if type(bands) ~= "table" or #bands ~= 4 then
			err("RarityTables.bands.%s: needs 4 bands", tostring(islandId))
			continue
		end
		for i, b in bands do
			local sum = 0
			for _, rid in P4_SPAWN do
				sum += b.weights[rid] or 0
			end
			if math.abs(sum - 100) > 1e-6 then
				err("RarityTables %s band %d: weights sum to %s, not 100", islandId, i, tostring(sum))
			end
			local ceiling = P4_RANK[b.ceiling]
			if ceiling == nil then
				err("RarityTables %s band %d: unknown ceiling", islandId, i)
				continue
			end
			for _, rid in P4_SPAWN do
				if P4_RANK[rid] > ceiling and b.weights[rid] > 0 then
					err("RarityTables %s band %d: %s is above the ceiling", islandId, i, rid)
				end
			end
			if b.mythicOneIn > 0 and ceiling < 5 then
				err("RarityTables %s band %d: Mythic roll under a ceiling below Legendary", islandId, i)
			end
			if b.secretOneIn > 0 and ceiling < 7 then
				err("RarityTables %s band %d: Secret roll under a ceiling below Secret", islandId, i)
			end
			if prev ~= nil then
				if b.weights.Common > prev.weights.Common then
					err("RarityTables %s band %d: Common share rose", islandId, i)
				end
				for _, rid in { "Rare", "Epic", "Legendary" } do
					if b.weights[rid] < prev.weights[rid] then
						err("RarityTables %s band %d: %s share fell", islandId, i, rid)
					end
				end
				for _, key in { "mythicOneIn", "secretOneIn" } do
					if prev[key] > 0 and (b[key] == 0 or b[key] > prev[key]) then
						err("RarityTables %s band %d: %s got worse", islandId, i, key)
					end
				end
				if P4_RANK[b.ceiling] < P4_RANK[prev.ceiling] then
					err("RarityTables %s band %d: ceiling fell", islandId, i)
				end
			end
			prev = b
		end
		if tables.rareLuckCap[islandId] == nil or tables.pity[islandId] == nil then
			err("RarityTables: rareLuckCap and pity need %s", islandId)
		end
	end
	local first = tables.bands.Meadow
	if first and (first[1].mythicOneIn ~= 0 or first[2].mythicOneIn ~= 0 or first[1].weights.Legendary ~= 0 or first[2].weights.Legendary ~= 0) then
		err("RarityTables: Meadow A and B must never give Legendary or better")
	end
	local lastPet, lastIncome = 1, 1
	for _, v in tables.variants do
		if not finishIds[v.finishId] then
			err("RarityTables.variants: %s is not a FinishId", tostring(v.finishId))
		end
		if v.petMultiplier <= lastPet or v.incomeMultiplier <= lastIncome then
			err("RarityTables.variants: %s must beat the variant below it", tostring(v.finishId))
		end
		lastPet, lastIncome = v.petMultiplier, v.incomeMultiplier
		local lastOdds = math.huge
		for _, islandId in tables.islandOrder do
			local o = v.oneIn[islandId]
			if type(o) ~= "number" or (o > 0 and o > lastOdds) then
				err("RarityTables.variants: %s odds must not get worse on %s", tostring(v.finishId), islandId)
			end
			if o and o > 0 then
				lastOdds = o
			end
		end
	end
	-- The fold: Config.Finishes carries the same names and pen multipliers as the variant table.
	for _, v in tables.variants do
		for _, f in c.Finishes do
			if f.id == v.finishId then
				if f.displayName ~= v.displayName then
					err("Finishes.%s: displayName must be %s (RarityTables.variants)", f.id, v.displayName)
				end
				if f.incomeMultiplier ~= v.incomeMultiplier then
					err("Finishes.%s: incomeMultiplier must be %s (RarityTables.variants)", f.id, tostring(v.incomeMultiplier))
				end
			end
		end
	end
	if tables.variants[1].displayName ~= "Shiny" or tables.variants[2].displayName ~= "Gold" then
		err("RarityTables.variants: the first two are Shiny and Gold (Cameron, 13 Dec)")
	end
	-- PetPower
	local lastPower = 0
	for _, rid in P4_RARITIES do
		for _, key in { "rarityPower", "levelCap", "rarityCost", "shinyCopies", "goldCopies" } do
			if type(pet[key][rid]) ~= "number" or pet[key][rid] <= 0 then
				err("PetPower.%s: needs %s > 0", key, rid)
			end
		end
		if (pet.rarityPower[rid] or 0) <= lastPower then
			err("PetPower.rarityPower: must rise with rarity (%s)", rid)
		end
		lastPower = pet.rarityPower[rid] or lastPower
		local row = pet.starCopies[rid]
		if type(row) ~= "table" or #row ~= pet.maxStar then
			err("PetPower.starCopies.%s: needs %d entries", rid, pet.maxStar)
		end
	end
	for s = 1, pet.maxStar do
		if not (pet.starMultiplier[s] > pet.starMultiplier[s - 1] and pet.starAllTraitShare[s] > pet.starAllTraitShare[s - 1]) then
			err("PetPower: star %d must beat star %d", s, s - 1)
		end
	end
	local lastIsland = 0
	for _, islandId in tables.islandOrder do
		if (pet.islandPower[islandId] or 0) <= lastIsland then
			err("PetPower.islandPower: %s must beat the island before it", islandId)
		end
		lastIsland = pet.islandPower[islandId] or lastIsland
	end
	for _, trait in c.Pets.traits do
		if not (pet.traitScale[trait] and pet.traitExponent[trait] and pet.caps[trait] and pet.traitDisplay[trait]) then
			err("PetPower: trait %s needs scale, exponent, cap and display name", trait)
		end
	end
	for _, f in c.Finishes do
		if pet.copiesPerTame[f.id] == nil then
			err("PetPower.copiesPerTame: missing %s", f.id)
		end
	end
	-- Progression and StatTree
	if not (prog.levelCap >= 50 and prog.xpBase > 0 and prog.xpExponent > 1) then
		err("Progression: level curve")
	end
	local nodeIds: { [string]: any } = {}
	local perBranch: { [string]: number } = {}
	local total = 0
	for _, n in tree.nodes do
		if nodeIds[n.id] then
			err("StatTree: duplicate node %s", n.id)
		end
		nodeIds[n.id] = n
		perBranch[n.branch] = (perBranch[n.branch] or 0) + 1
		total += n.maxRank * n.cost
		if not table.find(tree.branches, n.branch) then
			err("StatTree.%s: unknown branch", n.id)
		end
		if not (n.maxRank >= 1 and n.cost >= 1 and n.perRank > 0) then
			err("StatTree.%s: rank, cost and perRank must be positive", n.id)
		end
		if n.stage > 0 and stageByOrder[n.stage] == nil then
			err("StatTree.%s: unknown stage order", n.id)
		end
	end
	for _, n in tree.nodes do
		for _, req in n.requires do
			local r = nodeIds[req]
			local springs: any = tree.springs
			local spring = n.row == 1 and type(springs) == "table" and springs[n.branch] == req and r ~= nil and r.branch ~= n.branch
			if not spring and (r == nil or r.branch ~= n.branch or r.row >= n.row) then
				err("StatTree.%s: requires %s, which must be an earlier node of the same branch", n.id, tostring(req))
			end
		end
		if n.row > 1 and #n.requires == 0 then
			err("StatTree.%s: only row 1 has no requirement", n.id)
		end
	end
	if #tree.nodes < 25 or #tree.nodes > 48 then
		err("StatTree: 25 to 48 nodes (has %d)", #tree.nodes)
	end
	for _, b in tree.branches do
		if (perBranch[b] or 0) < 6 then
			err("StatTree: branch %s is too small", b)
		end
	end
	if tree.totalCost ~= total then
		err("StatTree.totalCost: expected %d", total)
	end
	-- Retention
	if not (ret.offline.rate > 0 and ret.offline.rate <= ret.offline.maxRate and ret.offline.maxRate <= 1 and ret.offline.capHours <= ret.offline.maxCapHours) then
		err("Retention.offline: rate and cap ranges")
	end
	local lastDays = 0
	for _, tier in ret.streak.tiers do
		if tier.days <= lastDays then
			err("Retention.streak.tiers: days must rise")
		end
		lastDays = tier.days
	end
	-- Stage Stamps (pass 9, R5): optional so an older Config still validates
	local stamps = ret.stamps
	if stamps ~= nil then
		local maxRank = P4_RANK[stamps.maxRarity]
		if maxRank == nil or maxRank > P4_RANK.Epic then
			err("Retention.stamps.maxRarity: must be a rarity no rarer than Epic (stamps never wait on luck)")
		end
		if type(stamps.pointEvery) ~= "number" or stamps.pointEvery < 1 or stamps.pointEvery ~= math.floor(stamps.pointEvery) then
			err("Retention.stamps.pointEvery: a whole number, 1 or more")
		end
		if type(stamps.gateFraction) ~= "number" or stamps.gateFraction < 0 or stamps.gateFraction > 0.5 then
			err("Retention.stamps.gateFraction: 0 to 0.5")
		end
		if type(stamps.xp) ~= "number" or stamps.xp < 0 then
			err("Retention.stamps.xp: 0 or more")
		end
	end
	-- Paint Nest (pass 9, R9): optional so an older Config still validates. Longer tiers never have less luck.
	local nest = ret.nest
	if nest ~= nil then
		local lastMin, lastLuck = 0, 1
		local ids: { [string]: boolean } = {}
		for _, tier in nest.tiers or {} do
			if type(tier.id) ~= "string" or ids[tier.id] then
				err("Retention.nest.tiers: ids must be unique strings")
			end
			ids[tier.id] = true
			if type(tier.minutes) ~= "number" or tier.minutes <= lastMin or type(tier.luck) ~= "number" or tier.luck < lastLuck or tier.luck > 10 then
				err("Retention.nest.tiers.%s: minutes rise, luck never falls (1 to 10)", tostring(tier.id))
			else
				lastMin, lastLuck = tier.minutes, tier.luck
			end
			if tier.minRarity ~= nil and P4_RANK[tier.minRarity] == nil then
				err("Retention.nest.tiers.%s: unknown minRarity", tostring(tier.id))
			end
		end
		local slots = nest.slotStages or {}
		if #slots < 1 or #slots > 3 or slots[1] ~= 1 then
			err("Retention.nest.slotStages: 1 to 3 slots, the first open from stage 1")
		end
	end
	-- Unlocks and Onboarding
	local unlockIds: { [string]: boolean } = {}
	local lastStage = 0
	for _, f in unlocks do
		if unlockIds[f.id] then
			err("Unlocks: duplicate %s", f.id)
		end
		unlockIds[f.id] = true
		if f.stage == nil and f.level == nil and f.tames == nil then
			err("Unlocks.%s: needs a rule", f.id)
		end
		if f.stage ~= nil then
			if stageByOrder[f.stage] == nil then
				err("Unlocks.%s: unknown stage order", f.id)
			end
			if f.stage < lastStage then
				err("Unlocks.%s: list must be in unlock order", f.id)
			end
			lastStage = f.stage
		end
	end
	for _, need in { "StatTree", "Pets", "PetUpgrade", "Fusion", "MakeShiny", "MakeGold", "OfflineEarnings", "Quests", "RushQuests", "WeeklyQuests", "Rebirth" } do
		if not unlockIds[need] then
			err("Unlocks: missing %s", need)
		end
	end
	local stepIds: { [string]: boolean } = {}
	local lastMinute = -1
	for _, step in onb.steps do
		if stepIds[step.id] then
			err("Onboarding: duplicate step %s", step.id)
		end
		stepIds[step.id] = true
		if step.targetMinute < lastMinute or step.targetMinute > 10 then
			err("Onboarding.%s: steps are in time order inside the first 10 minutes", step.id)
		end
		lastMinute = step.targetMinute
		local gateStage = string.match(step.guide, "^Gate:(.+)$")
		if gateStage and stageById[gateStage] == nil then
			err("Onboarding.%s: unknown stage in guide", step.id)
		end
	end
	-- Rebalance: one row per gated stage, in order, costs and toughness rising inside an island
	if #reb.gates ~= #c.Stages - 1 then
		err("Rebalance.gates: expected %d rows", #c.Stages - 1)
	end
	local lastGate: any = nil
	for i, g in reb.gates do
		local st = stageByOrder[i + 1]
		if st == nil or g.order ~= i + 1 or g.stageId ~= st.id then
			err("Rebalance.gates[%d]: must be stage order %d", i, i + 1)
			continue
		end
		if lastGate ~= nil then
			if g.toughness <= lastGate.toughness or g.reachMinutes <= lastGate.reachMinutes then
				err("Rebalance.gates %s: toughness and reachMinutes must rise", g.stageId)
			end
			if st.index ~= 1 and g.coins < lastGate.coins then
				err("Rebalance.gates %s: coins fell inside an island", g.stageId)
			end
		end
		lastGate = g
	end
end

-- PlotDecor (pass 9): tiers 1..n, both thresholds whole, non-decreasing, Pen Space levels within the upgrade's range.
function Schema.validatePlotDecor(d: any, penMax: number?, err: (string, ...any) -> ())
	if type(d) ~= "table" or type(d.penLevel) ~= "table" or type(d.rebirths) ~= "table" then
		err("PlotDecor: needs penLevel and rebirths lists")
		return
	end
	if #d.penLevel == 0 or #d.penLevel ~= #d.rebirths then
		err("PlotDecor: penLevel and rebirths need the same number of tiers (at least 1)")
	end
	for _, key in { "penLevel", "rebirths" } do
		local prev = 0
		for i, v in d[key] do
			if type(v) ~= "number" or v ~= math.floor(v) or v < 1 then
				err("PlotDecor.%s[%d]: needs a whole number >= 1", key, i)
			elseif v < prev then
				err("PlotDecor.%s: must not decrease (tier %d)", key, i)
			else
				prev = v
			end
			if key == "penLevel" and penMax and type(v) == "number" and v > penMax then
				err("PlotDecor.penLevel[%d]: %s is above Pen Space's max level %s", i, tostring(v), tostring(penMax))
			end
		end
	end
	if type(d.incomeRefreshSeconds) ~= "number" or d.incomeRefreshSeconds < 0.5 or d.incomeRefreshSeconds > 30 then
		err("PlotDecor.incomeRefreshSeconds: 0.5 to 30")
	end
end

-- Sessions (pass 9): playtime gifts rise in time, the wheel never has an empty slice, events have sane effects.
local SESSION_PODS = { CurrentIsland = true, Shiny = true, GoldChance = true }
local function validReward(r: any, where: string, err: (string, ...any) -> ())
	if type(r) ~= "table" then
		err("%s: reward missing", where)
		return
	end
	local any = false
	if r.gateFraction ~= nil then
		any = true
		if type(r.gateFraction) ~= "number" or r.gateFraction <= 0 or r.gateFraction > 1 then
			err("%s: gateFraction 0..1", where)
		end
	end
	for _, k in { "luckMinutes", "points", "spins" } do
		if r[k] ~= nil then
			any = true
			if type(r[k]) ~= "number" or r[k] <= 0 or r[k] ~= math.floor(r[k]) then
				err("%s: %s must be a whole number > 0", where, k)
			end
		end
	end
	if r.pod ~= nil then
		any = true
		if not SESSION_PODS[r.pod] then
			err("%s: pod %s unknown", where, tostring(r.pod))
		end
	end
	if not any then
		err("%s: the reward gives nothing", where)
	end
end

function Schema.validateSessions(s: any, products: { any }, err: (string, ...any) -> ())
	local last, ids = 0, {}
	if type(s.gifts) ~= "table" or #s.gifts < 6 or #s.gifts > 12 then
		err("Sessions.gifts: 6 to 12 gifts")
	end
	for i, g in s.gifts or {} do
		if ids[g.id] then
			err("Sessions.gifts: duplicate %s", tostring(g.id))
		end
		ids[g.id] = true
		if type(g.minute) ~= "number" or g.minute <= last then
			err("Sessions.gifts[%d]: minutes must rise", i)
		end
		last = g.minute or last
		validReward(g.reward, "Sessions.gifts." .. tostring(g.id), err)
	end
	if last > 40 then
		err("Sessions.gifts: the ladder stops by about 30 minutes (design review 3.2), last at %s", tostring(last))
	end
	local spin = s.spin
	if type(spin) ~= "table" or type(spin.segments) ~= "table" or #spin.segments < 4 then
		err("Sessions.spin: at least 4 segments")
	else
		for _, seg in spin.segments do
			if type(seg.weight) ~= "number" or seg.weight <= 0 then
				err("Sessions.spin.%s: weight > 0 (kid-safe: no empty slice)", tostring(seg.id))
			end
			validReward(seg.reward, "Sessions.spin." .. tostring(seg.id), err)
		end
		-- design review 3.2: the spin is free only; nothing in Products may sell spins
		for _, p in products do
			if string.find(string.lower(p.id), "spin", 1, true) then
				err("Products.%s: spins are never sold (Sessions.spin is free only)", tostring(p.id))
			end
		end
	end
	local defs = {}
	for _, d in (s.events and s.events.defs) or {} do
		defs[d.id] = true
		if not (d.luck >= 1 and d.luck <= 3 and d.coins >= 1 and d.coins <= 3 and d.minutes >= 1 and d.minutes <= 30) then
			err("Sessions.events.%s: luck and coins 1..3, minutes 1..30", tostring(d.id))
		end
	end
	for _, g in (s.events and s.events.global) or {} do
		if not defs[g.id] or g.startMinute < 0 or g.startMinute > 59 or g.everyHours < 1 then
			err("Sessions.events.global: %s badly scheduled", tostring(g.id))
		end
	end
	local mini = s.events and s.events.mini
	if type(mini) ~= "table" or mini.minGapMinutes <= 0 or mini.maxGapMinutes < mini.minGapMinutes then
		err("Sessions.events.mini: gaps")
	else
		for _, id in mini.ids do
			if not defs[id] then
				err("Sessions.events.mini: unknown %s", tostring(id))
			end
		end
	end
end

-- Pass 9 reward budget (Config.EconBudget, Logic/EconBudget.check has the same rules for tests): every source
-- priced in minutes of progress, a single grant at most 10 minutes, and all sources together under the caps.
-- Pass 10 first session (Config.FirstSession): sane arrival timings, a real variant for the first tame, a starter
-- nest on real nest tiers and a real pod, tomorrow toasts inside the first hour.
function Schema.validateFirstSession(f: any, finishes: { any }?, nestTiers: { any }?, eggs: { any }?, err: (string, ...any) -> ())
	local a = f.arrival
	if type(a) ~= "table" or type(a.enabled) ~= "boolean" or type(a.seconds) ~= "number" or a.seconds <= 0 or a.seconds > 3
		or type(a.dropStuds) ~= "number" or a.dropStuds <= 0 or type(a.splashStuds) ~= "number" or a.splashStuds <= 0 then
		err("FirstSession.arrival: enabled, seconds 0..3 (never holds the player up), dropStuds and splashStuds > 0")
	end
	if f.firstTameFinish ~= nil then
		local found = false
		for _, fin in finishes or {} do
			if fin.id == f.firstTameFinish then
				found = true
			end
		end
		if not found then
			err("FirstSession.firstTameFinish: unknown finish %s", tostring(f.firstTameFinish))
		end
	end
	local sn = f.starterNest
	local tiers: { [string]: boolean } = {}
	for _, t in nestTiers or {} do
		tiers[t.id] = true
	end
	local eggOk = false
	for _, e in eggs or {} do
		if type(sn) == "table" and e.id == sn.eggId and e.island == sn.poolIsland then
			eggOk = true
		end
	end
	if type(sn) ~= "table" or type(sn.enabled) ~= "boolean" or type(sn.minute) ~= "number" or sn.minute < 0 or sn.minute > 10
		or not tiers[sn.tier] or (sn.thenTier ~= nil and not tiers[sn.thenTier]) or not eggOk then
		err("FirstSession.starterNest: minute 0..10, real nest tiers, an island pod of its poolIsland")
	end
	-- pass 11: the jackpot tame and the first hatch (optional so an older Config still validates)
	local jp = f.jackpot
	if jp ~= nil then
		local TIERS = { Gold = true, Rainbow = true, Cosmic = true }
		if type(jp) ~= "table" or type(jp.enabled) ~= "boolean" or type(jp.tame) ~= "number" or jp.tame < 2 or jp.tame > 20
			or not TIERS[jp.tier] or type(jp.milestone) ~= "string" then
			err("FirstSession.jackpot: enabled, tame 2..20, a luck tier (Gold, Rainbow, Cosmic), a milestone key")
		end
	end
	local po = f.penOverflow
	if po ~= nil and (type(po) ~= "table" or type(po.tames) ~= "number" or po.tames < 0 or po.tames > 100
		or type(po.slots) ~= "number" or po.slots < 0 or po.slots > 20) then
		err("FirstSession.penOverflow: tames 0..100, slots 0..20")
	end
	local fh = f.firstHatch
	if fh ~= nil then
		local podOk = false
		for _, e in eggs or {} do
			if type(fh) == "table" and e.id == fh.eggId then
				podOk = true
			end
		end
		if type(fh) ~= "table" or type(fh.enabled) ~= "boolean" or type(fh.stageId) ~= "string" or not podOk
			or (fh.minRarity ~= nil and P4_RANK[fh.minRarity] == nil) or type(fh.milestone) ~= "string" then
			err("FirstSession.firstHatch: enabled, stageId, an island pod, a real minRarity, a milestone key")
		end
	end
	local hm = f.home
	if hm ~= nil then
		if type(hm) ~= "table" or type(hm.enabled) ~= "boolean" or type(hm.creatures) ~= "number" or hm.creatures < 1 or hm.creatures > 6
			or type(hm.untilStage) ~= "number" or hm.untilStage < 2 or type(hm.untilTames) ~= "number" or hm.untilTames < 1 or hm.untilTames > 6 or type(hm.minStuds) ~= "number" or type(hm.maxStuds) ~= "number"
			or hm.minStuds <= 0 or hm.maxStuds < hm.minStuds or hm.maxStuds > 40 or type(hm.nearStuds) ~= "number" or hm.nearStuds < hm.maxStuds
			or type(hm.gateStuds) ~= "number" or hm.gateStuds <= 0 or hm.gateStuds > 10000 then
			err("FirstSession.home: creatures 1..6, untilStage >= 2, untilTames 1..6, 0 < minStuds <= maxStuds <= 40 <= ..., nearStuds >= maxStuds, gateStuds 1..10000")
		end
	end
	local last = 0
	for _, m in (if type(f.tomorrow) == "table" then f.tomorrow.minutes else nil) or {} do
		if type(m) ~= "number" or m <= last or m > 60 then
			err("FirstSession.tomorrow.minutes: rising, inside the first hour")
		end
		last = if type(m) == "number" then m else last
	end
end

function Schema.validateEconBudget(b: any, err: (string, ...any) -> ())
	local function n(v: any): number
		return if type(v) == "number" and v == v and v ~= math.huge then v else -1
	end
	if type(b.sources) ~= "table" then
		err("EconBudget.sources must be a list")
		return
	end
	local seen: { [string]: boolean } = {}
	local minutes, pods, luck = 0, 0, 0
	for _, src in b.sources do
		local id = tostring(src.id)
		if type(src.id) ~= "string" or seen[id] then
			err("EconBudget: source id missing or repeated: %s", id)
		end
		seen[id] = true
		if not (n(src.minutes) > 0 and n(src.perHour) > 0 and n(src.maxMinutes) >= n(src.minutes) and n(src.maxMinutes) <= 10) then
			err("EconBudget.%s: minutes and perHour > 0, minutes <= maxMinutes <= 10", id)
		end
		if not (n(src.xpLevelShare) >= 0 and n(src.xpLevelShare) <= 0.25) then
			err("EconBudget.%s: xpLevelShare must be 0..0.25", id)
		end
		if type(src.live) ~= "boolean" then
			err("EconBudget.%s: live must be true or false", id)
		end
		minutes += math.max(0, n(src.minutes)) * math.max(0, n(src.perHour))
		pods += math.max(0, n(src.podsPerHour))
		luck += math.max(0, n(src.luckMinutesPerHour))
	end
	if minutes / 60 > n(b.extraShareCap) + 1e-9 then
		err("EconBudget: sources pay %.1f%% of an hour's progress, over extraShareCap", minutes / 60 * 100)
	end
	if pods > n(b.podsPerHourCap) + 1e-9 or luck > n(b.luckMinutesPerHourCap) + 1e-9 then
		err("EconBudget: pods or luck minutes an hour over their caps")
	end
	if not (n(b.maxSingleGateShare) > 0 and n(b.maxSingleGateShare) <= 0.5 and n(b.minGapMinutes) > 0 and n(b.minCoins) >= 0) then
		err("EconBudget: maxSingleGateShare 0..0.5, minGapMinutes > 0, minCoins >= 0")
	end
end

-- Movement (14 Dec): the speed ladder must stay ordered so sprint is always faster and nothing passes the cap.
function Schema.validateMovement(m: any, petSpeedCap: number?, err: (string, ...any) -> ())
	local function pos(name: string, v: any)
		if type(v) ~= "number" or v ~= v or v <= 0 then
			err("Movement.%s: needs a number > 0", name)
			return false
		end
		return true
	end
	local ok = pos("baseWalkSpeed", m.baseWalkSpeed) and pos("sprintMultiplier", m.sprintMultiplier)
		and pos("minWalkSpeed", m.minWalkSpeed) and pos("maxWalkSpeed", m.maxWalkSpeed)
	if ok then
		if m.sprintMultiplier < 1 then
			err("Movement.sprintMultiplier: must be >= 1")
		end
		if not (m.minWalkSpeed <= m.baseWalkSpeed and m.baseWalkSpeed <= m.maxWalkSpeed) then
			err("Movement: needs minWalkSpeed <= baseWalkSpeed <= maxWalkSpeed")
		end
		local top = m.baseWalkSpeed * (1 + (petSpeedCap or 0)) * m.sprintMultiplier
		if top > m.maxWalkSpeed + 1e-9 then
			err("Movement.maxWalkSpeed: %s is under the top speed %s (base x max Speed pets x sprint)", tostring(m.maxWalkSpeed), tostring(top))
		end
	end
	pos("sendInterval", m.sendInterval)
	pos("padLatchIdleSeconds", m.padLatchIdleSeconds)
	if type(m.sprintFovKick) ~= "number" or m.sprintFovKick < 0 or m.sprintFovKick > 20 then
		err("Movement.sprintFovKick: 0 to 20 degrees")
	end
	local a = m.autoRun
	if type(a) ~= "table" then
		err("Movement.autoRun: missing")
	else
		pos("autoRun.wallSeconds", a.wallSeconds)
		if type(a.wallSpeedFraction) ~= "number" or a.wallSpeedFraction <= 0 or a.wallSpeedFraction >= 1 then
			err("Movement.autoRun.wallSpeedFraction: between 0 and 1")
		end
		if type(a.stickDeadzone) ~= "number" or a.stickDeadzone < 0 or a.stickDeadzone >= 1 then
			err("Movement.autoRun.stickDeadzone: 0 to below 1")
		end
	end
	local s = m.sanity
	if type(s) ~= "table" then
		err("Movement.sanity: missing")
	else
		for _, k in { "intervalSeconds", "slackFactor", "skipVerticalStuds", "skipJumpStuds", "strikesToLog", "logCooldownSeconds" } do
			pos("sanity." .. k, s[k])
		end
		if type(s.slackFactor) == "number" and s.slackFactor < 1 then
			err("Movement.sanity.slackFactor: must be >= 1 (lenient)")
		end
	end
	local b = m.touchButton
	if type(b) ~= "table" then
		err("Movement.touchButton: missing")
	elseif type(b.tilePt) ~= "number" or type(b.minPt) ~= "number" or b.minPt < 48 or b.tilePt < b.minPt then
		err("Movement.touchButton: tilePt >= minPt >= 48 (Theme7.touch.min)")
	elseif type(b.jumpGapPt) ~= "number" or b.jumpGapPt < 8 then
		err("Movement.touchButton.jumpGapPt: at least 8")
	end
end

-- Pass 9 game feel (feel/juice9): the combo stays bounded and the feel numbers stay in the ranges the design asked for.
function Schema.validateFeel9(combat: any, err: (string, ...any) -> ())
	local cb = combat.combo
	local function num(v: any): boolean
		return type(v) == "number" and v == v
	end
	if not (num(cb.windowSeconds) and cb.windowSeconds >= 3 and cb.windowSeconds <= 30) then
		err("Combat.combo.windowSeconds: 3 to 30")
	end
	if not (num(cb.maxStep) and cb.maxStep >= 2 and cb.maxStep <= 10 and cb.maxStep == math.floor(cb.maxStep)) then
		err("Combat.combo.maxStep: a whole number 2 to 10")
	end
	if cb.chainCap ~= nil and not (num(cb.chainCap) and cb.chainCap >= (cb.maxStep or 10)) then
		err("Combat.combo.chainCap: at least maxStep")
	end
	if not (num(cb.bonusIncomeSecondsPerStep) and cb.bonusIncomeSecondsPerStep > 0) then
		err("Combat.combo.bonusIncomeSecondsPerStep: > 0")
	end
	if not (num(cb.maxBonusIncomeSeconds) and cb.maxBonusIncomeSeconds >= (cb.bonusIncomeSecondsPerStep or 0) and cb.maxBonusIncomeSeconds <= 60) then
		err("Combat.combo.maxBonusIncomeSeconds: at least one step, at most 60 (a cap, not a jackpot)")
	end
	if not (num(cb.minBonusCoins) and cb.minBonusCoins >= 0) then
		err("Combat.combo.minBonusCoins: >= 0")
	end
	if type(cb.sources) ~= "table" or cb.sources.Egg then
		err("Combat.combo.sources: a set of blaster tame sources (eggs never count)")
	end
	local fb = combat.feedback
	if fb then
		if not (num(fb.hitStopSeconds) and fb.hitStopSeconds >= 0.03 and fb.hitStopSeconds <= 0.05) then
			err("Combat.feedback.hitStopSeconds: 0.03 to 0.05")
		end
		if not (num(fb.critFovPunch) and fb.critFovPunch >= 0 and fb.critFovPunch <= 6) then
			err("Combat.feedback.critFovPunch: 0 to 6 degrees")
		end
		if not (num(fb.maxNumbersPhone) and fb.maxNumbersPhone >= 3 and fb.maxNumbersPhone <= (fb.maxNumbers or 10)) then
			err("Combat.feedback.maxNumbersPhone: 3 to maxNumbers")
		end
		if type(fb.stickersPerPaint) ~= "table" or not num(fb.stickersBase) then
			err("Combat.feedback.stickersBase and stickersPerPaint: missing")
		elseif fb.stickersBase + (fb.stickersPerPaint.phone or 99) > 6 then
			err("Combat.feedback: phones carry at most 6 splats per creature")
		end
	end
end

-- Pass 9 retention boosts (Config/Boosts) and codes (Config/Codes). eggIds: the pod egg ids that exist.
function Schema.validateBoosts(b: any, codes: any, eggIds: { [string]: boolean }, err: (string, ...any) -> ())
	local function frac(name: string, v: any, max: number)
		if type(v) ~= "number" or v ~= v or v < 0 or v > max then
			err("Boosts.%s: a number from 0 to %s", name, tostring(max))
		end
	end
	local function count(name: string, v: any)
		if type(v) ~= "number" or v ~= v or v < 1 or v ~= math.floor(v) then
			err("Boosts.%s: a whole number >= 1", name)
		end
	end
	local function pod(name: string, v: any)
		if v ~= "CurrentIsland" and not eggIds[v] then
			err("Boosts.%s: %s is not an egg id or CurrentIsland", name, tostring(v))
		end
	end
	local f, g, fav, cb, cd = b.friends, b.group, b.favourite, b.comeback, b.codes
	if type(f) ~= "table" or type(g) ~= "table" or type(fav) ~= "table" or type(cb) ~= "table" or type(cd) ~= "table" then
		err("Boosts: friends, group, favourite, comeback and codes are all required")
		return
	end
	frac("friends.coinsPerFriend", f.coinsPerFriend, 1)
	frac("friends.luckPerFriend", f.luckPerFriend, 1)
	count("friends.maxFriends", f.maxFriends)
	count("friends.retrySeconds", f.retrySeconds)
	if type(g.groupId) ~= "number" or g.groupId < 0 or g.groupId ~= math.floor(g.groupId) then
		err("Boosts.group.groupId: a whole number, 0 = perk off")
	end
	frac("group.luck", g.luck, 1)
	pod("group.pod", g.pod)
	count("group.checkCooldownSeconds", g.checkCooldownSeconds)
	count("favourite.afterStage", fav.afterStage)
	frac("favourite.delaySeconds", fav.delaySeconds, 120)
	count("comeback.minDaysAway", cb.minDaysAway)
	count("comeback.doubleMinutes", cb.doubleMinutes)
	count("comeback.cooldownDays", cb.cooldownDays)
	pod("comeback.pod", cb.pod)
	for _, k in { "maxLength", "maxFailures", "failWindowSeconds", "lockSeconds" } do
		count("codes." .. k, cd[k])
	end
	if type(codes) ~= "table" then
		err("Codes: missing")
		return
	end
	local seen: { [string]: boolean } = {}
	for i, c in codes do
		local code = c.code
		if type(code) ~= "string" or not string.match(code, "^[A-Z0-9]+$") or #code > (cd.maxLength or 20) then
			err("Codes[%d]: code must be upper-case letters and digits, at most maxLength", i)
		elseif seen[code] then
			err("Codes: %s is listed twice", code)
		else
			seen[code] = true
		end
		local r = c.reward
		if type(r) ~= "table" then
			err("Codes[%d]: reward missing", i)
		elseif r.kind == "Coins" then
			if type(r.gateFraction) ~= "number" or r.gateFraction <= 0 or r.gateFraction > 2 then
				err("Codes[%d]: Coins needs gateFraction in (0, 2]", i)
			end
		elseif r.kind == "LuckBoost" then
			if type(r.minutes) ~= "number" or r.minutes <= 0 or r.minutes > 120 then
				err("Codes[%d]: LuckBoost needs minutes in (0, 120]", i)
			end
		elseif r.kind == "Egg" then
			if r.pod ~= "CurrentIsland" and not eggIds[r.pod] then
				err("Codes[%d]: Egg needs pod = an egg id or CurrentIsland", i)
			end
		else
			err("Codes[%d]: reward kind must be Coins, LuckBoost or Egg", i)
		end
		if c.expiresAt ~= nil and (type(c.expiresAt) ~= "number" or c.expiresAt < 1.7e9) then
			err("Codes[%d]: expiresAt must be an os.time() number", i)
		end
		if c.minStage ~= nil and (type(c.minStage) ~= "number" or c.minStage < 1) then
			err("Codes[%d]: minStage must be a stage order >= 1", i)
		end
	end
end

-- Pass 9: achievements and titles. Ids unique; every category, tier, title and badge named exists; targets rise
-- within a metric so a later tier is never easier than an earlier one.
function Schema.validateAchievements(a: any, badges: { any }?, rarities: { any }?, err: (string, ...any) -> ())
	if type(a) ~= "table" or type(a.list) ~= "table" then
		err("Achievements.list is missing")
		return
	end
	local has = function(list: any, v: any): boolean
		return type(list) == "table" and table.find(list, v) ~= nil
	end
	local titleById: { [string]: any } = {}
	for _, tt in a.titles or {} do
		if titleById[tt.id] then
			err("Achievements.titles: duplicate %s", tostring(tt.id))
		end
		titleById[tt.id] = tt
		local known = rarities == nil
		for _, r in rarities or {} do
			if r.id == tt.rarity then
				known = true
			end
		end
		if not known then
			err("Achievements.titles.%s: unknown rarity %s", tostring(tt.id), tostring(tt.rarity))
		end
	end
	local badgeIds: { [string]: boolean } = {}
	for _, b in badges or {} do
		badgeIds[b.id] = true
	end
	local seen: { [string]: boolean } = {}
	local last: { [string]: number } = {}
	local granted: { [string]: boolean } = {}
	for _, d in a.list do
		if type(d.id) ~= "string" or seen[d.id] then
			err("Achievements.list: missing or duplicate id %s", tostring(d.id))
		end
		seen[d.id] = true
		if not has(a.categories, d.category) then
			err("Achievements.%s: unknown category %s", tostring(d.id), tostring(d.category))
		end
		if not has(a.tiers, d.tier) or type(a.rewards) ~= "table" or a.rewards[d.tier] == nil then
			err("Achievements.%s: tier %s has no reward", tostring(d.id), tostring(d.tier))
		end
		if type(d.metric) ~= "string" or type(d.target) ~= "number" or d.target < 1 or d.target ~= math.floor(d.target) then
			err("Achievements.%s: needs a metric and a whole target of 1 or more", tostring(d.id))
		elseif last[d.metric] ~= nil and d.target <= last[d.metric] then
			err("Achievements.%s: targets for %s must rise", tostring(d.id), d.metric)
		else
			last[d.metric] = d.target
		end
		if d.title ~= nil then
			if not titleById[d.title] then
				err("Achievements.%s: unknown title %s", tostring(d.id), tostring(d.title))
			elseif granted[d.title] then
				err("Achievements.%s: title %s is granted twice", tostring(d.id), tostring(d.title))
			end
			granted[d.title] = true
		end
		if d.badge ~= nil and badges ~= nil and not badgeIds[d.badge] then
			err("Achievements.%s: badge %s is not in Config.Badges", tostring(d.id), tostring(d.badge))
		end
	end
	for id in titleById do
		if not granted[id] then
			err("Achievements.titles.%s is never granted", id)
		end
	end
	for tier, r in a.rewards or {} do
		for _, k in { "gateFraction", "minCoins", "xp", "points", "luckMinutes" } do
			if type(r[k]) ~= "number" or r[k] < 0 then
				err("Achievements.rewards.%s.%s must be a number of 0 or more", tostring(tier), k)
			end
		end
		if type(r.gateFraction) == "number" and r.gateFraction > 0.5 then
			err("Achievements.rewards.%s.gateFraction is over half a gate", tostring(tier))
		end
	end
	for _, b in a.boards or {} do
		if type(b.id) ~= "string" or type(b.store) ~= "string" or type(b.metric) ~= "string" or type(b.pages) ~= "table" or #b.pages == 0 then
			err("Achievements.boards: each board needs id, store, metric and pages")
		else
			for _, page in b.pages do
				if page ~= "AllTime" and page ~= "Week" and page ~= "Server" then
					err("Achievements.boards.%s: unknown page %s", b.id, tostring(page))
				elseif page == "Week" and type(b.weekMetric) ~= "string" then
					err("Achievements.boards.%s: a Week page needs weekMetric", b.id)
				end
			end
		end
	end
end

-- Perf (pass 9): budgets stay inside the ranges the audit (docs/perf9.md) found safe for feel and network.
function Schema.validatePerf(p: any, err: (string, ...any) -> ())
	if type(p) ~= "table" then
		err("Perf: missing")
		return
	end
	local iv = p.statePatchMinInterval
	if type(iv) ~= "number" or iv < 0 or iv > 0.25 then
		err("Perf.statePatchMinInterval: 0 to 0.25 s (longer makes purchases feel late)")
	end
	local lod = p.creatureLod
	if type(lod) ~= "table" then
		err("Perf.creatureLod: missing")
	else
		for _, k in { "farStuds", "farDivisor", "idleStuds", "idleDivisor" } do
			if type(lod[k]) ~= "number" or lod[k] <= 0 then
				err("Perf.creatureLod.%s: needs a number > 0", k)
			end
		end
		if type(lod.farStuds) == "number" and lod.farStuds < 160 then
			err("Perf.creatureLod.farStuds: at least 160 (past the longest blaster reach, so a target never slows)")
		end
		if type(lod.farStuds) == "number" and type(lod.idleStuds) == "number" and lod.idleStuds < lod.farStuds then
			err("Perf.creatureLod: idleStuds must be >= farStuds")
		end
		if type(lod.farDivisor) == "number" and type(lod.idleDivisor) == "number" and (lod.farDivisor < 1 or lod.idleDivisor < lod.farDivisor) then
			err("Perf.creatureLod: 1 <= farDivisor <= idleDivisor")
		end
	end
	if type(p.maxFrameHandlers) ~= "number" or p.maxFrameHandlers < 1 then
		err("Perf.maxFrameHandlers: needs a number >= 1")
	end
end

function Schema.validate(c: Config): { string }
	local errors: { string } = {}
	local function err(fmt: string, ...)
		table.insert(errors, string.format(fmt, ...))
	end

	-- Rarities: exact ladder in order
	local rarityById = {}
	if #c.Rarities ~= #RARITY_IDS then
		err("Rarities: expected %d entries, got %d", #RARITY_IDS, #c.Rarities)
	end
	for i, r in c.Rarities do
		if r.id ~= RARITY_IDS[i] then
			err("Rarities[%d]: expected %s, got %s", i, RARITY_IDS[i], tostring(r.id))
		end
		if r.rank ~= i then
			err("Rarities.%s: rank %s should be %d", tostring(r.id), tostring(r.rank), i)
		end
		local species = i <= 5
		if species and not (type(r.spawnWeight) == "number" and r.spawnWeight > 0) then
			err("Rarities.%s: needs spawnWeight > 0", r.id)
		end
		if not species and not (type(r.tameOneIn) == "number" and r.tameOneIn >= 2) then
			err("Rarities.%s: needs tameOneIn >= 2", r.id)
		end
		if not (r.hitsToTame >= 1 and r.hitsToTame <= 8) then
			err("Rarities.%s: hitsToTame must be 1..8 (plan)", r.id)
		end
		rarityById[r.id] = r
	end

	-- Finishes
	if c.Finishes[1] == nil or c.Finishes[1].id ~= "None" or c.Finishes[1].oneIn ~= nil then
		err("Finishes[1] must be None with no oneIn")
	end
	local lastOneIn = 0
	for i = 2, #c.Finishes do
		local f = c.Finishes[i]
		if not (type(f.oneIn) == "number" and f.oneIn > lastOneIn) then
			err("Finishes.%s: oneIn must rise with rarity", tostring(f.id))
		else
			lastOneIn = f.oneIn
		end
		if not (f.incomeMultiplier > 1) then
			err("Finishes.%s: incomeMultiplier must be > 1", tostring(f.id))
		end
		-- Shiny and Gold are allowed since pass 4 (Cameron, 13 Dec: "you can also make Shiny and gold versions").
		for _, banned in { "Rainbow", "Diamond", "Huge", "Titanic" } do
			if string.find(f.displayName, banned) then
				err("Finishes.%s: name uses banned word %s", f.id, banned)
			end
		end
	end

	-- Islands
	local islandById = {}
	for i, isl in c.Islands do
		if isl.order ~= i - 1 then
			err("Islands.%s: order %s should be %d", tostring(isl.id), tostring(isl.order), i - 1)
		end
		islandById[isl.id] = isl
	end
	if not islandById.Home or not islandById.Meadow then
		err("Islands: Home and Meadow are required")
	end
	for _, isl in c.Islands do
		local o, b = isl.origin, isl.bounds
		if type(o) ~= "table" or type(b) ~= "table" or type(isl.cellSize) ~= "number" then
			err("Islands.%s: needs origin, cellSize and bounds", tostring(isl.id))
		else
			for _, axis in { "x", "y", "z" } do
				if not (b.min[axis] < b.max[axis]) then
					err("Islands.%s: bounds.min.%s must be below bounds.max.%s", isl.id, axis, axis)
				end
			end
			if isl.id ~= "Home" then
				local span = isl.cellSize * 5
				if not (b.min.x <= o.x and o.x + span <= b.max.x and b.min.z <= o.z and o.z + span <= b.max.z
					and b.min.y < o.y and o.y < b.max.y) then
					err("Islands.%s: bounds must contain the 5 x 5 stage grid", isl.id)
				end
			end
		end
		if not LIGHTING_PRESETS[isl.lightingPreset] then
			err("Islands.%s: unknown lightingPreset %s", tostring(isl.id), tostring(isl.lightingPreset))
		end
		if isl.opensAt ~= nil and type(isl.opensAt) ~= "number" then
			err("Islands.%s: opensAt must be a number or nil", tostring(isl.id))
		end
	end
	-- Island grids must not overlap each other or the hub (world spec 3.2).
	for i = 1, #c.Islands do
		for j = i + 1, #c.Islands do
			local a, b = c.Islands[i], c.Islands[j]
			if type(a.bounds) == "table" and type(b.bounds) == "table" then
				local ax0, az0 = a.origin.x, a.origin.z
				local ax1, az1 = ax0 + a.cellSize * (if a.id == "Home" then 3 else 5), az0 + a.cellSize * (if a.id == "Home" then 3 else 5)
				local bx0, bz0 = b.origin.x, b.origin.z
				local bx1, bz1 = bx0 + b.cellSize * (if b.id == "Home" then 3 else 5), bz0 + b.cellSize * (if b.id == "Home" then 3 else 5)
				if ax0 < bx1 and bx0 < ax1 and az0 < bz1 and bz0 < az1 then
					err("Islands: %s and %s overlap", a.id, b.id)
				end
			end
		end
	end

	-- Creatures
	local ids = {}
	local perIslandRarities: { [string]: { [string]: number } } = {}
	local mythic, secret = 0, 0
	for _, cr in c.Creatures do
		if ids[cr.id] then
			err("Creatures: duplicate id %s", cr.id)
		end
		ids[cr.id] = true
		local r = rarityById[cr.rarity]
		if not r then
			err("Creatures.%s: unknown rarity %s", cr.id, tostring(cr.rarity))
			continue
		end
		if r.rank <= 5 then
			if not cr.island or not islandById[cr.island] or cr.island == "Home" then
				err("Creatures.%s: Common..Legendary need a real non-Home island", cr.id)
			else
				perIslandRarities[cr.island] = perIslandRarities[cr.island] or {}
				perIslandRarities[cr.island][cr.rarity] = (perIslandRarities[cr.island][cr.rarity] or 0) + 1
			end
		else
			if cr.island ~= nil then
				err("Creatures.%s: Mythic and Secret must have island = nil", cr.id)
			end
			for _, isl in cr.rareIslands or {} do
				if not islandById[isl] or isl == "Home" then
					err("Creatures.%s: rareIslands has unknown island %s", cr.id, tostring(isl))
				end
			end
			if cr.rareStages ~= nil and #cr.rareStages == 0 then
				err("Creatures.%s: rareStages must name a stage, or be left out", cr.id)
			end
			-- Cameron, 10 Dec: Mythic and Secret may be heavily rebuilt from a pack body ("rebuilt:<PackId>"),
			-- never a plain recolour ("pack:<PackId>").
			if cr.source ~= "original" and string.sub(cr.source, 1, 8) ~= "rebuilt:" then
				err("Creatures.%s: Mythic and Secret must be original or rebuilt, never a plain pack recolour", cr.id)
			end
			if r.id == "Mythic" then
				mythic += 1
			else
				secret += 1
			end
		end
		if r.rank <= 5 and cr.rareStages ~= nil then
			err("Creatures.%s: rareStages is for Mythic and Secret only", cr.id)
		end
		if not (cr.incomePerSecond > 0) then
			err("Creatures.%s: incomePerSecond must be > 0", cr.id)
		end
		if not MOVEMENTS[cr.movement] then
			err("Creatures.%s: bad movement %s", cr.id, tostring(cr.movement))
		end
		if type(cr.modelKey) ~= "string" or cr.modelKey == "" then
			err("Creatures.%s: modelKey required", cr.id)
		end
		if type(cr.source) ~= "string" or not (cr.source == "original" or string.sub(cr.source, 1, 5) == "pack:" or string.sub(cr.source, 1, 8) == "rebuilt:") then
			err("Creatures.%s: source must be 'original', 'pack:<Id>' or 'rebuilt:<Id>'", cr.id)
		end
		if string.find(string.lower(cr.displayName), "catching") then
			err("Creatures.%s: display name must not reference the pack", cr.id)
		end
		if not table.find(PET_TRAITS, cr.petTrait) then
			err("Creatures.%s: petTrait must be one of Paint, Coins, Luck, Speed, Reach", cr.id)
		end
	end
	-- Launch: at least 1 Mythic (Ribbon Kite held for post-launch, DECISIONS 10 Dec) and 2 Secrets (Cameron's brief)
	if mythic < 1 then
		err("Creatures: launch needs at least 1 Mythic, found %d", mythic)
	end
	if secret < 2 then
		err("Creatures: launch needs 2 Secret, found %d", secret)
	end
	for _, isl in c.Islands do
		if isl.id ~= "Home" and not perIslandRarities[isl.id] then
			err("Islands.%s: has no creatures", isl.id)
		end
	end
	-- Economy rebase (world spec 4.5): base income is the rarity rung, the same on every island; later
	-- stages pay more through Stage.incomeScale. So every species of a rarity shares one base income,
	-- and the rungs rise strictly with rank.
	local rung: { [string]: number } = {}
	for _, cr in c.Creatures do
		if rarityById[cr.rarity] then
			if rung[cr.rarity] == nil then
				rung[cr.rarity] = cr.incomePerSecond
			elseif cr.rareStages ~= nil and cr.incomePerSecond < rung[cr.rarity] then
				-- a summit-only prize on an early island may earn less than its rarity, so it cannot skip the next island
				continue
			elseif rung[cr.rarity] ~= cr.incomePerSecond then
				err("Creatures.%s: incomePerSecond %s differs from other %s species (%s)", cr.id,
					tostring(cr.incomePerSecond), cr.rarity, tostring(rung[cr.rarity]))
			end
		end
	end
	local lastRung = 0
	for _, rid in RARITY_IDS do
		local v = rung[rid]
		if v ~= nil then
			if not (v > lastRung) then
				err("Creatures: %s base income must be above the rarity below it", rid)
			end
			lastRung = v
		end
	end

	-- Upgrades
	local upgradeSeen = {}
	for _, u in c.Upgrades do
		upgradeSeen[u.id] = true
		if not (u.maxLevel >= 2 and u.costBase > 0 and u.costGrowth > 1 and u.perLevel > 0) then
			err("Upgrades.%s: needs maxLevel >= 2, costBase > 0, costGrowth > 1, perLevel > 0", tostring(u.id))
		end
		if u.valueGrowth ~= nil and not (type(u.valueGrowth) == "number" and u.valueGrowth > 1 and u.valueGrowth <= 2) then
			err("Upgrades.%s: valueGrowth must be in (1, 2]", tostring(u.id))
		end
	end
	for _, id in UPGRADE_IDS do
		if not upgradeSeen[id] then
			err("Upgrades: missing %s", id)
		end
	end
	for _, isl in c.Islands do
		local lvl = isl.unlock.blasterRangeLevel
		if lvl then
			local range = nil
			for _, u in c.Upgrades do
				if u.id == "BlasterRange" then
					range = u
				end
			end
			if range and lvl > range.maxLevel then
				err("Islands.%s: needs BlasterRange %d but max is %d", isl.id, lvl, range.maxLevel)
			end
		end
	end

	-- Eggs
	local eggIds = {}
	for _, e in c.Eggs.Eggs do
		eggIds[e.id] = true
		if not islandById[e.island] then
			err("Eggs.%s: unknown island %s", e.id, tostring(e.island))
		end
		if e.minRarity and not rarityById[e.minRarity] then
			err("Eggs.%s: unknown minRarity", e.id)
		end
		if not (e.price > 0 and e.luckBonus >= 1) then
			err("Eggs.%s: price > 0 and luckBonus >= 1", e.id)
		end
	end
	local hatch = c.Eggs.Hatch
	if hatch ~= nil and not (type(hatch.multiCount) == "number" and type(hatch.maxPerBuy) == "number" and hatch.multiCount >= 1
		and hatch.maxPerBuy >= hatch.multiCount and hatch.maxPerBuy <= 20 and hatch.multiCount == math.floor(hatch.multiCount)
		and hatch.maxPerBuy == math.floor(hatch.maxPerBuy)) then
		err("Eggs.Hatch: whole numbers, 1 <= multiCount <= maxPerBuy <= 20")
	end
	if #c.Eggs.Shop.stockPerSlot ~= c.Eggs.Shop.slots then
		err("Eggs.Shop: stockPerSlot length must equal slots")
	end
	local stageById: { [string]: any } = {}
	for _, st in c.Stages or {} do
		stageById[st.id] = st
	end
	local stageEggIds: { [string]: any } = {}
	for _, e in c.Eggs.StageEggs or {} do
		if eggIds[e.id] or stageEggIds[e.id] then
			err("Eggs.StageEggs: duplicate egg id %s", tostring(e.id))
		end
		stageEggIds[e.id] = e
		local st = stageById[e.stageId]
		if not st then
			err("Eggs.StageEggs.%s: unknown stage %s", tostring(e.id), tostring(e.stageId))
		else
			if e.island ~= st.island then
				err("Eggs.StageEggs.%s: island must be its stage's island", e.id)
			end
			if st.eggId ~= e.id then
				err("Eggs.StageEggs.%s: stage %s must list it as eggId", e.id, st.id)
			end
			local coins = 0
			for _, g in st.gate do
				if g.kind == "Coins" then
					coins = g.amount
				end
			end
			local want = coins * c.Eggs.StageShop.priceGateFraction
			if not (e.price > 0 and math.abs(e.price - want) <= 0.05 * want) then
				err("Eggs.StageEggs.%s: price %s should be about %s (gate x %s)", e.id, tostring(e.price), tostring(want),
					tostring(c.Eggs.StageShop.priceGateFraction))
			end
		end
		if not (type(e.luckBonus) == "number" and e.luckBonus >= 1) then
			err("Eggs.StageEggs.%s: luckBonus >= 1", tostring(e.id))
		end
	end

	-- Economy
	local e = c.Economy
	if #e.dailyGift ~= 7 then
		err("Economy.dailyGift: need 7 days")
	end
	for day, g in e.dailyGift do
		if g.kind == "Egg" and not eggIds[g.eggId] then
			err("Economy.dailyGift day %d: unknown egg %s", day, tostring(g.eggId))
		elseif g.kind ~= "Egg" and g.kind ~= "Coins" and g.kind ~= "LuckBoost" then
			err("Economy.dailyGift day %d: unknown kind %s", day, tostring(g.kind))
		end
	end
	for rid in e.flock.rarityWeights do
		if not rarityById[rid] then
			err("Economy.flock.rarityWeights: unknown rarity %s", rid)
		end
	end
	if #e.paintColours < 8 then
		err("Economy.paintColours: need 8 (one per player)")
	end
	if e.offers.minMinutesPlayed < 8 then
		err("Economy.offers: plan says no offer before ~8 minutes")
	end
	-- 12 Dec economy rework
	local reb = e.rebirth
	if reb.costSchedule ~= nil then
		local last = 0
		for i, v in reb.costSchedule do
			if not (type(v) == "number" and v > last) then
				err("Economy.rebirth.costSchedule[%d] must rise", i)
			end
			last = v
		end
		if not (type(reb.endgameGrowth) == "number" and reb.endgameGrowth > 1) then
			err("Economy.rebirth.endgameGrowth must be > 1")
		end
	end
	if reb.multiplierGrowth ~= nil and not (type(reb.multiplierGrowth) == "number" and reb.multiplierGrowth > 1) then
		err("Economy.rebirth.multiplierGrowth must be > 1")
	end
	local perkIds: { [string]: boolean } = {}
	for _, p in reb.perks or {} do
		if perkIds[p.id] then
			err("Economy.rebirth.perks: duplicate %s", tostring(p.id))
		end
		perkIds[p.id] = true
		if not (type(p.perLevel) == "number" and p.perLevel > 0 and type(p.maxLevel) == "number" and p.maxLevel >= 1) then
			err("Economy.rebirth.perks.%s: perLevel > 0 and maxLevel >= 1", tostring(p.id))
		end
	end
	if reb.defaultPerk ~= nil and not perkIds[reb.defaultPerk] then
		err("Economy.rebirth.defaultPerk %s is not a perk", tostring(reb.defaultPerk))
	end
	local upgradeIds: { [string]: boolean } = {}
	for _, u in c.Upgrades do
		upgradeIds[u.id] = true
	end
	for _, id in reb.keepUpgrades or {} do
		if not upgradeIds[id] then
			err("Economy.rebirth.keepUpgrades: unknown upgrade %s", tostring(id))
		end
	end
	local ch = e.chest
	if ch.gateFractionFirst ~= nil then
		if not (ch.gateFractionFirst > 0 and ch.gateFractionLast >= ch.gateFractionFirst and ch.gateFractionLast < 1) then
			err("Economy.chest: 0 < gateFractionFirst <= gateFractionLast < 1")
		end
	end
	if e.index ~= nil then
		if not (type(e.index.milestoneEvery) == "number" and e.index.milestoneEvery >= 1) then
			err("Economy.index.milestoneEvery >= 1")
		end
		for i, r in e.index.milestoneRewards or {} do
			if r.kind ~= "Coins" and r.kind ~= "LuckBoost" and r.kind ~= "PetXp" then
				err("Economy.index.milestoneRewards[%d]: kind must be Coins, LuckBoost or PetXp", i)
			end
		end
		if #(e.index.milestoneRewards or {}) == 0 then
			err("Economy.index.milestoneRewards: need at least one")
		end
	end
	if e.spawn ~= nil then
		local sp = e.spawn
		if not (sp.maxAliveCap >= 12 and sp.extraAlivePerPlayer >= 0 and sp.respawnSpeedupPerPlayer >= 0 and sp.minRespawnSeconds > 0) then
			err("Economy.spawn: maxAliveCap >= 12, non-negative scaling, minRespawnSeconds > 0")
		end
	end

	-- Products
	local productIds = {}
	for _, p in c.Products do
		if productIds[p.id] then
			err("Products: duplicate %s", p.id)
		end
		productIds[p.id] = true
		if p.kind ~= "Pass" and p.kind ~= "Product" then
			err("Products.%s: bad kind", p.id)
		end
		if not (p.priceRobux > 0 and type(p.robloxId) == "number") then
			err("Products.%s: priceRobux > 0 and numeric robloxId", p.id)
		end
	end

	-- robux12 store (absent in configs built before it)
	if (c :: any).Store ~= nil then
		Schema.validateStore((c :: any).Store, (c :: any).StoreAnimals, c.Products, c.Creatures, c.Islands, err)
	end

	-- Badges
	local badgeIds: { [string]: boolean } = {}
	for _, b in c.Badges or {} do
		if badgeIds[b.id] then
			err("Badges: duplicate %s", tostring(b.id))
		end
		badgeIds[b.id] = true
		if type(b.robloxId) ~= "number" then
			err("Badges.%s: numeric robloxId", tostring(b.id))
		end
	end

	-- Pets
	local pets = c.Pets
	if type(pets) ~= "table" then
		err("Pets: missing")
	else
		for _, rid in RARITY_IDS do
			if not (type(pets.traitBase[rid]) == "number" and pets.traitBase[rid] > 0) then
				err("Pets.traitBase: needs %s > 0", rid)
			end
			if not (type(pets.heightCap[rid]) == "number" and pets.heightCap[rid] > 0) then
				err("Pets.heightCap: needs %s > 0", rid)
			end
		end
		for i = 2, #RARITY_IDS do
			if (pets.traitBase[RARITY_IDS[i]] or 0) <= (pets.traitBase[RARITY_IDS[i - 1]] or 0) then
				err("Pets.traitBase: must rise with rarity (%s)", RARITY_IDS[i])
			end
		end
		for _, f in c.Finishes do
			if not (type(pets.finishMultiplier[f.id]) == "number" and pets.finishMultiplier[f.id] >= 1) then
				err("Pets.finishMultiplier: needs %s >= 1", f.id)
			end
		end
		for _, trait in PET_TRAITS do
			if not (type(pets.caps[trait]) == "number" and pets.caps[trait] > 0) then
				err("Pets.caps: needs %s > 0", trait)
			end
			if not table.find(pets.traits, trait) then
				err("Pets.traits: missing %s", trait)
			end
		end
		if not (pets.maxLevel >= 2 and pets.levelBonus > 0 and pets.xpBase > 0 and pets.xpStep >= 0) then
			err("Pets: maxLevel >= 2, levelBonus > 0, xpBase > 0, xpStep >= 0")
		end
		if pets.slotsMax ~= PET_SLOT_REWARDS then
			err("Pets.slotsMax: expected %d (one per PetSlot stage reward)", PET_SLOT_REWARDS)
		end
		local pass = nil
		for _, p in c.Products do
			if p.id == pets.passProductId then
				pass = p
			end
		end
		if not pass or pass.kind ~= "Pass" then
			err("Pets.passProductId: %s must be a Pass in Products", tostring(pets.passProductId))
		end
	end

	-- Stages (world spec 8.2)
	local stages = c.Stages
	if type(stages) ~= "table" then
		err("Stages: missing")
		return errors
	end
	local creatureById: { [string]: any } = {}
	for _, cr in c.Creatures do
		creatureById[cr.id] = cr
	end
	local upgradeById: { [string]: any } = {}
	for _, u in c.Upgrades do
		upgradeById[u.id] = u
	end
	local econStage = c.Economy.stage or { incomeGrowth = 1.16, toughnessGrowth = 1.05 }
	if #stages ~= #STAGE_ISLANDS * STAGES_PER_ISLAND then
		err("Stages: expected %d, got %d", #STAGE_ISLANDS * STAGES_PER_ISLAND, #stages)
	end
	local seenStage: { [string]: boolean } = {}
	local lastCoins = 0
	local petSlots = 0
	local rebirthsNeeded = 0
	for i, st in stages do
		local sid = tostring(st.id)
		if seenStage[sid] then
			err("Stages: duplicate id %s", sid)
		end
		seenStage[sid] = true
		if st.order ~= i then
			err("Stages.%s: order %s should be %d (list is in unlock order, no gaps)", sid, tostring(st.order), i)
		end
		local wantIsland = STAGE_ISLANDS[math.floor((i - 1) / STAGES_PER_ISLAND) + 1]
		local wantIndex = (i - 1) % STAGES_PER_ISLAND + 1
		if st.island ~= wantIsland or st.index ~= wantIndex then
			err("Stages.%s: expected island %s index %d", sid, tostring(wantIsland), wantIndex)
		end
		if sid ~= string.format("%s_%02d", tostring(st.island), tonumber(st.index) or 0) then
			err("Stages.%s: id must be <island>_<NN>", sid)
		end
		if not islandById[st.island] then
			err("Stages.%s: unknown island %s", sid, tostring(st.island))
		end
		if type(st.displayName) ~= "string" or st.displayName == "" then
			err("Stages.%s: displayName required", sid)
		end
		local band = string.sub("ABCDE", math.floor((wantIndex - 1) / 4) + 1, math.floor((wantIndex - 1) / 4) + 1)
		local wantPalette = string.format("%s_%s%s", wantIsland, band, if wantIndex % 2 == 0 then "b" else "")
		if type(st.palette) ~= "string" or not string.match(st.palette, "^%a+_[A-E]b?$") then
			err("Stages.%s: palette %s is not a PaletteId", sid, tostring(st.palette))
		elseif st.palette ~= wantPalette then
			err("Stages.%s: palette %s should be %s (band and odd/even rule)", sid, st.palette, wantPalette)
		end
		if type(st.cell) ~= "table" or not (st.cell.col >= 0 and st.cell.col <= 4 and st.cell.row >= 0 and st.cell.row <= 4) then
			err("Stages.%s: cell must be inside the 5 x 5 grid", sid)
		end
		if type(st.floorY) ~= "number" or st.floorY < 0 then
			err("Stages.%s: floorY must be a number >= 0", sid)
		end
		if not (type(st.maxAlive) == "number" and st.maxAlive >= 8 and st.maxAlive <= 12) then
			err("Stages.%s: maxAlive must be 8..12", sid)
		end
		if not (type(st.respawnSeconds) == "number" and st.respawnSeconds > 0) then
			err("Stages.%s: respawnSeconds > 0", sid)
		end
		-- 12 Dec: x islandIncomeStep at every new island (island 1 = x1).
		local step = (econStage.islandIncomeStep or 1) ^ math.floor((i - 1) / STAGES_PER_ISLAND)
		if not relClose(st.incomeScale, econStage.incomeGrowth ^ (i - 1) * step, 1e-6) then
			err("Stages.%s: incomeScale must be %s ^ %d x %s", sid, tostring(econStage.incomeGrowth), i - 1, tostring(step))
		end
		if st.finishLuck ~= nil and not (type(st.finishLuck) == "number" and st.finishLuck >= 1 and st.finishLuck <= 10) then
			err("Stages.%s: finishLuck must be 1..10", sid)
		end
		-- Pass 4: toughness is folded from Config.Rebalance.gates (Meadow_01 = 1) and always rises.
		local rebGate = if type(c.Rebalance) == "table" and i > 1 then c.Rebalance.gates[i - 1] else nil
		local wantTough = if i == 1 then 1 elseif rebGate ~= nil then rebGate.toughness else nil
		if wantTough ~= nil and not relClose(st.toughness, wantTough, 1e-6) then
			err("Stages.%s: toughness must be %s (Config.Rebalance.gates)", sid, tostring(wantTough))
		end
		if i > 1 and not (type(st.toughness) == "number" and st.toughness > stages[i - 1].toughness) then
			err("Stages.%s: toughness must rise with order", sid)
		end
		-- The PlayerLevel requirement is exactly the one Rebalance asks for (none where it asks for none).
		local wantLevel = if rebGate ~= nil then rebGate.playerLevel else nil
		local gotLevel = nil
		for _, g in if type(st.gate) == "table" then st.gate else {} do
			if g.kind == "PlayerLevel" then
				gotLevel = g.level
			end
		end
		if c.Rebalance ~= nil and gotLevel ~= wantLevel then
			err("Stages.%s: PlayerLevel requirement %s should be %s (Config.Rebalance.gates)", sid, tostring(gotLevel), tostring(wantLevel))
		end
		if not (type(st.reachMinutes) == "number" and st.reachMinutes >= 0) then
			err("Stages.%s: reachMinutes >= 0", sid)
		end

		-- species and weights
		local stageRarities: { [string]: boolean } = {}
		if type(st.species) ~= "table" or #st.species == 0 then
			err("Stages.%s: needs species", sid)
		end
		for _, cid in st.species or {} do
			local cr = creatureById[cid]
			if not cr then
				err("Stages.%s: unknown species %s", sid, tostring(cid))
			elseif cr.island ~= st.island then
				err("Stages.%s: species %s belongs to %s", sid, cid, tostring(cr.island))
			elseif not SPECIES_RARITIES[cr.rarity] then
				err("Stages.%s: species %s must be Common..Legendary", sid, cid)
			else
				stageRarities[cr.rarity] = true
			end
		end
		for rid, w in st.rarityWeights or {} do
			if not stageRarities[rid] then
				err("Stages.%s: rarityWeights.%s has no species on this stage", sid, rid)
			end
			if not (type(w) == "number" and w > 0) then
				err("Stages.%s: rarityWeights.%s must be > 0", sid, rid)
			end
		end
		for rid in stageRarities do
			if (st.rarityWeights or {})[rid] == nil then
				err("Stages.%s: species of rarity %s can never spawn (no weight)", sid, rid)
			end
		end
		-- Pass 4: the weights ARE the island band's row (Config.RarityTables) for the rarities on the stage, and no
		-- species sits above the band's ceiling: higher islands and later bands always give the better creatures.
		local bands = if type(c.RarityTables) == "table" then c.RarityTables.bands[st.island] else nil
		local band = if bands ~= nil then bands[math.clamp(math.floor((st.index - 1) / 5) + 1, 1, 4)] else nil
		if band ~= nil then
			for rid in stageRarities do
				local want = band.weights[rid]
				if not (type(want) == "number" and want > 0) then
					err("Stages.%s: %s species are above what band %s of %s can give", sid, rid, tostring(math.floor((st.index - 1) / 5) + 1), st.island)
				elseif (st.rarityWeights or {})[rid] ~= want then
					err("Stages.%s: rarityWeights.%s should be %s (Config.RarityTables)", sid, rid, tostring(want))
				end
			end
		end
		if st.spotlight ~= nil and not table.find(st.species, st.spotlight) then
			err("Stages.%s: spotlight %s is not in species", sid, tostring(st.spotlight))
		end

		-- mechanics
		local mech: { [string]: boolean } = {}
		for _, m in st.mechanics or {} do
			if not MECHANICS[m] then
				err("Stages.%s: unknown mechanic %s", sid, tostring(m))
			end
			mech[m] = true
		end
		if not mech.Chest then
			err("Stages.%s: every stage has a Chest", sid)
		end
		if (st.spotlight ~= nil) ~= (mech.Spotlight == true) then
			err("Stages.%s: Spotlight mechanic and spotlight field must go together", sid)
		end
		if (wantIndex == 10 or wantIndex == 20) ~= (mech.Alpha == true) then
			err("Stages.%s: Alpha belongs on stages 10 and 20 only", sid)
		end
		if (wantIndex == STAGES_PER_ISLAND) ~= (mech.Summit == true) then
			err("Stages.%s: Summit belongs on stage 20 only", sid)
		end
		local outpost = wantIndex == 1 or wantIndex % 5 == 0
		if outpost ~= (mech.Outpost == true) then
			err("Stages.%s: Outpost belongs on stages 1, 5, 10, 15 and 20", sid)
		end
		-- Meadow_01 is a waypoint-only outpost (the hub stands are next door); every other outpost has an altar.
		local wantsEgg = outpost and sid ~= "Meadow_01"
		if wantsEgg and st.eggId == nil then
			err("Stages.%s: Outpost needs an eggId", sid)
		elseif not wantsEgg and st.eggId ~= nil then
			err("Stages.%s: eggId only on Outpost stages", sid)
		end
		if st.eggId ~= nil and not eggIds[st.eggId] and not stageEggIds[st.eggId] then
			err("Stages.%s: unknown eggId %s", sid, tostring(st.eggId))
		end
		if st.lighting ~= nil then
			local l = st.lighting
			if l.saturationAdd ~= nil and math.abs(l.saturationAdd) > 0.1 + 1e-9 then
				err("Stages.%s: lighting.saturationAdd outside +-0.1", sid)
			end
			if l.atmosphereDensityAdd ~= nil and math.abs(l.atmosphereDensityAdd) > 0.1 + 1e-9 then
				err("Stages.%s: lighting.atmosphereDensityAdd outside +-0.1", sid)
			end
			if l.clockTime ~= nil and not (l.clockTime >= 0 and l.clockTime < 24) then
				err("Stages.%s: lighting.clockTime must be 0..24", sid)
			end
		end

		-- gate
		if type(st.gate) ~= "table" then
			err("Stages.%s: gate must be a list", sid)
			continue
		end
		if i == 1 and #st.gate ~= 0 then
			err("Stages.%s: the first stage has no gate", sid)
		elseif i > 1 and #st.gate == 0 then
			err("Stages.%s: needs a gate", sid)
		end
		local coins = nil
		local needsRebirth = false
		for _, g in st.gate do
			if g.kind == "Rebirths" then
				needsRebirth = true
			end
		end
		for _, g in st.gate do
			if not GATE_KINDS[g.kind] then
				err("Stages.%s: unknown gate kind %s", sid, tostring(g.kind))
			elseif g.kind == "Coins" then
				if coins ~= nil then
					err("Stages.%s: one Coins requirement at most", sid)
				end
				coins = g.amount
				if not (type(g.amount) == "number" and g.amount > 0 and g.amount == math.floor(g.amount)) then
					err("Stages.%s: Coins amount must be a whole number > 0", sid)
				end
			elseif g.kind == "Tames" or g.kind == "Rebirths" then
				if not (type(g.count) == "number" and g.count >= 1) then
					err("Stages.%s: %s count >= 1", sid, g.kind)
				end
				if g.kind == "Rebirths" then
					rebirthsNeeded = math.max(rebirthsNeeded, g.count)
				end
			elseif g.kind == "IndexSpecies" then
				if not islandById[g.islandId] or g.islandId == "Home" then
					err("Stages.%s: IndexSpecies needs a real island", sid)
				end
				-- Only species that spawn on earlier stages can be collected before this gate.
				local reachable: { [string]: boolean } = {}
				local n = 0
				for j = 1, i - 1 do
					for _, cid in stages[j].species or {} do
						local cr = creatureById[cid]
						if cr and cr.island == g.islandId and not reachable[cid] then
							reachable[cid] = true
							n += 1
						end
					end
				end
				if not (type(g.count) == "number" and g.count >= 1 and g.count <= n) then
					err("Stages.%s: IndexSpecies %s %s but only %d can be found before this stage", sid,
						tostring(g.islandId), tostring(g.count), n)
				end
			elseif g.kind == "PlayerLevel" then
				local cap = if type(c.Progression) == "table" then c.Progression.levelCap else 100
				if not (type(g.level) == "number" and g.level >= 2 and g.level <= cap and g.level == math.floor(g.level)) then
					err("Stages.%s: PlayerLevel level must be a whole number 2..%d", sid, cap)
				end
			elseif g.kind == "Upgrade" then
				local u = upgradeById[g.upgradeId]
				if not u then
					err("Stages.%s: unknown upgrade %s", sid, tostring(g.upgradeId))
				elseif not (type(g.level) == "number" and g.level >= 2 and g.level <= u.maxLevel) then
					err("Stages.%s: Upgrade %s level must be 2..%d", sid, g.upgradeId, u.maxLevel)
				end
			end
		end
		if i > 1 then
			if coins == nil then
				err("Stages.%s: every gate after the first costs coins", sid)
			elseif needsRebirth then
				-- A gate that needs a rebirth may be cheaper: the rebirth has just reset coins (Economy, 12 Dec).
				-- It is the one exception; the stage after it must again be above every gate before it.
				if coins <= 0 then
					err("Stages.%s: gate coins must be > 0", sid)
				end
			elseif coins <= lastCoins then
				err("Stages.%s: gate coins %s must be above the previous stage's %s", sid, tostring(coins), tostring(lastCoins))
			else
				lastCoins = coins
			end
		end

		-- first-entry rewards
		if type(st.firstEntry) ~= "table" or #st.firstEntry == 0 then
			err("Stages.%s: needs at least one firstEntry reward", sid)
		end
		for _, r in st.firstEntry or {} do
			if not REWARD_KINDS[r.kind] then
				err("Stages.%s: unknown firstEntry kind %s", sid, tostring(r.kind))
			elseif r.kind == "Coins" then
				if not (type(r.incomeSeconds) == "number" and r.incomeSeconds > 0 and type(r.min) == "number" and r.min >= 0) then
					err("Stages.%s: Coins reward needs incomeSeconds > 0 and min >= 0", sid)
				end
				if r.gateFraction ~= nil and not (type(r.gateFraction) == "number" and r.gateFraction > 0 and r.gateFraction < 1) then
					err("Stages.%s: Coins gateFraction must be in (0, 1)", sid)
				end
			elseif r.kind == "PetXp" then
				if not (type(r.amount) == "number" and r.amount > 0 and r.amount == math.floor(r.amount)) then
					err("Stages.%s: PetXp amount must be a whole number > 0", sid)
				end
			elseif r.kind == "Egg" then
				if not eggIds[r.eggId] and not stageEggIds[r.eggId] then
					err("Stages.%s: Egg reward has unknown eggId %s", sid, tostring(r.eggId))
				end
			elseif r.kind == "LuckBoost" then
				if not (type(r.minutes) == "number" and r.minutes > 0) then
					err("Stages.%s: LuckBoost minutes > 0", sid)
				end
			elseif r.kind == "PetSlot" then
				petSlots += 1
			elseif r.kind == "Alpha" then
				if not table.find(st.species, r.creatureId) then
					err("Stages.%s: Alpha %s must be one of the stage's species", sid, tostring(r.creatureId))
				end
				if not mech.Alpha then
					err("Stages.%s: Alpha reward needs the Alpha mechanic", sid)
				end
			elseif r.kind == "Badge" then
				if not badgeIds[r.badgeKey] then
					err("Stages.%s: unknown badgeKey %s", sid, tostring(r.badgeKey))
				end
			end
		end
	end
	if petSlots ~= PET_SLOT_REWARDS then
		err("Stages: firstEntry must grant exactly %d PetSlot rewards, found %d", PET_SLOT_REWARDS, petSlots)
	end
	if type(pets) == "table" and petSlots ~= pets.slotsMax then
		err("Stages: PetSlot rewards (%d) must equal Pets.slotsMax (%s)", petSlots, tostring(pets.slotsMax))
	end
	-- Stage-locked species (Creature.rareStages): each named stage exists and can really roll that rarity, either
	-- from its band or from its own rareOdds. rareOdds with no such species would do nothing, so it is an error.
	local stageOf: { [string]: any } = {}
	for _, st in stages do
		stageOf[st.id] = st
	end
	local lockedAt: { [string]: boolean } = {}
	for _, cr in c.Creatures do
		for _, sid in cr.rareStages or {} do
			local st = stageOf[sid]
			if st == nil then
				err("Creatures.%s: rareStages has unknown stage %s", cr.id, tostring(sid))
				continue
			end
			local key = if cr.rarity == "Secret" then "secretOneIn" else "mythicOneIn"
			lockedAt[sid .. ":" .. key] = true
			local bands = if type(c.RarityTables) == "table" then c.RarityTables.bands[st.island] else nil
			local band = if bands ~= nil then bands[math.clamp(math.floor((st.index - 1) / 5) + 1, 1, 4)] else nil
			if band ~= nil then
				local fromBand = band[key] > 0 and P4_RANK[band.ceiling] >= P4_RANK[cr.rarity]
				if not fromBand and not (st.rareOdds ~= nil and (st.rareOdds[key] or 0) > 0) then
					err("Creatures.%s: %s can never roll a %s", cr.id, sid, cr.rarity)
				end
			end
		end
	end
	for _, st in stages do
		if st.rareOdds ~= nil then
			for _, key in { "mythicOneIn", "secretOneIn" } do
				local n = st.rareOdds[key]
				if type(n) ~= "number" or (n ~= 0 and n < 1000) then
					err("Stages.%s: rareOdds.%s must be 0 or at least 1000", st.id, key)
				elseif n > 0 and not lockedAt[st.id .. ":" .. key] then
					err("Stages.%s: rareOdds.%s has no stage-locked species to give", st.id, key)
				end
			end
		end
	end
	-- Every species Common..Legendary of a stage island spawns on at least one stage.
	for _, cr in c.Creatures do
		if SPECIES_RARITIES[cr.rarity] and cr.island ~= nil then
			local found = false
			for _, st in stages do
				if table.find(st.species or {}, cr.id) then
					found = true
					break
				end
			end
			if not found then
				err("Creatures.%s: spawns on no stage", cr.id)
			end
		end
	end
	-- Rebirth must be reachable before the stage that needs it.
	local minStage = c.Economy.rebirth.minHighestStage
	if rebirthsNeeded > 0 and type(minStage) == "number" then
		for _, st in stages do
			for _, g in st.gate do
				if g.kind == "Rebirths" and st.order <= minStage then
					err("Stages.%s: needs a rebirth but rebirth opens at stage %d", st.id, minStage)
				end
			end
		end
	end

	-- Quests (12 Dec)
	local q: any = c.Quests
	if q ~= nil then
		if not (type(q.slots) == "number" and q.slots >= 1 and q.slots <= 6) then
			err("Quests.slots must be 1..6")
		end
		if not (type(q.dailyClaimCap) == "number" and q.dailyClaimCap >= q.slots) then
			err("Quests.dailyClaimCap must be at least slots")
		end
		local kinds = { Tame = true, Chest = true, EquipPet = true, EarnCoins = true, VisitStage = true, PetLevel = true, Alpha = true }
		local needs = { chest = true, equip = true, income = true, visit = true, species = true, levelable = true, alpha = true }
		local seenQ: { [string]: boolean } = {}
		for _, d in q.pool do
			if seenQ[d.id] then
				err("Quests.pool: duplicate id %s", tostring(d.id))
			end
			seenQ[d.id] = true
			if not kinds[d.kind] then
				err("Quests.%s: unknown kind %s", tostring(d.id), tostring(d.kind))
			end
			local tier = q.tiers[d.tier]
			-- Pass 4: 4 / 6 / 9 percent of the next gate (design 9.3); the old floor of 8 percent is gone.
			if tier == nil or not (tier.fraction >= 0.03 and tier.fraction <= 0.15) then
				err("Quests.%s: tier %s must exist with a coin fraction of 3 to 15 percent", tostring(d.id), tostring(d.tier))
			end
			if not (type(d.weight) == "number" and d.weight > 0) then
				err("Quests.%s: weight must be > 0", tostring(d.id))
			end
			if d.needs ~= nil and not needs[d.needs] then
				err("Quests.%s: unknown needs %s", tostring(d.id), tostring(d.needs))
			end
			if d.coinsFraction == nil and not (d.target and d.target.min >= 1 and d.target.max >= d.target.min) then
				err("Quests.%s: needs target { min, max } or coinsFraction", tostring(d.id))
			end
		end
		if q.petXpBonus == nil or q.petXpBonus.easy == nil or q.petXpBonus.medium == nil or q.petXpBonus.hard == nil then
			err("Quests.petXpBonus needs easy, medium and hard")
		end
	end

	-- Pass 4 (absent in configs built before it)
	if c.Combat ~= nil or c.Rebalance ~= nil or c.StatTree ~= nil then
		Schema.validatePass4(c, err)
	end

	-- Pass 9 reward budget (absent in configs built before it)
	if c.EconBudget ~= nil then
		Schema.validateEconBudget(c.EconBudget, err)
	end

	-- Pass 10 first session (absent in configs built before it)
	if (c :: any).FirstSession ~= nil then
		local ret = (c :: any).Retention
		Schema.validateFirstSession((c :: any).FirstSession, c.Finishes, if ret and ret.nest then ret.nest.tiers else nil, c.Eggs and (c.Eggs :: any).Eggs, err)
	end

	-- Sessions (pass 9, absent in configs built before it)
	if c.Sessions ~= nil then
		Schema.validateSessions(c.Sessions, c.Products, err)
	end

	-- Pass 9 game feel: Combat.combo and the feel numbers (absent in configs built before it)
	if c.Combat ~= nil and (c.Combat :: any).combo ~= nil then
		Schema.validateFeel9(c.Combat, err)
	end

	-- Pass 9 achievements (absent in configs built before it)
	if (c :: any).Achievements ~= nil then
		Schema.validateAchievements((c :: any).Achievements, c.Badges, c.Rarities, err)
	end

	-- Movement (absent in configs built before it)
	if c.PlotDecor ~= nil then
		local penMax: number? = nil
		for _, u in c.Upgrades or {} do
			if u.id == "PenSpace" then
				penMax = u.maxLevel
			end
		end
		Schema.validatePlotDecor(c.PlotDecor, penMax, err)
	end
	if c.Movement ~= nil then
		Schema.validateMovement(c.Movement, if c.Pets and c.Pets.caps then c.Pets.caps.Speed else nil, err)
	end
	-- Perf (absent in configs built before it)
	if c.Perf ~= nil then
		Schema.validatePerf(c.Perf, err)
	end

	-- Sounds (pass 9; absent in configs built before it)
	if c.Sounds ~= nil then
		Schema.validateSounds(c.Sounds, err)
	end

	-- Pass 9 blasters (absent in configs built before them)
	if (c :: any).Blasters ~= nil then
		Schema.validateBlasters((c :: any).Blasters, #(c.Stages or {}), c.Combat, err)
	end

	-- Pass 9 boosts and codes (absent in configs built before them)
	if c.Boosts ~= nil then
		local eggIds: { [string]: boolean } = {}
		for _, e in (c.Eggs and c.Eggs.Eggs) or {} do
			eggIds[e.id] = true
		end
		Schema.validateBoosts(c.Boosts, c.Codes, eggIds, err)
	end

	return errors
end

-- Blasters (pass 9, blasters9): ids unique, orders 1..n, W_ kit pieces, unlock stages rising inside the stage
-- list, each tier painting faster than the last, splash within the combat cap, the starter free at stage 1.
-- (Logic/BlasterTiers.check holds the same rules for tests; Schema cannot require it.)
function Schema.validateBlasters(b: any, stageCount: number, combat: any, err: (string, ...any) -> ())
	if type(b) ~= "table" or type(b.tiers) ~= "table" or #b.tiers == 0 then
		err("Blasters: tiers missing")
		return
	end
	local function n(v: any): number
		return if type(v) == "number" and v == v then v else -1
	end
	local ids: { [string]: boolean } = {}
	local byOrder: { [number]: any } = {}
	for _, t in b.tiers do
		if type(t.id) ~= "string" or ids[t.id] then
			err("Blasters: tier id missing or repeated: %s", tostring(t.id))
		else
			ids[t.id] = true
		end
		byOrder[n(t.order)] = t
		if type(t.kitId) ~= "string" or string.sub(t.kitId, 1, 2) ~= "W_" then
			err("Blasters.%s: kitId must be a W_ piece", tostring(t.id))
		end
		if type(t.name) ~= "string" or t.name == "" then
			err("Blasters.%s: name missing", tostring(t.id))
		end
		if not (n(t.paintColour) >= 0 and n(t.paintColour) <= 0xFFFFFF) then
			err("Blasters.%s: paintColour must be 0xRRGGBB", tostring(t.id))
		end
		if not (n(t.unlockStage) >= 1 and n(t.unlockStage) <= stageCount) then
			err("Blasters.%s: unlockStage out of range", tostring(t.id))
		end
		if not (n(t.priceGateShare) >= 0 and n(t.priceGateShare) <= 2) then
			err("Blasters.%s: priceGateShare must be 0..2", tostring(t.id))
		end
		for _, k in { "damage", "fireRate", "splash" } do
			if not (n(t[k]) >= 0 and n(t[k]) <= 3) then
				err("Blasters.%s: %s must be 0..3", tostring(t.id), k)
			end
		end
		local cap = combat and combat.blaster and combat.blaster.targetCaps and combat.blaster.targetCaps.splash
		if type(cap) == "number" and n(t.splash) > cap then
			err("Blasters.%s: splash over Combat.blaster.targetCaps.splash", tostring(t.id))
		end
	end
	for i = 1, #b.tiers do
		local t, p = byOrder[i], byOrder[i - 1]
		if t == nil then
			err("Blasters: orders must run 1..%d", #b.tiers)
		elseif p ~= nil then
			if n(t.unlockStage) <= n(p.unlockStage) then
				err("Blasters.%s: unlockStage must rise tier by tier", tostring(t.id))
			end
			if (1 + n(t.damage)) * (1 + n(t.fireRate)) <= (1 + n(p.damage)) * (1 + n(p.fireRate)) then
				err("Blasters.%s: each tier must paint faster than the last", tostring(t.id))
			end
		end
	end
	local s = byOrder[1]
	if s == nil or s.id ~= b.starter or s.priceGateShare ~= 0 or s.unlockStage ~= 1 then
		err("Blasters.starter must be the free tier 1, open at stage 1")
	end
	if not (n(b.holdScale) > 0 and n(b.holdScale) <= 2) then
		err("Blasters.holdScale must be 0..2")
	end
end

-- Sounds (pass 9): every key has a playable id or a fallback that has one, a known group, sane mix numbers, and
-- every key the moment tables name exists. A typo here would otherwise be a silent moment in game.
local SOUND_GROUPS = { Music = true, SFX = true, UI = true, Ambient = true }
local function soundId(id: any): boolean
	return type(id) == "string" and (string.match(id, "^rbxassetid://%d+$") ~= nil or string.match(id, "^rbxasset://.+") ~= nil)
end
function Schema.validateSounds(s: any, err: (string, ...any) -> ())
	if type(s) ~= "table" or type(s.keys) ~= "table" then
		err("Sounds.keys: missing")
		return
	end
	for key, e in s.keys do
		if type(e) ~= "table" then
			err("Sounds.keys.%s: not a table", tostring(key))
			continue
		end
		if type(e.id) ~= "string" or (e.id ~= "" and not soundId(e.id)) then
			err("Sounds.keys.%s.id: rbxassetid://<n>, rbxasset://... or \"\"", key)
		end
		if e.id == "" and not (type(e.fallback) == "string" and s.keys[e.fallback] and soundId(s.keys[e.fallback].id)) then
			err("Sounds.keys.%s: no id and no playable fallback", key)
		end
		if not SOUND_GROUPS[e.group] then
			err("Sounds.keys.%s.group: Music, SFX, UI or Ambient", key)
		end
		for _, f in { "volume", "trim" } do
			local v = e[f]
			if v ~= nil and (type(v) ~= "number" or v < 0 or v > 1) then
				err("Sounds.keys.%s.%s: 0..1", key, f)
			end
		end
		if e.trim ~= nil and e.trim <= 0 then
			err("Sounds.keys.%s.trim: above 0", key)
		end
		if e.pitch ~= nil and (type(e.pitch) ~= "number" or e.pitch < 0.25 or e.pitch > 3) then
			err("Sounds.keys.%s.pitch: 0.25..3", key)
		end
		if (e.pitchVar or 0) > 0.15 or (e.volVar or 0) > 0.25 then
			err("Sounds.keys.%s: variation stays subtle (pitchVar <= 0.15, volVar <= 0.25)", key)
		end
		if (e.comboStep or 0) * (e.comboMax or 0) > 6 then
			err("Sounds.keys.%s: a combo climbs at most half an octave", key)
		end
		if e.maxActive ~= nil and (type(e.maxActive) ~= "number" or e.maxActive < 1) then
			err("Sounds.keys.%s.maxActive: 1 or more", key)
		end
		if e.cooldown ~= nil and (type(e.cooldown) ~= "number" or e.cooldown < 0 or e.cooldown > 10) then
			err("Sounds.keys.%s.cooldown: 0..10 s", key)
		end
	end
	local function named(where: string, key: any)
		if type(key) ~= "string" or s.keys[key] == nil then
			err("Sounds.%s: unknown key %s", where, tostring(key))
		end
	end
	if type(s.jingle) == "table" then
		named("jingle.key", s.jingle.key)
		for rank, k in s.jingle.stings do
			named("jingle.stings[" .. tostring(rank) .. "]", k)
		end
		if #s.jingle.notes ~= #RARITY_IDS then
			err("Sounds.jingle.notes: one entry per rarity (%d)", #RARITY_IDS)
		end
		for i = 2, #s.jingle.notes do
			if s.jingle.notes[i] < s.jingle.notes[i - 1] then
				err("Sounds.jingle.notes: must not fall as rarity rises")
			end
		end
	else
		err("Sounds.jingle: missing")
	end
	-- the egg hatch reveal is played by name, hatchReveal<Rarity> (UI/HatchModel.revealSound)
	for _, rid in RARITY_IDS do
		if s.keys["hatchReveal" .. rid] == nil then
			err("Sounds.keys.hatchReveal%s: missing (the egg hatch reveal for %s)", rid, rid)
		end
	end
	if type(s.beds) == "table" then
		for island, k in s.beds.byIsland do
			named("beds.byIsland." .. island, k)
		end
	end
	if type(s.waterfall) == "table" then
		named("waterfall.key", s.waterfall.key)
	end
	if type(s.rareSpawn) == "table" then
		named("rareSpawn.key", s.rareSpawn.key)
	end
	for beat, k in s.gateBeats or {} do
		named("gateBeats." .. beat, k)
	end
	for cin, list in s.cues or {} do
		for _, cue in list do
			named("cues." .. cin, cue[2])
		end
	end
	for _, g in s.groups or {} do
		if not SOUND_GROUPS[g] or not s.volumeSetting[g] or not s.groupInstance[g] then
			err("Sounds.groups: %s needs a volumeSetting and a groupInstance", tostring(g))
		end
	end
end

return Schema
