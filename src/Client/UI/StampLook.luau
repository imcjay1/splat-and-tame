--!strict
-- How the Stage Stamps (pass 9, docs/retention9.md R5) and the Legendary pity meter (R3) look in the Index. Pure: no
-- requires and no Roblox globals, so Lune tests it; Panels/Index.luau and StampMoment.luau draw what this returns.
--   * The stamp strip: one band under the Index collection header, on the tab of the island the player stands on.
--     Medal, "Clover Steps stamp" over "2 of 3 species: Puff Bun, Clovertoe, ?", and on the right one chip: the
--     Legendary meter where pity runs there, else the stamps still to go for the next skill point.
--   * The stamp book: a card over the Index with one section per island, 20 stage tiles each.
-- Words come in from Copy; nothing here is player-facing text except the separators.

local StampLook = {}

export type Rect = { x: number, y: number, w: number, h: number }

local function pick(t: { number }, form: string?): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end
StampLook.pick = pick

------------------------------------------------------------------------ the strip
-- Design px per form { phone, tablet, desktop }. 48 on phones: the whole strip is the stamp book's tap target, so it
-- stays at or above the 44 pt touch minimum on every device.
StampLook.STRIP = { h = { 48, 52, 52 }, pad = { 12, 14, 14 }, icon = { 28, 32, 32 }, chipW = { 200, 220, 236 }, chipH = { 34, 36, 36 }, gap = 12 }

export type StripRects = { h: number, icon: Rect, title: Rect, line: Rect, chip: Rect }

-- The strip across `w` design px: the medal on the left, two text lines beside it, one chip on the right. The chip is
-- never wider than a third of the strip, and the text column always keeps at least 120 px.
function StampLook.strip(w: number, form: string?): StripRects
	local S = StampLook.STRIP
	local h, pad, icon = pick(S.h, form), pick(S.pad, form), pick(S.icon, form)
	local chipH = pick(S.chipH, form)
	local chipW = math.min(pick(S.chipW, form), math.floor(w / 3))
	local textX = pad + icon + S.gap
	local textW = math.max(120, w - textX - S.gap - chipW - pad)
	local titleH = math.floor((h - 8) * 0.5)
	return {
		h = h,
		icon = { x = pad, y = math.floor((h - icon) / 2), w = icon, h = icon },
		title = { x = textX, y = 4, w = textW, h = titleH },
		line = { x = textX, y = 4 + titleH, w = textW, h = h - 8 - titleH },
		chip = { x = w - pad - chipW, y = math.floor((h - chipH) / 2), w = chipW, h = chipH },
	}
end

-- "Puff Bun, Clovertoe, ?": the caught species by name and a "?" for each one still to find, in set order. When the
-- whole list would pass `maxChars`, the caught names are dropped and only the count of question marks is kept by the
-- caller's short template (returns nil so the caller can say "{n} to find").
function StampLook.speciesList(names: { string }, caught: { boolean }, unknown: string, maxChars: number): string?
	local parts: { string } = {}
	for i, name in names do
		parts[i] = if caught[i] then name else unknown
	end
	local s = table.concat(parts, ", ")
	if #s > maxChars then
		return nil
	end
	return s
end

-- Characters that fit a line `w` px wide at `size` px type (an average glyph is a little over half the size).
function StampLook.charsFor(w: number, size: number): number
	return math.max(8, math.floor(w / math.max(1, size * 0.55)))
end

------------------------------------------------------------------------ the pity meter
export type Pity = { show: boolean, left: number, ratio: number, due: boolean, threshold: number }

-- The Legendary pity meter for `count` tames since the last Legendary (PlayerData.pity.sinceLegendary) against the
-- threshold where the player stands (Logic/Rolls.pityThreshold). Hidden where pity is off (threshold 0: early
-- Puffmeadow). `due` = the server spawns a Legendary reserved for the player now (it waits nearby until tamed).
function StampLook.pity(count: number?, threshold: number?): Pity
	local th = if type(threshold) == "number" and threshold > 0 then math.floor(threshold) else 0
	if th <= 0 then
		return { show = false, left = 0, ratio = 0, due = false, threshold = 0 }
	end
	local c = if type(count) == "number" and count == count then math.max(0, math.floor(count)) else 0
	local left = math.max(0, th - c)
	return { show = true, left = left, ratio = math.clamp(c / th, 0, 1), due = left == 0, threshold = th }
end

