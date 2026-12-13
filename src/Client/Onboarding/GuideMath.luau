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
	segments = 10, -- ground strip pieces (each follows the ground)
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
function GuideMath.bounce(t: number, period: number, height: number): (number, number, number)
	local p = (t % period) / period -- 0 at a landing
	local y = height * math.sin(math.pi * p)
	local speed = math.abs(math.cos(math.pi * p)) -- 1 at the landing, 0 at the top
	local squash = if p < 0.12 then 1 - 0.22 * (1 - p / 0.12) else 1 + 0.08 * speed
	local stretch = if p < 0.12 then 1 + 0.16 * (1 - p / 0.12) else 1 - 0.04 * speed
	return y, squash, stretch -- squash scales Y, stretch scales X
end

-- The screen-edge arrow. sx, sy: the target projected to the screen; inFront: Camera:WorldToViewportPoint's Z > 0.
-- Returns shown, x, y, rotation (degrees, 0 = pointing up). Hidden when the target is on screen.
function GuideMath.edgeArrow(sx: number, sy: number, inFront: boolean, viewW: number, viewH: number, margin: number?): (boolean, number, number, number)
	local m = margin or GuideMath.look.edgeMargin
	if inFront and sx >= m and sx <= viewW - m and sy >= m and sy <= viewH - m then
		return false, 0, 0, 0
	end
	local cx, cy = viewW / 2, viewH / 2
	local dx, dy = sx - cx, sy - cy
	if not inFront then
		-- behind the camera the projection is mirrored: point the other way, and never at the top or bottom centre
		dx, dy = -dx, -dy
		if math.abs(dx) < 1e-3 and math.abs(dy) < 1e-3 then
			dx = 1
		end
	end
	if math.abs(dx) < 1e-6 and math.abs(dy) < 1e-6 then
		dy = -1
	end
	local hw, hh = cx - m, cy - m
	local scale = math.min(if dx ~= 0 then hw / math.abs(dx) else math.huge, if dy ~= 0 then hh / math.abs(dy) else math.huge)
	local x, y = cx + dx * scale, cy + dy * scale
	local rot = math.deg(math.atan2(dx, -dy)) -- 0 = up, 90 = right
	return true, x, y, rot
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
