--!strict
-- Pass 10 first-day session model (docs/first_session10.md). Deterministic: a new player's first sitting, minute by
-- minute, from the in-repo pacing model (tests/lib/pacing.luau) on the live Config, plus the first-session layer
-- (Config.Onboarding chips and cards, Config.FirstSession arrival, starter nest and tomorrow preview). It then
-- applies a simple hazard (quit) model and predicts the median and p25 first-day minutes and the D1 return.
--
--   lune run tests/lib/session_model.luau            prints the timeline and the predictions
--
-- Beats (what a player sees happen):
--   reveal  a new thing on screen: first tame, a new species, a gate opening into a new stage, a pod hatch, a pet
--           slot or first pet, a blaster tier, a Golden Flock, an alpha, the arrival moment, a nest hatch
--   reward  a payout or a banner: gift, spin, chest, quest, milestone, stamp, level, luck, daily, offline
--   goal    a new visible goal or timer: an onboarding chip, a nest timer started, the tomorrow preview
--   minor   a stand upgrade (bought in batches at a stand; it never resets dead air, but a stand coming within
--           60 s counts as a visible goal)
-- Dead air: seconds since the last reveal, reward or goal. Cards (onboarding popups) are interruptions.
--
-- Hazard (chance a still-playing player quits during minute m), all constants in K below:
--   h(m) = base(m) x mult(m) (+ bounce in minute 0)
--   base(m) = floor + (start - floor) x exp(-m / tau)                 3.5% at minute 0, 2.5% late
--   bounce  = bounce0 + lateTame x max(0, firstTameSeconds - 20) + modalEarly x cards before the first tame,
--             x arrivalCut with an arrival moment, x shinyCut with a sparkle first tame
--   mult(m) = dead air: 1 + deadSlope x min(dead - 45, deadCap) / 60 when the longest dead stretch in the minute
--             passes 45 s; x revealCut with a reveal in the minute, else x rewardCut with a reward or new goal;
--             x goalCut when a gate, stand, gift or nest hatch is under 60 s away; x cardCost per card shown.
-- Survival S(m+1) = S(m) x (1 - h(m)), to the 60-minute sitting cap. median / p25: where S crosses 0.5 / 0.75.
--
-- D1 return of a player who stops at minute m:
--   d1(m) = d1Base + d1PerMinute x min(m, 30) + hooks the player has seen by m:
--     d1Timer   an unfinished timer they can see (a nested egg)
--     d1Preview the tomorrow preview (tomorrow's daily gift and streak)
--     d1Offline the away-earnings promise (onboarding AwayEarnings chip)
--     d1Streak  the daily streak started (the day-1 daily claim)
--   capped at d1Cap; D1 = sum over quit minutes of P(quit at m) x d1(m), plus S(60) x d1(60).

local Pacing = require("./pacing")
local Timeline = require("./pacing_timeline")
local Stages = require("../../src/Shared/Config/Stages") :: { any }
local Onboarding = require("../../src/Shared/Config/Onboarding") :: any
local Retention = require("../../src/Shared/Config/Retention") :: any
local Combat = require("../../src/Shared/Config/Combat") :: any
local SessionsCfg = require("../../src/Shared/Config/Sessions") :: any
local UpgradesCfg = require("../../src/Shared/Config/Upgrades") :: any
local okFs, FirstSessionCfg = pcall(require, "../../src/Shared/Config/FirstSession")
local FS: any = if okFs then FirstSessionCfg else nil

local SessionModel = {}

SessionModel.K = {
	horizon = 60, -- minutes: the first sitting (Roblox counts playtime to 60 a day)
	start = 0.035, floor = 0.025, tau = 10, -- base quit chance a minute (3.5% early, 2.5% late)
	bounce0 = 0.10, -- extra minute-0 quit chance: with the base, 13.5% leave in the first 60 s (Roblox first-play bounce)
	lateTame = 0.005, -- per second the first tame comes after 20 s
	modalEarly = 0.04, -- per card before the first tame
	arrivalCut = 0.85, shinyCut = 0.9, -- minute-0 bounce with an arrival moment / a sparkle first tame
	deadGrace = 45, deadSlope = 0.35, deadCap = 195, -- dead air: x1 at 45 s, x2.1 at 240 s or more
	revealCut = 0.7, rewardCut = 0.85, goalCut = 0.85, cardCost = 1.08,
	tameGap = 14, tameGapAssist = 8, -- seconds between the first tames (chase and paint); Combat.hp.earlyTames halves the paint
	quickStartCut = 0.92, quickStartBy = 35, -- minute-0 bounce x0.92 when the third tame lands by 35 s (three quick wins)
	firstStandCut = 0.95, firstStandBy = 45, -- minute-0 bounce x0.95 when the first upgrade is bought by 45 s (the first coin pays for it)
	goalAhead = 60, -- seconds: a visible goal this close lowers the hazard
	d1Base = 0.12, d1PerMinute = 0.004, d1Timer = 0.07, d1Preview = 0.03, d1Offline = 0.03, d1Streak = 0.02, d1Cap = 0.6,
	nestClaimSeconds = 30, -- a ready nest egg is collected this long after it is ready
	seeds = 6,
}

local CLASS: { [string]: string } = {
	FirstTame = "reveal", Species = "reveal", Gate = "reveal", Pod = "reveal", FirstPet = "reveal", PetSlot = "reveal",
	Blaster = "reveal", Flock = "reveal", Alpha = "reveal", FirstFuse = "reveal", Rebirth = "reveal", Arrival = "reveal",
	NestHatch = "reveal",
	Gift = "reward", Spin = "reward", Chest = "reward", Quest = "reward", Milestone = "reward", IndexMilestone = "reward",
	Stamp = "reward", Level = "reward", Luck = "reward", Daily = "reward", Offline = "reward",
	Chip = "goal", NestStart = "goal", Tomorrow = "goal",
	Stand = "minor",
}
-- Things with a progress bar or a timer on screen: one under 60 s away is a visible goal.
local SEEABLE: { [string]: boolean } = { Gate = true, Stand = true, Gift = true, NestHatch = true }

export type Beat = { t: number, kind: string, class: string, card: boolean? }

-- Options: features = false turns the Config.FirstSession layer off (the "before" run); fs = a FirstSession table
-- to use instead of the Config one (tests).
-- pass11 = false drops the pass 11 layer (the jackpot tame and the first hatch; docs/ftue11.md) for a before/after.
export type Opts = { features: boolean?, fs: any?, k: { [string]: number }?, pass11: boolean? }

-- The first sitting's beats for one seed, sorted by time (seconds).
function SessionModel.beats(seed: number, opts: Opts?): ({ Beat }, any)
	local o = opts or {}
	local fs = if o.features == false then nil else (o.fs or FS)
	local st = Timeline.run(seed, Pacing.TYPICAL, SessionModel.K.horizon / 60)
	local out: { Beat } = {}
	local horizon = SessionModel.K.horizon * 60
	local firstTame = math.huge
	for _, e in st.log do
		local c = CLASS[e.kind]
		if c and e.t < horizon then
			table.insert(out, { t = e.t, kind = e.kind, class = c })
			if e.kind == "FirstTame" then
				firstTame = math.min(firstTame, e.t)
			end
		end
	end
	-- the onboarding layer: chips are new goals, cards interrupt (Config.Onboarding targetMinute)
	for _, step in Onboarding.steps do
		local t = step.targetMinute * 60
		if t > 0 and t < horizon then
			table.insert(out, { t = t, kind = "Chip", class = "goal", card = step.popup == true })
		end
	end
	-- the 2nd and 3rd tame: wins of their own (Combat.hp.earlyTames makes the paint count double, so they come sooner)
	local assist = if o.features == false then false else (Combat.hp.earlyTames ~= nil)
	local gap = if assist then SessionModel.K.tameGapAssist else SessionModel.K.tameGap
	local third = firstTame + 2 * gap
	for n = 1, 2 do
		table.insert(out, { t = firstTame + n * gap, kind = "Tame" .. (n + 1), class = "reward" })
	end
	-- pass 11: the jackpot (the account's Nth tame forced to a Rainbow luck tier, a full reveal) and the first hatch (a
	-- free pod floored at Epic on entering stage 2, the end of the tutorial)
	if fs and o.pass11 ~= false then
		local jp = fs.jackpot
		if jp and jp.enabled then
			local n = jp.tame
			local at = if n <= 3 then firstTame + (n - 1) * gap else third + (n - 3) * SessionModel.K.tameGap
			table.insert(out, { t = at, kind = "Jackpot", class = "reveal" })
		end
		local fh = fs.firstHatch
		if fh and fh.enabled then
			for _, b in out do
				if b.kind == "Gate" then
					table.insert(out, { t = b.t + 5, kind = "FirstHatch", class = "reveal" })
					break
				end
			end
		end
	end
	-- the first coin: the first gift pays for the cheapest stand (Costs.upgradeCost level 2) at once
	local firstStand = math.huge
	if o.features ~= false then
		local g1 = SessionsCfg.gifts[1]
		local gate = (Stages[2].gate[1] :: any).amount
		local cheapest = math.huge
		for _, u in UpgradesCfg do
			cheapest = math.min(cheapest, u.costBase)
		end
		if g1.reward.gateFraction and math.floor(g1.reward.gateFraction * gate) >= cheapest then
			firstStand = g1.minute * 60 + 5
			table.insert(out, { t = firstStand, kind = "FirstStand", class = "reward" })
		end
	end
	if fs then
		if fs.arrival and fs.arrival.enabled then
			table.insert(out, { t = 0, kind = "Arrival", class = "reveal" })
		end
		local sn = fs.starterNest
		if sn and sn.enabled then
			local tiers: { [string]: number } = {}
			for _, tier in Retention.nest.tiers do
				tiers[tier.id] = tier.minutes
			end
			local placed = sn.minute * 60
			local ready = placed + (tiers[sn.tier] or 10) * 60 + SessionModel.K.nestClaimSeconds
			table.insert(out, { t = placed, kind = "NestStart", class = "goal" })
			if ready < horizon then
				table.insert(out, { t = ready, kind = "NestHatch", class = "reveal" })
				if sn.thenTier then
					table.insert(out, { t = ready + 5, kind = "NestStart", class = "goal" })
				end
			end
		end
		for _, m in (if fs.tomorrow then fs.tomorrow.minutes else nil) or {} do
			if m * 60 < horizon then
				table.insert(out, { t = m * 60, kind = "Tomorrow", class = "goal" })
			end
		end
	end
	table.sort(out, function(a: Beat, b: Beat)
		return a.t < b.t
	end)
	return out, { firstTame = firstTame, fs = fs, thirdTame = third, firstStand = firstStand }
end

export type Row = {
	minute: number, reveals: number, rewards: number, goals: number, minor: number, cards: number,
	dead: number, goalSoon: boolean, hazard: number, survival: number,
}

-- Minute rows for one seed's beats.
function SessionModel.rows(beats: { Beat }, info: any): { Row }
	local K = SessionModel.K
	local rows: { Row } = {}
	local S = 1
	local fs = info.fs
	-- dead air by 5 s steps
	local lastReset = 0
	local bi = 1
	for m = 0, K.horizon - 1 do
		local r: Row = { minute = m, reveals = 0, rewards = 0, goals = 0, minor = 0, cards = 0, dead = 0, goalSoon = false, hazard = 0, survival = S }
		local t0 = m * 60
		for t = t0, t0 + 55, 5 do
			while bi <= #beats and beats[bi].t <= t + 5 do
				local b = beats[bi]
				if b.class == "reveal" then
					r.reveals += 1
				elseif b.class == "reward" then
					r.rewards += 1
				elseif b.class == "goal" then
					r.goals += 1
				else
					r.minor += 1
				end
				if b.card then
					r.cards += 1
				end
				if b.class ~= "minor" then
					lastReset = b.t
				end
				bi += 1
			end
			r.dead = math.max(r.dead, t + 5 - lastReset)
		end
		for _, b in beats do
			if SEEABLE[b.kind] and b.t > t0 and b.t <= t0 + K.goalAhead then
				r.goalSoon = true
				break
			end
		end
		local base = K.floor + (K.start - K.floor) * math.exp(-m / K.tau)
		local mult = 1
		if r.dead > K.deadGrace then
			mult *= 1 + K.deadSlope * math.min(r.dead - K.deadGrace, K.deadCap) / 60
		end
		if r.reveals > 0 then
			mult *= K.revealCut
		elseif r.rewards + r.goals > 0 then
			mult *= K.rewardCut
		end
		if r.goalSoon then
			mult *= K.goalCut
		end
		mult *= K.cardCost ^ r.cards
		local h = base * mult
		if m == 0 then
			local cardsBefore = 0
			for _, b in beats do
				if b.card and b.t < info.firstTame then
					cardsBefore += 1
				end
			end
			local bounce = K.bounce0 + K.lateTame * math.max(0, info.firstTame - 20) + K.modalEarly * cardsBefore
			if fs and fs.arrival and fs.arrival.enabled then
				bounce *= K.arrivalCut
			end
			if fs and fs.firstTameFinish then
				bounce *= K.shinyCut
			end
			if info.firstStand <= K.firstStandBy then
				bounce *= K.firstStandCut
			end
			if info.thirdTame <= K.quickStartBy then
				bounce *= K.quickStartCut
			end
			h += bounce
		end
		r.hazard = math.min(h, 0.95)
		S *= 1 - r.hazard
		table.insert(rows, r)
	end
	return rows
end

-- D1 return of a player who stops at second t.
function SessionModel.d1At(t: number, beats: { Beat }, info: any): number
	local K = SessionModel.K
	local v = K.d1Base + K.d1PerMinute * math.min(t / 60, 30)
	local timerOn, preview, offline = false, false, false
	for _, b in beats do
		if b.t > t then
			break
		end
		if b.kind == "NestStart" then
			timerOn = true -- an egg in the nest: ready when they come back (or already ready: a reason too)
		elseif b.kind == "Tomorrow" then
			preview = true
		end
	end
	for _, step in Onboarding.steps do
		if step.id == "AwayEarnings" and step.targetMinute * 60 <= t then
			offline = true
		end
	end
	if timerOn then
		v += K.d1Timer
	end
	if preview then
		v += K.d1Preview
	end
	if offline then
		v += K.d1Offline
	end
	v += K.d1Streak -- the day-1 daily claim starts the streak for everyone (Economy.dailyGift)
	return math.min(v, K.d1Cap)
end

-- The harsher quit constants (docs/first_session10.md): a 15% minute-0 bounce and a 4% falling to 2.8% base.
SessionModel.HARSH = { bounce0 = 0.15, start = 0.04, floor = 0.028 }

export type Prediction = {
	median: number, p25: number, d1: number, survival: { number }, hazard: { number }, rows: { Row },
	firstTameSeconds: number, gaps: { { from: number, to: number, seconds: number } },
}

local function crossing(surv: { number }, level: number): number
	-- surv[i] = survival at the start of minute i - 1; linear inside the minute
	for i = 1, #surv - 1 do
		if surv[i + 1] < level then
			local a, b = surv[i], surv[i + 1]
			return (i - 1) + (a - level) / math.max(a - b, 1e-9)
		end
	end
	return #surv - 1
end

-- The prediction, averaged over seeds (survival and D1 averaged; median and p25 read from the mean curve).
function SessionModel.predict(opts: Opts?): Prediction
	local K = SessionModel.K
	local saved: { [string]: number }? = nil
	if opts and opts.k then
		saved = {}
		for key, v in opts.k do
			(saved :: any)[key] = (K :: any)[key];
			(K :: any)[key] = v
		end
	end
	local surv = table.create(K.horizon + 1, 0)
	local haz = table.create(K.horizon, 0)
	local d1 = 0
	local rows0: { Row } = {}
	local firstTame = 0
	local gaps = {}
	for seed = 1, K.seeds do
		local beats, info = SessionModel.beats(seed, opts)
		local rows = SessionModel.rows(beats, info)
		firstTame += info.firstTame / K.seeds
		if seed == 1 then
			rows0 = rows
			local last = 0
			for _, b in beats do
				if b.class ~= "minor" then
					if b.t - last > K.deadGrace then
						table.insert(gaps, { from = last, to = b.t, seconds = b.t - last })
					end
					last = b.t
				end
			end
		end
		local S = 1
		surv[1] += 1 / K.seeds
		local seedD1 = 0
		for i, r in rows do
			local quit = S * r.hazard
			seedD1 += quit * SessionModel.d1At((i - 0.5) * 60, beats, info)
			S *= 1 - r.hazard
			surv[i + 1] += S / K.seeds
			haz[i] += r.hazard / K.seeds
		end
		seedD1 += S * SessionModel.d1At(K.horizon * 60, beats, info)
		d1 += seedD1 / K.seeds
	end
	if saved then
		for key, v in saved do
			(K :: any)[key] = v
		end
	end
	return {
		median = crossing(surv, 0.5), p25 = crossing(surv, 0.75), d1 = d1, survival = surv, hazard = haz,
		rows = rows0, firstTameSeconds = firstTame, gaps = gaps,
	}
end

do
	local ok, process = pcall(require, "@lune/process")
	local isMain = ok and (process :: any).args ~= nil and (process :: any).args[1] == "print"
	if isMain then
		local function show(name: string, p: Prediction)
			print(string.format("%s: median %.1f min, p25 %.1f min, D1 %.1f%%, first tame %.0f s", name, p.median, p.p25, p.d1 * 100, p.firstTameSeconds))
		end
		local before = SessionModel.predict({ features = false })
		local after = SessionModel.predict()
		show("features off", before)
		show("pass 10 (no pass 11 layer)", SessionModel.predict({ pass11 = false }))
		show("current", after)
		show("harsh constants", SessionModel.predict({ k = SessionModel.HARSH }))
		print("min  rev rew goal minor card dead soon hazard surv")
		for _, r in after.rows do
			print(string.format("%3d  %3d %3d %4d %5d %4d %4d %4s %5.1f%% %5.1f%%", r.minute, r.reveals, r.rewards, r.goals, r.minor, r.cards, r.dead,
				if r.goalSoon then "y" else "", r.hazard * 100, r.survival * 100))
		end
		print("dead-air gaps (seed 1, over 45 s):")
		for _, g in after.gaps do
			print(string.format("  %5.1f -> %5.1f min  %3.0f s", g.from / 60, g.to / 60, g.seconds))
		end
	end
end

return SessionModel
