--!strict
-- Pass 11 luck tiers (W3): what the odds panel and the upgrade spin show, decided here (pure, Lune-tested).
-- LuckOdds and LuckSpin draw it. Odds follow the Roblox paid random items rule: every outcome with a numeric
-- percentage, at least four significant digits, a "rounded" note, live while a boost runs.

local LuckModel = {}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A probability (0..1) as a percentage with 4 significant digits: 0.0666 -> "6.660%", 0.000666 -> "0.06660%".
function LuckModel.percent(p: number): string
	if not finite(p) or p <= 0 then
		return "0%"
	end
	if p >= 1 then
		return "100%"
	end
	local pct = p * 100
	local digits = math.max(0, 3 - math.floor(math.log10(pct)))
	return string.format("%." .. digits .. "f%%", pct)
end

-- "x2.5" (numbers only, readable without words).
function LuckModel.luckText(luck: number): string
	local l = if finite(luck) then luck else 1
	return string.format("x%.1f", math.floor(l * 10 + 0.5) / 10)
end

export type Row = { tier: string, percent: string, colour: number, chance: number }

-- Rows best tier first (the exciting ones on top), Normal last.
function LuckModel.rows(chances: { [string]: number }, tiers: { any }): { Row }
	local out: { Row } = {}
	for i = #tiers, 1, -1 do
		local t = tiers[i]
		local p = chances[t.id] or 0
		table.insert(out, { tier = t.id, percent = LuckModel.percent(p), colour = t.colour, chance = p })
	end
	return out
end

-- The odds with a Luck Boost running, for the pre-purchase view of a luck product (the boost multiplies the tier
-- luck; the cap still applies). Already boosted: the same luck (time stacks, not the multiplier).
function LuckModel.boostedLuck(luck: number, boosted: boolean, multiplier: number, cap: number): number
	local l = if finite(luck) and luck >= 1 then luck else 1
	if boosted then
		return l
	end
	return math.min(cap, l * (if finite(multiplier) and multiplier > 0 then multiplier else 1))
end

-- Shop products whose purchase changes random results: they must show odds before the purchase prompt.
LuckModel.ODDS_PRODUCTS = { LuckBoost30 = true, VIP = true, LuckyLure = true }
function LuckModel.needsOdds(productId: string): boolean
	return LuckModel.ODDS_PRODUCTS[productId] == true
end

-- FeatureGate "luck_odds" condition (W1/W2 register it; this is the fallback while FeatureGate is absent): the
-- player has seen a tier upgrade, or finished onboarding.
function LuckModel.oddsUnlocked(state: any): boolean
	if type(state) ~= "table" then
		return false
	end
	local luck = state.luck
	if type(luck) == "table" and finite(luck.upgrades) and luck.upgrades >= 1 then
		return true
	end
	return type(state.onboarding) == "table" and state.onboarding.done == true
end

-- The spin's look per tick: medallion colour and scale. Escalation: rarer landings are bigger and hold longer.
function LuckModel.landing(tier: string): { scale: number, hold: number, flash: number, edge: number, confetti: number, rainbow: boolean, shake: boolean }
	if tier == "Cosmic" then
		return { scale = 1.6, hold = 2.6, flash = 0.75, edge = 0.9, confetti = 90, rainbow = true, shake = true }
	elseif tier == "Rainbow" then
		return { scale = 1.4, hold = 2.0, flash = 0.6, edge = 0.75, confetti = 60, rainbow = true, shake = true }
	elseif tier == "Gold" then
		return { scale = 1.2, hold = 1.4, flash = 0.4, edge = 0.5, confetti = 30, rainbow = false, shake = false }
	end
	return { scale = 1, hold = 0, flash = 0, edge = 0, confetti = 0, rainbow = false, shake = false }
end

-- Sound key for a landing (Config.Sounds keys owned by W6; missing keys play nothing).
function LuckModel.landSound(tier: string, forced: boolean): string
	if tier == "Cosmic" or (forced and tier ~= "Gold") then
		return "Jackpot"
	elseif tier == "Rainbow" then
		return "LuckLand_Rainbow"
	end
	return "LuckLand_Gold"
end

return LuckModel
