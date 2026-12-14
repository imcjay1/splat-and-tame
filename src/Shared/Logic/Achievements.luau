--!strict
-- Achievement and title rules (pass 9). Pure: no requires and no Roblox globals. Config tables are passed in.
-- The same code runs on the server (on the saved profile) and on the client (on the ClientState it was sent), so the
-- panel's bars and the server's claim check can never disagree about the maths; the server is the one that pays.

local Achievements = {}

local function num(v: any): number
	return if type(v) == "number" and v == v and v ~= math.huge and v > 0 then v else 0
end

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _, v in t do
			if v then
				n += 1
			end
		end
	end
	return n
end

-- Every number an achievement can ask about, read from a profile (PlayerData.Data) or the client's copy of it.
-- incomePerSecond is passed in on the server (it is derived, not saved); the client state carries it.
export type Metrics = { [string]: number }
function Achievements.metrics(d: any, incomePerSecond: number?): Metrics
	local stats = if type(d.stats) == "table" then d.stats else {}
	local species, finishes = 0, 0
	if type(d.index) == "table" then
		for _, entry in d.index do
			if type(entry) == "table" and num(entry.count) > 0 then
				species += 1
				if type(entry.finishes) == "table" then
					for finishId, seen in entry.finishes do
						if seen and finishId ~= "None" then
							finishes += 1
						end
					end
				end
			end
		end
	end
	local bestPetLevel, bestStar, starPets = 0, 0, 0
	if type(d.pen) == "table" then
		for _, owned in d.pen do
			if type(owned) == "table" then
				bestPetLevel = math.max(bestPetLevel, num(owned.petLevel))
				local star = num(owned.star)
				bestStar = math.max(bestStar, star)
				if star >= 1 then
					starPets += 1
				end
			end
		end
	end
	local pets = if type(d.pets) == "table" then d.pets else {}
	local daily = if type(d.daily) == "table" then d.daily else {}
	return {
		tames = num(stats.tames), mythics = num(stats.mythics), secrets = num(stats.secrets),
		species = species, finishes = finishes, sets = count(d.indexRewards),
		bestPetLevel = bestPetLevel, equipped = if type(pets.equipped) == "table" then #pets.equipped else 0,
		bestStar = bestStar, starPets = starPets,
		highestStage = num(d.highestStage), chests = count(d.chests), alphas = count(d.alphasTamed),
		rebirths = num(d.rebirths),
		bestCombo = num(stats.bestCombo),
		playMinutes = math.floor(num(stats.playSeconds) / 60), dailyBest = math.max(num(daily.best), num(daily.streak)), level = num(d.level),
		income = num(if incomePerSecond ~= nil then incomePerSecond else d.incomePerSecond),
		weekTames = Achievements.weekTames(d.weekBoard, num(stats.tames)),
	}
end

-- The weekly board (resets Monday 00:00 UTC, the weekly quests' clock: Retention4.weekOf). The save keeps the
-- lifetime tames at the moment the week was first seen; this week's tames are what has been added since.
function Achievements.weekOf(now: number): number
	return math.floor((math.floor(num(now) / 86400) + 3) / 7)
end

-- The baseline for `week`: the same table when it is already this week's, else a fresh one (changed = true).
function Achievements.weekBaseline(state: any, week: number, tames: number): ({ week: number, tamesAt: number }, boolean)
	if type(state) == "table" and state.week == week and type(state.tamesAt) == "number" and state.tamesAt <= tames then
		return state, false
	end
	return { week = week, tamesAt = tames }, true
end

function Achievements.weekTames(state: any, tames: number): number
	if type(state) ~= "table" or type(state.tamesAt) ~= "number" or num(state.week) == 0 then
		return 0
	end
	return math.max(0, tames - state.tamesAt)
end

export type Status = {
	id: string, category: string, tier: string, value: number, target: number, ratio: number,
	state: string, -- "claimed" | "ready" (done, reward waiting) | "progress"
	title: string?,
}
function Achievements.status(def: any, metrics: Metrics, claimed: { [string]: boolean }?): Status
	local value = math.min(num(metrics[def.metric]), def.target)
	local done = value >= def.target
	local isClaimed = claimed ~= nil and claimed[def.id] == true
	return {
		id = def.id, category = def.category, tier = def.tier, value = value, target = def.target,
		ratio = if def.target > 0 then math.clamp(value / def.target, 0, 1) else 1,
		state = if isClaimed then "claimed" elseif done then "ready" else "progress",
		title = def.title,
	}
end

function Achievements.all(list: { any }, metrics: Metrics, claimed: { [string]: boolean }?): { Status }
	local out: { Status } = {}
	for i, def in list do
		out[i] = Achievements.status(def, metrics, claimed)
	end
	return out
end

-- Rows for one category (nil = every category), in the order a player wants them: ready to claim first, then the
-- closest to done, then the claimed ones at the bottom.
local RANK = { ready = 1, progress = 2, claimed = 3 }
function Achievements.sorted(statuses: { Status }, category: string?): { Status }
	local out: { Status } = {}
	for _, s in statuses do
		if category == nil or s.category == category then
			table.insert(out, s)
		end
	end
	table.sort(out, function(a, b)
		if RANK[a.state] ~= RANK[b.state] then
			return RANK[a.state] < RANK[b.state]
		elseif a.state == "progress" and a.ratio ~= b.ratio then
			return a.ratio > b.ratio
		end
		return a.id < b.id
	end)
	return out
end

-- The achievement to point the player at: the unfinished one nearest its target (ties: the smaller target).
function Achievements.nextClose(statuses: { Status }): Status?
	local best: Status? = nil
	for _, s in statuses do
		if s.state == "progress" then
			if best == nil or s.ratio > best.ratio or (s.ratio == best.ratio and s.target < best.target) then
				best = s
			end
		end
	end
	return best
end

export type Totals = { total: number, claimed: number, ready: number, byCategory: { [string]: { total: number, claimed: number, ready: number } } }
function Achievements.totals(statuses: { Status }): Totals
	local t: Totals = { total = 0, claimed = 0, ready = 0, byCategory = {} }
	for _, s in statuses do
		local c = t.byCategory[s.category]
		if not c then
			c = { total = 0, claimed = 0, ready = 0 }
			t.byCategory[s.category] = c
		end
		t.total += 1
		c.total += 1
		if s.state == "claimed" then
			t.claimed += 1
			c.claimed += 1
		elseif s.state == "ready" then
			t.ready += 1
			c.ready += 1
		end
	end
	return t
end

-- Why a claim is refused, or nil when it may be paid: "Invalid" (no such id), "MaxLevel" (already claimed),
-- "Locked" (not done yet).
function Achievements.canClaim(byId: { [string]: any }, id: any, metrics: Metrics, claimed: { [string]: boolean }): string?
	local def = if type(id) == "string" then byId[id] else nil
	if not def then
		return "Invalid"
	elseif claimed[def.id] then
		return "MaxLevel"
	elseif num(metrics[def.metric]) < def.target then
		return "Locked"
	end
	return nil
end

-- What a claim pays: the tier's reward, its coins a share of the next gate (never under the tier's floor).
export type Bundle = { coins: number, xp: number, points: number, luckMinutes: number }
function Achievements.reward(rewards: { [string]: any }, tier: string, nextGateCoins: number): Bundle
	local r = rewards[tier] or rewards.Bronze
	local gate = num(nextGateCoins)
	return {
		coins = math.max(r.minCoins, math.floor(gate * r.gateFraction + 0.5)),
		xp = r.xp, points = r.points, luckMinutes = r.luckMinutes,
	}
