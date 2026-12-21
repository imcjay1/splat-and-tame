--!strict
-- Maths for the onboarding guide: the ground path, its flowing chevrons, the bouncing arrow and the screen-edge
-- arrow. Pure (tests/onboard_guide.spec.luau); GuidePath draws it.

local GuideMath = {}

export type V3 = { x: number, y: number, z: number }

-- Look numbers. Config.Onboarding.beam holds the shared ones (width, bob, arrow height, fade distance); these are
-- the extra feel numbers for the chevrons and the edge arrow.
GuideMath.look = {
	chevronSpacing = 3.2, -- studs between chevrons
	chevronSpeed = 7, -- studs a second toward the target
	startGap = 2.5, -- no chevrons right under the player's feet
	endGap = 3, -- or inside the target ring
	edgeFade = 2.5, -- studs over which a chevron fades in and out at each end
	maxChevrons = 16, -- phone budget; low effects halves it
	segments = 18, -- ground strip pieces laid along the route (enough to bend round a corner and up a bridge ramp)
	maxPathLength = 260, -- beyond this the path shows only its first part (the arrow and edge arrow still point)
	edgeMargin = 46, -- px from the screen edge to the edge arrow centre
}

-- Distances along a path of `length` where chevrons sit at time `t`; they flow from the player to the target.
function GuideMath.chevrons(length: number, t: number, look: any?): { number }
	local L = look or GuideMath.look
	local out: { number } = {}
	local usable = math.min(length, L.maxPathLength) - L.endGap
	if usable <= L.startGap then
		return out
	end
	local phase = (t * L.chevronSpeed) % L.chevronSpacing
	local d = L.startGap + phase
	while d <= usable and #out < L.maxChevrons do
		table.insert(out, d)
		d += L.chevronSpacing
	end
	return out
end

-- 0 (invisible) to 1 (full) for a chevron at distance d: fades in after the start and out before the end.
function GuideMath.chevronAlpha(d: number, length: number, look: any?): number
	local L = look or GuideMath.look
	local usable = math.min(length, L.maxPathLength) - L.endGap
	local a = math.clamp((d - L.startGap) / L.edgeFade, 0, 1)
	local b = math.clamp((usable - d) / L.edgeFade, 0, 1)
	return math.min(a, b)
end

-- Evenly spaced points from `from` to `to` (inclusive), `n` segments. Heights are interpolated; the runtime snaps
-- each to the ground with a raycast.
function GuideMath.points(from: V3, to: V3, n: number): { V3 }
	local out: { V3 } = {}
	for i = 0, n do
		local a = i / n
		table.insert(out, { x = from.x + (to.x - from.x) * a, y = from.y + (to.y - from.y) * a, z = from.z + (to.z - from.z) * a })
	end
	return out
end

-- Where along the path (studs) the drawn part ends: the whole path up to maxPathLength.
function GuideMath.drawnLength(length: number, look: any?): number
	local L = look or GuideMath.look
	return math.min(length, L.maxPathLength)
end

-- Path opacity by the player's distance to the target: gone inside fadeDistance, full 6 studs further out.
function GuideMath.pathAlpha(distance: number, fadeDistance: number): number
	return math.clamp((distance - fadeDistance) / 6, 0, 1)
end

-- A bouncing ball: height above rest and a squash scale (1 = round). Lands every `period` seconds; it stretches as
-- it falls fast and squashes for a moment on landing, which is what makes it read as a bounce, not a float.
-- clean11: the guide arrow stands over its target, never over the player. Within ARROW_NEAR studs (flat) the player
-- is at the target: the arrow, path and ring step aside and the target itself (its glow) is the cue.
GuideMath.ARROW_NEAR = 6
function GuideMath.arrowShown(flatDistance: number, near: number?): boolean
	return flatDistance > (near or GuideMath.ARROW_NEAR)
end

function GuideMath.bounce(t: number, period: number, height: number): (number, number, number)
	local p = (t % period) / period -- 0 at a landing
	local y = height * math.sin(math.pi * p)
	local speed = math.abs(math.cos(math.pi * p)) -- 1 at the landing, 0 at the top
	local squash = if p < 0.12 then 1 - 0.22 * (1 - p / 0.12) else 1 + 0.08 * speed
	local stretch = if p < 0.12 then 1 + 0.16 * (1 - p / 0.12) else 1 - 0.04 * speed
	return y, squash, stretch -- squash scales Y, stretch scales X
end

export type Insets = { left: number, top: number, right: number, bottom: number }

