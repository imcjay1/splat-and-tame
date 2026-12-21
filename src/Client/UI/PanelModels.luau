--!strict
-- Pure view-models for the panels (index, rebirth, daily gift, offline, shop, pod shop). Config tables and
-- cost functions are passed in so this file requires nothing and Lune can test it.

local PanelModels = {}

------------------------------------------------------------------------ index
export type IndexEntry = {
	id: string, name: string, rarity: string, rank: number, colour: number, found: boolean, count: number, finishes: number, firstAt: number,
	income: number, island: string?, -- coins per second at Finish None, and the home island id (nil for Mythic and Secret),
	onlyAt: string?, -- StageId of a summit-only species
}
export type IndexGroup = {
	id: string, name: string, entries: { IndexEntry }, found: number, total: number,
	complete: boolean, claimed: boolean, claimable: boolean, hasReward: boolean,
	setTotal: number?, -- creatures that count towards the set bonus
}

local REWARD_MAX_RANK = 5 -- Common to Legendary count towards the island set reward

function PanelModels.index(state: any, creatures: { any }, islands: { any }, rarityById: { [string]: any }): { IndexGroup }
	local groups: { IndexGroup } = {}
	local byIsland: { [string]: IndexGroup } = {}
	local ordered = table.clone(islands)
	table.sort(ordered, function(a, b)
		return a.order < b.order
	end)
	for _, isl in ordered do
		if isl.id ~= "Home" then
			local g: IndexGroup = { id = isl.id, name = isl.displayName, entries = {}, found = 0, total = 0, complete = false, claimed = false, claimable = false, hasReward = true }
			byIsland[isl.id] = g
			table.insert(groups, g)
		end
	end
	local special: IndexGroup = { id = "Special", name = "Mythic and Secret", entries = {}, found = 0, total = 0, complete = false, claimed = false, claimable = false, hasReward = false }
	local index = state.index or {}
	for _, c in creatures do
		local r = rarityById[c.rarity]
		local g = if c.island then byIsland[c.island] else special
		if g and r then
			local rec = index[c.id]
			local count = if rec then rec.count or 0 else 0
			local nFin = 0
			if rec and rec.finishes then
				for _ in rec.finishes do
					nFin += 1
				end
			end
			table.insert(g.entries, { id = c.id, name = c.displayName, rarity = c.rarity, rank = r.rank, colour = r.colour, found = rec ~= nil, count = count, finishes = nFin, firstAt = if rec then rec.firstAt or 0 else 0, income = c.incomePerSecond or 0, island = c.island, onlyAt = if c.rareStages then c.rareStages[1] else nil })
		end
	end
	table.insert(groups, special)
	for _, g in groups do
		table.sort(g.entries, function(a, b)
			if a.rank ~= b.rank then
				return a.rank < b.rank
			end
			return a.id < b.id
		end)
		local setComplete = true
		local setTotal = 0
		for _, e in g.entries do
			g.total += 1
			if e.found then
				g.found += 1
			end
			if e.rank <= REWARD_MAX_RANK then
				setTotal += 1
				if not e.found then
					setComplete = false
				end
			end
		end
		g.complete = g.total > 0 and g.found == g.total
		g.claimed = (state.indexRewards and state.indexRewards[g.id]) == true
		g.claimable = g.hasReward and setTotal > 0 and setComplete and not g.claimed
		g.setTotal = setTotal
	end
	return groups
end

-- Which state the set-bonus button shows: "claimed" (tick), "claimable" (bright, pulses) or "locked"
-- (muted, not interactive, "Find all N").
function PanelModels.claimState(g: { claimed: boolean, claimable: boolean }): string
	if g.claimed then
		return "claimed"
	elseif g.claimable then
		return "claimable"
	end
	return "locked"
end

function PanelModels.indexTotals(groups: { IndexGroup }): (number, number)
	local f, t = 0, 0
	for _, g in groups do
		f += g.found
		t += g.total
	end
	return f, t
end

-- Income boost from claimed set rewards. boostEach = Config.Economy.indexSetBoost.
function PanelModels.indexBoost(groups: { IndexGroup }, boostEach: number): (number, number)
	local claimed = 0
	for _, g in groups do
		if g.hasReward and g.claimed then
			claimed += 1
		end
	end
	return claimed * boostEach, claimed
end

------------------------------------------------------------------------ rebirth
export type CostFns = { rebirthCost: (any, number) -> number, rebirthMultiplier: (any, number) -> number }

PanelModels.fallbackRebirth = {
	rebirthCost = function(economy: any, rebirths: number): number
		return economy.rebirth.baseCost * economy.rebirth.costGrowth ^ rebirths
	end,
	rebirthMultiplier = function(economy: any, rebirths: number): number
		return 1 + rebirths * economy.rebirth.multiplierPerRebirth
	end,
}

function PanelModels.rebirth(state: any, economy: any, costs: CostFns)
	local n = state.rebirths or 0
	local cost = costs.rebirthCost(economy, n)
	local coins = state.coins or 0
	return {
		count = n,
		cost = cost,
		multiplier = costs.rebirthMultiplier(economy, n),
		nextMultiplier = costs.rebirthMultiplier(economy, n + 1),
		canAfford = coins >= cost,
		ratio = math.clamp(coins / math.max(cost, 1), 0, 1),
	}
end

-- Rebirth perks (Economy.rebirth.perks, 12 Dec): each rebirth levels the one the player picks. state.rebirthPerks is
-- perk id -> level. now / next are the bonus at the current level and at the next one (perLevel x level); the panel
-- turns them into text ("+25% income", "+1 pen slot").
export type PerkRow = { id: string, level: number, maxLevel: number, perLevel: number, maxed: boolean, now: number, next: number }
function PanelModels.rebirthPerks(state: any, economy: any): { PerkRow }
	local out: { PerkRow } = {}
	local levels = (state and state.rebirthPerks) or {}
	for _, p in (economy.rebirth.perks or {}) do
		local lv = math.clamp(math.floor(levels[p.id] or 0), 0, p.maxLevel)
		local maxed = lv >= p.maxLevel
		table.insert(out, {
			id = p.id, level = lv, maxLevel = p.maxLevel, perLevel = p.perLevel, maxed = maxed,
			now = lv * p.perLevel, next = if maxed then lv * p.perLevel else (lv + 1) * p.perLevel,
		})
	end
	return out
end

