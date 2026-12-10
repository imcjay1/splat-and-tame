--!strict
-- Validates the whole config. Pure: takes the config tables as arguments so Lune and Roblox can
-- both run it. Returns a list of error strings (empty = valid). Run by tests/config.spec.luau and
-- by Config/init.luau at server start (errors abort the server in Studio).

local Schema = {}

local RARITY_IDS = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
local UPGRADE_IDS = { "BlasterRange", "FireRate", "PaintStrength", "PenSpace" }
local MOVEMENTS = { Walk = true, Hover = true, Fly = true }

export type Config = {
	Rarities: { any },
	Finishes: { any },
	Creatures: { any },
	Islands: { any },
	Upgrades: { any },
	Eggs: { Eggs: { any }, Shop: any },
	Economy: any,
	Products: { any },
}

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
	-- income must rise with island order (otherwise higher islands are pointless)
	local function bestIncome(islandId: string): number
		local best = 0
		for _, cr in c.Creatures do
			if cr.island == islandId then
				best = math.max(best, cr.incomePerSecond)
			end
		end
		return best
	end
	for i = 3, #c.Islands do
		local a, b = c.Islands[i - 1], c.Islands[i]
		if bestIncome(b.id) <= bestIncome(a.id) then
			err("Islands.%s: best income must beat %s", b.id, a.id)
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

	return errors
end

return Schema