-- The screen-edge arrow. sx, sy: the target projected to the screen; inFront: Camera:WorldToViewportPoint's Z > 0.
-- `insets` keeps the arrow inside the safe play area (clear of the HUD side rail, the top bar and the XP bar); a
-- target on screen hides it wherever it is. Returns shown, x, y, rotation (degrees, 0 = pointing up).
function GuideMath.edgeArrow(sx: number, sy: number, inFront: boolean, viewW: number, viewH: number, margin: number?, insets: Insets?): (boolean, number, number, number)
	local m = margin or GuideMath.look.edgeMargin
	if inFront and sx >= m and sx <= viewW - m and sy >= m and sy <= viewH - m then
		return false, 0, 0, 0
	end
	local ins = insets or { left = 0, top = 0, right = 0, bottom = 0 }
	-- the safe box the arrow centre may use; it never collapses below a sliver in the middle of the screen
	local x0 = math.min(ins.left + m, viewW / 2 - 1)
	local x1 = math.max(viewW - ins.right - m, viewW / 2 + 1)
	local y0 = math.min(ins.top + m, viewH / 2 - 1)
	local y1 = math.max(viewH - ins.bottom - m, viewH / 2 + 1)
	local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
	local dx, dy = sx - cx, sy - cy
	if not inFront then
		-- behind the camera the projection is mirrored: point the other way
		dx, dy = -dx, -dy
		if math.abs(dx) < 1e-3 and math.abs(dy) < 1e-3 then
			dx = 1
		end
	end
	if math.abs(dx) < 1e-6 and math.abs(dy) < 1e-6 then
		dy = -1
	end
	local hw, hh = (x1 - x0) / 2, (y1 - y0) / 2
	local scale = math.min(if dx ~= 0 then hw / math.abs(dx) else math.huge, if dy ~= 0 then hh / math.abs(dy) else math.huge)
	local x, y = cx + dx * scale, cy + dy * scale
	local rot = math.deg(math.atan2(dx, -dy)) -- 0 = up, 90 = right
	return true, x, y, rot
end

-- Insets from HUD rects (screen pixels): a rect hugging the left or right edge pushes that side in, one at the top
-- pushes the top down, one at the bottom pushes the bottom up. Rects in the middle of the screen are ignored.
function GuideMath.insetsFrom(rects: { { x: number, y: number, w: number, h: number } }, viewW: number, viewH: number, gap: number?): Insets
	local g = gap or 8
	local ins: Insets = { left = 0, top = 0, right = 0, bottom = 0 }
	for _, r in rects do
		if r.w > 0 and r.h > 0 then
			local cx, cy = r.x + r.w / 2, r.y + r.h / 2
			if cx < viewW * 0.2 then
				ins.left = math.max(ins.left, r.x + r.w + g)
			elseif cx > viewW * 0.8 then
				ins.right = math.max(ins.right, viewW - r.x + g)
			elseif cy < viewH * 0.25 then
				ins.top = math.max(ins.top, r.y + r.h + g)
			elseif cy > viewH * 0.75 then
				ins.bottom = math.max(ins.bottom, viewH - r.y + g)
			end
		end
	end
	ins.left = math.min(ins.left, viewW * 0.35)
	ins.right = math.min(ins.right, viewW * 0.35)
	ins.top = math.min(ins.top, viewH * 0.35)
	ins.bottom = math.min(ins.bottom, viewH * 0.35)
	return ins
end

-- Slides the edge arrow disc (centre x, y, side `size`) along its screen edge until it touches none of `avoid`
-- (HUD buttons and the coach bubble, read at runtime; QA ui7b N7). On a left or right edge it moves up and down; on
-- the top or bottom edge, left and right. Tries the nearest free spot first; keeps the original if none is free.
function GuideMath.clearAlongEdge(x: number, y: number, size: number, avoid: { { x: number, y: number, w: number, h: number } }, viewW: number, viewH: number, gap: number?): (number, number)
	local g = gap or 6
	local half = size / 2
	local function free(cx: number, cy: number): boolean
		if cx - half < 0 or cy - half < 0 or cx + half > viewW or cy + half > viewH then
			return false
		end
		for _, r in avoid do
			if cx + half + g > r.x and cx - half - g < r.x + r.w and cy + half + g > r.y and cy - half - g < r.y + r.h then
				return false
			end
		end
		return true
	end
	if free(x, y) then
		return x, y
	end
	local vertical = x < viewW * 0.25 or x > viewW * 0.75 -- on a side edge: slide vertically
	local step = math.max(8, math.floor(size / 3))
	local limit = if vertical then viewH else viewW
	for k = 1, math.ceil(limit / step) do
		for _, sgn in { -1, 1 } do
			local nx, ny = x, y
			if vertical then
				ny = y + sgn * k * step
			else
				nx = x + sgn * k * step
			end
			if free(nx, ny) then
				return nx, ny
			end
		end
	end
	return x, y
end

