--!strict
-- Pass 4 retention maths (docs/pass4_design.md sections 5 and 6), shared by Server/Retention and Client/Retention.
-- Pure: requires nothing, touches no Roblox globals; Config tables come in as arguments. Owner: retention4.
-- Tested by tests/retain_logic.spec.luau.

local R = {}

local DAY = 86400

local function num(v: any, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

------------------------------------------------------------------------ milestones
-- Tracks in display order. counts: { tames, species, shinies, stars }.
R.MILESTONE_TRACKS = {
	{ track = "tames", reward = "tameReward" },
	{ track = "species", reward = "speciesReward" },
	{ track = "shinies", reward = "shinyReward" },
	{ track = "stars", reward = "starReward" },
}

export type Milestone = {
	id: string, track: string, need: number, have: number, ready: boolean, claimed: boolean,
	gateFraction: number, xp: number,
}

-- "<track>:<threshold>" -> track, need, reward spec; nil for anything not in Config.Retention.milestones.
function R.parseMilestone(cfg: any, id: any): (string?, number?, any?)
	if type(id) ~= "string" or #id > 32 then
		return nil, nil, nil
	end
	local track, n = string.match(id, "^(%a+):(%d+)$")
	if not track or not n then
		return nil, nil, nil
	end
	local need = tonumber(n)
	for _, t in R.MILESTONE_TRACKS do
		if t.track == track then
			for _, threshold in cfg.milestones[track] or {} do
				if threshold == need then
					local at = if track == "tames" and cfg.milestones.tameRewardAt then cfg.milestones.tameRewardAt[need] else nil
					return track, need, at or cfg.milestones[t.reward]
				end
			end
		end
	end
	return nil, nil, nil
end

-- Every milestone of every track: claimed ones, the ready ones and the next one to aim at per track.
function R.milestones(cfg: any, counts: { [string]: number }, claimed: { [string]: boolean }): { Milestone }
	local out: { Milestone } = {}
	for _, t in R.MILESTONE_TRACKS do
		local have = num(counts[t.track], 0)
		local reward = cfg.milestones[t.reward] or { gateFraction = 0, xp = 0 }
		for _, need in cfg.milestones[t.track] or {} do
			local id = t.track .. ":" .. tostring(need)
			local at = if t.track == "tames" and cfg.milestones.tameRewardAt then cfg.milestones.tameRewardAt[need] else nil
			local reward = at or reward
			table.insert(out, {
				id = id, track = t.track, need = need, have = have, claimed = claimed[id] == true,
				ready = have >= need and claimed[id] ~= true, gateFraction = reward.gateFraction, xp = reward.xp,
			})
		end
	end
	return out
end

-- Per track: the first milestone not yet claimed (what the panel shows), in track order.
function R.milestoneFronts(list: { Milestone }): { Milestone }
	local seen: { [string]: boolean } = {}
	local out: { Milestone } = {}
	for _, m in list do
		if not m.claimed and not seen[m.track] then
			seen[m.track] = true
			table.insert(out, m)
		end
	end
	return out
end

function R.readyMilestones(list: { Milestone }): number
	local n = 0
	for _, m in list do
		if m.ready then
			n += 1
		end
	end
	return n
end

-- Milestone counts from a profile (or the client state, which has the same field names).
-- shinyFinishIds: the finishes that count as "Shiny or better" (Shiny, Gold, Aurora, Stormglass).
function R.milestoneCounts(data: any, shinyFinishIds: { [string]: boolean }): { [string]: number }
	local species, shinies, stars = 0, 0, 0
	for _, e in (data.index or {}) :: { [string]: any } do
		if type(e) == "table" and num(e.count, 0) >= 1 then
			species += 1
		end
	end
	for _, p in (data.pen or {}) :: { any } do
		if type(p) == "table" and p.exclusive ~= true then -- robux12: a bought Gold version is not a shiny catch
			if shinyFinishIds[p.finish] then
				shinies += 1
			end
			stars += math.max(0, math.floor(num(p.star, 0)))
		end
	end
	return { tames = num(data.stats and data.stats.tames, 0), species = species, shinies = shinies, stars = stars }
end

------------------------------------------------------------------------ index sets
R.INDEX_STEPS = { "25", "50", "75", "Shiny", "Gold" }

export type SetStep = { step: string, ready: boolean, claimed: boolean, have: number, need: number, bonus: { [string]: number } }

local SET_RARITIES: { [string]: boolean } = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }

