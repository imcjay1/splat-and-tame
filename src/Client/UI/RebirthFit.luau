--!strict
-- Rebirth panel fit (QA ui7 M6: the hold button was below the fold, the perk line overlapped the perk buttons). Pure.
-- The panel's rows, top to bottom: before/after hero, perk tiles, the labelled progress bar, the hold button, then
-- the keep/reset icon lists and the rebirth count as reading below the decision. This shrinks the optional rows until
-- the decision (hero through button) fits in the content height, so the button is always on screen without scrolling.

local RebirthFit = {}

export type Fit = {
	hero: number, perks: number, chip: number, cost: number, bar: number, button: number, lists: number, count: number,
	tier: string, -- "full" | "compact" (the keep/reset lists' style; both carry captions)
	perkInfo: boolean, -- the line under the perk tiles (dropped only on the smallest screens)
	decision: number, -- height of hero..button including gaps
	total: number, -- everything including gaps
}

-- QA ui7 N12: the perk picker is a row of Paintbox tiles (icon and name, TILE px tall, a blue selection ring with a
-- white gap that needs RING px round the tile), and the cost line is folded into a labelled progress bar ("1.2M / 5M"
-- on the bar itself), so cost is always 0 and the bar is BAR px tall.
RebirthFit.TILE = 60
RebirthFit.RING = 9 -- outside the tile: its 3 px ink outline, a 2 px white gap, then the 4 px blue ring
RebirthFit.BAR = 28
RebirthFit.LINE = 20 -- the picked perk's line under the tiles
-- QA ui7 m8 (round 3): the keep/reset lists always carry their captions (never shorter than LISTS_MIN), and the height
-- left over once everything fits goes to the perk tiles (up to TILE_MAX, so the icons are big), then the lists and the
-- hero, so the panel has no empty band at the bottom.
RebirthFit.LISTS_MIN = 64
RebirthFit.TILE_MAX = 112
RebirthFit.LISTS_MAX = 100
RebirthFit.HERO_MAX = 160

local function perksH(chip: number, edge: number, info: boolean): number
	return RebirthFit.RING + chip + edge + RebirthFit.RING + 1 + (if info then RebirthFit.LINE else 0)
end

-- r: PanelModels.rebirthLayout's row heights. avail: the content height in design px. gap: the content list padding.
-- edge: a button's block edge (it sits under the face, so the row needs it). withPerks: the perk picker shows.
function RebirthFit.fit(r: any, avail: number, minTouch: number, gap: number, edge: number, withPerks: boolean): Fit
	local chip = math.max(minTouch, RebirthFit.TILE)
	local f: Fit = {
		hero = r.hero, chip = chip, perks = if withPerks then perksH(chip, edge, true) else 0, cost = 0,
		bar = math.max(RebirthFit.BAR, r.bar + 12), button = r.button + edge + 4, lists = r.lists, count = r.count, tier = r.tier,
		perkInfo = withPerks, decision = 0, total = 0,
	}
	local function decision(): number
		local rows = { f.hero + 4, f.perks, f.cost, f.bar, f.button }
		local n, sum = 0, 0
		for _, h in rows do
			if h > 0 then
				n += 1
				sum += h
			end
		end
		return sum + (n - 1) * gap
	end
	-- shrink the hero first (it is the most elastic), then the bar, never the button below the touch minimum
	while decision() > avail and f.hero > 56 do
		f.hero = math.max(56, f.hero - 8)
	end
	if decision() > avail then
		f.bar = 24
	end
	if decision() > avail then
		f.button = math.max(minTouch + edge, f.button - 6)
	end
	-- the smallest phones: the perk tiles keep their icons and names but lose the line under them, then shrink to the
	-- touch minimum, then the bar gets thinner (its label still reads)
	if decision() > avail and withPerks then
		f.perkInfo = false
		f.perks = perksH(f.chip, edge, false)
	end
	if decision() > avail and withPerks then
		f.chip = minTouch
		f.perks = perksH(f.chip, edge, false)
	end
	if decision() > avail then
		f.bar = 20
	end
	while decision() > avail and f.hero > 48 do
		f.hero -= 4
	end
	if f.hero < 92 then
		f.count = 0
	elseif f.hero < 120 and f.tier == "full" then
		f.count = 0
	end
	f.lists = math.max(f.lists, RebirthFit.LISTS_MIN)
	local function total(): number
		return decision() + f.lists + gap + (if f.count > 0 then f.count + gap else 0)
	end
	-- hand out the spare height: bigger perk tiles first, then the lists, then the hero
	local spare = avail - total()
	if spare > 0 and withPerks and f.chip < RebirthFit.TILE_MAX then
		local add = math.min(spare, RebirthFit.TILE_MAX - f.chip)
		f.chip += add
		f.perks = perksH(f.chip, edge, f.perkInfo)
		spare -= add
	end
	if spare > 0 and f.lists < RebirthFit.LISTS_MAX then
		local add = math.min(spare, RebirthFit.LISTS_MAX - f.lists)
		f.lists += add
		spare -= add
	end
	if spare > 0 and f.hero < RebirthFit.HERO_MAX then
		f.hero += math.min(spare, RebirthFit.HERO_MAX - f.hero)
	end
	-- the lists' style follows their height: icons with captions always, a smaller title when short
	f.tier = if f.lists >= 84 then "full" else "compact"
	f.decision = decision()
	f.total = total()
	return f
end

-- Where the picked perk's line sits: below the tile face, its edge AND its selection ring, so it never overlaps.
function RebirthFit.perkLineY(f: Fit, edge: number): number
	return RebirthFit.RING + f.chip + edge + RebirthFit.RING + 1
end

-- Where a perk tile's face starts in its row (room above it for the selection ring).
function RebirthFit.tileY(): number
	return RebirthFit.RING
end

return RebirthFit
