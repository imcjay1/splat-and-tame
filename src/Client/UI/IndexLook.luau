--!strict
-- How an Index cell and the collection header look (polish pass 8, docs/ui_polish8.md, Index items 1 to 3). Pure: no
-- requires and no Roblox globals, so Lune tests it. Panels/Index.luau draws what this returns.
--   * Undiscovered is not locked: an undiscovered species is its ink silhouette on a paper well with a "?" chip. The
--     padlock is only for species whose island the player has not opened.
--   * Every cell has a 6 px band along the bottom: the rarity's colour once found, paperEdge while unknown.
--   * The header says why to collect: the set count on a short bar, the next Index milestone as an icon and a
--     number, and the set bonus as a goal chip (or its Claim button).

local IndexLook = {}

IndexLook.BAND = 6 -- the rarity band along the bottom of a cell, design px
IndexLook.BAND_LINE = 2 -- the ink line on top of the band (A3: 2 px inside a card), so it reads as a band

-- The band's fill. QA ui8 #12 found no bands: they were drawn in the rarity's EDGE colour, which is exactly the colour
-- of the cell's block edge directly beneath, so band and edge merged into one thicker edge. The band is the rarity's
-- base colour (paperEdge while unknown) under a 2 px ink line, which never matches the edge below it.
function IndexLook.bandFill(found: boolean, rarity: { base: number, edge: number }?, paperEdge: number): number
	if found and rarity then
		return rarity.base
	end
	return paperEdge
end
IndexLook.SILHOUETTE_TRANSPARENCY = 0.2 -- the silhouette at 80 percent

