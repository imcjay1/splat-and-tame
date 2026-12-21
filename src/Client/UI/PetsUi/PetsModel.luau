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
	incomeOf: ((entry: any) -> number)?, -- Logic/Income.ownedIncome of one pen entry (before the pen-wide multipliers)
	incomeScale: number?, -- pen-wide multiplier right now, so every card adds up to the HUD's coins a second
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
	tier: string?, -- luck tier: "Gold" | "Rainbow" | "Cosmic", nil for Normal
	income: number, -- coins a second this pet earns in the pen (0 when the deps carry no income rule)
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
		tier = entry.tier, -- look12: missing here, so a Rainbow pet showed a plain pet's power (the server always counted it)
	})
	local trait = def.petTrait or "Paint"
	local boosts = D4.petBoosts(cfg, trait, power, star)
	local xp = PetsModel.xpProgress(entry.petXp or 0, level, cap, deps.xpBase, deps.xpStep)
	local v = PetsModel.variantOf(deps.variants, finish)
	local atCap = level >= cap
	return {
		uid = entry.uid, creatureId = entry.creatureId, name = def.displayName or entry.creatureId, rarity = entry.rarity,
		rank = rarity.rank or 1, finish = finish, variant = if v then v.displayName else nil, look = PetsModel.lookOf(deps, finish),
		tier = if type(entry.tier) == "string" and entry.tier ~= "Normal" then entry.tier else nil,
		income = if deps.incomeOf then deps.incomeOf(entry) * num(deps.incomeScale, 1) else 0,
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
PetsModel.SORTS = { "Power", "Rarity", "Level", "Copies", "Newest", "Ready" }
PetsModel.FILTERS = { "All", "Equipped", "Ready", "Variant" }

local function stable(a: Card, b: Card): boolean
	return a.uid < b.uid
end

-- Equipped pets always lead, then the chosen key, then power, then uid so a re-render never reshuffles. Sort: Ready
-- puts the pets that can fuse or level up now (`ready` = their uids) ahead of everything, equipped or not.
function PetsModel.sort(cards: { Card }, mode: string, ready: { [string]: any }?): { Card }
	local list = table.clone(cards)
	table.sort(list, function(a: Card, b: Card): boolean
		if mode == "Ready" and ready then
			local ar, br = ready[a.uid] ~= nil, ready[b.uid] ~= nil
			if ar ~= br then
				return ar
			end
		end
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

-- "3.2/s", "45/s", "1.2K/s": coins a second on a card.
function PetsModel.rate(v: number): string
	local n = math.max(0, num(v, 0))
	if n < 10 then
		local r = math.floor(n * 10 + 0.5) / 10
		if n > 0 and r == 0 then
			r = 0.1
		end
		return (if r == math.floor(r) then tostring(math.floor(r)) else string.format("%.1f", r)) .. "/s"
	end
	return PetsModel.short(math.floor(n + 0.5)) .. "/s"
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

------------------------------------------------------------------------ ui7 layout (Paintbox Pets panel)
export type Rect = { x: number, y: number, w: number, h: number }
export type PanelLayout = {
	stacked: boolean, -- narrow screens: the grid over the detail card instead of beside it
	detail: Rect, grid: Rect, team: Rect?,
	cols: number, cellW: number, cellH: number, cellGap: number, wellPad: number,
}

PetsModel.EDGE = 5 -- the block edge under a pet block and a card (Theme7.edge.card)

-- Width of the detail column beside the grid, or 0 when the body is too narrow for two columns (portrait phones:
-- the detail card then sits under the grid). `w` is the full width of the panel body.
function PetsModel.sideWidth(w: number, _form: string?): number
	if w < 520 then
		return 0
	end
	return math.floor(math.clamp(w * 0.34, 236, 420))
end

-- The panel body. With `hasSide` the detail card lives in the shell's side column (PetsModel.sideWidth, full height
-- beside the tabs) and the body is the grid well, with the Team well above it on tablet and PC (phones show
-- equipped pets first in the grid instead). Without it the grid sits over the detail card. Rects are design px
-- inside the body, which is w by h.
PetsModel.TEAM_COMPACT_H = 52 -- the phone Team strip: small slots and the count, no boost line
PetsModel.TEAM_COMPACT_MIN_BODY = 160
PetsModel.TEAM_MIN_BODY = 300 -- the Team well shows (tablet and PC) when the body is at least this tall
PetsModel.GRID_SCROLL_PAD = 16 -- see panelLayout: scroller padding 8 + 12, less the 4 it is widened by

function PetsModel.panelLayout(w: number, h: number, form: string?, gapIn: number?, hasSide: boolean?): PanelLayout
	local gap = gapIn or 8
	local phone = form == nil or form == "phone"
	local wellPad = if phone then 8 else 12
	local detail: Rect, grid: Rect
	local team: Rect? = nil
	local stacked = hasSide ~= true
	if stacked then
		local dh = math.floor(math.clamp(h * 0.48, 200, 320))
		grid = { x = 0, y = 0, w = w, h = h - dh - gap }
		detail = { x = 0, y = grid.h + gap, w = w, h = dh }
	else
		detail = { x = 0, y = 0, w = 0, h = 0 } -- in the side column
		local top = 0
		-- QA ui7 M2: the Team well never showed on a 720p PC, where the body is about 340 px tall (the bar was 420)
		if not phone and h >= PetsModel.TEAM_MIN_BODY then
			local th = math.floor(math.clamp(h * 0.26, 92, 150))
			team = { x = 0, y = 0, w = w, h = th }
			top = th + gap
		end
		-- QA ui7 round 3, m9: phones had no Team well at all. A compact strip (TEAM_COMPACT_H) when the body can
		-- spare it and still show a full row of pets.
		if phone and h >= PetsModel.TEAM_COMPACT_MIN_BODY then
			team = { x = 0, y = 0, w = w, h = PetsModel.TEAM_COMPACT_H }
			top = PetsModel.TEAM_COMPACT_H + gap
		end
		grid = { x = 0, y = top, w = w, h = h - top }
	end
	local cellGap = if phone then 10 else 12
	-- What the scrolling grid really has for cells: the well's padding, then the scroller's own padding (8 left and
	-- 12 right, for the corner chips and the scroll bar) less the 4 px it is widened by. QA ui7 M2: this was
	-- under-counted by 6 px, so the last column wrapped and about a third of the well stood empty.
	local inner = grid.w - wellPad * 2 - PetsModel.GRID_SCROLL_PAD
	local minCell = if phone then 78 else 100
	local cols = math.clamp(math.floor((inner + cellGap) / (minCell + cellGap)), 3, 7)
	local cellW = math.floor((inner - (cols - 1) * cellGap) / cols)
	return {
		stacked = stacked, detail = detail, grid = grid, team = team,
		cols = cols, cellW = cellW, cellH = math.floor(cellW * 1.06) + PetsModel.EDGE, cellGap = cellGap, wellPad = wellPad,
	}
end

-- The chips at the free end of the tab row, for the width that is left there. In order of importance: Sort (the
-- only one the player acts on), the team count on phones (there is no Team well there), then how many pets are
-- owned. Phones get compact chips ("Power", "3 / 4"). A chip that does not fit is left out; when even Sort does not
-- fit, `sortInGrid` tells the panel to float it on the grid well instead, so Sort is always reachable.
export type TabChip = { id: string, w: number, compact: boolean }
function PetsModel.tabChips(rightW: number, form: string?, gapIn: number?): ({ TabChip }, boolean)
	local gap = gapIn or 8
	local phone = form == nil or form == "phone"
	local want: { TabChip } = if phone
		then { { id = "sort", w = 76, compact = true }, { id = "team", w = 64, compact = true }, { id = "count", w = 72, compact = true } }
		else { { id = "sort", w = 132, compact = false }, { id = "count", w = 84, compact = false } }
	local out: { TabChip } = {}
	local used = 0
	for _, c in want do
		local need = c.w + (if #out > 0 then gap else 0)
		if used + need <= rightW then
			table.insert(out, c)
			used += need
		end
	end
	local hasSort = false
	for _, c in out do
		hasSort = hasSort or c.id == "sort"
	end
	return out, not hasSort
end

-- What stays of the detail card while the Release confirm is up: the confirm covers the three action buttons and
-- nothing else, with Keep (the safe choice) the larger of its two buttons.
export type ConfirmLayout = { box: Rect, text: Rect, keep: Rect, release: Rect }
function PetsModel.releaseConfirm(d: DetailLayout, minTouch: number, edgeIn: number?): ConfirmLayout
	local edge = edgeIn or 6
	local top = d.equip.y - 4
	local bottom = d.levelUp.y + d.levelUp.h + edge
	local box = { x = d.equip.x - 4, y = top, w = d.equip.w + 8, h = bottom - top + 2 }
	local bh = math.max(math.min(minTouch, 56), 40)
	local by = box.h - 6 - edge - bh
	local inner = box.w - 16
	local releaseW = math.floor(math.clamp(inner * 0.38, math.max(minTouch, 64), 160))
	return {
		box = box,
		text = { x = 8, y = 4, w = inner, h = math.max(16, by - 8) },
		keep = { x = 8, y = by, w = inner - releaseW - 8, h = bh },
		release = { x = 8 + inner - releaseW, y = by, w = releaseW, h = bh },
	}
end

export type DetailLayout = {
	tall: boolean, -- the art block across the top (PC and tablet); else a small tile beside the name
	art: Rect, name: Rect, rarity: Rect, level: Rect, xp: Rect,
	stats: { Rect }, statRows: boolean, -- rows (label and value) when tall, chips in one line when compact
	equip: Rect, levelUp: Rect, release: Rect,
}

-- The detail card for a card of w by h. It never scrolls: everything is placed, and the three actions keep the
-- brand's order of weight: Equip is the largest, Level up next, Release the smallest. Button rects are faces; each
-- has a block edge of `edge` px under it. minTouch is the touch target in design px.
function PetsModel.detailLayout(w: number, h: number, minTouch: number, edgeIn: number?): DetailLayout
	local edge = edgeIn or 6
	local pad = if w < 300 then 10 else 14
	local inner = w - pad * 2
	local b2 = math.max(minTouch, 40) -- level up, release
	local b1 = math.max(minTouch, 44) -- equip
	local rowsY = h - pad - edge - b2
	local equipY = rowsY - 8 - edge - b1
	local releaseW = math.floor(math.clamp(inner * 0.34, math.max(minTouch, 64), 150))
	local levelW = inner - releaseW - 8
	local equip = { x = pad, y = equipY, w = inner, h = b1 }
	local levelUp = { x = pad, y = rowsY, w = levelW, h = b2 }
	local release = { x = pad + levelW + 8, y = rowsY, w = releaseW, h = b2 }
	local room = equipY - 8 - pad -- height above the buttons
	local tall = room >= 300 and w >= 260
	local stats: { Rect } = {}
	if tall then
		local artH = math.floor(math.clamp(room - 150, 96, 200))
		local y = pad + artH + edge + 6
		local name = { x = pad, y = y, w = inner - 88, h = 30 }
		local level = { x = pad + inner - 88, y = y + 4, w = 88, h = 24 }
		local xp = { x = pad, y = y + 36, w = inner, h = 22 }
		local sy = y + 36 + 22 + 8
		local rowH = math.floor(math.clamp((room + pad - sy) / 3, 20, 30))
		for i = 1, 3 do
			stats[i] = { x = pad, y = sy + (i - 1) * rowH, w = inner, h = rowH }
		end
		return {
			tall = true, art = { x = pad, y = pad, w = inner, h = artH },
			name = name, rarity = { x = pad + 8, y = pad + 8, w = 110, h = 24 }, level = level, xp = xp,
			stats = stats, statRows = true, equip = equip, levelUp = levelUp, release = release,
		}
	end
	-- compact: tile on the left with name, rarity and level beside it, the XP bar, then one line of stat chips
	local chipsH = 28
	local xpH = 18
	local tile = room - (6 + xpH) - (6 + chipsH)
	if tile < 56 then
		chipsH = 0 -- no room: the chips go, the tile, the bar and the buttons stay
		tile = room - (6 + xpH)
	end
	tile = math.floor(math.clamp(tile, 44, 110))
	local tx = pad + tile + 10
	local tw = inner - tile - 10
	local third = math.floor(tile / 3)
	local xpY = pad + tile + edge + 6
	if chipsH > 0 then
		local cw = math.floor((inner - 12) / 3)
		for i = 1, 3 do
			stats[i] = { x = pad + (i - 1) * (cw + 6), y = xpY + xpH + 6, w = cw, h = chipsH - 3 }
		end
	end
	return {
		tall = false, art = { x = pad, y = pad, w = tile, h = tile },
		name = { x = tx, y = pad, w = tw, h = math.max(18, third) },
		rarity = { x = tx, y = pad + third + 1, w = math.min(tw, 120), h = math.max(18, math.min(26, third - 2)) },
		level = { x = tx, y = pad + third * 2 + 1, w = tw, h = math.max(16, third - 2) },
		xp = { x = pad, y = xpY, w = inner, h = xpH },
		stats = stats, statRows = false, equip = equip, levelUp = levelUp, release = release,
	}
end

return PetsModel
