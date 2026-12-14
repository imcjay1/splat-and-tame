--!strict
-- Pure: tame combos (pass 9). No requires, no Roblox globals (tests/feel_combo.spec.luau). Config.Combat.combo is
-- passed in. ComboService keeps one State per player and the server's clock, so the client cannot fake a combo.
--
-- A tame within windowSeconds of the previous counted tame raises the combo by one (up to chainCap: the count feeds
-- the Combo achievements); a later tame starts a new combo at 1. A combo of 2 or more pays a coin bonus on that tame
-- whose step stops growing at maxStep.

local ComboLogic = {}

export type State = { count: number, lastAt: number, best: number, logged: { [number]: boolean } }
export type Cfg = {
	windowSeconds: number,
	maxStep: number,
	chainCap: number?,
	bonusIncomeSecondsPerStep: number,
	maxBonusIncomeSeconds: number,
	minBonusCoins: number,
	sources: { [string]: boolean },
	analyticsSteps: { number },
}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function ComboLogic.new(): State
	return { count = 0, lastAt = -math.huge, best = 0, logged = {} }
end

function ComboLogic.counts(source: any, cfg: Cfg): boolean
	return type(source) == "string" and cfg.sources[source] == true
end

-- True when the combo has run out at `now` (the client shows it breaking gently; the next tame starts at 1).
function ComboLogic.expired(st: State, now: number, cfg: Cfg): boolean
	return now - st.lastAt > cfg.windowSeconds
end

-- A counted tame at `now` (server seconds). Returns the new combo count (1 = no combo yet).
function ComboLogic.onTame(st: State, now: number, cfg: Cfg): number
	if st.count > 0 and not ComboLogic.expired(st, now, cfg) and now >= st.lastAt then
		st.count = math.min(st.count + 1, cfg.chainCap or 999)
	else
		st.count = 1
		st.logged = {}
	end
	st.lastAt = now
	st.best = math.max(st.best, st.count)
	return st.count
end

-- Coins this tame's combo pays: none below x2; incomePerSecond x min(perStep x (count - 1), maxSeconds), at least
-- minBonusCoins. A bad income (nil, NaN, negative) pays the minimum only. The count is clamped to maxStep.
function ComboLogic.bonus(count: number, incomePerSecond: any, cfg: Cfg): number
	if not finite(count) or count < 2 then
		return 0
	end
	local k = math.min(math.floor(count), cfg.maxStep)
	local ips = if finite(incomePerSecond) then math.max(0, incomePerSecond) else 0
	local secs = math.min(cfg.bonusIncomeSecondsPerStep * (k - 1), cfg.maxBonusIncomeSeconds)
	return math.max(cfg.minBonusCoins, math.floor(ips * secs))
end

-- The analytics milestone this count reaches for the first time in this combo, or nil.
function ComboLogic.milestone(st: State, cfg: Cfg): number?
	for _, step in cfg.analyticsSteps do
		if st.count == step and not st.logged[step] then
			st.logged[step] = true
			return step
		end
	end
	return nil
end

return ComboLogic
