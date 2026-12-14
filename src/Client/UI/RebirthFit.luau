--!strict
-- Rebirth panel fit (QA ui7 M6: the hold button was below the fold, the perk line overlapped the perk buttons). Pure.
-- The panel's rows, top to bottom: before/after hero, perk picker, cost, bar, the hold button, then the keep/reset
-- lists and the rebirth count as reading below the decision. This shrinks the optional rows until the decision
-- (hero through button) fits in the content height, so the button is always on screen without scrolling.

local RebirthFit = {}

export type Fit = {
	hero: number, perks: number, chip: number, cost: number, bar: number, button: number, lists: number, count: number,
	tier: string, -- "full" | "compact" | "tight" (the keep/reset lists' style)
	perkInfo: boolean, -- the line under the perk buttons (dropped only on the smallest screens)
	decision: number, -- height of hero..button including gaps
	total: number, -- everything including gaps
}

-- r: PanelModels.rebirthLayout's row heights. avail: the content height in design px. gap: the content list padding.
-- edge: a button's block edge (it sits under the face, so the row needs it). withPerks: the perk picker shows.
function RebirthFit.fit(r: any, avail: number, minTouch: number, gap: number, edge: number, withPerks: boolean): Fit
	local f: Fit = {
		hero = r.hero, chip = minTouch, perks = if withPerks then minTouch + edge + 24 else 0, cost = r.cost, bar = r.bar + 4,
		button = r.button + edge + 4, lists = r.lists, count = r.count, tier = r.tier, perkInfo = withPerks, decision = 0, total = 0,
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
	-- shrink the hero first (it is the most elastic), then the cost line, never the button below the touch minimum
	while decision() > avail and f.hero > 56 do
		f.hero = math.max(56, f.hero - 8)
	end
	if decision() > avail then
		f.cost = math.max(22, f.cost - 6)
		f.bar = math.max(12, f.bar - 4)
	end
	if decision() > avail then
		f.button = math.max(minTouch + edge, f.button - 6)
	end
	-- the smallest phones: the perk buttons keep their names but lose the line under them, then the cost line goes
	-- (the progress bar and the button's own "Need X more" still say it)
	if decision() > avail and withPerks then
		f.perkInfo = false
		f.perks = minTouch + edge
	end
	if decision() > avail then
		f.cost = 0
	end
	if f.hero < 92 then
		f.tier = "tight"
		f.lists = math.min(f.lists, 34)
		f.count = 0
	elseif f.hero < 120 and f.tier == "full" then
		f.tier = "compact"
		f.count = 0
	end
	f.decision = decision()
	f.total = f.decision + (if f.lists > 0 then f.lists + gap else 0) + (if f.count > 0 then f.count + gap else 0)
	return f
end

-- Where the perk line sits under its buttons: below the button face AND its edge, so it never overlaps.
function RebirthFit.perkLineY(f: Fit, edge: number): number
	return f.chip + edge + 2
end

return RebirthFit
