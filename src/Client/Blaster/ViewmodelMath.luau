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

-- vw, vh: the view in px; vfovDeg: Camera.FieldOfView (vertical); extent: the blaster's largest size, studs.
function ViewmodelMath.place(vw: number, vh: number, vfovDeg: number, extent: number, look: any?): Place
	local L = look or ViewmodelMath.LOOK
	local M, E = ViewmodelMath.MARGIN, ViewmodelMath.EDGE
	local tv = math.tan(math.rad(vfovDeg) / 2)
	local th = tv * vw / vh
	local w = L.frac * vw
	local cx, cy = L.cx * vw, L.cy * vh
	-- never taller than the view allows
	w = math.min(w, vh - 2 * E)
	cy = math.clamp(cy, E + w / 2, vh - E - w / 2)
	local left, top = vw * 0.75 + M, vh * 0.75 + M
	if cy - w / 2 < top and cx - w / 2 < left then
		-- beside the centre box: in the strip right of it, shifted right first, then shrunk
		w = math.min(w, vw - E - left)
		cx = math.clamp(cx, left + w / 2, vw - E - w / 2)
		cy = math.clamp(cy, E + w / 2, vh - E - w / 2)
	end
	cx = math.min(cx, vw - E - w / 2)
	-- at depth d the view is 2 * d * th studs wide: the box covers w / vw of it
	local depth = extent / (2 * (w / vw) * th)
	local x = (2 * cx / vw - 1) * depth * th
	local y = -(2 * cy / vh - 1) * depth * tv
	return { depth = depth, x = x, y = y, rect = { x = cx - w / 2, y = cy - w / 2, w = w, h = w } }
end

-- The view's centre box (the middle 50 % by 50 %).
function ViewmodelMath.centreBox(vw: number, vh: number): { x: number, y: number, w: number, h: number }
	return { x = vw * 0.25, y = vh * 0.25, w = vw * 0.5, h = vh * 0.5 }
end

return ViewmodelMath