local function members(creatures: { any }, islandId: string): { string }
	local out = {}
	for _, c in creatures do
		if c.island == islandId and SET_RARITIES[c.rarity] then
			table.insert(out, c.id)
		end
	end
	return out
end

-- The claimable steps of one island's set (the 100% step stays ClaimIndexReward and is not listed).
-- index: CreatureId -> { count, finishes }; claimedKeys: PlayerData.indexRewards ("<island>:<step>" = true).
function R.indexSetSteps(cfg: any, creatures: { any }, islandId: string, index: { [string]: any }, claimedKeys: { [string]: any }, shinyId: string, goldId: string): { SetStep }
	local ids = members(creatures, islandId)
	local total = #ids
	local found, shiny, gold = 0, 0, 0
	for _, id in ids do
		local e = index[id]
		if type(e) == "table" and num(e.count, 0) >= 1 then
			found += 1
			local f = if type(e.finishes) == "table" then e.finishes else {}
			if f[shinyId] then
				shiny += 1
			end
			if f[goldId] then
				gold += 1
			end
		end
	end
	local out: { SetStep } = {}
	if total == 0 then
		return out
	end
	for _, s in cfg.indexSets.steps do
		if s.found < 1 then
			local step = tostring(math.floor(s.found * 100 + 0.5))
			local need = math.ceil(total * s.found - 1e-9)
			table.insert(out, {
				step = step, have = found, need = need, claimed = claimedKeys[islandId .. ":" .. step] == true,
				ready = found >= need and claimedKeys[islandId .. ":" .. step] ~= true, bonus = { coins = s.coins },
			})
		end
	end
	for _, v in { { "Shiny", shiny, cfg.indexSets.shinySet }, { "Gold", gold, cfg.indexSets.goldSet } } do
		local step, have, bonus = v[1] :: string, v[2] :: number, v[3] :: any
		local key = islandId .. ":" .. step
		table.insert(out, { step = step, have = have, need = total, claimed = claimedKeys[key] == true, ready = have >= total and claimedKeys[key] ~= true, bonus = table.clone(bonus) })
	end
	return out
end

-- Standing bonuses from claimed set steps: { coins, luck, paintDamage } (fractions).
function R.indexSetBonus(cfg: any, claimedKeys: { [string]: any }): { coins: number, luck: number, paintDamage: number }
	local out = { coins = 0, luck = 0, paintDamage = 0 }
	for key, on in claimedKeys do
		if on == true and type(key) == "string" then
			local step = string.match(key, ":(%w+)$")
			if step == "Shiny" then
				out.luck += num(cfg.indexSets.shinySet.luck, 0)
			elseif step == "Gold" then
				out.paintDamage += num(cfg.indexSets.goldSet.paintDamage, 0)
			elseif step then
				for _, s in cfg.indexSets.steps do
					if s.found < 1 and tostring(math.floor(s.found * 100 + 0.5)) == step then
						out.coins += s.coins
					end
				end
			end
		end
	end
	return out
end

------------------------------------------------------------------------ weekly
-- Weeks start Monday 00:00 UTC: day 0 (1 Jan 1970) was a Thursday, so +3 lands Mondays on multiples of 7.
function R.weekOf(now: number): number
	return math.floor((math.floor(num(now, 0) / DAY) + 3) / 7)
end

-- Start of the next week (os.time), for the "resets in" line.
function R.nextWeekAt(now: number): number
	return (R.weekOf(now) + 1) * 7 * DAY - 3 * DAY
end

-- A fresh state when the week rolled over; otherwise the same table.
function R.weeklyNormalise(state: any, now: number): (any, boolean)
	local week = R.weekOf(now)
	if type(state) ~= "table" or state.week ~= week then
		return { week = week, progress = {}, claimed = {} }, true
	end
	return state, false
end

