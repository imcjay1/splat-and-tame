--!strict
-- Pets panel v2 view-model (pass 4, design section 3). Pure: no requires, no Roblox globals. Every Config table and
-- the shared maths (Shared/Logic/Design4) come in through `Deps`, so Lune tests it with the real Config and the
-- client and server can never disagree on power, boosts or prices. The server is still the judge: these numbers
-- only decide what the card shows and whether a button looks ready.

local PetsModel = {}

export type Deps = {
	D4: any, -- Shared/Logic/Design4
	power: any, -- Config.PetPower
	variants: { any }, -- Config.RarityTables.variants
	shinyFinishId: string, -- Config.RarityTables.shinyFinishId ("WetPaint")
	goldFinishId: string, -- Config.RarityTables.goldFinishId ("Prism")
	creatureById: { [string]: any },
	rarityById: { [string]: any },
	stageByOrder: { [number]: any }, -- Stage by Stage.order
	xpBase: number, -- Config.Pets.xpBase
	xpStep: number, -- Config.Pets.xpStep
	tree: { [string]: number }?, -- Design4.treeStats of the player's ranks (PetBoost, PetUpgradeDiscount, FuseDiscount)
}

export type Card = {
	uid: string,
	creatureId: string,
	name: string,
	rarity: string,
	rank: number,
	finish: string,
	variant: string?, -- variant display name ("Shiny", "Gold", "Aurora", "Stormglass") or nil for a normal pet
	look: string?, -- "Shiny" | "Gold" | nil: which badge and model dressing it gets
	trait: string,
	power: number,
	boosts: { [string]: number }, -- this pet's boosts before caps (own trait in full, a star share of the others)
	ownBoost: number,
	allShare: number, -- star share given to every other trait (0 at 0 stars)
	level: number,
	levelCap: number,
	atCap: boolean,
	xpInto: number,
	xpNeed: number,
	xpRatio: number,
	xpReady: boolean, -- enough banked XP for the next level
	xpShort: number, -- XP still missing for the next level (0 when ready)
	upgradeCost: number, -- coins for the next level (0 at the cap)
	star: number,
	copies: number, -- this species' copies
	equipped: boolean,
	islandId: string,
	stageOrder: number,
	stageIndex: number,
	incomeScale: number,
	tamedAt: number,
}

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Lifetime XP at which `level` is first reached: sum of (xpBase + xpStep x l) for l = 1 .. level - 1. Not capped by
-- the old Config.Pets.maxLevel: pass 4 caps go to 75.
function PetsModel.totalXp(level: number, xpBase: number, xpStep: number): number
	local l = math.max(1, math.floor(num(level, 1))) - 1
	return l * xpBase + xpStep * l * (l + 1) / 2
end

export type XpProgress = { into: number, need: number, ratio: number, ready: boolean, short: number }

function PetsModel.xpProgress(petXp: number, level: number, cap: number, xpBase: number, xpStep: number): XpProgress
	local xp = math.max(0, num(petXp, 0))
	if level >= cap then
		return { into = 0, need = 0, ratio = 1, ready = false, short = 0 }
	end
	local from = PetsModel.totalXp(level, xpBase, xpStep)
	local to = PetsModel.totalXp(level + 1, xpBase, xpStep)
	local need = to - from
	local into = math.clamp(xp - from, 0, need)
	return { into = into, need = need, ratio = if need > 0 then into / need else 1, ready = xp >= to, short = math.max(0, to - xp) }
end

-- The variant row for a finish id, or nil for a normal pet.
function PetsModel.variantOf(variants: { any }, finish: string?): any?
	if finish == nil or finish == "None" then
		return nil
	end
	for _, v in variants do
		if v.finishId == finish then
			return v
		end
	end
	return nil
end

-- Badge and dressing look: Shiny for the Shiny finish, Gold for Gold and the rarer roll-only variants (they are
-- stronger than Gold and have no look of their own yet).
function PetsModel.lookOf(deps: Deps, finish: string?): string?
	if finish == deps.shinyFinishId then
		return "Shiny"
	end
	if finish == nil or finish == "None" then
		return nil
	end
	return if PetsModel.variantOf(deps.variants, finish) then "Gold" else nil
end

local function treeStat(deps: Deps, stat: string): number
	local t = deps.tree
	return if t then math.max(0, num(t[stat], 0)) else 0
end

-- Coins after the tree discount (Thrifty, Forgemaster), exactly as Logic/PetMath applies it (capped at 50%, never
-- below 1 coin). Display only; the server decides.
PetsModel.MAX_DISCOUNT = 0.5
function PetsModel.discounted(cost: number, discount: number): number
	return math.max(1, math.floor(cost * (1 - math.clamp(num(discount, 0), 0, PetsModel.MAX_DISCOUNT)) + 0.5))