-- Which perk the next rebirth levels: the player's pick when it is still open, else Economy's default, else the first
-- perk that is not maxed. nil when every perk is maxed (the server then levels nothing and still doubles income).
function PanelModels.chosenPerk(rows: { PerkRow }, picked: string?, defaultId: string?): string?
	local function open(id: string?): boolean
		if id == nil then
			return false
		end
		for _, r in rows do
			if r.id == id then
				return not r.maxed
			end
		end
		return false
	end
	if open(picked) then
		return picked
	end
	if open(defaultId) then
		return defaultId
	end
	for _, r in rows do
		if not r.maxed then
			return r.id
		end
	end
	return nil
end

-- Toast key for a failed Rebirth: MaxLevel and Invalid are about the perk, the rest use the common table.
function PanelModels.rebirthFailKey(code: string?): string?
	if code == "MaxLevel" then
		return "PerkMaxed"
	elseif code == "Invalid" then
		return "PerkInvalid"
	end
	return nil
end

------------------------------------------------------------------------ daily gift
export type DailyDay = { day: number, kind: string, status: string, amount: number?, minutes: number?, eggId: string? }

-- schedule = Config.Economy.dailyGift. nowUnix = os.time(). Day numbers are UTC days like the server uses.
function PanelModels.daily(state: any, schedule: { any }, nowUnix: number, incomePerSecond: number)
	local today = nowUnix // 86400
	local last = (state.daily and state.daily.lastClaimDay) or 0
	local streak = (state.daily and state.daily.streak) or 0
	local claimedToday = last == today
	local day: number
	if claimedToday then
		day = ((math.max(streak, 1) - 1) % #schedule) + 1 -- the server's streak keeps counting past 7; the reward day wraps
	elseif last == today - 1 and streak > 0 then
		day = (streak % #schedule) + 1
	else
		day = 1
	end
	local days: { DailyDay } = {}
	for i, g in schedule do
		local status = "locked"
		if i < day or (claimedToday and i == day) then
			status = "claimed"
		elseif i == day then
			status = "today"
		end
		local entry: DailyDay = { day = i, kind = g.kind, status = status }
		if g.kind == "Coins" then
			entry.amount = math.max(g.min or 0, math.floor((g.incomeSeconds or 0) * incomePerSecond))
		elseif g.kind == "LuckBoost" then
			entry.minutes = g.minutes
		elseif g.kind == "Egg" then
			entry.eggId = g.eggId
		end
		table.insert(days, entry)
	end
	return { day = day, claimable = not claimedToday, claimedToday = claimedToday, days = days }
end

------------------------------------------------------------------------ offline
function PanelModels.offline(state: any, minSeconds: number)
	local o = state.offline or { pendingCoins = 0, pendingSeconds = 0 }
	return { show = o.pendingCoins > 0 and o.pendingSeconds >= minSeconds, coins = o.pendingCoins, seconds = o.pendingSeconds }
end

-- Index rewards row (owner's Studio capture: milestones were plain lines of text). One row of reward chips: the
-- island's chests first, then the milestones. Each chip is an icon, a label, a small bar and a count or a tick.
function PanelModels.rewardIcon(kind: string?): string
	return if kind == "Coins" then "coin" elseif kind == "LuckBoost" then "stat_luck" elseif kind == "PetXp" then "stat_xp"
		elseif kind == "Egg" then "egg" elseif kind == "Chest" then "chest" else "star"
end

-- Chip rects for `n` chips across `w` px: up to `perRow` a row (2 on a narrow body), wrapping. Returns the rects
-- and the height they take.
function PanelModels.rewardChips(w: number, n: number, form: string?): ({ { x: number, y: number, w: number, h: number } }, number)
	local gap = 8
	local perRow = if w < 520 then 2 else 4
	local cols = math.max(1, math.min(n, perRow))
	local cw = math.floor((w - (cols - 1) * gap) / cols)
	local ch = if form == "phone" then 52 else 56
	local out = {}
	for i = 1, n do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		out[i] = { x = col * (cw + gap), y = row * (ch + gap), w = cw, h = ch }
	end
	local rows = math.ceil(n / cols)
	return out, if n > 0 then rows * ch + (rows - 1) * gap else 0
end

-- Daily's streak card (QA ui7 round 2, N19: about a third of the panel stood empty under a thin line of text).
-- Given the body height, what the button takes and the height the row of seven actually used, the card takes the
-- room that is left, between 64 and 120 px. `tiers` are Retention.streak.tiers ({ days }), ascending. Returns the
-- card height, the tier in force, the next tier, and progress toward the next (1 at the top tier).
function PanelModels.dailyStreak(streak: number, tiers: { any }): (any?, any?, number)
	local cur, nxt = nil, nil
	for _, t in tiers do
		if streak >= t.days then
			cur = t
		elseif not nxt then
			nxt = t
		end
	end
	local from = if cur then cur.days else 0
	local ratio = if nxt then math.clamp((streak - from) / math.max(1, nxt.days - from), 0, 1) else 1
	return cur, nxt, ratio
end

-- Pips toward the next streak bonus (polish 8, Daily 4): one per day from the tier in force to the next one, at
-- most 7 shown; `filled` of them are done. At the top tier there are no pips.
function PanelModels.streakPips(streak: number, cur: any?, nxt: any?): (number, number)
	if not nxt then
		return 0, 0
	end
	local from = if cur then cur.days else 0
	local total = math.max(1, nxt.days - from)
	local filled = math.clamp(streak - from, 0, total)
	if total > 7 then
		-- a long stretch: scale to 7 pips, never showing a full row before the bonus is reached
		filled = math.min(6, math.floor(filled * 7 / total))
		total = 7
	end
	return total, filled
end

-- The Gifts panel's Spin tab (QA pass 9 m6: at 1199x655 the Spin button sat half under the fold). The wheel and
-- its action must show without scrolling: when the list is wide enough the status line and the Spin button stand
-- beside the wheel ("side"), else under it ("stack"). The wheel takes the height left, between minD and maxD.
-- contentW/H: the list's width and the content band's height; listTop: the list's top padding; rowBleed: a Kit.row's
-- outline room (each side); gap: the list padding; statusH: the status line; buttonH: the Spin button (with edge);
-- buttonW: its width; fade: the bottom fade's height (a scrollable list draws it over its last 40 px).
-- Returns { mode, d, rowH, status = rect, button = rect } in content coordinates (rects inside the first row for
-- "side"; full list positions for "stack").
export type SpinLayout = { mode: string, d: number, rowH: number, status: { x: number, y: number, w: number, h: number },
	button: { x: number, y: number, w: number, h: number }, colW: number }
PanelModels.SPIN = { minD = 140, maxD = 300, sideGap = 24, statusH = 28, inner = 12 } -- inner: 8 px drawn past the button outline
function PanelModels.spinLayout(contentW: number, contentH: number, buttonH: number, buttonW: number, listTop: number,
	rowBleed: number, gap: number, fade: number): SpinLayout
	local S = PanelModels.SPIN
	local colW = math.min(320, math.max(buttonW, 200))
	-- side by side: one row as tall as the wheel, inside the band; the status and button, centred on the wheel,
	-- stay clear of the bottom fade
	local colH = S.statusH + S.inner + buttonH
	local fit = math.min(contentH - listTop - 2 * rowBleed - S.inner, 2 * (contentH - fade - listTop - rowBleed) - colH)
	local sideD = math.floor(math.clamp(fit, S.minD, S.maxD))
	if contentW >= sideD + S.sideGap + colW then
		local d = sideD
		local total = d + S.sideGap + colW
		local x0 = math.floor((contentW - total) / 2)
		local y0 = listTop + rowBleed + math.floor((d - colH) / 2)
		local cx = x0 + d + S.sideGap
		return {
			mode = "side", d = d, rowH = d, colW = colW,
			status = { x = cx, y = y0, w = colW, h = S.statusH },
			button = { x = cx + math.floor((colW - buttonW) / 2), y = y0 + S.statusH + S.inner, w = buttonW, h = buttonH },
		}
	end
	-- stacked: the wheel, the status row and the button row, all above the fade
	local below = gap + (S.statusH + 2 * rowBleed) + gap + (buttonH + 2 * rowBleed)
	local d = math.floor(math.clamp(math.min(contentW, contentH - listTop - 2 * rowBleed - below - fade), S.minD, S.maxD))
	local y = listTop + d + 2 * rowBleed + gap
	local status = { x = 0, y = y + rowBleed, w = contentW, h = S.statusH }
	y += S.statusH + 2 * rowBleed + gap
	return {
		mode = "stack", d = d, rowH = d, colW = contentW, status = status,
		button = { x = math.floor((contentW - buttonW) / 2), y = y + rowBleed, w = buttonW, h = buttonH },
	}
end

-- The Daily tab's vertical budget (QA pass 9 phone re-test: "Claim day 1" sat at y 296 to 345 in a 330 pt view).
-- The day row needs DAILY_ROW_MIN; when the row, the streak card and the Claim row cannot all fit the content band,
-- the streak card gives way (the header's streak chip still counts the streak). Returns the room for the day row
-- and whether the card shows. fixed: what the tab spends besides the row and the card (tag room, edges, gaps, air).
PanelModels.DAILY_ROW_MIN = 72 -- Kit7.dailyPrizeRow's floor
PanelModels.DAILY_ICON_MIN = 20 -- a day tile's icon never draws smaller
function PanelModels.dailyBudget(contentH: number, buttonRowH: number, listGap: number, cardSlotH: number, fixed: number, wantCard: boolean): (number, boolean)
	local room = contentH - buttonRowH - listGap - fixed
	if wantCard and room - cardSlotH >= PanelModels.DAILY_ROW_MIN then
		return room - cardSlotH, true
	end
	return room, false
end

-- Today's tile: its "Today" ribbon (Ui.tag, at -6, -8 in the tile, tilted) and the "Day N" label laid out apart
-- (QA pass 9 m6: the ribbon covered "Day 1"). Returns the label's top inside the tile, plus the ribbon's box and
-- drawn bleed (outline, block edge and the tilt's overhang) for the spacing walker; `gap` is the sibling token.
PanelModels.DAILY_TAG_AT = { x = -6, y = -8 }
function PanelModels.dailyTodayLabel(tagW: number, tagH: number, outline: number, edge: number, rotateDeg: number, gap: number)
	local a = math.rad(math.abs(rotateDeg))
	local tilt = math.ceil(math.sin(a) * tagW / 2 + (1 - math.cos(a)) * tagH / 2)
	local rect = { x = PanelModels.DAILY_TAG_AT.x, y = PanelModels.DAILY_TAG_AT.y, w = tagW, h = tagH }
	local bleed = { top = outline + tilt, side = outline + tilt, bottom = outline + edge + tilt }
	local top = math.ceil(rect.y + tagH + bleed.bottom + gap)
	return top, rect, bleed
end

function PanelModels.dailyStreakCardH(bodyH: number, rowH: number, buttonH: number, gap: number): number
	-- 2 list gaps, the card's own outline and edge (11), the list's top padding (4) and 13 px of air at the bottom
	return math.floor(math.clamp(bodyH - rowH - buttonH - gap * 2 - 28, 64, 120))
end

-- Welcome back is a compact card with no scroll (QA ui7 M9): its rows are budgeted to the body height `h`. The
-- amount, the chips and Collect always show; the "kept earning" line shows when there is room for it; the pen
-- scene takes what is left and is dropped when that is under 56 px. `gap` is the list gap, `pad` the list's own
-- top and bottom padding. Returns the scene height (0 = none), whether the line shows, and the height used.
function PanelModels.offlineBudget(h: number, bodyH: number, amountH: number, chipRowH: number, btnRowH: number, gap: number?, pad: number?): (number, boolean, number)
	local g = gap or 10
	local need = amountH + chipRowH + btnRowH + g * 2 + (pad or 14)
	local showBody = h - need >= bodyH + g
	if showBody then
		need += bodyH + g
	end
	local sceneH = math.floor(math.min(h - need - g, 180))
	if sceneH < 56 then
		sceneH = 0
	else
		need += sceneH + g
	end
	return sceneH, showBody, need
end

------------------------------------------------------------------------ shop
export type ShopRow = {
	id: string, name: string, kind: string, price: number, buyable: boolean, owned: boolean, robloxId: number, blurb: string,
	state: string, -- "owned" | "soon" (robloxId 0) | "buy"
	ribbon: string?, -- "best" | "popular"
	premium: boolean, -- passes get the gold border and the shine
}

-- Presentation choices, not tuning: which product wears which ribbon.
PanelModels.SHOP_BEST_VALUE = "VIP"
PanelModels.SHOP_MOST_POPULAR = "DoubleCoins"


-- blurbs: player-facing copy keyed by product id (Copy.shopBlurbs). Products.grants is a spec for Commerce and is
-- never shown; a product without copy shows no blurb.
function PanelModels.shop(products: { any }, passes: { [string]: boolean }?, blurbs: { [string]: string }?): { ShopRow }
	local rows: { ShopRow } = {}
	for _, p in products do
		local owned = p.kind == "Pass" and passes ~= nil and passes[p.id] == true
		local buyable = p.robloxId > 0 and not owned
		table.insert(rows, {
			id = p.id, name = p.displayName, kind = p.kind, price = p.priceRobux, robloxId = p.robloxId,
			owned = owned, buyable = buyable, blurb = if blurbs and blurbs[p.id] then blurbs[p.id] else "",
			state = if owned then "owned" elseif p.robloxId <= 0 then "soon" else "buy",
			ribbon = if p.id == PanelModels.SHOP_BEST_VALUE then "best" elseif p.id == PanelModels.SHOP_MOST_POPULAR then "popular" else nil,
			premium = p.kind == "Pass",
		})
	end
	return rows
end

------------------------------------------------------------------------ pod shop
-- slots from the EggShopState remote: { { eggId, stock, price } }. restockAt is server time.
function PanelModels.eggs(slots: any, eggById: { [string]: any }, coins: number, restockAt: number, serverNow: number)
	local rows = {}
	if type(slots) == "table" then
		for i, s in slots do
			local egg = if type(s) == "table" then eggById[s.eggId] else nil
			if egg then
				table.insert(rows, {
					slot = i, name = egg.displayName, island = egg.island, price = s.price, stock = s.stock,
					soldOut = s.stock <= 0, canAfford = coins >= s.price and s.stock > 0,
				})
			end
		end
	end
	return { rows = rows, restockIn = math.max(0, restockAt - serverNow) }
end

------------------------------------------------------------------------ pod value (Eggs panel labels)
export type PodCopy = {
	best: string, earlierLow: string, locked: string, income: string, incomeOne: string?, payback: string, noIncome: string,
	confirmWallet: string, confirmPayback: string,
}
export type PodRow = {
	slot: number, eggId: string, name: string, poolIsland: string, islandName: string, price: number, stock: number,
	soldOut: boolean, canAfford: boolean, locked: boolean, best: boolean,
	marker: string?, -- "best" | "earlier" | "later" (nil: a plain current-island pod)
	markerText: string?,
	valueText: string?, -- "Makes 12 coins every second" newline "Earns back its price in 2 hours" (nil from an old server that sends no income)
	confirm: { string }, -- the reasons to ask for a second tap, already worded (empty: buy straight away)
}

-- The island of the player's highest stage (nil before any stage is known).
function PanelModels.currentIsland(stages: { any }, highestStage: number): string?
	local want = math.max(1, math.floor(highestStage))
	for _, st in stages do
		if st.order == want then
			return st.island
		end
	end
	return nil
end

-- Pod rows for the Eggs panel. slots: the EggShopState list { eggId, stock, price, poolIsland?, incomeEach? }; `ev` is
-- Logic/EggValue and `fmt` = { rate = (n) -> string, render = (template, params) -> string }. The income comes from the
-- server (same maths as Income.total), never worked out here. Sorted: "Best for you" first, then the player's island,
-- earlier islands (nearest first), later islands. A server that sends no incomeEach gets plain rows in shop order.
function PanelModels.podRows(slots: any, eggById: { [string]: any }, islandById: { [string]: any }, stages: { any }, highestStage: number,
	coins: number, ev: any, copy: PodCopy, fmt: { rate: (number) -> string, render: (string, { [string]: any }) -> string, duration: ((number) -> string)?, income: ((number) -> string)? }): { PodRow }
	local out: { PodRow } = {}
	if type(slots) ~= "table" then
		return out
	end
	local islandName = function(id: string): string
		local isl = islandById[id]
		return if isl then isl.displayName else id
	end
	local order: { [string]: number } = {}
	for id, isl in islandById do
		order[id] = isl.order
	end
	local dur = fmt.duration or ev.durationText
	local current = PanelModels.currentIsland(stages, highestStage)
	local valued = current ~= nil
	local list: { any } = {}
	for i, s in slots do
		local egg = if type(s) == "table" then eggById[s.eggId] else nil
		if egg then
			local pool = if type(s.poolIsland) == "string" then s.poolIsland else egg.island
			if type(s.incomeEach) ~= "number" or s.incomeEach ~= s.incomeEach then
				valued = false
			end
			table.insert(list, { slot = i, poolIsland = pool, price = s.price, stock = s.stock, incomeEach = s.incomeEach, egg = egg })
		end
	end
	local function base(it: any): PodRow
		return {
			slot = it.slot, eggId = it.egg.id, name = it.egg.displayName, poolIsland = it.poolIsland, islandName = islandName(it.poolIsland),
			price = it.price, stock = it.stock, soldOut = it.stock <= 0, canAfford = coins >= it.price and it.stock > 0,
			locked = false, best = false, marker = nil, markerText = nil, valueText = nil, confirm = {},
		}
	end
	if not valued then
		for _, it in list do
			table.insert(out, base(it))
		end
		return out
	end
	local rows = ev.classify(list, current, order)
	local quickest = ev.quickestPayback(rows)
	local byIt: { [number]: any } = {}
	for _, it in list do
		byIt[it.slot] = it
	end
	for _, r in rows do
		local row = base(byIt[r.slot])
		row.locked = r.locked
		row.best = r.best
		row.canAfford = row.canAfford and not r.locked
		if r.best then
			row.marker, row.markerText = "best", copy.best
		elseif r.relation == "earlier" then
			row.marker, row.markerText = "earlier", copy.earlierLow -- a pen slot is scarce: an earlier island's creature earns far less per slot
		elseif r.relation == "later" then
			row.marker, row.markerText = "later", fmt.render(copy.locked, { island = row.islandName })
		end
		if r.incomeEach > 0 then
			-- two plain lines: what it makes, and when it has paid for itself (PodHelp words; "\n" is a line break)
			local income = if fmt.income then fmt.income(r.incomeEach) else fmt.render(copy.income, { rate = fmt.rate(r.incomeEach) })
			row.valueText = income .. "\n" .. fmt.render(copy.payback, { time = dur(r.payback) })
		else
			row.valueText = copy.noIncome
		end
		for _, why in ev.confirmReasons(r, coins, quickest) do
			if why == "Wallet" then
				table.insert(row.confirm, copy.confirmWallet)
			elseif why == "Payback" then
				table.insert(row.confirm, fmt.render(copy.confirmPayback, { time = dur(r.payback), best = dur(quickest :: number) }))
			end
		end
		table.insert(out, row)
	end
	return out
end

-- Card geometry for one pod row (design px inside a card of width `w`): icon and name on top, island chip and marker
-- under the name, the value line, then the price and Buy row. Pure so Lune checks it at every test viewport.
export type PodRect = { x: number, y: number, w: number, h: number }
export type PodCard = { h: number, icon: PodRect, name: PodRect, chip: PodRect, marker: PodRect?, value: PodRect?, price: PodRect, buy: PodRect }
function PanelModels.podCard(w: number, minTouch: number, chipW: number, hasMarker: boolean, hasValue: boolean): PodCard
	local pad = 12
	local iconS = 44
	local textX = pad + iconS + 10
	local textW = w - textX - pad
	local buyW = math.min(130, math.max(96, math.floor(w * 0.34)))
	local y = 8
	local card: any = {}
	card.icon = { x = pad, y = y, w = iconS, h = iconS }
	card.name = { x = textX, y = y, w = textW, h = 24 }
	local chipH = 22
	card.chip = { x = textX, y = y + 26, w = math.min(chipW, textW), h = chipH }
	if hasMarker then
		local mx = textX + card.chip.w + 6
		card.marker = { x = mx, y = y + 26, w = math.max(0, w - pad - mx), h = chipH }
	end
	y += iconS + 6
	if hasValue then
		card.value = { x = pad, y = y, w = w - 2 * pad, h = 20 }
		y += 24
	end
	local rowH = math.max(minTouch, 40)
	card.buy = { x = w - pad - buyW, y = y, w = buyW, h = rowH }
	card.price = { x = pad, y = y, w = w - 3 * pad - buyW, h = rowH }
	card.h = y + rowH + 10
	return card
end

------------------------------------------------------------------------ shared frame
export type Margin = { top: number, left: number, bottom: number, right: number }
PanelModels.OVERHANG = 12 -- the close button sticks out of the window's top-right corner by this much
PanelModels.WINDOW_PAD = 20 -- the window CanvasGroup is this much bigger on every side, so the overhang and shadow are not clipped

-- Window size per device (ui_vfx_spec 4.1). View sizes are design px; sideW is the HUD side button width.
function PanelModels.windowSize(form: string, landscape: boolean, viewW: number, viewH: number, margin: Margin, sideW: number): (number, number)
	local mw, mh = margin.left + margin.right, margin.top + margin.bottom
	local w, h
	if form == "phone" and not landscape then
		w, h = viewW - mw - 8, math.min(640, viewH - mh - 24)
	elseif form == "phone" then
		w, h = math.min(620, viewW - mw - 2 * sideW - 24), viewH - mh - 8
	elseif form == "tablet" then
		w, h = 620, math.min(600, viewH - mh - 40)
	else
		w, h = 640, math.min(540, viewH - mh - 40)
	end
	return math.max(240, math.floor(w)), math.max(220, math.floor(h))
end

-- Window origin inside the view (design px): centred in the safe area, then nudged so the close button's overhang
-- (its real size, not just 12 px, since the button grows with minTouch) stays on screen.
function PanelModels.windowOrigin(viewW: number, viewH: number, margin: Margin, w: number, h: number, closeSize: number): (number, number)
	local overhang = math.max(PanelModels.OVERHANG, closeSize / 2 - 14)
	local x = margin.left + ((viewW - margin.left - margin.right) - w) / 2
	local y = margin.top + ((viewH - margin.top - margin.bottom) - h) / 2
	x = math.min(x, viewW - w - overhang)
	y = math.max(y, overhang)
	return math.max(0, x), y
end

export type Bands = { header: number, tabsTop: number, tabs: number, contentTop: number, contentH: number, closeX: number, closeY: number, closeSize: number, titleW: number }
-- Header band, optional tab row and scroll area inside a window of w x h. Close button centre is (w - 14, 14).
function PanelModels.frame(w: number, h: number, minTouch: number, hasTabs: boolean): Bands
	local header = minTouch + 18
	local close = math.max(52, minTouch)
	local tabsTop = header + 8
	local tabs = if hasTabs then minTouch else 0
	local contentTop = if hasTabs then tabsTop + tabs + 8 else header + 6
	return {
		header = header, tabsTop = tabsTop, tabs = tabs, contentTop = contentTop, contentH = h - contentTop - 8,
		closeX = w - 14 - close / 2, closeY = 14 - close / 2, closeSize = close,
		-- the title stops short of the close button's left edge, so a long title can never sit under it
		titleW = math.max(0, w - 14 - close - 12 - 18),
	}
end

------------------------------------------------------------------------ index (cells, tabs, new)
export type IndexTab = { id: string, label: string, found: number, total: number }
function PanelModels.indexTabs(groups: { IndexGroup }, raresLabel: string): { IndexTab }
	local out: { IndexTab } = {}
	for _, g in groups do
		table.insert(out, { id = g.id, label = if g.id == "Special" then raresLabel else g.name, found = g.found, total = g.total })
	end
	return out
end

-- 104 x 124 cells (phone 92 x 112); icon 84 (phone 74); name strip 24.
-- The Index grid across a body `w` wide (QA ui7 round 3, m7: centred fixed cells left the grid about 45 px in from
-- the tab row). Cells start at the left edge, level with the tabs, and widen to share the whole row.
function PanelModels.indexGrid(w: number, form: string): { cols: number, cellW: number, pad: number }
	local m = PanelModels.indexCell(form)
	local cols = math.max(1, math.floor((w + m.pad) / (m.w + m.pad)))
	return { cols = cols, cellW = math.floor((w - (cols - 1) * m.pad) / cols), pad = m.pad }
end

-- Cell padding of a tile grid: 8 px between DRAWN tiles, and each tile draws a 3 px outline outside its cell
-- (QA round 8: Index tiles were 2 px apart). Mirrors Kit7.pad(space.sibling, tile, tile).
PanelModels.GRID_PAD = 8 + 3 + 3

function PanelModels.indexCell(form: string): { w: number, h: number, icon: number, strip: number, pad: number }
	if form == "phone" then
		return { w = 92, h = 112, icon = 74, strip = 24, pad = PanelModels.GRID_PAD }
	end
	-- 116 tall (it was 124): with every gap now measured on drawn edges, the header card and two full rows of
	-- tiles only fit a 720p PC body (340 px) at this height
	return { w = 104, h = 116, icon = 84, strip = 24, pad = PanelModels.GRID_PAD }
end

function PanelModels.gridColumns(innerW: number, cellW: number, pad: number): number
	return math.max(1, math.floor((innerW + pad) / (cellW + pad)))
end

-- Creatures found since the player last looked: found, not in `seen`, and first found this session (firstAt is
-- unix seconds). seen is the per-session set of ids already shown; nil means nothing seen yet.
function PanelModels.newlyFound(seen: { [string]: boolean }?, g: IndexGroup, sessionStart: number): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, e in g.entries do
		if e.found and not (seen and seen[e.id]) and e.firstAt >= sessionStart then
			out[e.id] = true
		end
	end
	return out
end

function PanelModels.markSeen(seen: { [string]: boolean }, groups: { IndexGroup })
	for _, g in groups do
		for _, e in g.entries do
			if e.found then
				seen[e.id] = true
			end
		end
	end
end

-- The detail popover: label/value rows for a found creature, or a hint for an undiscovered one. Labels and formatters
-- are passed in (this file requires nothing). unix dates are shown in UTC as "12 Dec 2026".
export type DetailLabels = {
	island: string, caught: string, first: string, income: string, anyIsland: string, hintIsland: string, hintAny: string, unknown: string, hintTop: string?,
}
export type DetailRow = { label: string, value: string }
export type Detail = { found: boolean, title: string, rows: { DetailRow }, hint: string? }

function PanelModels.dateText(unix: number): string
	return os.date("!%d %b %Y", unix) :: string
end

function PanelModels.indexDetail(e: IndexEntry, islandName: string?, labels: DetailLabels, rate: (number) -> string, render: (string, { [string]: any }) -> string, topName: string?): Detail
	if not e.found then
		local hint = if topName and labels.hintTop then render(labels.hintTop, { place = topName })
			elseif islandName then render(labels.hintIsland, { island = islandName })
			else labels.hintAny
		return { found = false, title = labels.unknown, rows = {}, hint = hint }
	end
	local rows: { DetailRow } = {
		{ label = labels.island, value = islandName or labels.anyIsland },
		{ label = labels.caught, value = "x" .. tostring(e.count) },
		{ label = labels.income, value = rate(e.income) },
	}
	if e.firstAt > 0 then
		table.insert(rows, 3, { label = labels.first, value = PanelModels.dateText(e.firstAt) })
	end
	return { found = true, title = e.name, rows = rows, hint = nil }
end

export type SetProgress = { found: number, total: number, ratio: number, state: string, needed: number }
function PanelModels.setProgress(g: IndexGroup): SetProgress
	return {
		found = g.found, total = g.total, ratio = if g.total > 0 then g.found / g.total else 0,
		state = if not g.hasReward then "none" else PanelModels.claimState(g), needed = g.setTotal or g.total,
	}
end

------------------------------------------------------------------------ shop layout
function PanelModels.shopKinds(): { string }
	return { "Pass", "Product" }
end

function PanelModels.shopFilter(rows: { ShopRow }, tab: number): { ShopRow }
	local kind = PanelModels.shopKinds()[tab] or "Pass"
	local out: { ShopRow } = {}
	for _, r in rows do
		if r.kind == kind then
			table.insert(out, r)
		end
	end
	return out
end

-- Two columns on tablet, desktop and phone landscape; one on phone portrait. Heights: 140 (1 col) or 196 (2 col).
function PanelModels.shopCards(form: string, landscape: boolean): { cols: number, h: number, illo: number }
	if form == "phone" and not landscape then
		return { cols = 1, h = 140, illo = 104 }
	end
	return { cols = 2, h = 196, illo = 104 }
end

------------------------------------------------------------------------ daily layout and celebration
export type DailyTile = { day: number, x: number, y: number, w: number, h: number, cx: number, cy: number }
-- Tiles inside a canvas of innerW wide. One row on landscape, tablet and desktop (days 1 to 6 at 76 x 100, day 7 at
-- 100 x 124, scaled down to fit); phone portrait is 4 + 3 rows with day 7 bigger. Returns tiles and the canvas height.
function PanelModels.dailyTiles(form: string, landscape: boolean, innerW: number): ({ DailyTile }, number)
	local gap = 14 -- wide enough for a visible dotted path between tiles (QA 10 Dec issue 12)
	local tiles: { DailyTile } = {}
	local function put(day: number, x: number, y: number, w: number, h: number)
		table.insert(tiles, { day = day, x = x, y = y, w = w, h = h, cx = x + w / 2, cy = y + h / 2 })
	end
	if form == "phone" and not landscape then
		local w = math.floor((innerW - 3 * gap) / 4)
		local h = math.floor(w * 1.32)
		for i = 1, 4 do
			put(i, (i - 1) * (w + gap), 0, w, h)
		end
		-- second row: days 5, 6 and a bigger day 7, centred
		local big = math.min(math.floor(w * 1.5), innerW - 2 * w - 2 * gap)
		local rowW = 2 * w + big + 2 * gap
		local x0 = math.floor((innerW - rowW) / 2)
		local y2 = h + gap + 8
		local bh = math.floor(h * 1.24)
		put(5, x0, y2 + (bh - h), w, h)
		put(6, x0 + w + gap, y2 + (bh - h), w, h)
		put(7, x0 + 2 * (w + gap), y2, big, bh)
		return tiles, y2 + bh
	end
	local scale = 1
	local need = 6 * 76 + 100
	if need + 6 * gap > innerW then
		scale = (innerW - 6 * gap) / need -- the gaps do not shrink, only the tiles
	end
	local w, h = math.floor(76 * scale), math.floor(100 * scale)
	local bw, bh = math.floor(100 * scale), math.floor(124 * scale)
	local total = 6 * w + bw + 6 * gap
	local x = math.floor((innerW - total) / 2)
	for i = 1, 6 do
		put(i, x, bh - h, w, h)
		x += w + gap
	end
	put(7, x, 0, bw, bh)
	return tiles, bh
end

-- Fit a Daily tile's reward text in a box `boxW` wide (QA 11 Dec issue 3: "10 min", "Candy" and "30 min" were cut to
-- "10...", "Can...", "30..."; retest 2: "60.1M", "Candy" and "90.2M" shrank to about 12 px beside 20 px values). The
-- runtime fitter was measuring before the tile had its width, so the size is worked out here instead, from a per
-- character width table (heavy font plus outline, generous) rather than one flat allowance, so narrow glyphs such as
-- digits and dots no longer pay for a wide letter. One line when it fits at `minSize`; otherwise two lines split at the
-- space nearest the middle; an unsplittable word shrinks as far as it must (floor 9). Never cut with dots.
PanelModels.DAILY_MIN_SIZE = 16 -- one line only when it reaches this; otherwise two lines (QA retest 2: 12 px beside 20 px)
PanelModels.DAILY_GLYPH = 0.72 -- the widest single glyph, kept as the upper bound for callers and tests
local NARROW = { ["."] = 0.32, [","] = 0.32, [":"] = 0.32, ["!"] = 0.32, ["'"] = 0.3, [" "] = 0.3, i = 0.4, l = 0.4, j = 0.4, t = 0.5, f = 0.5, r = 0.5, ["1"] = 0.5 }
local WIDE = { M = 0.95, W = 0.95, m = 0.95, w = 0.85, K = 0.78, ["%"] = 0.9 }
-- Width of `text` in units of one pixel of font size.
function PanelModels.textUnits(text: string): number
	local sum = 0
	for i = 1, #text do
		local ch = string.sub(text, i, i)
		sum += NARROW[ch] or WIDE[ch] or (if string.match(ch, "%u") then 0.72 else 0.6)
	end
	return math.max(sum, 0.5)
end

-- UI pass 7: the seven day tiles in ONE row, scroll-free on every device (brand book: Daily). Tiles share the
-- width evenly, are never taller than 1.4 times their width, and the row is centred in the space it is given.
-- Today's tile is the same size as the rest; it reads as raised through its colour and block edge, not by growing.
PanelModels.DAILY7_GAP = 8 + 3 + 3 -- 8 px between drawn day tiles (each draws a 3 px outline outside its box)
function PanelModels.dailyRow(innerW: number, maxH: number, gapIn: number?): ({ DailyTile }, number)
	local gap = gapIn or PanelModels.DAILY7_GAP
	local w = math.floor((innerW - 6 * gap) / 7)
	local h = math.floor(math.max(72, math.min(maxH, w * 1.4)))
	local x0 = math.floor((innerW - (7 * w + 6 * gap)) / 2)
	local tiles: { DailyTile } = {}
	for day = 1, 7 do
		tiles[day] = { day = day, x = x0 + (day - 1) * (w + gap), y = 0, w = w, h = h }
	end
	return tiles, h
end

function PanelModels.dailyAmountFit(text: string, boxW: number, maxSize: number, minSize: number): { size: number, lines: { string } }
	local avail = math.max(boxW - 2, 1)
	local function sizeFor(s: string): number
		return math.floor(avail / PanelModels.textUnits(s) + 0.3)
	end
	local one = sizeFor(text)
	if one >= minSize then
		return { size = math.min(one, maxSize), lines = { text } }
	end
	local best, bestDist = nil, math.huge
	for i = 1, #text do
		if string.sub(text, i, i) == " " and math.abs(i - #text / 2) < bestDist then
			best, bestDist = i, math.abs(i - #text / 2)
		end
	end
	if not best then
		-- one long word: a smaller single line beats a word broken in two (never below 9)
		return { size = math.max(math.min(one, maxSize), 9), lines = { text } }
	end
	local a, b = string.sub(text, 1, best - 1), string.sub(text, best + 1)
	return { size = math.max(math.min(sizeFor(a), sizeFor(b), maxSize), 9), lines = { a, b } }
end

-- Scale for a button's breathing glow ring so the ring stays inside the free gap above and below the button
-- (QA 11 Dec issue 6: the Rebirth ring overlapped the progress bar). `gap` is the layout padding to the next row,
-- `stroke` the ring's own outline, `peak` the breathe scale of the button. Clamped to a ring that still reads.
function PanelModels.ringScale(buttonH: number, gap: number, stroke: number, peak: number): number
	local allow = math.max(gap - 2 - stroke, 0)
	local k = (buttonH + 2 * allow) / math.max(buttonH, 1) / math.max(peak, 1)
	return math.clamp(k, 1.02, 1.4)
end

-- Which HUD side button, if any, a point lands on: rects is { { id, x, y, w, h } } in the same space as `points`.
-- Several points are tried because a tap reports its position with and without the top-bar inset.
export type HitRect = { id: string, x: number, y: number, w: number, h: number }
function PanelModels.hitButton(points: { { x: number, y: number } }, rects: { HitRect }): string?
	for _, p in points do
		for _, r in rects do
			if p.x >= r.x and p.x <= r.x + r.w and p.y >= r.y and p.y <= r.y + r.h then
				return r.id
			end
		end
	end
	return nil
end

-- Index set card columns. The claim button breathes (about 6 percent bigger and a glow beyond that), so the bar column
-- and the button column keep a 14 px gutter and the button keeps a 16 px margin to the card edge: before, the gutter was
-- 2 px and the breathing button overlapped the bar's right end and spilled past the card (QA 11 Dec retest 2).
-- Returns the left (bar) width and the right column's x.
PanelModels.SET_GUTTER = 14
PanelModels.SET_MARGIN_RIGHT = 16
function PanelModels.setCardColumns(W: number, rightW: number): (number, number)
	if rightW <= 0 then
		return W - 28, W
	end
	local rx = W - rightW - PanelModels.SET_MARGIN_RIGHT
	local leftW = rx - PanelModels.SET_GUTTER - 14
	return leftW, rx
end

-- Points to hit-test a backdrop tap against HUD rects. The rects are AbsolutePosition values, which exclude the top
-- inset; GetMouseLocation includes it (QA 11 Dec retest 2: tapping Index hit the button one row lower, 58 px off).
-- So the tap's own `input.Position` (no inset) goes first and the mouse location is only a fallback with the inset
-- taken off. No "plus inset" candidate: that is the wrong space and could only ever hit a neighbour.
function PanelModels.tapPoints(inputPos: { x: number, y: number }?, mouse: { x: number, y: number }?, inset: { x: number, y: number }): { { x: number, y: number } }
	local out = {}
	if inputPos then
		table.insert(out, { x = inputPos.x, y = inputPos.y })
	end
	if mouse and not inputPos then
		table.insert(out, { x = mouse.x - inset.x, y = mouse.y - inset.y })
	end
	return out
end

export type PathDot = { x: number, y: number, segment: number, order: number } -- segment i links day i to day i+1
-- Dotted path (5 px dots, 7 px apart) between tile centres, only inside a row (rows wrap on phone portrait).
function PanelModels.pathDots(tiles: { DailyTile }): { PathDot }
	local dots: { PathDot } = {}
	for i = 1, #tiles - 1 do
		local a, b = tiles[i], tiles[i + 1]
		if math.abs(a.cy - b.cy) < 1 or math.abs((a.y + a.h) - (b.y + b.h)) < 1 then
			local ax, ay = a.x + a.w, a.y + a.h / 2
			local bx, by = b.x, b.y + b.h / 2
			-- the tiles in a row share a baseline, not a centre line, so the path runs along the lower tile's middle
			local y = math.min(math.max(ay, by), math.min(a.y + a.h, b.y + b.h) - 8)
			local len = bx - ax
			local n = math.max(2, math.floor(len / 7))
			for k = 1, n do
				table.insert(dots, { x = ax + (k - 0.5) * len / n, y = y, segment = i, order = k })
			end
		end
	end
	return dots
end

-- A segment is filled once the day it leaves from has been claimed.
function PanelModels.segmentFilled(days: { DailyDay }, segment: number): boolean
	local d = days[segment]
	return d ~= nil and d.status == "claimed"
end

-- Seconds until the next UTC day (the daily reset the server uses).
function PanelModels.dailyCountdown(nowUnix: number): number
	return 86400 - (nowUnix % 86400)
end

export type Beat = { at: number, id: string }
-- The claim celebration, as beats (seconds from the tap). Panels/Daily runs them; input on the tile is ignored until `total`.
PanelModels.DAILY_CELEBRATION = {
	total = 1.6,
	beats = {
		{ at = 0.00, id = "pop" }, -- tile pops, rays, sting
		{ at = 0.15, id = "lift" }, -- reward icon lifts out of the tile
		{ at = 0.35, id = "fly" }, -- coins fly, luck flies, pod pops
		{ at = 0.40, id = "confetti" },
		{ at = 0.55, id = "stamp" }, -- check stamp slams on
		{ at = 0.80, id = "path" }, -- path fills to the next tile, button becomes the countdown
	} :: { Beat },
}

------------------------------------------------------------------------ rebirth (hold to confirm, layout)
PanelModels.HOLD_SECONDS = 1.2
PanelModels.HOLD_TICK = 0.2
PanelModels.HOLD_DRAIN = 0.2

-- startedAt nil means not holding. Progress is linear; complete when the full time has been held.
function PanelModels.holdProgress(startedAt: number?, now: number, duration: number?): (number, boolean)
	if startedAt == nil then
		return 0, false
	end
	local d = duration or PanelModels.HOLD_SECONDS
	if now - startedAt >= d - 1e-9 then
		return 1, true
	end
	return math.clamp((now - startedAt) / d, 0, 1), false
end

-- Tick times (seconds into the hold) and a rising volume for each, one tick per 0.2 s.
function PanelModels.holdTicks(duration: number?): { { at: number, volume: number } }
	local d = duration or PanelModels.HOLD_SECONDS
	local n = math.floor(d / PanelModels.HOLD_TICK + 1e-6)
	local out = {}
	for i = 1, n do
		table.insert(out, { at = i * PanelModels.HOLD_TICK, volume = 0.3 + 0.6 * (i / n) })
	end
	return out
end

function PanelModels.rebirthNeed(cost: number, coins: number): number
	return math.max(0, math.ceil(cost - coins))
end

export type RebirthLayout = { tier: string, hero: number, lists: number, cost: number, bar: number, button: number, count: number, perks: number }
-- Row heights from the room there is, so the hold button never leaves the window. Tiers: full (hero at least 120),
-- compact (shorter hero, lists kept), tight (one-line keep/lose note).
-- withPerks: leave room for the perk picker (a row of chips at the touch minimum plus a line of text). The default
-- (false) is the pre-perk layout.
function PanelModels.rebirthLayout(avail: number, minTouch: number, withPerks: boolean?): RebirthLayout
	local gap = 8
	local btn = math.max(68, minTouch + 8)
	local perks = if withPerks then minTouch + 26 else 0
	local tiers: { RebirthLayout } = {
		{ tier = "full", hero = 132, lists = 84, cost = 32, bar = 16, button = btn, count = 22, perks = perks },
		{ tier = "compact", hero = 92, lists = 68, cost = 28, bar = 14, button = math.max(minTouch, 60), count = 0, perks = perks },
		{ tier = "tight", hero = 64, lists = 34, cost = 24, bar = 12, button = minTouch, count = 0, perks = perks },
	}
	for _, r in tiers do
		local n, sum = 0, 0
		for _, h in { r.hero, r.lists, r.cost, r.bar, r.button, r.count, r.perks } do
			if h > 0 then
				n += 1
				sum += h
			end
		end
		if sum + (n - 1) * gap <= avail then
			return r
		end
	end
	return tiers[3]
end

------------------------------------------------------------------------ settings
export type SettingRow = { key: string, copy: string, on: boolean }
local SETTING_ROWS = {
	{ key = "lowEffects", copy = "settingsLowEffects" },
	{ key = "reducedMotion", copy = "settingsReducedMotion" },
	{ key = "music", copy = "settingsMusic" },
	{ key = "sfx", copy = "settingsSfx" },
	{ key = "skipCinematics", copy = "settingsSkip" },
	{ key = "autoFire", copy = "settingsAutoFire" }, -- aim11: default ON
	{ key = "rewardsFull", copy = "settingsRewardsFull" }, -- off = Compact reward pop-ups (the default)
}
function PanelModels.settingsRows(settings: { [string]: any }?): { SettingRow }
	local out: { SettingRow } = {}
	for _, r in SETTING_ROWS do
		-- music and sfx default to on in PlayerData; everything else defaults to off
		local default = r.key == "music" or r.key == "sfx" or r.key == "autoFire"
		local v = if settings then settings[r.key] else nil
		table.insert(out, { key = r.key, copy = r.copy, on = if v == nil then default else v == true })
	end
	return out
end

function PanelModels.settingsRowHeight(minTouch: number): number
	return math.max(64, minTouch + 8)
end

-- Toggle: track 64 x 34, knob 28; knob x is 3 (off) or 33 (on).
PanelModels.TOGGLE = { w = 64, h = 34, knob = 28, offX = 3, onX = 33 }
function PanelModels.knobX(on: boolean): number
	return if on then PanelModels.TOGGLE.onX else PanelModels.TOGGLE.offX
end

------------------------------------------------------------------------ unlock
function PanelModels.islandHeader(island: { palette: { number }? }?): (number?, number?)
	local p = if island then island.palette else nil
	if p and p[1] and p[2] then
		return p[1], p[2]
	end
	return nil, nil
end

-- Tint for a pod icon: the main colour of the island the pod belongs to, so a pod is never a plain white oval.
function PanelModels.podTint(island: string?, islandById: { [string]: any }, fallback: number): number
	local isl = if island then islandById[island] else nil
	local p = if isl and type(isl.palette) == "table" then isl.palette[1] else nil
	return if type(p) == "number" then p else fallback
end

-- Tint for a Daily pod reward: the same island colour the Pod Shop draws for that pod (`podTint` on the egg's island).
-- Daily used the teal button colour while the Pod Shop drew Candy pink.
function PanelModels.eggTint(egg: { island: string? }?, islandById: { [string]: any }, fallback: number): number
	return PanelModels.podTint(if egg then egg.island else nil, islandById, fallback)
end

-- Short forms so one-line labels never truncate (QA 10 Dec issue 9). Shop titles drop a trailing "(30 min)" (the
-- blurb already says it); pod names drop the word "Pod" (the tile or row shows a pod icon).
function PanelModels.shortTitle(name: string): string
	local out = string.gsub(name, "%s*%b()", "")
	out = string.gsub(out, "%s+$", "")
	return if out == "" then name else out
end

function PanelModels.podShort(name: string): string
	local out = string.gsub(name, "%s+Pod$", "")
	return if out == "" then name else out
end

return PanelModels