-- The edge arrow's place (QA pass 9, v144 at 667x375: in 7 of 42 sweep angles it covered the fire button, it sat on
-- Sprint, and it could land at y -55 behind Roblox's top bar). edgeArrow picks the spot on the safe box, which now
-- starts below the top bar; clearAlongEdge slides it off the HUD; when that still leaves it on something (or
-- outside the box), the nearest free spot on the whole box wins. avoid: HUD rects and the touch keep-outs (stick,
-- jump and fire zones, the fire button, Sprint), all in this screen space. Returns shown, x, y, rotation.
-- v145 (Studio, ftue/first10): the arrow showed at 9 of 48 angles at 844x390 and 0 of 144 at 667x375, because the
-- fallback only walked the safe box (inside the HUD insets), which on a phone sits almost wholly on the touch zones and
-- the centre box. Now, when the ideal spot is taken: the safe box, then the screen's own edges (left, bottom, right,
-- and just under the top bar) are walked, then any free pocket off the HUD; if nothing is free at the full size the arrow shrinks to minSize
-- (44 pt, still a touch target) and walks them again. Returns shown, x, y, rotation, and the size it fits at.
export type EdgeOpts = { insets: Insets?, avoid: { { x: number, y: number, w: number, h: number } }, size: number, topBar: number, margin: number?, gap: number?, minSize: number? }
function GuideMath.placeEdge(sx: number, sy: number, inFront: boolean, viewW: number, viewH: number, o: EdgeOpts): (boolean, number, number, number, number)
	local m = o.margin or GuideMath.look.edgeMargin
	local g = o.gap or 6
	local sizes = { o.size }
	local minSize = o.minSize or 44
	if minSize < o.size then
		table.insert(sizes, minSize)
	end
	for _, size in sizes do
		local half = size / 2
		local ins = table.clone(o.insets or { left = 0, top = 0, right = 0, bottom = 0 })
		-- the arrow centre stays a half size plus a gap under the top bar, whatever the HUD insets say
		ins.top = math.max(ins.top, o.topBar + half + g - m)
		local shown, x, y, rot = GuideMath.edgeArrow(sx, sy, inFront, viewW, viewH, m, ins)
		if not shown then
			return false, 0, 0, 0, size
		end
		local function free(cx: number, cy: number): boolean
			if cx - half < 0 or cx + half > viewW or cy - half < o.topBar or cy + half > viewH then
				return false
			end
			for _, r in o.avoid do
				if cx + half + g > r.x and cx - half - g < r.x + r.w and cy + half + g > r.y and cy - half - g < r.y + r.h then
					return false
				end
			end
			return true
		end
		local nx, ny = GuideMath.clearAlongEdge(x, y, size, o.avoid, viewW, viewH, g)
		local ok = free(nx, ny)
		if not ok then
			local best, bd = nil :: { number }?, math.huge
			local function try(px: number, py: number)
				if free(px, py) then
					local d = (px - x) ^ 2 + (py - y) ^ 2
					if d < bd then
						bd, best = d, { px, py }
					end
				end
			end
			local function ring(x0: number, x1: number, y0: number, y1: number)
				for px = x0, x1, 8 do
					try(px, y0)
					try(px, y1)
				end
				for py = y0, y1, 8 do
					try(x0, py)
					try(x1, py)
				end
			end
			-- the safe box first (nearest the ideal spot), then the screen's own edges
			ring(math.min(ins.left + m, viewW / 2 - 1), math.max(viewW - ins.right - m, viewW / 2 + 1),
				math.min(ins.top + m, viewH / 2 - 1), math.max(viewH - ins.bottom - m, viewH / 2 + 1))
			if not best then
				ring(half + 2, viewW - half - 2, o.topBar + half + g, viewH - half - 2)
			end
			if not best then
				-- a phone's edges can be all controls (667x375: rail, stick, jump zone, Sprint): the nearest free pocket
				-- anywhere off the HUD, still never on a control or in the centre box (a few thousand checks, only here; GuidePath re-places at most every 0.1 s)
				-- candidates: a 12 px grid plus the spots just clear of each rect's sides (a pocket between two controls
				-- can be only a few px wide, narrower than the grid)
				local xs, ys = {}, {}
				for px = half + 2, viewW - half - 2, 12 do
					table.insert(xs, px)
				end
				for py = o.topBar + half + g, viewH - half - 2, 12 do
					table.insert(ys, py)
				end
				for _, r in o.avoid do
					table.insert(xs, r.x - half - g - 0.5)
					table.insert(xs, r.x + r.w + half + g + 0.5)
					table.insert(ys, r.y - half - g - 0.5)
					table.insert(ys, r.y + r.h + half + g + 0.5)
				end
				for _, py in ys do
					for _, px in xs do
						try(px, py)
					end
				end
			end
			if best then
				nx, ny, ok = best[1], best[2], true
			end
		end
		if ok then
			if inFront and (nx ~= x or ny ~= y) then
				rot = math.deg(math.atan2(sx - nx, -(sy - ny)))
			end
			return true, nx, ny, rot, size
		end
	end
	return false, 0, 0, 0, o.size -- nowhere free even at the small size: no arrow rather than one on a control
end

-- The nearest few of a list of candidate positions (for the "Creatures" guide): indices sorted by distance.
function GuideMath.nearest(from: V3, cands: { V3 }, max: number, radius: number): { number }
	local list: { { i: number, d: number } } = {}
	for i, c in cands do
		local dx, dy, dz = c.x - from.x, c.y - from.y, c.z - from.z
		local d = math.sqrt(dx * dx + dy * dy + dz * dz)
		if d <= radius then
			table.insert(list, { i = i, d = d })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local out: { number } = {}
	for k = 1, math.min(max, #list) do
		out[k] = list[k].i
	end
	return out
end

return GuideMath
