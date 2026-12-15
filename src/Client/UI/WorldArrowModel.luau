--!strict
-- The guide arrow over world targets (owner, ui9/arrow2: the 3D crossed-prism arrow read as "an M" or "a split
-- shuttlecock" and clipped behind the bridge beam). Pure: no requires, no Roblox globals. WorldArrow draws it.
-- It is now a camera-facing billboard of the ui7 "guide_arrow" image (the same image as the HUD pointer and the
-- screen-edge arrow, via Paint.arrow):
--   * drawn over world geometry (AlwaysOnTop), so no beam or tree hides it;
--   * sized in screen pixels with a floor and a ceiling: it still reads at 60 studs on a phone and is never huge up
--     close;
--   * a gentle bob in pixels, none with reduce motion;
--   * an optional badge above it (the chest hint's chest disc) that bobs with it.

local WorldArrowModel = {}

WorldArrowModel.WORLD_STUDS = 4.5 -- how tall it would stand in the world; sets how it grows as the player walks up
WorldArrowModel.MIN_PX = 44 -- never smaller than this (far away, on a phone)
WorldArrowModel.MAX_PX = 92 -- never bigger than this (right next to it)
WorldArrowModel.GAP = 0.6 -- studs from the target's top to the tip, at rest

WorldArrowModel.BOB_SHARE = 0.2 -- the bob, as a share of the arrow's height
WorldArrowModel.BOB_SECONDS = 1.4

WorldArrowModel.RING_RADIUS = 2.6 -- the soft ground ring under the target (studs)
WorldArrowModel.RING_WIDTH = 0.45
WorldArrowModel.RING_ALPHA = 0.45 -- its transparency
WorldArrowModel.RING_DROP = 40 -- how far down it looks for the ground under the target (studs)

-- The arrow's height on screen, in px, at `dist` studs for a camera with vertical field of view `fovDeg` on a screen
-- `screenH` px tall (design px). `scale` is the dim look (GuideModel styles: an extra marker is a size down).
function WorldArrowModel.px(dist: number, fovDeg: number, screenH: number, scale: number?): number
	local angle = 2 * math.atan(WorldArrowModel.WORLD_STUDS / 2 / math.max(dist, 0.01))
	local raw = angle / math.rad(math.max(fovDeg, 1)) * screenH
	return math.floor(math.clamp(raw, WorldArrowModel.MIN_PX, WorldArrowModel.MAX_PX) * (scale or 1) + 0.5)
end

-- The bob at time t, 0..1 of BOB_SHARE (0 is the rest position). reduced: always 0.
function WorldArrowModel.bob(t: number, reduced: boolean): number
	if reduced then
		return 0
	end
	return 0.5 - 0.5 * math.cos(t * 2 * math.pi / WorldArrowModel.BOB_SECONDS)
end

export type Layout = { w: number, h: number, arrow: number, badge: number, room: number }

-- The billboard's size in px for an arrow `arrowPx` tall with a badge `badgePx` above it (0 for none): `room` is the
-- headroom the bob moves into. The billboard's bottom edge sits on the target, so the tip never covers it.
function WorldArrowModel.layout(arrowPx: number, badgePx: number?): Layout
	local b = math.max(badgePx or 0, 0)
	local room = math.ceil(arrowPx * WorldArrowModel.BOB_SHARE)
	return { w = math.max(arrowPx, b), h = arrowPx + b + room, arrow = arrowPx, badge = b, room = room }
end

-- Resize only when the size changed by at least this many px (every resize re-lays the billboard).
WorldArrowModel.RESIZE_PX = 2
function WorldArrowModel.needsResize(current: number, want: number): boolean
	return math.abs(want - current) >= WorldArrowModel.RESIZE_PX
end

return WorldArrowModel