end

function PetsModel.card(entry: any, state: any, deps: Deps, equippedSet: { [string]: boolean }?): Card?
	local def = deps.creatureById[entry.creatureId]
	local rarity = deps.rarityById[entry.rarity]
	if not def or not rarity then
		return nil
	end
	local cfg, D4 = deps.power, deps.D4
	local stage = deps.stageByOrder[math.floor(num(entry.stageOrder, 1))]
	-- the stage decides the island (hub pods carry the stage they were priced from), as Logic/PetMath.petInfo
	local islandId = if stage then stage.island else (entry.islandId or "Meadow")
	local stageIndex = if stage then (stage.index or 1) else 1
	local incomeScale = if stage then num(stage.incomeScale, 1) else 1
	local star = math.clamp(math.floor(num(entry.star, 0)), 0, cfg.maxStar)
	local cap = D4.petLevelCap(cfg, entry.rarity, star)
	local level = math.clamp(math.floor(num(entry.petLevel, 1)), 1, cap)
	local finish = entry.finish or "None"
	local power = D4.petPower(cfg, deps.variants, {
		rarity = entry.rarity, finish = finish, petLevel = level, star = star, islandId = islandId, stageOrder = math.floor(num(entry.stageOrder, 1)), stageIndex = stageIndex,
	})
	local trait = def.petTrait or "Paint"
	local boosts = D4.petBoosts(cfg, trait, power, star)
	local xp = PetsModel.xpProgress(entry.petXp or 0, level, cap, deps.xpBase, deps.xpStep)
	local v = PetsModel.variantOf(deps.variants, finish)
	local atCap = level >= cap
	return {
		uid = entry.uid, creatureId = entry.creatureId, name = def.displayName or entry.creatureId, rarity = entry.rarity,
		rank = rarity.rank or 1, finish = finish, variant = if v then v.displayName else nil, look = PetsModel.lookOf(deps, finish),
		trait = trait, power = power, boosts = boosts, ownBoost = boosts[trait] or 0,
		allShare = cfg.starAllTraitShare[star] or 0,
		level = level, levelCap = cap, atCap = atCap,
		xpInto = xp.into, xpNeed = xp.need, xpRatio = xp.ratio, xpReady = xp.ready, xpShort = xp.short,
		upgradeCost = if atCap then 0 else PetsModel.discounted(D4.petUpgradeCost(cfg, entry.rarity, level, incomeScale), treeStat(deps, "PetUpgradeDiscount")),
		star = star,
		copies = math.max(0, math.floor(num((state.copies or {})[entry.creatureId], 0))),
		equipped = equippedSet ~= nil and equippedSet[entry.uid] == true,
		islandId = islandId, stageOrder = math.floor(num(entry.stageOrder, 1)), stageIndex = stageIndex, incomeScale = incomeScale, tamedAt = num(entry.tamedAt, 0),
	}
end