export type CellLook = {
	found: boolean,
	silhouette: boolean, -- draw the creature's silhouette (undiscovered)
	padlock: boolean, -- only for a species on an island the player has not opened
	band: string, -- "rarity" (the rarity's colour) or "paperEdge"
	chip: string?, -- the corner chip text: "x3" when found, "?" when not
}

-- `islandOpen` is false only when the species belongs to an island the player has not opened (Mythic and Secret
-- belong to no island and are never padlocked). `seenText` is the found corner chip ("x3"), `unknownText` the
-- undiscovered one (Copy.panels.indexUnknownChip, "?").
function IndexLook.cell(found: boolean, islandOpen: boolean, seenText: string?, unknownText: string?): CellLook
	if found then
		return { found = true, silhouette = false, padlock = false, band = "rarity", chip = seenText }
	end
	return { found = false, silhouette = true, padlock = not islandOpen, band = "paperEdge", chip = unknownText }
end

-- Is an island open? `islands` is ClientState.islands ({ [IslandId]: true }); unknown state counts as open, like
-- StateView.islandUnlocked, so a missing snapshot never draws a grid of padlocks.
function IndexLook.islandOpen(islands: { [string]: any }?, islandId: string?): boolean
	if islandId == nil or islands == nil then
		return true
	end
	return islands[islandId] == true
end

-- The next Index milestone not yet reached, from RewardModel.Milestone rows, or nil when every one is done.
function IndexLook.nextMilestone(list: { any }?): any?
	for _, m in list or {} do
		if not m.done then
			return m
		end
	end
	return nil
end

-- A milestone's reward as one icon and a number. `coins` is the coin amount already worked out for a Coins reward;
-- `luckShort` is the "{minutes}m" template.
function IndexLook.rewardPart(kind: string?, reward: any, coins: number, fmt: (number) -> string, luckShort: string): { icon: string, text: string }
	local r = reward or {}
	if kind == "LuckBoost" then
		return { icon = "stat_luck", text = (string.gsub(luckShort, "{minutes}", tostring(r.minutes or 0))) }
	elseif kind == "PetXp" then
		return { icon = "stat_xp", text = tostring(r.amount or 0) }
	elseif kind == "Egg" then
		return { icon = "egg", text = tostring(r.amount or 1) }
	end
	return { icon = "coin", text = fmt(coins) }
end

export type Rect = { x: number, y: number, w: number, h: number }
-- Pass 9 (Stage Stamps, R5 and the pity meter, R3): on the tab of the island the player is on, the header folds the
-- stage's stamp into its left column instead of adding a band (a 720p PC must still show two full rows of cells).
-- The name row becomes the stamp row: the medal, "Clover Steps: 2 of 3" and one small pip per species of the set; the
-- bar row gives up room on its right to the Legendary meter (or the next skill point) as a slim pill.
export type StampRects = { icon: Rect, text: Rect, pips: Rect, pip: number, pipGap: number, meter: Rect }
export type HeaderRects = { h: number, name: Rect, bar: Rect, next: Rect, goal: Rect?, stamp: StampRects? }

local function pick(t: { number }, form: string?): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

-- One band, 64 px on tablet and PC: with it the PC body (340 px at 1280 x 720) still shows two full rows of cells.
IndexLook.HEADER = { h = { 76, 64, 64 }, pad = { 12, 14, 14 }, name = { 26, 24, 24 }, bar = { 20, 20, 20 }, chip = { 40, 40, 40 } }
IndexLook.BAR_MAX = 280
IndexLook.MAX_SHARE = 0.45
IndexLook.STACK_W = 480 -- narrower than this (a phone held upright) the chips take a row of their own under the set

-- The header card across `w` design px: the set's name over its bar on the left; on the right, side by side, the next
-- milestone chip and the goal (the set bonus chip, or its Claim button). `hasGoal` is false on Rares, which has no
-- set bonus. Nothing is wider than 45 percent of the card, and the bar stops at 280 px.
IndexLook.STAMP = { rowGap = 11, barGap = 13, gap = 8, pip = 12, pipGap = 4, pipMin = 6, pipsShare = 0.45, meterW = 176, meterShare = 0.5 }

function IndexLook.header(w: number, form: string?, hasGoal: boolean, pips: number?): HeaderRects
	local H = IndexLook.HEADER
	local h, pad = pick(H.h, form), pick(H.pad, form)
	local nameH, barH, chipH = pick(H.name, form), pick(H.bar, form), pick(H.chip, form)
	local stack = w < IndexLook.STACK_W
	local cap = if stack then w else math.floor(w * IndexLook.MAX_SHARE)
	-- 8 px between the drawn edges of the next chip (2 px outline) and the goal, which can be the gold Claim button
	-- (3 px outline): the boxes sit 8 + 2 + 3 apart (owner's rule: nothing touches, no exclusions)
	local gap = 13
	-- the right cluster: next chip then goal, each a share of what is left after the left column's minimum
	local nextW = math.min(math.floor(w * 0.22), 200)
	local goalW = if hasGoal then math.min(math.floor(w * 0.24), 220) else 0
	if stack then
		nextW = if hasGoal then math.floor((w - 2 * pad - gap) / 2) else w - 2 * pad
		goalW = if hasGoal then nextW else 0
	end
	local rightW = if stack then -24 else nextW + (if hasGoal then gap + goalW else 0)
	local leftW = math.min(cap, w - 2 * pad - rightW - 24)
	local top = math.floor((h - (nameH + IndexLook.STAMP.rowGap + barH)) / 2)
	local cy = if stack then h else math.floor((h - chipH) / 2)
	local goalX = w - pad - goalW
	local nextX = if hasGoal then goalX - gap - nextW else w - pad - nextW
	local name = { x = pad, y = top, w = leftW, h = nameH }
	local bar = { x = pad, y = top + nameH + IndexLook.STAMP.rowGap, w = math.min(leftW, IndexLook.BAR_MAX), h = barH }
	local stamp: StampRects? = nil
	local n = if type(pips) == "number" then math.floor(pips) else 0
	if n > 0 then
		local S = IndexLook.STAMP
		-- the rows sit 8 px apart on drawn edges (the bar draws a 3 px outline), so the pair is re-centred
		top = math.floor((h - (nameH + S.rowGap + barH)) / 2)
		name.y = top
		bar.y = top + nameH + S.rowGap
		-- the stamp row, in the name's place: medal, words, pips (pips shrink to fit their share, never under 6 px)
		local icon = { x = pad, y = top, w = nameH, h = nameH }
		local pipsMax = math.floor(leftW * S.pipsShare)
		local pip = math.clamp(math.floor((pipsMax + S.pipGap) / n) - S.pipGap, S.pipMin, S.pip)
		local pipsW = n * pip + (n - 1) * S.pipGap
		local textX = icon.x + icon.w + S.gap
		local pipsX = pad + leftW - pipsW
		local text = { x = textX, y = top, w = math.max(0, pipsX - S.gap - textX), h = nameH }
		-- the bar row: the set bar keeps what the meter pill leaves, 8 px between their outlines (3 and 2 px)
		local meterW = math.min(S.meterW, math.floor(leftW * S.meterShare))
		bar.w = math.min(IndexLook.BAR_MAX, leftW - meterW - S.barGap)
		stamp = {
			icon = icon, text = text, pip = pip, pipGap = S.pipGap,
			pips = { x = pipsX, y = top + math.floor((nameH - pip) / 2), w = pipsW, h = pip },
			meter = { x = pad + leftW - meterW, y = bar.y, w = meterW, h = barH },
		}
	end
	return {
		h = if stack then h + chipH + pad else h,
		name = name,
		bar = bar,
		next = { x = nextX, y = cy, w = nextW, h = chipH },
		goal = if hasGoal then { x = goalX, y = cy, w = goalW, h = chipH } else nil,
		stamp = stamp,
	}
end

return IndexLook
