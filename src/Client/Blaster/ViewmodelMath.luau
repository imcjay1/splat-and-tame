--!strict
-- Pure maths of the first-person blaster viewmodel (FirstPersonBlaster; Lune-tested in tests/qa9e_fixes). The
-- viewmodel is fixed to the camera, so its screen place does not depend on pitch: a box `extent` studs across,
-- centred at a camera-space point chosen so it covers `frac` of the view's width with its centre at (cx, cy), as
-- fractions of the view. QA pass 9, v145: the world blaster in first person covered the right third of the view and
-- drifted with pitch.

local ViewmodelMath = {}

-- frac: share of the view width; (cx, cy): the centre, as fractions of the view (lower right).
ViewmodelMath.LOOK = { frac = 0.15, cx = 0.84, cy = 0.80 }

export type Place = { depth: number, x: number, y: number, rect: { x: number, y: number, w: number, h: number } }

-- Clear of the centre box by MARGIN px, and EDGE px inside the view (QA pass 10, v150: on a 1482x655 view the rect's
-- left edge sat 2.5 px inside the centre box). The rect shifts right, then shrinks, as needed.
ViewmodelMath.MARGIN = 12
ViewmodelMath.EDGE = 8

-- The screen rect a sphere of radius r covers with its centre at camera-space (X, Y, -D): per axis, the tangents of
-- the centre's angle plus and minus the sphere's angular radius. Off-axis it is wider than on-axis (a wide view at
-- 47 degrees out stretches it by about half), which a flat "extent at depth" missed (QA pass 10, v155: Studio
-- measured the real blaster 0.1 px from the centre box where the maths promised 12).
function ViewmodelMath.sphereRect(vw: number, vh: number, tv: number, th: number, X: number, Y: number, D: number, r: number)
	local dist = math.sqrt(X * X + Y * Y + D * D)
	local a = math.asin(math.min(0.999, r / dist))
	local ax, ay = math.atan(X / D), math.atan(Y / D)
	local x0 = (math.tan(ax - a) / th + 1) / 2 * vw
	local x1 = (math.tan(ax + a) / th + 1) / 2 * vw
	local y0 = (1 - math.tan(ay + a) / tv) / 2 * vh
	local y1 = (1 - math.tan(ay - a) / tv) / 2 * vh
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- vw, vh: the view in px; vfovDeg: Camera.FieldOfView (vertical); extent: the blaster's bounding box DIAGONAL in
-- studs (from the real model's GetBoundingBox at runtime: any turn of the model stays inside that sphere).
function ViewmodelMath.place(vw: number, vh: number, vfovDeg: number, extent: number, look: any?): Place
	local L = look or ViewmodelMath.LOOK
	local M, E = ViewmodelMath.MARGIN, ViewmodelMath.EDGE
	local tv = math.tan(math.rad(vfovDeg) / 2)
	local th = tv * vw / vh
	local r = extent / 2
	local maxW = L.frac * vw
	local left, top = vw * 0.75 + M, vh * 0.75 + M
	local cx, cy = L.cx * vw, L.cy * vh
	local function ok(rect: any): boolean
		if rect.x < E or rect.y < E or rect.x + rect.w > vw - E or rect.y + rect.h > vh - E then
			return false
		end
		if rect.w > maxW + 1e-9 then
			return false
		end
		return rect.x >= left or rect.y >= top -- clear of the centre box grown by M (it sits up and left of us)
	end
	-- the centre point itself must be outside the grown box: beside it, in the strip to its right
	if cy < top and cx < left + E then
		cx = left + E
	end
	local function at(D: number): (number, number, any)
		local X = (2 * cx / vw - 1) * D * th
		local Y = -(2 * cy / vh - 1) * D * tv
		return X, Y, ViewmodelMath.sphereRect(vw, vh, tv, th, X, Y, D, r)
	end
	-- the nearest depth that fits (a bigger depth only shrinks the rect towards its centre point)
	local lo, hi = r * 1.01, r * 400
	for _ = 1, 60 do
		local mid = (lo + hi) / 2
		local _, _, rect = at(mid)
		if ok(rect) then
			hi = mid
		else
			lo = mid
		end
	end
	local X, Y, rect = at(hi)
	return { depth = hi, x = X, y = Y, rect = rect }
end

-- The view's centre box (the middle 50 % by 50 %).
function ViewmodelMath.centreBox(vw: number, vh: number): { x: number, y: number, w: number, h: number }
	return { x = vw * 0.25, y = vh * 0.25, w = vw * 0.5, h = vh * 0.5 }
end

return ViewmodelMath