-- Adds n to every objective of `kind`. Returns the ids that just reached their target.
function R.weeklyAdd(cfg: any, state: any, kind: string, n: number): { string }
	local reached = {}
	for _, o in cfg.weekly.objectives do
		if o.kind == kind then
			local before = num(state.progress[o.id], 0)
			if before < o.target then
				local after = math.min(o.target, before + math.max(0, num(n, 0)))
				state.progress[o.id] = after
				if after >= o.target then
					table.insert(reached, o.id)
				end
			end
		end
	end
	return reached
end

export type WeeklyRow = { id: string, kind: string, target: number, progress: number, ready: boolean, claimed: boolean }

function R.weeklyRows(cfg: any, state: any): { WeeklyRow }
	local out: { WeeklyRow } = {}
	for _, o in cfg.weekly.objectives do
		local p = num(state.progress and state.progress[o.id], 0)
		local claimed = state.claimed and state.claimed[o.id] == true
		table.insert(out, { id = o.id, kind = o.kind, target = o.target, progress = math.min(p, o.target), ready = p >= o.target and not claimed, claimed = claimed })
	end
	return out
end

-- The chest opens once every objective is claimed, and only once a week.
function R.weeklyChestReady(cfg: any, state: any): boolean
	if state.claimed and state.claimed.Chest then
		return false
	end
	for _, o in cfg.weekly.objectives do
		if not (state.claimed and state.claimed[o.id]) then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------ rush
-- The rush to offer: rotates through the pool by how many rushes were offered (`count`).
function R.rushDef(cfg: any, id: string): any?
	for _, d in cfg.rush.pool do
		if d.id == id then
			return d
		end
	end
	return nil
end

