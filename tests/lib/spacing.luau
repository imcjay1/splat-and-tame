--!strict
-- Shared spacing check (owner's rule: no two UI elements touch). Any panel's test can call it: build the panel's
-- layout model as a list of sibling items ({ name, rect, bleed }), in one coordinate space, and walk every pair on
-- their DRAWN bounds (rect plus bleed: the ink outline and the block edge). Fails under the token.
--
--   local Spacing = require("./lib/spacing")
--   Spacing.check(t, "Quests @ 1280x720", items, 8)                      -- every pair at least 8 px apart
--   Spacing.inside(t, "Quests @ 1280x720", items, { x, y, w, h }, 12)    -- and 12 px or more inside the panel
--
-- An item may carry `group`: two items in the same group are checked against `min`; pass `groups = { name = px }`
-- in opts for a different token per group (cards 12, chips 8).
local K = require("../../src/Client/UI/Kit7")
local T = require("../../src/Client/UI/Theme7")
K.use(T)

local Spacing = {}

export type Item = { name: string, rect: { x: number, y: number, w: number, h: number }, bleed: { top: number, side: number, bottom: number }?, group: string? }

-- The six sizes every panel is checked at: three phones, a tablet and two PCs.
Spacing.SIZES = {
	{ name = "phone 667x375", w = 667, h = 375, touch = true },
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "phone 932x430", w = 932, h = 430, touch = true },
	{ name = "tablet 1180x820", w = 1180, h = 820, touch = true },
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
}
-- Pass 9 (all devices): phones and tablets held upright, and large screens (1440p, 4K, ultrawide).
Spacing.MORE_SIZES = {
	{ name = "small phone portrait 360x640", w = 360, h = 640, touch = true },
	{ name = "phone portrait 390x844", w = 390, h = 844, touch = true },
	{ name = "tablet portrait 768x1024", w = 768, h = 1024, touch = true },
	{ name = "tablet portrait 820x1180", w = 820, h = 1180, touch = true },
	{ name = "PC 2560x1440", w = 2560, h = 1440, touch = false },
	{ name = "PC 3840x2160", w = 3840, h = 2160, touch = false },
	{ name = "ultrawide 3440x1440", w = 3440, h = 1440, touch = false },
}

-- Smallest drawn gap among the items, and the pair that has it.
function Spacing.min(items: { Item }): (number, string?, string?)
	return K.minDrawnGap(items :: any)
end

-- Every pair of items is at least `min` px apart on drawn edges (or its group's token). Returns the smallest gap.
function Spacing.check(t: any, where: string, items: { Item }, min: number, groups: { [string]: number }?): number
	local smallest = math.huge
	for i = 1, #items do
		for j = i + 1, #items do
			local a, b = items[i], items[j]
			local g = K.drawnGap(K.drawn(a.rect, a.bleed), K.drawn(b.rect, b.bleed))
			local need = min
			if groups and a.group and a.group == b.group and groups[a.group] then
				need = groups[a.group]
			end
			smallest = math.min(smallest, g)
			t.ok(g >= need - 0.01, string.format("%s: %s and %s are %.1f px apart on drawn edges (need %d)", where, a.name, b.name, g, need))
		end
	end
	return smallest
end

-- Every item's drawn bounds are at least `min` px inside `frame` (the panel's drawn inner edge). Returns the
-- smallest margin.
function Spacing.inside(t: any, where: string, items: { Item }, frame: { x: number, y: number, w: number, h: number }, min: number, sides: { string }?): number
	local smallest = math.huge
	local want = sides or { "left", "right", "top" }
	for _, it in items do
		local d = K.drawn(it.rect, it.bleed)
		local m = { left = d.x - frame.x, right = frame.x + frame.w - (d.x + d.w), top = d.y - frame.y, bottom = frame.y + frame.h - (d.y + d.h) }
		for _, side in want do
			local v = (m :: any)[side]
			smallest = math.min(smallest, v)
			t.ok(v >= min - 0.01, string.format("%s: %s is %.1f px from the panel's %s edge (need %d)", where, it.name, v, side, min))
		end
	end
	return smallest
end

return Spacing
