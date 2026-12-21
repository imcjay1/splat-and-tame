--!strict
-- The egg altar panel (16 Dec rework): every number it shows and every decision it makes. Pure: config, coins,
-- sizes and bleeds come in, so Lune tests it (tests/eggs_altar.spec.luau). Panels/StageEgg.luau only draws it.
--
--   odds(...)           the rarity strip: the chance of each rarity on one open (the stage's weights, the altar's
--                       Rare-and-better boost, luck on the luck-affected rarities), lowest first
--   newChance(...)      the chance one open is a species the player has not found (the lit marker)
--   buttons(...)        Open 1, Open 3 and Open Max: how many each opens now, what it costs, whether it can
--   afterOpen(res)      what the panel does with a BuyStageEggs answer: it always stays open
--   autoStep(...)       Auto: open again, or stop and why
--   layout(W, H, sz)    where everything goes in the popup's body (design px), and bodyHeight for popupBody
--
-- The server re-checks everything (price, coins, distance, cap); nothing here is trusted.

local AltarModel = {}

export type Rarity = { id: string, rank: number, spawnWeight: number?, luckAffected: boolean? }
export type OddsRow = { rarity: string, rank: number, p: number }

local function num(v: any): number
	return if type(v) == "number" and v == v and v > -math.huge and v < math.huge then v else 0
end

-- Mirrors Logic/EggShop.boostWeights + Logic/PodOdds.rows (the stage part; the band's rare Mythic and Secret
-- upgrade is left off the strip, it is under one in a thousand). species: the stage's species list; rarityOf(id).
function AltarModel.odds(rarities: { Rarity }, weights: { [string]: number }, species: { string }, rarityOf: (string) -> string?,
	boost: number, minRank: number, luck: number): { OddsRow }
	local present: { [string]: boolean } = {}
	for _, id in species do
		local r = rarityOf(id)
		if r then
			present[r] = true
		end
	end
	local l = if num(luck) > 0 then luck else 1
	local b = if num(boost) > 0 then boost else 1
	local list: { OddsRow } = {}
	local total = 0
	for _, r in rarities do
		local w = num(weights[r.id])
		if r.spawnWeight ~= nil and w > 0 and present[r.id] then
			w *= (if r.rank >= minRank then b else 1) * (if r.luckAffected then l else 1)
			table.insert(list, { rarity = r.id, rank = r.rank, p = w })
			total += w
		end
	end
	if total <= 0 then
		return {}
	end
	for _, row in list do
		row.p /= total
	end
	table.sort(list, function(a: OddsRow, c: OddsRow): boolean
		return a.rank < c.rank
	end)
	return list
end

-- P(a species not yet found) on one open: each rarity's chance x the share of its stage species still missing.
function AltarModel.newChance(rows: { OddsRow }, species: { string }, rarityOf: (string) -> string?, found: (string) -> boolean): number
	local total: { [string]: number } = {}
	local missing: { [string]: number } = {}
	for _, id in species do
		local r = rarityOf(id)
		if r then
			total[r] = (total[r] or 0) + 1
			if not found(id) then
				missing[r] = (missing[r] or 0) + 1
			end
		end
	end
	local p = 0
	for _, row in rows do
		local n = total[row.rarity] or 0
		if n > 0 then
			p += row.p * (missing[row.rarity] or 0) / n
		end
	end
	return math.clamp(p, 0, 1)
end

