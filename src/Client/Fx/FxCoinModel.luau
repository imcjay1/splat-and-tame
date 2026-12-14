--!strict
-- Pass 9: "+n" coin floats and income ticks. Pure: no requires, no Roblox globals.

local FxCoinModel = {}

-- Text scale for a float worth `coins`: minScale at 1 coin, + perDecade per power of ten, capped at maxScale.
function FxCoinModel.scale(coins: number, cfg: any): number
	local c = math.max(1, coins)
	return math.clamp(cfg.minScale + math.log10(c) * cfg.perDecade, cfg.minScale, cfg.maxScale)
end

-- 0xRRGGBB for the float's colour: the last tier whose `at` the value reaches.
function FxCoinModel.colour(coins: number, cfg: any): number
	local out = cfg.colours[1].colour
	for _, tier in cfg.colours do
		if coins >= tier.at then
			out = tier.colour
		end
	end
	return out
end

-- Rise (0..1 of cfg.rise) and transparency of a float `age` seconds in: eases up, pops in, fades over the last 40%.
function FxCoinModel.motion(age: number, time: number): (number, number)
	local a = math.clamp(age / math.max(0.01, time), 0, 1)
	local rise = 1 - (1 - a) ^ 3
	local alpha = if a < 0.1 then 1 - a / 0.1 elseif a < 0.6 then 0 else (a - 0.6) / 0.4
	return rise, math.clamp(alpha, 0, 1)
end

-- Pop size multiplier for the first moments of a float: overshoots to 1.25 at 0.08 s and settles at 1 by 0.2 s.
function FxCoinModel.pop(age: number): number
	if age < 0.08 then
		return 0.6 + (1.25 - 0.6) * (age / 0.08)
	elseif age < 0.2 then
		return 1.25 - 0.25 * ((age - 0.08) / 0.12)
	end
	return 1
end

-- May a tick play for `key` now? At most one per minGap seconds per key; records it when yes.
function FxCoinModel.tickAllowed(last: { [any]: number }, key: any, now: number, minGap: number): boolean
	local prev = last[key]
	if prev and now - prev < minGap then
		return false
	end
	last[key] = now
	return true
end

return FxCoinModel
