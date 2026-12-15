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

-- vw, vh: the view in px; vfovDeg: Camera.FieldOfView (vertical); extent: the blaster's largest size, studs.
function ViewmodelMath.place(vw: number, vh: number, vfovDeg: number, extent: number, look: any?): Place
	local L = look or ViewmodelMath.LOOK
	local tv = math.tan(math.rad(vfovDeg) / 2)
	local th = tv * vw / vh
	-- at depth d the view is 2 * d * th studs wide: the box covers frac of it
	local depth = extent / (2 * L.frac * th)
	local x = (2 * L.cx - 1) * depth * th
	local y = -(2 * L.cy - 1) * depth * tv
	-- its screen rect (the box's projection at that depth: square, extent studs)
	local pxPerStud = vw / (2 * depth * th)
	local w = extent * pxPerStud
	return { depth = depth, x = x, y = y, rect = { x = L.cx * vw - w / 2, y = L.cy * vh - w / 2, w = w, h = w } }
end

-- The view's centre box (the middle 50 % by 50 %).
function ViewmodelMath.centreBox(vw: number, vh: number): { x: number, y: number, w: number, h: number }
	return { x = vw * 0.25, y = vh * 0.25, w = vw * 0.5, h = vh * 0.5 }
end

return ViewmodelMath
