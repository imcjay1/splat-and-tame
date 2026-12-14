--!strict
-- Pass 9 reward budget maths (Config.EconBudget, docs/economy9.md). Pure: no requires, no Roblox globals; every
-- Config table is passed in, so the server, the UI and Lune share it.
--
-- For builders adding a reward source (server side, the server stays authoritative):
--   local coins = EconBudget.rewardFor(Config, "PlaytimeGift", { highestStage = data.highestStage })
--   local xp = EconBudget.xpFor(Config, "PlaytimeGift", data.level)
--   -- a jackpot or tier: pass multiplier (clamped to the source's maxMinutes / minutes)
--   local coins = EconBudget.rewardFor(Config, "DailySpin", { highestStage = data.highestStage, multiplier = 3 })
-- or bind once: local Budget = EconBudget.bind(Config); Budget.rewardFor("Mastery", data.highestStage)
-- Unknown sources pay 0 (and EconBudget.check reports a config problem), never a guessed amount.

local EconBudget = {}

export type Ctx = {
	highestStage: number, -- PlayerData.highestStage (the player's progress, not where they stand)
	multiplier: number?, -- 1 = the source's average grant; clamped to [0, maxMinutes / minutes]
}

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

local function gateCoins(stage: any): number
	if stage == nil then
		return 0
	end
	for _, g in stage.gate do
		if g.kind == "Coins" then
			return g.amount or 0
		end
	end
	return 0
end

function EconBudget.source(cfg: any, id: string): any?
	for _, s in cfg.sources do
		if s.id == id then
			return s
		end
	end
	return nil
end

-- Minutes of progress a source pays an hour of play (its budget).
function EconBudget.minutesPerHour(cfg: any, id: string): number
	local s = EconBudget.source(cfg, id)
	return if s then s.minutes * s.perHour else 0
end

-- Share of an hour's progress all sources (or only the live ones) pay together.
function EconBudget.totalShare(cfg: any, liveOnly: boolean?): number
	local total = 0
	for _, s in cfg.sources do
		if not liveOnly or s.live then
			total += s.minutes * s.perHour
		end
	end
	return total / 60
end

-- The live sources with their minutes an hour (the pacing model pays these).
function EconBudget.liveSources(cfg: any): { { id: string, minutesPerHour: number } }
	local out = {}
	for _, s in cfg.sources do
		if s.live then
			table.insert(out, { id = s.id, minutesPerHour = s.minutes * s.perHour })
		end
	end
	return out
end

-- Coin cost of the gate after `order` (never below the gate of `order`; past the last, the last x lastStageGrowth).
function EconBudget.nextGate(stages: { any }, economy: any, order: number): number
	local o = math.clamp(math.floor(num(order, 1)), 1, #stages)
	local nxt = stages[o + 1]
	if nxt ~= nil then
		return math.max(gateCoins(nxt), gateCoins(stages[o]))
	end
	local growth = (economy and economy.rewards and economy.rewards.lastStageGrowth) or 1.25
	return gateCoins(stages[#stages]) * growth
end

-- Minutes of play per stage around `order` (Stage.reachMinutes): the average of the gap before, the gap after and
-- the one after that, so one short gap (a welcome-back claim that opens two gates) never spikes a reward. Floored
-- at cfg.minGapMinutes; at the ends of the list the window shrinks.
function EconBudget.gapMinutes(cfg: any, stages: { any }, order: number): number
	local n = #stages
	local o = math.clamp(math.floor(num(order, 1)), 1, n)
	local lo, hi = math.max(1, o - 1), math.min(n, o + 2)
	if hi - lo < 1 then
		lo, hi = n - 1, n
	end
	local span = (stages[hi].reachMinutes or 0) - (stages[lo].reachMinutes or 0)
	return math.max(cfg.minGapMinutes or 1, span / (hi - lo))
end

-- Coins a second of progress toward the next gate for a typical player whose highest stage is `order`.
function EconBudget.progressRate(cfg: any, stages: { any }, economy: any, order: number): number
	return EconBudget.nextGate(stages, economy, order) / (EconBudget.gapMinutes(cfg, stages, order) * 60)
end

-- Share of a session reward's coins (gifts, spin, quests) the player keeps at this highest stage: 1 up to
-- cfg.sessionDecay.fromStage, then x perStage a stage, never below floor. 1 when the config has no decay.
function EconBudget.sessionShare(cfg: any, highestStage: number): number
	local d = cfg and cfg.sessionDecay
	if d == nil then
		return 1
	end
	local over = math.max(0, math.floor(num(highestStage, 1)) - d.fromStage)
	return math.max(d.floor, d.perStage ^ over)
end

-- Coins for one grant of `sourceId`. config: the whole Config (EconBudget, Stages, Economy).
function EconBudget.rewardFor(config: any, sourceId: string, ctx: Ctx): number
	local cfg = config.EconBudget
	local s = EconBudget.source(cfg, sourceId)
	if s == nil then
		return 0
	end
	local order = math.max(1, math.floor(num(ctx.highestStage, 1)))
	local mult = math.clamp(num(ctx.multiplier, 1), 0, s.maxMinutes / math.max(1e-9, s.minutes))
	local rate = EconBudget.progressRate(cfg, config.Stages, config.Economy, order)
	local coins = s.minutes * mult * 60 * rate
	coins = math.min(coins, cfg.maxSingleGateShare * EconBudget.nextGate(config.Stages, config.Economy, order))
	if mult <= 0 then
		return 0
	end
	return math.max(cfg.minCoins, math.floor(coins))
end

-- Player XP for one grant: xpLevelShare of the XP from `level` to the next (Progression's curve).
function EconBudget.xpFor(config: any, sourceId: string, level: number): number
	local s = EconBudget.source(config.EconBudget, sourceId)
	local p = config.Progression
	if s == nil or p == nil then
		return 0
	end
	local l = math.clamp(math.floor(num(level, 1)), 1, p.levelCap or 100)
	return math.floor(s.xpLevelShare * math.floor(p.xpBase * l ^ p.xpExponent + 0.5) + 0.5)
end

-- The same calls with Config bound: Budget.rewardFor(source, highestStage, multiplier?), Budget.xpFor(source, level).
function EconBudget.bind(config: any): any
	return {
		rewardFor = function(sourceId: string, highestStage: number, multiplier: number?): number
			return EconBudget.rewardFor(config, sourceId, { highestStage = highestStage, multiplier = multiplier })
		end,
		xpFor = function(sourceId: string, level: number): number
			return EconBudget.xpFor(config, sourceId, level)
		end,
	}
end

-- Config problems as strings (Schema and tests call it). Empty when the budget holds.
function EconBudget.check(cfg: any): { string }
	local errs: { string } = {}
	local seen: { [string]: boolean } = {}
	local pods, luck = 0, 0
	for _, s in cfg.sources or {} do
		if type(s.id) ~= "string" or seen[s.id] then
			table.insert(errs, "EconBudget: source id missing or repeated: " .. tostring(s.id))
		else
			seen[s.id] = true
		end
		if not (num(s.minutes, -1) > 0 and num(s.perHour, -1) > 0) then
			table.insert(errs, "EconBudget." .. tostring(s.id) .. ": minutes and perHour must be > 0")
		end
		if not (num(s.maxMinutes, -1) >= num(s.minutes, 0)) then
			table.insert(errs, "EconBudget." .. tostring(s.id) .. ": maxMinutes must be at least minutes")
		end
		if num(s.maxMinutes, 0) * 60 > 0 and num(s.maxMinutes, 0) > 10 then
			table.insert(errs, "EconBudget." .. tostring(s.id) .. ": a single grant above 10 minutes of progress")
		end
		if not (num(s.xpLevelShare, -1) >= 0 and num(s.xpLevelShare, 1) <= 0.25) then
			table.insert(errs, "EconBudget." .. tostring(s.id) .. ": xpLevelShare must be 0..0.25")
		end
		if type(s.live) ~= "boolean" then
			table.insert(errs, "EconBudget." .. tostring(s.id) .. ": live must be true or false")
		end
		pods += num(s.podsPerHour, 0)
		luck += num(s.luckMinutesPerHour, 0)
	end
	if EconBudget.totalShare(cfg, false) > num(cfg.extraShareCap, 0) + 1e-9 then
		table.insert(errs, string.format("EconBudget: sources pay %.1f%% of an hour, over the %.0f%% cap",
			EconBudget.totalShare(cfg, false) * 100, num(cfg.extraShareCap, 0) * 100))
	end
	if pods > num(cfg.podsPerHourCap, 0) + 1e-9 then
		table.insert(errs, "EconBudget: pods an hour over podsPerHourCap")
	end
	if luck > num(cfg.luckMinutesPerHourCap, 0) + 1e-9 then
		table.insert(errs, "EconBudget: luck minutes an hour over luckMinutesPerHourCap")
	end
	if not (num(cfg.maxSingleGateShare, 0) > 0 and num(cfg.maxSingleGateShare, 1) <= 0.5) then
		table.insert(errs, "EconBudget.maxSingleGateShare must be 0..0.5")
	end
	return errs
end

return EconBudget