end

-- Titles the player owns: the title of every claimed achievement that grants one.
function Achievements.ownedTitles(list: { any }, claimed: { [string]: boolean }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, def in list do
		if def.title and claimed[def.id] then
			out[def.title] = true
		end
	end
	return out
end

-- Equipping: "" always works (no title); otherwise the title must exist and be owned. Returns a refusal code or nil.
function Achievements.canEquip(list: { any }, titleById: { [string]: any }, claimed: { [string]: boolean }, titleId: any): string?
	if titleId == "" then
		return nil
	elseif type(titleId) ~= "string" or not titleById[titleId] then
		return "Invalid"
	elseif not Achievements.ownedTitles(list, claimed)[titleId] then
		return "Locked"
	end
	return nil
end

-- Achievements that are done and have not been announced yet (the completion toast and the badge): ids, in list order.
function Achievements.newlyDone(list: { any }, metrics: Metrics, told: { [string]: boolean }, claimed: { [string]: boolean }): { string }
	local out: { string } = {}
	for _, def in list do
		if not told[def.id] and not claimed[def.id] and num(metrics[def.metric]) >= def.target then
			table.insert(out, def.id)
		end
	end
	return out
end

-- A profile card: what one player may see of another. Never coins, never purchases.
export type Card = { title: string, rebirths: number, level: number, indexPercent: number, species: number, tames: number, claimed: number, pets: { { creatureId: string, rarity: string, finish: string, petLevel: number, star: number } } }
function Achievements.card(d: any, totalSpecies: number, maxPets: number, rarityRank: { [string]: number }): Card
	local m = Achievements.metrics(d, 0)
	local pets: { any } = {}
	if type(d.pen) == "table" then
		for _, owned in d.pen do
			if type(owned) == "table" and type(owned.creatureId) == "string" then
				table.insert(pets, { creatureId = owned.creatureId, rarity = tostring(owned.rarity), finish = tostring(owned.finish), petLevel = num(owned.petLevel), star = num(owned.star) })
			end
		end
	end
	-- best first: rarity, then stars, then level, then id (stable for the test)
	table.sort(pets, function(a, b)
		local ra, rb = rarityRank[a.rarity] or 0, rarityRank[b.rarity] or 0
		if ra ~= rb then
			return ra > rb
		elseif a.star ~= b.star then
			return a.star > b.star
		elseif a.petLevel ~= b.petLevel then
			return a.petLevel > b.petLevel
		end
		return a.creatureId < b.creatureId
	end)
	local best = {}
	for i = 1, math.min(maxPets, #pets) do
		best[i] = pets[i]
	end
	local ach = if type(d.achievements) == "table" then d.achievements else {}
	return {
		title = if type(d.title) == "string" then d.title else "",
		rebirths = m.rebirths, level = math.max(1, m.level), species = m.species, tames = m.tames,
		indexPercent = if totalSpecies > 0 then math.floor(math.clamp(m.species / totalSpecies, 0, 1) * 100 + 0.5) else 0,
		claimed = count(ach.claimed), pets = best,
	}
end

-- Leaderboard scores are whole numbers that only ever rise in the store.
function Achievements.boardScore(metric: string, metrics: Metrics): number
	return math.floor(math.clamp(num(metrics[metric]), 0, 9e15))
end

return Achievements