function PetsModel.equippedSet(state: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, uid in (state.pets and state.pets.equipped) or {} do
		set[uid] = true
	end
	return set
end

function PetsModel.cards(state: any, deps: Deps): { Card }
	local set = PetsModel.equippedSet(state)
	local out: { Card } = {}
	for _, entry in state.pen or {} do
		local c = PetsModel.card(entry, state, deps, set)
		if c then
			table.insert(out, c)
		end
	end
	return out
end

------------------------------------------------------------------------ sort and filter
PetsModel.SORTS = { "Power", "Rarity", "Level", "Copies", "Newest" }
PetsModel.FILTERS = { "All", "Equipped", "Ready", "Variant" }

local function stable(a: Card, b: Card): boolean
	return a.uid < b.uid
end

-- Equipped pets always lead, then the chosen key, then power, then uid so a re-render never reshuffles.
function PetsModel.sort(cards: { Card }, mode: string): { Card }
	local list = table.clone(cards)
	table.sort(list, function(a: Card, b: Card): boolean
		if a.equipped ~= b.equipped then
			return a.equipped
		end
		if mode == "Rarity" and a.rank ~= b.rank then
			return a.rank > b.rank
		elseif mode == "Level" and a.level ~= b.level then
			return a.level > b.level
		elseif mode == "Copies" and a.copies ~= b.copies then
			return a.copies > b.copies
		elseif mode == "Newest" and a.tamedAt ~= b.tamedAt then
			return a.tamedAt > b.tamedAt
		end
		if a.power ~= b.power then
			return a.power > b.power
		end
		return stable(a, b)
	end)
	return list
end

-- `ready(card)` decides the Ready filter (an upgrade or a fuse the player can afford now); the runtime passes it in
-- because it needs coins and lock state.
function PetsModel.filter(cards: { Card }, mode: string, ready: ((Card) -> boolean)?): { Card }
	if mode == "All" then
		return cards
	end
	local out: { Card } = {}
	for _, c in cards do
		local keep = (mode == "Equipped" and c.equipped) or (mode == "Variant" and c.variant ~= nil)
			or (mode == "Ready" and ready ~= nil and ready(c))
		if keep then
			table.insert(out, c)
		end
	end
	return out
end

function PetsModel.cycle(list: { string }, current: string): string
	for i, v in list do
		if v == current then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

------------------------------------------------------------------------ team
-- What Equip Best will pick (the server ranks by power): the top `slots` uids.
function PetsModel.best(cards: { Card }, slots: number): { string }
	local list = table.clone(cards)
	table.sort(list, function(a: Card, b: Card): boolean
		if a.power ~= b.power then
			return a.power > b.power
		end
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.uid < b.uid
	end)
	local out: { string } = {}
	for i = 1, math.min(math.max(0, slots), #list) do
		out[i] = list[i].uid
	end
	return out
end

-- True when Equip Best would change the team (the button only pulses when it would do something).
function PetsModel.bestDiffers(cards: { Card }, slots: number): boolean
	local want = PetsModel.best(cards, slots)
	local have: { [string]: boolean } = {}
	local n = 0
	for _, c in cards do
		if c.equipped then
			have[c.uid] = true
			n += 1
		end
	end
	if n ~= #want then
		return true
	end
	for _, uid in want do
		if not have[uid] then
			return true
		end
	end
	return false
end

export type Team = { power: number, boosts: { [string]: number }, capped: { [string]: boolean }, count: number }

function PetsModel.team(cards: { Card }, deps: Deps): Team
	local list: { { [string]: number } } = {}
	local power = 0
	for _, c in cards do
		if c.equipped then
			table.insert(list, c.boosts)
			power += c.power
		end
	end
	local cfg = deps.power
	local summed = deps.D4.sumBoosts(cfg, list, treeStat(deps, "PetBoost"))
	local capped: { [string]: boolean } = {}
	for t, v in summed do
		capped[t] = v >= cfg.caps[t] - 1e-9 and v > 0
	end
	return { power = power, boosts = summed, capped = capped, count = #list }
end

------------------------------------------------------------------------ upgrade
-- How many levels the next UpgradePet call could buy right now (XP and coins), up to `maxLevels`. Mirrors the
-- server's "stop at the first it cannot buy". Returns levels, coins spent, and the blocker ("Xp", "Coins", "Max").
function PetsModel.upgradePlan(card: Card, petXp: number, coins: number, maxLevels: number, deps: Deps): (number, number, string?)
	local level, spent, bought = card.level, 0, 0
	local discount = treeStat(deps, "PetUpgradeDiscount")
	while bought < maxLevels do
		if level >= card.levelCap then
			return bought, spent, "Max"
		end
		if num(petXp, 0) < PetsModel.totalXp(level + 1, deps.xpBase, deps.xpStep) then
			return bought, spent, "Xp"
		end
		local cost = PetsModel.discounted(deps.D4.petUpgradeCost(deps.power, card.rarity, level, card.incomeScale), discount)
		if spent + cost > coins then
			return bought, spent, "Coins"
		end
		spent += cost
		level += 1
		bought += 1
	end
	return bought, spent, nil
end

-- Big-number text for power and prices: 950, 12.4K, 3.1M, 2.0B ...
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi" }
function PetsModel.short(n: number): string
	local v = math.max(0, num(n, 0))
	if v < 1000 then
		return tostring(math.floor(v + 0.5))
	end
	local i = 1
	while v >= 1000 and i < #SUFFIX do
		v /= 1000
		i += 1
	end
	local text = if v >= 100 then string.format("%d", math.floor(v)) elseif v >= 10 then string.format("%.1f", math.floor(v * 10) / 10)
		else string.format("%.2f", math.floor(v * 100) / 100)
	if string.find(text, ".", 1, true) then
		text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "") :: string
	end
	return text .. SUFFIX[i]
end

function PetsModel.percent(fraction: number): string
	local p = num(fraction, 0) * 100
	if p >= 10 then
		return string.format("%d%%", math.floor(p + 0.5))
	end
	return (string.gsub(string.format("%.1f", p), "%.0$", "")) .. "%"
end

return PetsModel
