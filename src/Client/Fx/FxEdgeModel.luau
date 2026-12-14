--!strict
-- Pass 9: the screen-edge glint that points at a rare creature off screen. Pure: no requires, no Roblox globals.

local FxEdgeModel = {}

export type Edge = { onScreen: boolean, x: number, y: number, angle: number }

-- Where the glint sits for a target whose viewport projection is (sx, sy) at depth `depth` (negative: behind the
-- camera, so the direction flips). vw, vh: viewport size; inset: px kept clear of every edge (the glint's centre
-- sits at inset + size / 2); top: extra px at the top (the Roblox top bar). onScreen is true when the target is in
-- view inside that frame, and then no glint shows. angle: radians from the screen centre to the glint (0 = right,
-- pi / 2 = down, screen y grows downwards).
function FxEdgeModel.place(sx: number, sy: number, depth: number, vw: number, vh: number, inset: number, size: number, top: number?): Edge
	local t0 = top or 0
	local cx, cy = vw * 0.5, (vh + t0) * 0.5
	local margin = inset + size * 0.5
	local minX, maxX = margin, vw - margin
	local minY, maxY = t0 + margin, vh - margin
	if depth > 0 and sx >= minX and sx <= maxX and sy >= minY and sy <= maxY then
		return { onScreen = true, x = sx, y = sy, angle = math.atan2(sy - cy, sx - cx) }
	end
	local dx, dy = sx - cx, sy - cy
	if depth <= 0 then
		dx, dy = -dx, -dy
	end
	if math.abs(dx) < 1e-6 and math.abs(dy) < 1e-6 then
		dy = 1 -- straight behind: point down, towards the player's feet
	end
	local hw, hh = math.max(1, (maxX - minX) * 0.5), math.max(1, (maxY - minY) * 0.5)
	local tx = if math.abs(dx) > 1e-6 then hw / math.abs(dx) else math.huge
	local ty = if math.abs(dy) > 1e-6 then hh / math.abs(dy) else math.huge
	local k = math.min(tx, ty)
	local x = math.clamp(cx + dx * k, minX, maxX)
	local y = math.clamp(cy + dy * k, minY, maxY)
	return { onScreen = false, x = x, y = y, angle = math.atan2(dy, dx) }
end

-- Image transparency of the glint `age` seconds after it was armed: fades in over 0.3 s, breathes between
-- cfg.alpha and 0.6 every cfg.pulse seconds, fades out over the last second of cfg.seconds; 1 (hidden) after.
function FxEdgeModel.alpha(age: number, cfg: any): number
	if age < 0 or age >= cfg.seconds then
		return 1
	end
	local breathe = 0.5 + 0.5 * math.cos(age / cfg.pulse * math.pi * 2)
	local a = cfg.alpha + (0.6 - cfg.alpha) * (1 - breathe)
	local fadeIn = math.clamp(age / 0.3, 0, 1)
	local fadeOut = math.clamp(cfg.seconds - age, 0, 1)
	local vis = math.min(fadeIn, fadeOut)
	return 1 - (1 - a) * vis
end

-- Reduced motion: the same fade in and out, held steady at the middle of the breathing range in between.
function FxEdgeModel.steadyAlpha(age: number, cfg: any): number
	if age < 0 or age >= cfg.seconds then
		return 1
	end
	local a = (cfg.alpha + 0.6) * 0.5
	local vis = math.min(math.clamp(age / 0.3, 0, 1), math.clamp(cfg.seconds - age, 0, 1))
	return 1 - (1 - a) * vis
end

-- The one rare the glint follows: rarest first, then nearest. list entries: { key, rank, d }.
function FxEdgeModel.pick(list: { { key: any, rank: number, d: number } }): any?
	local best: { key: any, rank: number, d: number }? = nil
	for _, e in list do
		if not best or e.rank > best.rank or (e.rank == best.rank and e.d < best.d) then
			best = e
		end
	end
	return if best then best.key else nil
end

-- Has this uid been seen before? Records it if not; forgets the oldest beyond `remember`. state: { order, set }.
function FxEdgeModel.firstSight(state: { order: { string }, set: { [string]: boolean } }, uid: string, remember: number): boolean
	if state.set[uid] then
		return false
	end
	state.set[uid] = true
	table.insert(state.order, uid)
	while #state.order > remember do
		local old = table.remove(state.order, 1)
		if old then
			state.set[old] = nil
		end
	end
	return true
end

return FxEdgeModel
