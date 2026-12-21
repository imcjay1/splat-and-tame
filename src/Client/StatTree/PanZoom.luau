--!strict
-- Pass 11 one-page skill tree: the camera over the tree. Pure maths, so Lune pins it; RadialView feeds it input.
-- State: the world point at the middle of the view (x, y) and the zoom (screen px per world px).
--   worldToScreen / screenToWorld   view = { w, h } in screen px
--   zoomAt(s, factor, sx, sy, view) mouse wheel or pinch: the world point under (sx, sy) stays put
--   pinch(s, a0, b0, a1, b1, view)   two touches moved from a0, b0 to a1, b1: zoom by the spread, pan by the mid
--   drag(s, dx, dy)                  one finger or the mouse moved dx, dy screen px
--   stick(s, sx, sy, dt, speed)      gamepad: pan speed screen px a second at full tilt
--   clamp(s, bounds, view, limits)   zoom within limits, and the middle never leaves the tree's bounds
--   fit(bounds, view, pad)           the zoom that shows the whole tree

local PanZoom = {}

export type State = { x: number, y: number, zoom: number }
export type View = { w: number, h: number }
export type Bounds = { minX: number, minY: number, maxX: number, maxY: number }
export type Limits = { min: number, max: number }

function PanZoom.worldToScreen(s: State, wx: number, wy: number, view: View): (number, number)
	return view.w / 2 + (wx - s.x) * s.zoom, view.h / 2 + (wy - s.y) * s.zoom
end

function PanZoom.screenToWorld(s: State, sx: number, sy: number, view: View): (number, number)
	return s.x + (sx - view.w / 2) / s.zoom, s.y + (sy - view.h / 2) / s.zoom
end

function PanZoom.fit(b: Bounds, view: View, pad: number?): number
	local p = pad or 0
	local w, h = math.max(1, b.maxX - b.minX), math.max(1, b.maxY - b.minY)
	return math.min((view.w - 2 * p) / w, (view.h - 2 * p) / h)
end

-- The closest zoom range a phone and a PC both read: never smaller than the whole tree (or 0.25), never past 1.6.
function PanZoom.limits(b: Bounds, view: View): Limits
	local f = PanZoom.fit(b, view, 16)
	return { min = math.clamp(f, 0.2, 0.6), max = 1.6 }
end

function PanZoom.clamp(s: State, b: Bounds, _view: View, lim: Limits): State
	local z = math.clamp(s.zoom, lim.min, lim.max)
	return { x = math.clamp(s.x, b.minX, b.maxX), y = math.clamp(s.y, b.minY, b.maxY), zoom = z }
end

function PanZoom.zoomAt(s: State, factor: number, sx: number, sy: number, view: View, lim: Limits?): State
	local wx, wy = PanZoom.screenToWorld(s, sx, sy, view)
	local z = s.zoom * factor
	if lim then
		z = math.clamp(z, lim.min, lim.max)
	end
	-- keep (wx, wy) under (sx, sy): sx = w/2 + (wx - x) z  ->  x = wx - (sx - w/2) / z
	return { x = wx - (sx - view.w / 2) / z, y = wy - (sy - view.h / 2) / z, zoom = z }
end

function PanZoom.drag(s: State, dx: number, dy: number): State
	return { x = s.x - dx / s.zoom, y = s.y - dy / s.zoom, zoom = s.zoom }
end

function PanZoom.pinch(s: State, a0: { number }, b0: { number }, a1: { number }, b1: { number }, view: View, lim: Limits?): State
	local d0 = math.sqrt((a0[1] - b0[1]) ^ 2 + (a0[2] - b0[2]) ^ 2)
	local d1 = math.sqrt((a1[1] - b1[1]) ^ 2 + (a1[2] - b1[2]) ^ 2)
	local factor = if d0 > 1 then d1 / d0 else 1
	local m0x, m0y = (a0[1] + b0[1]) / 2, (a0[2] + b0[2]) / 2
	local m1x, m1y = (a1[1] + b1[1]) / 2, (a1[2] + b1[2]) / 2
	local zoomed = PanZoom.zoomAt(s, factor, m0x, m0y, view, lim)
	return PanZoom.drag(zoomed, m1x - m0x, m1y - m0y)
end

-- Gamepad stick: a dead zone of 0.2, then speed scales with tilt (screen px a second, so it feels the same zoomed).
function PanZoom.stick(s: State, sx: number, sy: number, dt: number, speed: number): State
	local mag = math.sqrt(sx * sx + sy * sy)
	if mag < 0.2 then
		return s
	end
	local k = (mag - 0.2) / 0.8 / mag
	-- stick up (sy > 0) moves the view up the screen
	return { x = s.x + sx * k * speed * dt / s.zoom, y = s.y - sy * k * speed * dt / s.zoom, zoom = s.zoom }
end

-- A tap that moved less than this many screen px is a tap, not a drag (touch is looser than a mouse).
function PanZoom.tapSlop(touch: boolean): number
	return if touch then 14 else 6
end

return PanZoom
