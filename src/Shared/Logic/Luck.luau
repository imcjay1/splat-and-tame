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


------------------------------------------------------------------------ pass 11 luck tiers (W3)
-- Tier upgrade on every tame: Normal, Gold, Rainbow, Cosmic. The numbers mirror Config.LuckTiers (pure modules
-- never require Config; tests/luck11.spec.luau pins the mirror). Callers may pass that config table as cfg.
export type Tier = { id: string, oneIn: number, cap: number, power: number, income: number, colour: number, spinSeconds: number }
export type TierConfig = { tiers: { Tier }, luckCap: number, [string]: any }

Luck.DEFAULT_TIERS = {
	tiers = {
		{ id = "Normal", oneIn = 0, cap = 1, power = 1, income = 1, colour = 0xFFFFFF, spinSeconds = 0 },
		{ id = "Gold", oneIn = 15, cap = 0.5, power = 1.5, income = 1.5, colour = 0xFFC83D, spinSeconds = 1.2 },
		{ id = "Rainbow", oneIn = 150, cap = 0.15, power = 2.5, income = 2.5, colour = 0xFF5FD2, spinSeconds = 1.8 },
		{ id = "Cosmic", oneIn = 1500, cap = 0.03, power = 4, income = 4, colour = 0x7B5CFF, spinSeconds = 2.4 },
	},
	luckCap = 10,
} :: TierConfig

Luck.TIERS = { "Normal", "Gold", "Rainbow", "Cosmic" }

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- 1 for Normal (or an unknown or missing tier), up to #tiers for the best.
function Luck.tierIndex(tier: string?, cfg: TierConfig?): number
	local c = cfg or Luck.DEFAULT_TIERS
	for i, t in c.tiers do
		if t.id == tier then
			return i
		end
	end
	return 1
end

function Luck.tierOf(tier: string?, cfg: TierConfig?): Tier
	local c = cfg or Luck.DEFAULT_TIERS
	return c.tiers[Luck.tierIndex(tier, c)]
end

-- "power" or "income" multiplier of a tier (1 for Normal or unknown).
function Luck.multiplier(tier: string?, kind: string, cfg: TierConfig?): number
	local t = Luck.tierOf(tier, cfg) :: any
	local v = t[kind]
	return if finite(v) and v > 0 then v else 1
end

-- Tier luck: the general luck x (1 + additive sources), clamped to [1, luckCap]. Sources ADD (Sol's RNG style)
-- so stacking many small sources never explodes; the general luck (boost, VIP...) multiplies once.
function Luck.tierLuck(general: number, additive: { number }?, cfg: TierConfig?): number
	local c = cfg or Luck.DEFAULT_TIERS
	local g = if finite(general) and general > 0 then general else 1
	local add = 0
	for _, v in additive or {} do
		if finite(v) and v > 0 then
			add += v
		end
	end
	return math.clamp(g * (1 + add), 1, c.luckCap)
end

-- Exact chance of each tier at this luck, summing to 1. Rarest first: chance = min(cap, luck / oneIn) of what is
-- left, so the odds panel shows exactly what Luck.roll does.
function Luck.tierChances(luck: number, cfg: TierConfig?): { [string]: number }
	local c = cfg or Luck.DEFAULT_TIERS
	local l = math.clamp(if finite(luck) then luck else 1, 1, c.luckCap)
	local out: { [string]: number } = {}
	local left = 1
	for i = #c.tiers, 2, -1 do
		local t = c.tiers[i]
		local p = if t.oneIn > 0 then math.min(t.cap, l / t.oneIn) else 0
		out[t.id] = left * p
		left -= left * p
	end
	out[c.tiers[1].id] = left
	return out
end

-- Rolls one tier. rng() returns [0, 1). One draw, so a seeded rng replays exactly.
function Luck.roll(luck: number, rng: () -> number, cfg: TierConfig?): string
	local c = cfg or Luck.DEFAULT_TIERS
	local chances = Luck.tierChances(luck, c)
	local r = rng()
	local acc = 0
	for i = #c.tiers, 2, -1 do
		local id = c.tiers[i].id
		acc += chances[id]
		if r < acc then
			return id
		end
	end
	return c.tiers[1].id
end

-- A forced roll (first-session jackpot, a guaranteed item): pass the result as grantTame input.forceTier. Unknown
-- tiers fall back to the best tier so a typo still feels like a jackpot rather than silently doing nothing.
function Luck.forceTier(tier: string, cfg: TierConfig?): string
	local c = cfg or Luck.DEFAULT_TIERS
	for _, t in c.tiers do
		if t.id == tier then
			return tier
		end
	end
	return c.tiers[#c.tiers].id
end

-- The better of two tiers (a forced tier never makes a luckier roll worse).
function Luck.better(a: string?, b: string?, cfg: TierConfig?): string
	local c = cfg or Luck.DEFAULT_TIERS
	local ia, ib = Luck.tierIndex(a, c), Luck.tierIndex(b, c)
	return c.tiers[math.max(ia, ib)].id
end

-- The upgrade spin the client plays before the tier lands: the tier ids shown tick by tick, slowing down, ending on
-- the result. Escalates per tier: more ticks and a longer spin for rarer tiers. Normal gets no spin (empty).
function Luck.spinPlan(tier: string, cfg: TierConfig?): { ticks: { string }, gaps: { number }, seconds: number }
	local c = cfg or Luck.DEFAULT_TIERS
	local idx = Luck.tierIndex(tier, c)
	local t = c.tiers[idx]
	if idx <= 1 or t.spinSeconds <= 0 then
		return { ticks = {}, gaps = {}, seconds = 0 }
	end
	local n = 6 + 3 * idx -- Gold 12, Rainbow 15, Cosmic 18 ticks
	local ticks, gaps = {}, {}
	-- gaps grow quadratically so the spin visibly slows into the landing; scaled to spinSeconds total
	local weights, sum = {}, 0
	for i = 1, n do
		weights[i] = 1 + (i / n) ^ 2 * 6
		sum += weights[i]
	end
	for i = 1, n do
		-- cycle through every tier up to one above the result (a near miss keeps it exciting), land on the result
		local span = math.min(#c.tiers, idx + 1)
		ticks[i] = if i == n then t.id else c.tiers[((i - 1) % span) + 1].id
		gaps[i] = t.spinSeconds * weights[i] / sum
	end
	if ticks[n - 1] == t.id then
		ticks[n - 1] = c.tiers[1].id
	end
	return { ticks = ticks, gaps = gaps, seconds = t.spinSeconds }
end

-- Luck stand: bonus at a level, and the coins to buy the next level (nil at max).
function Luck.standBonus(stand: any, level: number): number
	return stand.perLevel * math.clamp(math.floor(if finite(level) then level else 0), 0, stand.maxLevel)
end
function Luck.standCost(stand: any, level: number): number?
	local l = math.floor(if finite(level) then level else 0)
	if l >= stand.maxLevel then
		return nil
	end
	return math.floor(stand.costBase * stand.costGrowth ^ l + 0.5)
end

return Luck
