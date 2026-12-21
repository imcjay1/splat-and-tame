--!strict
-- clean11 (Cameron 21 Dec 18:14: signs, boards and bars all over a fresh player's first view): the distance rules for
-- world billboards, one table so every sign and board agrees. A billboard shows fully in its band, fades out over the
-- last FADE share of its range, and steps aside when the camera is almost on top of it (it would fill the screen and
-- sit over the HUD). Pure Luau: tests/clean11_hud.spec.luau.

local BillboardRules = {}

-- studs from the camera: near = closer than this it fades away; range = beyond this it is gone
BillboardRules.KINDS = {
	sign = { near = 22, range = 45 }, -- "Your Pen", "Free Plot" (World/PlotSigns). look12: gone inside the pen, where every pet pops its own rate
	stand = { near = 0, range = 30 }, -- upgrade stand boards (StandBoard.MAX_DISTANCE)
	nest = { near = 4, range = 40 }, -- the Paint Nest's state sign
	shop = { near = 0, range = 160 }, -- the plaza's pod shop sign (after EggShop opens)
} :: { [string]: { near: number, range: number } }

BillboardRules.FADE = 0.25 -- the outer quarter of the range fades

-- 0 (hidden) .. 1 (fully shown)
function BillboardRules.alpha(kind: string, distance: number): number
	local k = BillboardRules.KINDS[kind] or BillboardRules.KINDS.sign
	if distance >= k.range then
		return 0
	end
	local outer = k.range * (1 - BillboardRules.FADE)
	local a = if distance > outer then (k.range - distance) / (k.range - outer) else 1
	if k.near > 0 and distance < k.near then
		a = math.min(a, math.max(0, (distance - k.near * 0.5) / (k.near * 0.5)))
	end
	return math.clamp(a, 0, 1)
end

-- Snapped to 0.1 so a twice-a-second update only writes when it changes.
function BillboardRules.step(kind: string, distance: number): number
	return math.floor(BillboardRules.alpha(kind, distance) * 10 + 0.5) / 10
end

return BillboardRules
