--!strict
-- Pure rules for the plot decoration tiers and the pen sign (pass 9 hub). No requires, no Roblox globals: Lune loads it
-- by path (tests/world_plotdecor.spec.luau). PlotDecor.luau is the Roblox wiring.

local PlotDecorLogic = {}

export type Cfg = { penLevel: { number }, rebirths: { number } }

-- Highest tier whose Pen Space level OR rebirth count the owner has reached; 0 for none (and for a free plot).
function PlotDecorLogic.tierFor(penLevel: number?, rebirths: number?, cfg: Cfg): number
	local pen = if type(penLevel) == "number" then penLevel else 0
	local reb = if type(rebirths) == "number" then rebirths else 0
	local tier = 0
	for i = 1, math.min(#cfg.penLevel, #cfg.rebirths) do
		if pen >= cfg.penLevel[i] or reb >= cfg.rebirths[i] then
			tier = i
		end
	end
	return tier
end

-- The tier a plot piece belongs to from its Role attribute ("decor2" -> 2); nil for anything that is not decor.
-- "decor0" is the always-shown dressing.
function PlotDecorLogic.roleTier(role: any): number?
	if type(role) ~= "string" then
		return nil
	end
	local n = string.match(role, "^decor(%d+)$")
	return if n then tonumber(n) else nil
end

-- Whether a piece of `pieceTier` shows on a plot at `plotTier`.
function PlotDecorLogic.shows(pieceTier: number, plotTier: number): boolean
	return pieceTier <= plotTier
end

-- What a tier change means for the analytics event: "pen" when Pen Space alone reached the new tier, else "rebirth".
function PlotDecorLogic.source(penLevel: number?, newTier: number, cfg: Cfg): string
	local pen = if type(penLevel) == "number" then penLevel else 0
	local need = cfg.penLevel[newTier]
	return if need and pen >= need then "pen" else "rebirth"
end

-- Income shown on the sign: never negative, NaN or infinite (a bad read shows 0 rather than garbage).
function PlotDecorLogic.cleanIncome(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge or x < 0 then
		return 0
	end
	return x
end

return PlotDecorLogic