function R.rushPick(cfg: any, count: number): any
	local pool = cfg.rush.pool
	return pool[(math.max(0, math.floor(num(count, 0))) % #pool) + 1]
end

-- Target of a rush: tames for Tame kinds; coins (a share of the next gate) for EarnCoins.
function R.rushTarget(def: any, nextGateCoins: number): number
	if def.kind == "EarnCoins" then
		return math.max(1, math.floor(num(def.coinsFraction, 0) * math.max(0, num(nextGateCoins, 0))))
	end
	return def.target
end

-- What the rush loop should do now. state: PlayerData.rush. Returns
--   "offer" (time for a new offer), "expireOffer" (an offer ran out unaccepted), "fail" (accepted, time up, not
--   done), or nil. A finished rush waits for its claim (no expiry).
function R.rushStep(state: any, now: number, unlocked: boolean): string?
	if state.def == "" then
		if unlocked and state.nextAt > 0 and now >= state.nextAt then
			return "offer"
		end
		return nil
	end
	if not state.accepted then
		return if now > state.endsAt then "expireOffer" else nil
	end
	if state.progress < state.target and now > state.endsAt then
		return "fail"
	end
	return nil
end

-- The only coin reasons an EarnCoins rush counts: earning while playing (pen income, and coins from tames during
-- the golden flock). Chests, first-entry rewards, releases and every other one-off payout would let a rush be
-- finished in one go (review #12).
R.RUSH_COUNTED_REASONS = { PenIncome = true, Flock = true }

------------------------------------------------------------------------ gating and the goal chip
-- The goal chip's second line: { featureId, kind, value } for the next locked feature, or nil when all are open.
function R.nextUnlock(unlocks: { any }, highestStage: number, level: number, tames: number): any?
	for _, f in unlocks do
		local open = (f.stage == nil or highestStage >= f.stage) and (f.level == nil or level >= f.level) and (f.tames == nil or tames >= f.tames)
		if not open then
			if f.tames ~= nil and tames < f.tames then
				return { featureId = f.id, kind = "Tames", value = f.tames }
			elseif f.level ~= nil and level < f.level then
				return { featureId = f.id, kind = "Level", value = f.level }
			end
			return { featureId = f.id, kind = "Stage", value = f.stage }
		end
	end
	return nil
end

-- Features that just opened: open now, not open at `before`, not seen, and not under the baseline.
-- before/now: { stage, level, tames }.
function R.newlyOpen(unlocks: { any }, before: any, now: any, seen: { [string]: boolean }, baseline: any): { string }
	local function open(f: any, p: any): boolean
		return (f.stage == nil or p.stage >= f.stage) and (f.level == nil or p.level >= f.level) and (f.tames == nil or p.tames >= f.tames)
	end
	local out = {}
	for _, f in unlocks do
		if open(f, now) and not open(f, before) and not seen[f.id] and not (baseline and open(f, baseline)) then
			table.insert(out, f.id)
		end
	end
	return out
end

-- Has the player been told about this feature yet? Open AND (its unlock moment was seen, or it was open before
-- pass 4 under unlockBaseline). Until then nothing about it shows: no badge, chip or toast (QA B5). Works on the
-- server profile and the client state alike. A feature id not in the list is always announced (never gated).
function R.announced(unlocks: { any }, featureId: string, data: any): boolean
	local f: any = nil
	for _, u in unlocks do
		if u.id == featureId then
			f = u
		end
	end
	if not f then
		return true
	end
	if type(data) ~= "table" then
		return false
	end
	local function open(stage: number, level: number, tames: number): boolean
		return (f.stage == nil or stage >= f.stage) and (f.level == nil or level >= f.level) and (f.tames == nil or tames >= f.tames)
	end
	if not open(num(data.highestStage, 1), num(data.level, 1), num(data.stats and data.stats.tames, 0)) then
		return false
	end
	if type(data.unlockSeen) == "table" and data.unlockSeen[featureId] == true then
		return true
	end
	local b = data.unlockBaseline
	return type(b) == "table" and open(num(b.stage, 0), num(b.level, 0), num(b.tames, 0))
end

-- The claim the goal chip names first (section 5.6 rule "Claim"), or nil. Order: offline, milestone, weekly, rush,
-- index set. n is how many of that kind are ready.
function R.firstClaim(c: { offline: boolean?, milestones: number?, weekly: number?, rush: boolean?, sets: number? }): (string?, number)
	if c.offline then
		return "Offline", 1
	elseif (c.milestones or 0) > 0 then
		return "Milestone", c.milestones :: number
	elseif (c.weekly or 0) > 0 then
		return "Weekly", c.weekly :: number
	elseif c.rush then
		return "Rush", 1
	elseif (c.sets or 0) > 0 then
		return "IndexSet", c.sets :: number
	end
	return nil, 0
end

------------------------------------------------------------------------ level-up moments
-- What a level-up shows: big every 5th level, the free pod every 5th and luck every 10th (Progression.levelRewards).
function R.levelMoment(progression: any, level: number): { big: boolean, pod: boolean, luckMinutes: number }
	local lr = progression.levelRewards or {}
	local every10 = level % 10 == 0
	local every5 = level % 5 == 0
	return {
		big = every5,
		pod = every5 and lr.every5 ~= nil,
		luckMinutes = if every10 and lr.every10 then num(lr.every10.minutes, 0) else 0,
	}
end

------------------------------------------------------------------------ offline
-- The welcome-back card's numbers: share of the cap used (0..1), whether the cap cut the stay short, hours of cap.
function R.offlineCard(seconds: number, capSeconds: number, capped: boolean): { used: number, capped: boolean, capHours: number }
	local cap = math.max(1, num(capSeconds, 1))
	return { used = math.clamp(num(seconds, 0) / cap, 0, 1), capped = capped == true, capHours = cap / 3600 }
end

-- Streak standing bonus: coins fraction and extra away hours from the best tier reached.
function R.streakBonus(retention: any, streak: number): (number, number)
	local coins, hours = 0, 0
	for _, t in retention.streak.tiers do
		if num(streak, 0) >= t.days then
			coins, hours = t.coins, t.offlineCapHours
		end
	end
	return coins, hours
end

-- The streak after a claim on `today` (UTC day). Keeps the gift cycle's day = ((streak - 1) % 7) + 1.
-- One missed day is forgiven once per graceEveryDays. Returns streak, graceDayUsed (0 = none), usedGrace.
function R.nextStreak(retention: any, streak: number, lastClaimDay: number, graceDay: number, today: number): (number, number, boolean)
	local gap = today - lastClaimDay
	if lastClaimDay <= 0 or streak <= 0 then
		return 1, graceDay, false
	end
	if gap <= 0 then
		return streak, graceDay, false
	elseif gap == 1 then
		return streak + 1, graceDay, false
	elseif gap == 1 + retention.streak.graceDays and (graceDay <= 0 or today - graceDay >= retention.streak.graceEveryDays) then
		return streak + 1, today, true
	end
	return 1, graceDay, false
end

return R
