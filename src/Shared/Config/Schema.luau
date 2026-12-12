--!strict
-- Validates the whole config. Pure: takes the config tables as arguments so Lune and Roblox can
-- both run it. Returns a list of error strings (empty = valid). Run by tests/config.spec.luau and
-- by Config/init.luau at server start (errors abort the server in Studio).

local Schema = {}

local RARITY_IDS = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
local UPGRADE_IDS = { "BlasterRange", "FireRate", "PaintStrength", "PenSpace" }
local MOVEMENTS = { Walk = true, Hover = true, Fly = true }
local PET_TRAITS = { "Paint", "Coins", "Luck", "Speed", "Reach" }
local SPECIES_RARITIES = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }
local GATE_KINDS = { Coins = true, Tames = true, IndexSpecies = true, Rebirths = true, Upgrade = true }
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
	Eggs: { Eggs: { any }, Shop: any, StageEggs: { any }, StageShop: any },
	Economy: any,
	Products: { any },
	Stages: { any },
	Pets: any,
	Badges: { any },
	Quests: any?, -- 12 Dec quests (absent in configs built before it)
}

local function relClose(a: number, b: number, tol: number): boolean
	return type(a) == "number" and math.abs(a - b) <= tol * math.max(1, math.abs(b))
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
		for _, banned in { "Gold", "Rainbow", "Shiny", "Diamond", "Huge", "Titanic" } do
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
		if not relClose(st.toughness, econStage.toughnessGrowth ^ (i - 1), 1e-6) then
			err("Stages.%s: toughness must be %s ^ %d", sid, tostring(econStage.toughnessGrowth), i - 1)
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
			if tier == nil or not (tier.fraction >= 0.08 and tier.fraction <= 0.15) then
				err("Quests.%s: tier %s must exist with a coin fraction of 8 to 15 percent", tostring(d.id), tostring(d.tier))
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

	return errors
end

return Schema
