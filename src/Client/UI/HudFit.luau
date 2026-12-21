--!strict
-- clean11 (Cameron 21 Dec 18:14: "UI and arrows all over the place"): every standing HUD plate hugs what it shows.
-- The wordless tutorial took the words out of the goal card, the coin plate, the stage card and the gate chip but left
-- each at its full layout width: long dark bars with a star, a "0" or a "640" at one end. Layout (Layout.hud) still
-- gives each plate its slot (the MAXIMUM); HudFit says how much of it the content needs and which edge it keeps:
--   goal card   top-left: keeps its left edge (compact phones: its right edge, beside the coin plate)
--   coin plate  top-centre: stays centred
--   stage card and gate chip   top-right: keep the right edge
-- Pure Luau, no requires: tests/clean11_hud.spec.luau checks every plate at phone, iPad, PC and Studio sizes.

local HudFit = {}

export type Rect = { x: number, y: number, w: number, h: number }

HudFit.PAD = 12 -- inner padding at a plate's open end (design px)
HudFit.GLYPH = 0.62 -- the estimate of a glyph's width per point of text size (tests and first frames)

-- A text's width estimate (the runtime measures TextBounds and passes that instead).
function HudFit.estimate(text: string, size: number): number
	return math.ceil(#text * size * HudFit.GLYPH)
end

-- The coin plate: the 3D coin overlaps its left end (1.25 x the height, the count starts 0.75 of it in), then the
-- count, then the +n/s chip if it shows.
function HudFit.coinW(h: number, textW: number, incomeW: number?): number
	local amountX = math.floor(math.floor(h * 1.25) * 0.75)
	local w = amountX + math.max(textW, 0) + (if incomeW and incomeW > 0 then 8 + incomeW + 10 else HudFit.PAD + 2)
	return math.ceil(math.max(w, h * 1.6))
end

-- The goal card. tile: its icon tile's side. textW: the line's width (0: no words). barW: the progress bar's minimum
-- (0: no bar). No words and no bar: just the tile in a square plate.
function HudFit.goalW(h: number, tile: number, textW: number, barW: number, compact: boolean?): number
	if textW <= 0 and barW <= 0 then
		return if compact then h else tile + 20
	end
	local lead = if compact then h + 2 else 10 + tile + 8
	return math.ceil(lead + math.max(textW, barW) + HudFit.PAD + 2)
end

-- spawn11: the reward tail ("Pet slot: 2 stages") sits in the card's right half, REWARD_LEAD short of its middle. The
-- card hugged only the line and the bar, so a short goal left the tail about 50 px and it was cut off: the card's width
-- that gives a tail of `rewardW` its room (0: no tail).
HudFit.REWARD_LEAD = 44
function HudFit.goalRewardCardW(rewardW: number): number
	return if rewardW <= 0 then 0 else math.ceil(2 * (rewardW + HudFit.REWARD_LEAD))
end

-- spawn11: a compact phone's goal line is one line until it would drop under this share of its starting size; then it
-- wraps to two, because a long goal in the 180 pt pill ran off the pill's right end at 844x390.
HudFit.COMPACT_ONE_LINE = 0.8
function HudFit.compactOneLineMin(base: number): number
	return math.max(9, math.floor(base * HudFit.COMPACT_ONE_LINE))
end

-- The gate chip: the gate icon, the price ("640").
function HudFit.chipW(h: number, iconW: number, textW: number): number
	local lead = if iconW > 0 then 10 + iconW + 6 else 6
	return math.ceil(math.max(lead + math.max(textW, 0) + HudFit.PAD, h * 2))
end

-- The stage card at Home during the wordless tutorial: the island badge, the gold Continue arrow and the map glyph.
function HudFit.contW(h: number): number
	return math.max(64, math.floor(h * 1.6))
end
function HudFit.homeCardW(h: number): number
	return 8 + 38 + 6 + HudFit.contW(h) + 8 + 22 + HudFit.PAD
end

-- `w` inside slot `r`, keeping the given edge.
function HudFit.place(r: Rect, w: number, keep: string): Rect
	local fw = math.min(w, r.w)
	local x = if keep == "right" then r.x + r.w - fw elseif keep == "centre" then r.x + (r.w - fw) / 2 else r.x
	return { x = x, y = r.y, w = fw, h = r.h }
end

export type Content = {
	coinText: string, coinSize: number, incomeW: number?,
	goalText: string, goalSize: number, goalBar: boolean,
	chipText: string, chipSize: number,
	home: boolean, wordless: boolean,
}

HudFit.GOAL_BAR_MIN = 120

-- The fitted plates for a Layout.hud() result and what each shows (tests; the runtime does the same piece by piece).
function HudFit.fit(rects: any, c: Content): { coins: Rect, goal: Rect, stage: Rect, gateChip: Rect }
	local compact = rects.compact == true
	local pill = rects.pill
	local coins = HudFit.place(pill, HudFit.coinW(pill.h, HudFit.estimate(c.coinText, c.coinSize), c.incomeW), "centre")
	if compact then
		coins = pill -- the compact phone's plate is already the small fixed pill
	end
	local g = rects.goal
	local tile = math.floor(g.h * 0.72)
	local gw = HudFit.goalW(g.h, tile, if c.goalText == "" then 0 else HudFit.estimate(c.goalText, c.goalSize),
		if c.goalBar then HudFit.GOAL_BAR_MIN else 0, compact)
	local goal = HudFit.place(g, gw, if compact then "right" else "left")
	local st = rects.stage
	local stage = st
	if c.home and c.wordless and not compact then
		stage = HudFit.place(st, HudFit.homeCardW(st.h), "right")
	end
	local gc = rects.gateChip
	local iconW = if rects.gateIcon == false then 0 else math.min(21, gc.h - 4)
	local chip = HudFit.place(gc, HudFit.chipW(gc.h, iconW, HudFit.estimate(c.chipText, c.chipSize)), "right")
	return { coins = coins, goal = goal, stage = stage, gateChip = chip }
end

-- Empty width: how much of a plate is padding beyond what its content needs (0 when it hugs).
function HudFit.slack(drawnW: number, neededW: number): number
	return math.max(0, drawnW - neededW)
end

return HudFit