-- The toast nudges while playing (no HUD slot, so the phone HUD budget is untouched): one as the meter crosses into
-- the last 50 and the last 10 tames, and one when the Legendary is due. nil otherwise. Only between two readings at the
-- same threshold (walking to another island changes the threshold, which is not progress).
StampLook.NUDGES = { 50, 10 }
function StampLook.pityNudge(before: Pity?, now: Pity): string?
	if before == nil or not before.show or not now.show or before.threshold ~= now.threshold then
		return nil
	end
	if now.due and not before.due then
		return "due"
	end
	for _, n in StampLook.NUDGES do
		if before.left > n and now.left <= n and now.left > 0 then
			return "near"
		end
	end
	return nil
end

------------------------------------------------------------------------ the stamp book
StampLook.BOOK = {
	maxW = { 720, 860, 900 }, pad = { 12, 16, 16 }, headH = { 48, 52, 56 }, close = { 44, 48, 52 },
	tile = { 52, 60, 64 }, sectionHead = 28, gap = 14, -- 8 px between drawn tiles, each with a 3 px outline
}

export type BookRects = {
	card: Rect, title: Rect, sub: Rect, close: Rect, scroll: Rect,
	cols: number, tile: number, gap: number, sectionH: number, contentH: number,
}

-- The book card inside a `winW` x `winH` window (design px), for `stagesPerIsland` tiles in each of `islands`
-- sections. The card is centred, 12 px clear of the window on every side; its head row (title, the count line and
-- the close button) never scrolls, the sections do.
function StampLook.book(winW: number, winH: number, form: string?, islands: number, stagesPerIsland: number): BookRects
	local B = StampLook.BOOK
	local pad, headH, close = pick(B.pad, form), pick(B.headH, form), pick(B.close, form)
	local W = math.min(pick(B.maxW, form), winW - 24)
	local H = winH - 24
	local x, y = math.floor((winW - W) / 2), 12
	local tileWanted = pick(B.tile, form)
	local innerW = W - 2 * pad - 8 -- room for the scroll bar
	local cols = math.max(5, math.floor((innerW + B.gap) / (tileWanted + B.gap)))
	cols = math.min(cols, 10)
	local tile = math.min(tileWanted, math.floor((innerW - (cols - 1) * B.gap) / cols))
	local rows = math.ceil(stagesPerIsland / cols)
	local sectionH = B.sectionHead + 8 + rows * tile + (rows - 1) * B.gap + 16
	local scrollY = y + pad + headH + 12
	return {
		card = { x = x, y = y, w = W, h = H },
		title = { x = x + pad, y = y + pad, w = W - 2 * pad - close - 12, h = math.floor(headH * 0.55) },
		sub = { x = x + pad, y = y + pad + math.floor(headH * 0.55), w = W - 2 * pad - close - 12, h = headH - math.floor(headH * 0.55) },
		close = { x = x + W - pad - close, y = y + pad + math.floor((headH - close) / 2), w = close, h = close },
		scroll = { x = x + pad, y = scrollY, w = W - 2 * pad, h = y + H - pad - scrollY },
		cols = cols, tile = tile, gap = B.gap, sectionH = sectionH, contentH = islands * sectionH,
	}
end

-- A stage tile's state in the book: "stamped", "open" (unlocked, set not complete), "locked" (stage not unlocked yet).
function StampLook.tileState(stamped: boolean, unlocked: boolean): string
	if stamped then
		return "stamped"
	end
	return if unlocked then "open" else "locked"
end

------------------------------------------------------------------------ the stamp moment
-- Timings of the centre moment (StampMoment): the card pops, the stamp slams down at `slamAt` (the thud), and it
-- leaves by itself after `hold` seconds (the first stamp ever, which carries the one-line intro, after `holdFirst`).
-- Taps in the first `tapGuard` seconds are ignored so a firing thumb cannot skip it (brand book 8).
StampLook.MOMENT = { slamAt = 0.28, slamFrom = 2.4, slamSeconds = 0.16, hold = 2.8, holdFirst = 4.5, tapGuard = 0.6, enqueueDelay = 1.0 }

-- The card size of the moment for a `viewW` x `viewH` viewport (design px): popup proportions (brand book 5), never
-- under 300 x 220.
function StampLook.momentSize(viewW: number, viewH: number, form: string?): (number, number)
	local wShare = if form == "desktop" then 0.30 elseif form == "tablet" then 0.40 else 0.50
	local w = math.clamp(math.floor(viewW * wShare), 300, 420)
	local h = math.clamp(math.floor(viewH * 0.62), 220, 300)
	return w, h
end

return StampLook
