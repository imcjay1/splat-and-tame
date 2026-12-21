--!strict
-- Pure: where the touch sprint and auto-run tiles sit (14 Dec movement; design note docs/ui_polish8.md: square HUD
-- tiles stacked above the jump keep-out, never inside it, 12 pt clear of it). No requires, no Roblox globals; the
-- caller passes the HUD frame and Layout's spacing tokens (tests/ui_phone_hud, ui_hud7 and ui_spacing check them).
--
-- All rects are HUD DESIGN px (the same frame and UIScale as Layout.hud), so they compare directly with the HUD.
-- Gaps are measured between what is drawn (the rect plus the ink outline and block edge, Layout.drawn), like
-- tests/ui_spacing. Sprint sits right-aligned just above the jump keep-out; auto-run goes above it (a column) where
-- that clears the HUD, otherwise beside it (a row: compact phones, where the stage pill is right above).

local MovementLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Bleed = { top: number, side: number, bottom: number }
export type View = { viewW: number, viewH: number, scale: number, margin: { top: number, left: number, bottom: number, right: number } }
export type Tokens = {
	tilePt: number, -- tile size, screen pt
	minPt: number, -- smallest the tile may shrink to where the HUD leaves too little room
	jumpGapPt: number, -- drawn tile to the jump keep-out
	tileGapPt: number, -- drawn tile to drawn tile
	hudGapPt: number, -- drawn tile to any other drawn HUD element
	bleed: Bleed, -- design px drawn outside a HUD rect
}
export type Placed = { sprint: Rect, autoRun: Rect, size: number, arrangement: string, fits: boolean }

-- The tokens for one HUD frame. `tb` is Config.Movement.touchButton, `S` Layout.SPACING. QA ui8 (phone coverage
-- 16.7 %): a compact phone's tiles are the 44 pt touch minimum, not 56.
function MovementLayout.tokensFor(info: any, tb: any, S: any): Tokens
	local compact = info.compact == true
	return {
		tilePt = if compact then 44 else tb.tilePt, minPt = if compact then 44 else tb.minPt, jumpGapPt = tb.jumpGapPt,
		tileGapPt = S.tileGap, hudGapPt = S.hudGap[info.form] or 12, bleed = S.hudBleed,
	}
end

function MovementLayout.drawn(r: Rect, b: Bleed): Rect
	return { x = r.x - b.side, y = r.y - b.top, w = r.w + 2 * b.side, h = r.h + b.top + b.bottom }
end

-- Distance between two rects along the axis that separates them (negative = overlap).
function MovementLayout.clearance(a: Rect, b: Rect): number
	return math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), b.y - (a.y + a.h), a.y - (b.y + b.h))
end

local function clearOf(tiles: { Rect }, view: View, tok: Tokens, avoid: { Rect }): boolean
	local m, s = view.margin, view.scale
	for _, r in tiles do
		if r.x < m.left - 1e-9 or r.y < m.top - 1e-9 or r.x + r.w > view.viewW - m.right + 1e-9 or r.y + r.h > view.viewH - m.bottom + 1e-9 then
			return false
		end
		local d = MovementLayout.drawn(r, tok.bleed)
		for _, a in avoid do
			if MovementLayout.clearance(d, MovementLayout.drawn(a, tok.bleed)) * s < tok.hudGapPt - 1e-9 then
				return false
			end
		end
	end
	return true
end

function MovementLayout.union(a: Rect, b: Rect): Rect
	local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
	return { x = x, y = y, w = math.max(a.x + a.w, b.x + b.w) - x, h = math.max(a.y + a.h, b.y + b.h) - y }
end

