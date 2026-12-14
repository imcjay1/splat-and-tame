--!strict
-- Layout and row order for the Achievements panel (pass 9). Pure: Theme7 is passed in as `T`, Logic/Achievements
-- as `L`, so Lune tests it. Card anatomy follows docs/ui_polish8.md A5: one icon tile, one title, one support line,
-- one compact bar with its count, and one action (Claim) or the reward. Design px.

local AchievementsModel = {}

export type Rect = { x: number, y: number, w: number, h: number }

local function pick(v: any, form: string): number
	return v[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

export type CardRects = { h: number, tile: Rect, title: Rect, line: Rect, bar: Rect, count: Rect, action: Rect, chip: Rect }
-- A row card `w` wide. Everything inside is at least 8 px from its neighbours and `pad` from the card's edge.
function AchievementsModel.card(w: number, form: string): CardRects
	local h = pick({ 80, 92, 100 }, form)
	local pad = pick({ 10, 12, 14 }, form)
	local tile = pick({ 48, 56, 64 }, form) -- A7 card icon tile
	local actionW = math.min(pick({ 104, 128, 140 }, form), math.floor(w * 0.3))
	local actionH = pick({ 44, 48, 52 }, form)
	local midX = pad + tile + 12
	local midW = math.max(40, w - midX - 12 - actionW - pad)
	local titleH = pick({ 22, 24, 26 }, form)
	local lineH = pick({ 16, 18, 18 }, form)
	local barH = pick({ 12, 14, 14 }, form) -- A6 compact
	local inner = h - 5 -- the card's block edge
	local stack = titleH + 2 + lineH + 6 + barH
	local top = math.floor((inner - stack) / 2)
	local countW = pick({ 64, 76, 84 }, form)
	local barW = math.max(40, math.min(280, midW - countW - 8)) -- a bar is never the widest thing on the card
	return {
		h = h,
		tile = { x = pad, y = math.floor((inner - tile) / 2), w = tile, h = tile },
		title = { x = midX, y = top, w = midW, h = titleH },
		line = { x = midX, y = top + titleH + 2, w = midW, h = lineH },
		bar = { x = midX, y = top + titleH + 2 + lineH + 6, w = barW, h = barH },
		count = { x = midX + barW + 8, y = top + titleH + 2 + lineH + 6 - 2, w = countW, h = barH + 4 },
		action = { x = w - pad - actionW, y = math.floor((inner - actionH) / 2), w = actionW, h = actionH },
		-- the title chip (when the achievement grants one) sits at the right end of the title row
		chip = { x = midX + midW - math.min(midW * 0.5, 150), y = top, w = math.min(midW * 0.5, 150), h = titleH },
	}
end

-- The summary card at the top: totals on the left, the next close achievement on the right.
export type Summary = { h: number, totals: Rect, bar: Rect, next: Rect }
function AchievementsModel.summary(w: number, form: string): Summary
	local h = pick({ 64, 76, 84 }, form)
	local pad = pick({ 10, 12, 14 }, form)
	local half = math.floor((w - 2 * pad - 16) / 2)
	local inner = h - 5
	local barH = pick({ 12, 14, 14 }, form)
	return {
		h = h,
		totals = { x = pad, y = pad - 2, w = half, h = inner - 2 * pad - barH },
		bar = { x = pad, y = inner - pad - barH + 2, w = math.min(half, 280), h = barH },
		next = { x = pad + half + 16, y = pad - 2, w = half, h = inner - 2 * pad + 4 },
	}
end

-- The rows a tab shows: its categories' achievements (every one for a tab with no categories), ready to claim
-- first, then the nearest to done, then the claimed ones.
function AchievementsModel.rows(L: any, statuses: { any }, categories: { string }): { any }
	if #categories == 0 then
		return L.sorted(statuses, nil)
	end
	local keep: { any } = {}
	for _, s in statuses do
		if table.find(categories, s.category) then
			table.insert(keep, s)
		end
	end
	return L.sorted(keep, nil)
end

-- How many rewards are waiting in a tab (its badge), and in all.
function AchievementsModel.ready(statuses: { any }, categories: { string }): number
	local n = 0
	for _, s in statuses do
		if s.state == "ready" and (#categories == 0 or table.find(categories, s.category)) then
			n += 1
		end
	end
	return n
end

-- "37 / 500", with big targets shortened by `short` (Format.coins).
function AchievementsModel.countText(value: number, target: number, short: (number) -> string): string
	local function f(n: number): string
		return if n >= 10000 then short(n) else tostring(math.floor(n))
	end
	return f(value) .. " / " .. f(target)
end

return AchievementsModel
