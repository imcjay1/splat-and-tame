--!strict
-- Luck: all sources multiply together, then cap. Pure.

export type Sources = { vip: boolean, luckBoost: boolean, paintStorm: boolean, extra: number?, pet: number? }
export type LuckConfig = { cap: number, vipMultiplier: number, luckBoostMultiplier: number, paintStormMultiplier: number }

local Luck = {}

function Luck.compute(sources: Sources, economy: { luck: LuckConfig }): number
	local c = economy.luck
	local v = 1
	if sources.vip then
		v *= c.vipMultiplier
	end
	if sources.luckBoost then
		v *= c.luckBoostMultiplier
	end
	if sources.paintStorm then
		v *= c.paintStormMultiplier
	end
	-- Equipped-pet Luck buff (already capped by Config.Pets.caps.Luck): +100% doubles luck. It multiplies
	-- like every other source and the global cap below still applies (world spec 5.1).
	local pet = sources.pet
	if pet ~= nil and pet == pet and pet > 0 and pet ~= math.huge then
		v *= 1 + pet
	end
	local extra = sources.extra
	if extra ~= nil and extra == extra and extra > 0 then
		v *= extra
	end
	return math.max(1, math.min(c.cap, v))
end

return Luck
