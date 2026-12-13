--!strict
-- XP bar maths and placement (pass 4). Pure: no requires, no Roblox globals.

local XpModel = {}

export type Rect = { x: number, y: number, w: number, h: number }

XpModel.HEIGHT = 44 -- the level badge; the bar itself is thinner and sits centred on it
XpModel.BAR_H = 20
XpModel.MAX_STEPS = 3 -- level-ups animated one after another; more than this jumps to the last

-- 0..1 into the current level. A capped level (need 0) reads as full.
function XpModel.ratio(xp: number, need: number): number
	if type(need) ~= "number" or need ~= need or need <= 0 then
		return 1
	end
	if type(xp) ~= "number" or xp ~= xp then
		return 0
	end
	return math.clamp(xp / need, 0, 1)
end

-- XP to the next level, the same curve as Logic/Design4.xpToNext (passed Config.Progression).
function XpModel.need(progression: any, level: number): number
	local l = math.floor(level)
	if l >= progression.levelCap then
		return 0
	end
	return math.floor(progression.xpBase * math.max(1, l) ^ progression.xpExponent + 0.5)
end

-- The fills to play when the bar moves from (fromLevel, fromRatio) to (toLevel, toRatio): each step is
-- { from, to, level, levelUp }. A gain inside one level is one step; each level-up fills to the end, then the bar
-- restarts from empty. Going backwards (a reset) snaps.
export type Step = { from: number, to: number, level: number, levelUp: boolean }
function XpModel.steps(fromLevel: number, fromRatio: number, toLevel: number, toRatio: number): { Step }
	if toLevel < fromLevel or (toLevel == fromLevel and toRatio < fromRatio) then
		return { { from = toRatio, to = toRatio, level = toLevel, levelUp = false } }
	end
	local out: { Step } = {}
	local ups = toLevel - fromLevel
	if ups == 0 then
		return { { from = fromRatio, to = toRatio, level = toLevel, levelUp = false } }
	end
	local first = math.max(fromLevel, toLevel - XpModel.MAX_STEPS)
	local start = if first == fromLevel then fromRatio else 0
	for level = first, toLevel - 1 do
		table.insert(out, { from = start, to = 1, level = level + 1, levelUp = true })
		start = 0
	end
	table.insert(out, { from = 0, to = toRatio, level = toLevel, levelUp = false })
	return out
end

-- Where the widget sits, in HUD design px: along the bottom edge. Desktop: centred. Touch: centred in the band
-- left of the fire thumb zone, and moved right of the side buttons when their block reaches down to it.
function XpModel.rect(viewW: number, viewH: number, margin: { left: number, right: number, bottom: number }, touch: boolean, side: Rect?, fireX: number?): Rect
	local h = XpModel.HEIGHT
	local y = viewH - margin.bottom - h
	local left, right = margin.left, viewW - margin.right
	if touch then
		right = math.min(right, (fireX or viewW * 0.62) - 8)
		if side and side.y + side.h > y - 6 then
			left = math.max(left, side.x + side.w + 8)
		end
	end
	local avail = math.max(0, right - left)
	local w = math.max(math.min(150, avail), math.min(if touch then 300 else 380, avail))
	local x = if touch then left + (avail - w) / 2 else (viewW - w) / 2
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = h }
end

return XpModel