-- `keep`: the jump keep-out (Layout.keepOuts(info, true)[2]). `jump`: Roblox's jump button in the same design px,
-- when known; on tablets its 120 pt button reaches above the 180 pt keep-out, so the tiles clear both. `avoid`: the
-- HUD rects that stand while the tiles show.
function MovementLayout.place(view: View, keep: Rect, avoid: { Rect }, tok: Tokens, jump: Rect?): Placed
	if jump then
		keep = MovementLayout.union(keep, jump)
	end
	local s = view.scale
	local b = tok.bleed
	local first: Placed? = nil
	-- full size first; where the HUD leaves too little room above the keep-out (big phones), down to minPt
	local pt = tok.tilePt
	while true do
		local size = pt / s
		local x = view.viewW - view.margin.right - size
		-- sprint: its drawn bottom jumpGapPt above the keep-out
		local sprint: Rect = { x = x, y = keep.y - tok.jumpGapPt / s - b.bottom - size, w = size, h = size }
		local column: Rect = { x = x, y = sprint.y - (tok.tileGapPt / s + b.bottom + b.top) - size, w = size, h = size }
		if clearOf({ sprint, column }, view, tok, avoid) then
			return { sprint = sprint, autoRun = column, size = size, arrangement = "column", fits = true }
		end
		local row: Rect = { x = x - (tok.tileGapPt / s + 2 * b.side) - size, y = sprint.y, w = size, h = size }
		local placed: Placed = { sprint = sprint, autoRun = row, size = size, arrangement = "row", fits = clearOf({ sprint, row }, view, tok, avoid) }
		if placed.fits then
			return placed
		end
		first = first or placed
		if pt - 4 < tok.minPt - 1e-9 then
			break
		end
		pt -= 4
	end
	-- QA pass 9, v145 (667x375 and the iPhone 14 frames): with the gate chip standing under the stage pill there is no
	-- room above the 180 pt keep-out. The keep-out is wider than what it guards: the tiles then stand in its right
	-- column, a column right above Roblox's own jump button and right of the Blaster's fire button ("low"), clear of
	-- both by the jump gap.
	if jump then
		local js = jump.w
		local fsz = math.floor(js * 1.05)
		local fcx, fcy = jump.x + js / 2 - js * 1.2, jump.y + jump.h / 2 - js * 0.75
		local fire: Rect = { x = fcx - fsz / 2, y = fcy - fsz / 2 - 22 / s, w = fsz, h = fsz + 22 / s }
		local size = tok.minPt / s
		local x = view.viewW - view.margin.right - size
		local sprint: Rect = { x = x, y = jump.y - tok.jumpGapPt / s - b.bottom - size, w = size, h = size }
		local column: Rect = { x = x, y = sprint.y - (tok.tileGapPt / s + b.bottom + b.top) - size, w = size, h = size }
		local guard = table.clone(avoid)
		table.insert(guard, fire)
		local fireClear = MovementLayout.clearance(MovementLayout.drawn(sprint, b), fire) * s >= tok.jumpGapPt - 1e-9
			and MovementLayout.clearance(MovementLayout.drawn(column, b), fire) * s >= tok.jumpGapPt - 1e-9
		if fireClear and clearOf({ sprint, column }, view, tok, guard) then
			return { sprint = sprint, autoRun = column, size = size, arrangement = "low", fits = true }
		end
	end
	return first :: Placed -- nothing fits (a tiny screen): full size in a row, still above the keep-out
end

-- The HUD rects that stand while the tiles show. On compact phones the utility fan is a tap-only drop-down drawn
-- above the tiles' gui (the HUD is DisplayOrder 10, the tiles 9), so it is left out there. The gate chip is not: it
-- also stands on its own (the golden flock countdown, the next pet slot), and at 667x375 it sat over Sprint (QA
-- pass 9, v145).
function MovementLayout.avoidFrom(hud: any): { Rect }
	local out: { Rect } = {}
	local names = { "coins", "goal", "stage", "rail", "xp", "more", "toasts", "tip", "paint", "gateChip" }
	if not hud.compact then
		for _, n in { "utility", "players", "quest" } do
			table.insert(names, n)
		end
	end
	for _, n in names do
		local r = hud[n]
		if r and r.w > 0 and r.h > 0 then
			table.insert(out, r)
		end
	end
	return out
end

-- Roblox's touch jump button (TouchJumpModule) and the Blaster's fire button (Reticle.placeFireButton), in screen
-- pt with (0, 0) at the screen's top-left: the tests check the tiles clear both.
function MovementLayout.robloxJump(w: number, h: number): Rect
	if math.min(w, h) <= 500 then
		return { x = w - 95, y = h - 90, w = 70, h = 70 }
	end
	return { x = w - 170, y = h - 210, w = 120, h = 120 }
end

function MovementLayout.reticleFire(jump: Rect): Rect
	local js = jump.w
	local size = math.clamp(math.floor(js * 1.25), 80, 118)
	local cx, cy = jump.x + js / 2 - js * 1.3, jump.y + jump.h / 2 - js * 0.6
	return { x = cx - size / 2, y = cy - size / 2, w = size, h = size }
end

return MovementLayout