-- Same rule as Logic/EggShop.altarCount (the server's): never past the cap or the coins.
function AltarModel.count(coins: number, price: number, want: number, cap: number): number
	if num(price) <= 0 then
		return 0
	end
	return math.max(0, math.min(want, cap, math.floor(math.max(0, num(coins)) / price)))
end

export type Button = { id: string, want: number, count: number, cost: number, enabled: boolean }
-- Open 1 and Open 3 open exactly that many (greyed until affordable); Open Max opens as many as the coins pay for,
-- up to the cap (shows the cap's cost when not one is affordable, so the price is always on the button).
function AltarModel.buttons(coins: number, price: number, cap: number, multi: number, locked: boolean?): { Button }
	local out: { Button } = {}
	for _, spec in { { id = "one", want = 1 }, { id = "three", want = multi }, { id = "max", want = cap } } do
		local n = AltarModel.count(coins, price, spec.want, cap)
		local exact = spec.id ~= "max"
		local enabled = not locked and (if exact then n >= spec.want else n >= 1)
		local shown = if exact then spec.want elseif n >= 1 then n else 1
		table.insert(out, { id = spec.id, want = spec.want, count = if exact then spec.want else n, cost = shown * price, enabled = enabled })
	end
	return out
end

export type After = { stayOpen: boolean, results: { any }, mode: string, toast: string? }
-- A BuyStageEggs answer: play what hatched (one pod: the full moment; more: the grid, best pull big), then the panel
-- is still there for the next press. A refusal is a toast; the panel stays either way.
function AltarModel.afterOpen(res: any, codeToKey: { [string]: string }): After
	if type(res) ~= "table" or not res.ok then
		local code = if type(res) == "table" then res.code else nil
		return { stayOpen = true, results = {}, mode = "none", toast = codeToKey[code or ""] or "Busy" }
	end
	local tames = if type(res.data) == "table" and type(res.data.tames) == "table" then res.data.tames else {}
	return { stayOpen = true, results = tames, mode = if #tames > 1 then "grid" else "one", toast = nil }
end

-- Auto: keep opening one at a time while it is on and affordable; stop on the player, coins, a refusal, or a
-- Legendary-or-better / new species pull (so the big moment is not buried).
function AltarModel.autoStep(on: boolean, coins: number, price: number, last: { any }?, rankOf: (string) -> number, legendaryRank: number): (boolean, string?)
	if not on then
		return false, "Player"
	end
	for _, r in last or {} do
		if (rankOf(r.rarity) or 1) >= legendaryRank then
			return false, "Rare"
		end
		if r.isNewToIndex then
			return false, "NewSpecies"
		end
	end
	if num(coins) < price then
		return false, "Coins"
	end
	return true, nil
end

------------------------------------------------------------------------ layout
export type Rect = { x: number, y: number, w: number, h: number }
export type Bleed = { top: number, side: number, bottom: number }
export type Sizes = { heading: number, label: number, chip: number, button: number, touch: number }
export type Bleeds = { card: Bleed, button: Bleed, chip: Bleed }
export type Layout = {
	wide: boolean,
	compact: boolean, -- Auto sits beside the new-species marker
	egg: Rect, -- the egg card (pink art tile, bobbing pod, name, luck)
	art: Rect, -- the pod itself, inside egg (card-relative)
	name: Rect, luck: Rect, -- card-relative
	oddsTitle: Rect, chips: { Rect }, newMark: Rect,
	one: Rect, three: Rect, max: Rect,
	auto: Rect, autoLabel: Rect,
}

local CARD_GAP = 12 -- drawn gap card | anything
local GAP = 8 -- drawn gap between siblings

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

-- Height of the right-hand column (or the stack under the egg when narrow), with chips in `chipRows` rows.
local function columnH(sz: Sizes, b: Bleeds, chipRows: number): number
	local btnH = math.max(sz.button, sz.touch) + sz.label + 6
	local autoH = math.max(sz.touch, 36)
	local chipStep = sz.chip + b.chip.top + b.chip.bottom + GAP
	return sz.label + GAP + b.chip.top
		+ chipRows * chipStep - GAP - b.chip.top - b.chip.bottom + b.chip.bottom -- the chip rows
		+ GAP + b.chip.top + sz.chip + b.chip.bottom -- the new-species marker
		+ CARD_GAP + b.button.top + btnH + b.button.bottom
		+ GAP + autoH
end

AltarModel.WIDE_MIN = 460
AltarModel.CHIP_MIN = 92 -- a rarity chip narrower than this wraps the strip to two rows

local function chipRowsFor(w: number, n: number): number
	if n <= 0 then
		return 1
	end
	local per = math.max(1, math.floor((w + GAP) / (AltarModel.CHIP_MIN + GAP)))
	return math.ceil(n / per)
end

-- The body the popup asks for (Panels: module.popupBody) at a typical width of the form.
function AltarModel.bodyHeight(sz: Sizes, b: Bleeds, nOdds: number, w: number): number
	local wide = w >= AltarModel.WIDE_MIN
	local leftW = if wide then math.clamp(math.floor(w * 0.36), 150, 260) else w
	local rw = if wide then w - leftW - b.card.side * 2 - CARD_GAP else w
	local col = columnH(sz, b, chipRowsFor(rw, nOdds))
	if wide then
		return math.max(col, 220) + 4
	end
	return b.card.top + 190 + b.card.bottom + CARD_GAP + col + 4
end

function AltarModel.layout(W: number, H: number, sz: Sizes, b: Bleeds, nOdds: number): Layout
	local wide = W >= AltarModel.WIDE_MIN
	local cb = b.card
	local btnH = math.max(sz.button, sz.touch) + sz.label + 6 -- two lines: "Open 3" over the price
	local autoH = math.max(sz.touch, 36)
	local leftW, rx, rw, ry, eggH
	local side = math.max(b.chip.side, b.button.side) -- the right column's widest drawn edge
	if wide then
		leftW = math.clamp(math.floor(W * 0.36), 150, 260)
		rx = cb.side + leftW + cb.side + CARD_GAP + side
		rw = W - rx - side
		ry = 0
		eggH = H - cb.top - cb.bottom
	else
		leftW = W - cb.side * 2
		local col = columnH(sz, b, chipRowsFor(W, nOdds))
		eggH = math.max(120, H - col - CARD_GAP - cb.top - cb.bottom)
		rx = side
		rw = W - side * 2
		ry = cb.top + eggH + cb.bottom + CARD_GAP
	end
	local egg = rect(cb.side, cb.top, leftW, eggH)
	-- inside the egg card: the pod as large as the card allows, the name and the luck chip under it
	local inner = 12
	local textH = sz.heading + 6 + sz.chip
	local artSize = math.max(56, math.min(egg.w - inner * 2, egg.h - inner * 2 - textH - 8))
	local art = rect((egg.w - artSize) / 2, inner, artSize, artSize)
	local name = rect(inner, art.y + artSize + 8, egg.w - inner * 2, sz.heading)
	local luckW = math.min(egg.w - inner * 2, 120)
	local luck = rect((egg.w - luckW) / 2, name.y + sz.heading + 6, luckW, sz.chip)
	-- the right column: the odds strip title, the chips, the marker, the three Open buttons, Auto
	local y = ry
	local oddsTitle = rect(rx, y, rw, sz.label)
	y += sz.label + GAP + b.chip.top
	local rows = chipRowsFor(rw, nOdds)
	local per = math.max(1, math.ceil(nOdds / rows))
	local chipW = math.floor((rw - (per - 1) * (GAP + b.chip.side * 2)) / per)
	local chips: { Rect } = {}
	for i = 1, nOdds do
		local row = math.floor((i - 1) / per)
		local col = (i - 1) % per
		chips[i] = rect(rx + col * (chipW + GAP + b.chip.side * 2), y + row * (sz.chip + b.chip.top + b.chip.bottom + GAP), chipW, sz.chip)
	end
	y += rows * (sz.chip + b.chip.top + b.chip.bottom + GAP) - b.chip.top
	y += b.chip.top
	local newMark = rect(rx, y, rw, sz.chip)
	-- short phone windows: Auto shares the marker's row (its label shortens to "Auto") instead of a row of its own
	local colTop = if wide then 0 else ry
	local compact = colTop + columnH(sz, b, rows) > H
	local autoW, autoLblW = 64, math.min(90, math.floor(rw * 0.22))
	local auto, autoLabel
	if compact then
		local rowH = math.max(sz.chip, 36)
		newMark = rect(rx, y + (rowH - sz.chip) / 2, rw - autoW - autoLblW - 2 * GAP - b.chip.side, sz.chip)
		autoLabel = rect(rx + rw - autoW - GAP - autoLblW, y + (rowH - sz.label) / 2, autoLblW, sz.label)
		auto = rect(rx + rw - autoW, y + (rowH - 36) / 2, autoW, 36)
		y += rowH - sz.chip
	end
	y += sz.chip + b.chip.bottom + CARD_GAP + b.button.top
	local bw = math.floor((rw - 2 * (GAP + b.button.side * 2)) / 3)
	local one = rect(rx, y, bw, btnH)
	local three = rect(rx + bw + GAP + b.button.side * 2, y, bw, btnH)
	local max = rect(rx + 2 * (bw + GAP + b.button.side * 2), y, rw - 2 * (bw + GAP + b.button.side * 2), btnH)
	y += btnH + b.button.bottom + GAP
	if not compact then
		auto = rect(rx, y + (autoH - 36) / 2, autoW, 36)
		autoLabel = rect(rx + autoW + 12, y + (autoH - sz.label) / 2, rw - autoW - 12, sz.label)
	end
	return {
		wide = wide, compact = compact, egg = egg, art = art, name = name, luck = luck,
		oddsTitle = oddsTitle, chips = chips, newMark = newMark, one = one, three = three, max = max,
		auto = auto, autoLabel = autoLabel,
	}
end

-- onb2: the animals one egg can hatch, rarest first, with each one's own chance (its rarity's chance shared by that
-- rarity's species here). At most `max`; the rarest always make it.
AltarModel.MAX_PETS = 5
export type Pet = { id: string, rarity: string, p: number }
function AltarModel.pets(rows: { OddsRow }, species: { string }, rarityOf: (string) -> string?, max: number): { Pet }
	local n: { [string]: number } = {}
	for _, id in species do
		local r = rarityOf(id)
		if r then
			n[r] = (n[r] or 0) + 1
		end
	end
	local out: { Pet } = {}
	for i = #rows, 1, -1 do
		local row = rows[i]
		for _, id in species do
			if rarityOf(id) == row.rarity and #out < max then
				table.insert(out, { id = id, rarity = row.rarity, p = row.p / n[row.rarity] })
			end
		end
	end
	return out
end

-- Where they go: one row over the chip and marker band of the right column (Auto lives under the egg now).
function AltarModel.petTiles(L: Layout, n: number): { Rect }
	local out: { Rect } = {}
	if n <= 0 then
		return out
	end
	local x, y = L.oddsTitle.x + 2, L.oddsTitle.y + 2
	local w = L.oddsTitle.w - 4
	local h = L.newMark.y + L.newMark.h - y
	local tw = math.floor(math.min((w - (n - 1) * GAP) / n, h * 0.95))
	for i = 1, n do
		out[i] = rect(x + (i - 1) * (tw + GAP), y, tw, math.min(h, tw + 34))
	end
	return out
end

-- Auto: its word and switch in the egg card's bottom line, where "Luck x1" said nothing.
function AltarModel.autoRow(L: Layout): (Rect, Rect)
	local y = L.egg.y + L.luck.y + math.floor((L.luck.h - 36) / 2)
	local sw = 64
	return rect(L.egg.x + 14, y, L.egg.w - 28 - sw - 8, 36), rect(L.egg.x + L.egg.w - 14 - sw, y, sw, 36)
end

-- Bob of the pod (px, Motion.loop target): gentle, a fraction of its size.
function AltarModel.bob(artSize: number): number
	return math.max(3, math.floor(artSize * 0.04))
end

return AltarModel
