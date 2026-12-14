--!strict
-- Pure model and layout for the Settings volume rows (pass 9): one full-width tile per mix group with its icon, its
-- name and a stepper (a 44 pt "-" button, a four-block level meter, a 44 pt "+" button). Settings draws it with the
-- panel kit; tests/audio9_volume_rows.spec.luau walks the layout with the shared spacing check. No requires.

local VolumeRows = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Row = { group: string, key: string, level: number, filled: number, icon: string, copy: string, canDown: boolean, canUp: boolean }
export type Layout = { icon: Rect, label: Rect, minus: Rect, meter: Rect, plus: Rect, segments: { Rect }, compact: boolean }

-- Row order and looks. copy names a Copy.panels key; icon an Icons7 key.
VolumeRows.ORDER = {
	{ group = "Music", icon = "music", copy = "volumeMusic" },
	{ group = "SFX", icon = "sound", copy = "volumeSfx" },
	{ group = "UI", icon = "settings", copy = "volumeUi" },
	{ group = "Ambient", icon = "island", copy = "volumeAmbient" },
}

VolumeRows.SEGMENTS = 4 -- blocks in the meter: level 0.25 lights one, 1 lights all four, 0 none
VolumeRows.MARGIN = 14 -- tile edge to the outer controls (the switch tiles use the same)
VolumeRows.GAP = 8 -- drawn gap between siblings (Theme7 spacing token)
VolumeRows.BUTTON_OUTLINE = 3
VolumeRows.WELL_OUTLINE = 3
VolumeRows.ICON_OUTLINE = 2

-- One row per group from the saved settings. `cfg` is Config.Sounds (volumeSetting, volumeSteps).
function VolumeRows.rows(settings: { [string]: any }?, cfg: any): { Row }
	local out: { Row } = {}
	local steps = cfg.volumeSteps
	for _, d in VolumeRows.ORDER do
		local key = cfg.volumeSetting[d.group]
		local v = if settings then settings[key] else nil
		local level = if type(v) == "number" and v == v then math.clamp(v, 0, 1) else (cfg.defaultVolume or 1)
		-- snap onto the steps so the meter and the buttons agree with what is saved
		local best, bestD = steps[#steps], math.huge
		for _, s in steps do
			if math.abs(s - level) < bestD then
				best, bestD = s, math.abs(s - level)
			end
		end
		table.insert(out, {
			group = d.group, key = key, level = best, icon = d.icon, copy = d.copy,
			filled = math.floor(best * VolumeRows.SEGMENTS + 0.5),
			canDown = best > steps[1], canUp = best < steps[#steps],
		})
	end
	return out
end

VolumeRows.MIN_LABEL = 90 -- below this the tile goes compact: no icon tile, a narrower meter

local function build(w: number, h: number, touch: number, compact: boolean): Layout
	local m, gap = if compact then 12 else VolumeRows.MARGIN, VolumeRows.GAP
	local bo, wo, io = VolumeRows.BUTTON_OUTLINE, VolumeRows.WELL_OUTLINE, VolumeRows.ICON_OUTLINE
	local seg, segGap, meterH = if compact then 8 else 14, if compact then 3 else 4, 24
	local meterW = VolumeRows.SEGMENTS * seg + (VolumeRows.SEGMENTS - 1) * segGap + 8 -- 4 px padding each side
	local plus = { x = w - m - touch, y = math.floor((h - touch) / 2), w = touch, h = touch }
	local meter = { x = plus.x - bo - gap - wo - meterW, y = math.floor((h - meterH) / 2), w = meterW, h = meterH }
	local minus = { x = meter.x - wo - gap - bo - touch, y = plus.y, w = touch, h = touch }
	local icon = if compact then { x = 12, y = math.floor(h / 2), w = 0, h = 0 } else { x = 12, y = math.floor((h - 44) / 2), w = 44, h = 44 }
	local labelX = if compact then 12 else icon.x + icon.w + io + gap
	local label = { x = labelX, y = 0, w = math.max(0, minus.x - bo - gap - labelX), h = h }
	local segments: { Rect } = {}
	for i = 1, VolumeRows.SEGMENTS do
		segments[i] = { x = 4 + (i - 1) * (seg + segGap), y = 4, w = seg, h = meterH - 8 }
	end
	return { icon = icon, label = label, minus = minus, meter = meter, plus = plus, segments = segments, compact = compact }
end

-- Rects inside a tile `w` x `h` (its face, edge excluded). `touch` is the button size (44 pt or more). A narrow
-- tile (portrait phone) drops the icon tile and narrows the meter so the name keeps MIN_LABEL px.
function VolumeRows.layout(w: number, h: number, touch: number): Layout
	local full = build(w, h, touch, false)
	if full.label.w >= VolumeRows.MIN_LABEL then
		return full
	end
	return build(w, h, touch, true)
end

-- The drawn items of one tile, for the spacing walker (rect plus what each draws past its box).
function VolumeRows.items(l: Layout): { { name: string, rect: Rect, bleed: { top: number, side: number, bottom: number } } }
	local function b(n: number)
		return { top = n, side = n, bottom = n }
	end
	local out = {
		{ name = "label", rect = l.label, bleed = b(0) },
		{ name = "minus", rect = l.minus, bleed = b(VolumeRows.BUTTON_OUTLINE) },
		{ name = "meter", rect = l.meter, bleed = b(VolumeRows.WELL_OUTLINE) },
		{ name = "plus", rect = l.plus, bleed = b(VolumeRows.BUTTON_OUTLINE) },
	}
	if not l.compact then
		table.insert(out, 1, { name = "icon", rect = l.icon, bleed = b(VolumeRows.ICON_OUTLINE) })
	end
	return out
end

return VolumeRows
