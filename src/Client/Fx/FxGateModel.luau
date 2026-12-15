--!strict
-- Pass 9: the gate-opening sequence's maths. Pure: no requires, no Roblox globals; vectors are plain x, y, z.

local FxGateModel = {}

-- Unit direction from the barrier into the stage. (nx, nz) is the barrier's thin-axis normal (either sign); the
-- player stands on the locked side, so the path runs away from them. With no player position the normal is kept.
function FxGateModel.pathDir(nx: number, nz: number, bx: number, bz: number, px: number?, pz: number?): (number, number)
	local m = math.sqrt(nx * nx + nz * nz)
	if m < 1e-6 then
		return 0, -1
	end
	nx, nz = nx / m, nz / m
	if px and pz then
		local toPlayer = (px - bx) * nx + (pz - bz) * nz
		if toPlayer > 0 then
			return -nx, -nz
		end
	end
	return nx, nz
end

-- Marker i (1-based) of the lit path: its distance from the barrier and the seconds after the start it lights.
function FxGateModel.marker(i: number, path: any): (number, number)
	return path.first + (i - 1) * path.step, (i - 1) * path.interval
end

-- Transparency of a lit marker `age` seconds after it lit: pops in over 0.12 s, holds, fades over path.fade.
function FxGateModel.markerAlpha(age: number, path: any): number
	if age < 0 then
		return 1
	end
	if age < 0.12 then
		return 1 - age / 0.12 * 0.85
	end
	if age < path.hold then
		return 0.15
	end
	return math.clamp(0.15 + (age - path.hold) / path.fade * 0.85, 0.15, 1)
end

-- Seconds the whole path takes from the first marker lighting to the last one gone.
function FxGateModel.pathSeconds(n: number, path: any): number
	return (math.max(1, n) - 1) * path.interval + path.hold + path.fade
end

-- One shard's flight: position after t seconds from (x, y, z) with velocity (vx, vy, vz) under gravity g, stopping
-- on the ground at groundY (nil: no ground under it, it keeps falling). Returns x, y, z and whether it has landed.
function FxGateModel.shardAt(x: number, y: number, z: number, vx: number, vy: number, vz: number, g: number, t: number,
	groundY: number?): (number, number, number, boolean)
	local ny = y + vy * t - 0.5 * g * t * t
	if groundY and ny <= groundY then
		-- solve for the landing time so the splat sits where the shard actually hit
		local a, b, c = -0.5 * g, vy, y - groundY
		local disc = b * b - 4 * a * c
		local tl = if disc >= 0 then (-b - math.sqrt(disc)) / (2 * a) else t
		tl = math.clamp(tl, 0, t)
		return x + vx * tl, groundY, z + vz * tl, true
	end
	return x + vx * t, ny, z + vz * t, false
end

-- Should the path and confetti start? Yes once the gate card is up, or once `wait` seconds have passed without it.
function FxGateModel.cardReady(current: string?, stageId: string, waited: number, wait: number): boolean
	return current == "gate:" .. stageId or waited >= wait
end

-- The path beat (and the confetti after it): the card rule above, but never sooner than `minGap` seconds after the
-- shatter, so the beats stay apart and each sound lands on its own (Config.Fx.gateOpen.beats).
function FxGateModel.pathReady(current: string?, stageId: string, waited: number, wait: number, minGap: number): boolean
	return waited >= minGap and FxGateModel.cardReady(current, stageId, waited, wait)
end

return FxGateModel
