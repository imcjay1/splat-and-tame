--!strict
-- Rotating quests, pure rules (12 Dec). No requires and no Roblox globals: Config.Quests, the draw context and the
-- rng are passed in, so the server (QuestFlow), the client UI and Lune all use the same functions.
--
-- Counting is server-authoritative and anti-cheat safe by construction:
--   * only server events advance a quest (Engine hooks: tame, chest, equip, coins, stage visit, pet level, Alpha);
--     the client can only ask to claim, and the claim re-checks progress against the saved quest;
--   * every event amount is sanitised (finite, positive, capped), progress never exceeds the target;
--   * Egg tames and Release never count toward tame quests, and only play income counts toward earn-coins
--     (Config.Quests.earnReasons), so nothing a quest pays can feed another quest;
--   * a quest def is drawn at most once a UTC day unless it is `repeatable` (then repeatCap times), and a claimed
--     slot refills only until Config.Quests.dailyClaimCap claims that day.

export type Def = {
	id: string, kind: string, tier: string, weight: number, target: { min: number, max: number }?, coinsFraction: number?,
	scope: string?, minRank: number?, newOnly: boolean?, flockOnly: boolean?, needs: string?, minStage: number?,
	group: string?, repeatable: boolean?,
}
export type Quest = {
	id: string, def: string, kind: string, tier: string, target: number, progress: number, fraction: number,
	coins: number?, -- reward locked when drawn
	island: string?, bonus: { kind: string, minutes: number?, amount: number? }?,
}
export type State = { day: number, claimedToday: number, totalClaimed: number, counter: number, active: { Quest }, drawn: { [string]: number } }

-- What the glue knows about the player when it draws (all precomputed, so this module stays pure).
export type Ctx = {
	position: number, -- 0..1 progress through the stage list (Progress.position of the highest stage)
	highestStage: number,
	island: string, -- the island of the player's highest stage
	nextGate: number, -- Progress.nextGateCoins of the highest stage
	equippedCount: number,
	hasUnopenedChest: boolean, canEquip: boolean, hasIncome: boolean, canVisit: boolean,
	hasNewSpecies: boolean, hasLevelablePet: boolean, hasAlpha: boolean,
	rng: () -> number,
	coinShare: number?, -- pass 9: share of the tier's coins paid at this stage (EconBudget.sessionShare); 1 when nil
}

local Quests = {}

Quests.SECONDS_PER_DAY = 86400
Quests.MAX_EVENT_COUNT = 50 -- one event never advances a counting quest by more than this
Quests.KINDS = { Tame = true, Chest = true, EquipPet = true, EarnCoins = true, VisitStage = true, PetLevel = true, Alpha = true } :: { [string]: boolean }

function Quests.dayOf(now: number): number
	return math.floor(now / Quests.SECONDS_PER_DAY)
end

function Quests.secondsToRotation(now: number): number
	return (Quests.dayOf(now) + 1) * Quests.SECONDS_PER_DAY - now
end

-- (hours, minutes) for the "new quests in 5h 12m" line, rounded UP to the minute so it never reads 0m before the flip.
function Quests.hm(seconds: number): (number, number)
	local mins = math.max(0, math.ceil(seconds / 60))
	return mins // 60, mins % 60
end

function Quests.defById(cfg: any): { [string]: Def }
	local out: { [string]: Def } = {}
	for _, d in cfg.pool do
		out[d.id] = d
	end
	return out
end

local function finitePositive(n: any): boolean
	return type(n) == "number" and n == n and n > 0 and n ~= math.huge
end

------------------------------------------------------------------------ eligibility and targets
local NEEDS: { [string]: (Ctx) -> boolean } = {
	chest = function(c) return c.hasUnopenedChest end,
	equip = function(c) return c.canEquip end,
	income = function(c) return c.hasIncome end,
	visit = function(c) return c.canVisit end,
	species = function(c) return c.hasNewSpecies end,
	levelable = function(c) return c.hasLevelablePet end,
	alpha = function(c) return c.hasAlpha end,
}

function Quests.eligible(def: Def, ctx: Ctx): boolean
	if def.minStage and ctx.highestStage < def.minStage then
		return false
	end
	if def.needs then
		local check = NEEDS[def.needs]
		if check == nil or not check(ctx) then
			return false
		end
	end
	return true
end

-- Target at this player's progress: linear between min (first stage) and max (last), or a share of the next gate.
function Quests.targetFor(def: Def, ctx: Ctx): number
	if def.coinsFraction then
		return math.max(1, math.floor(ctx.nextGate * def.coinsFraction))
	end
	local t = def.target
	if t == nil then
		return 1
	end
	return math.max(1, math.floor(t.min + (t.max - t.min) * math.clamp(ctx.position, 0, 1) + 0.5))
end

------------------------------------------------------------------------ draw
-- One new quest (no id yet: the caller numbers it) for a free slot, or nil when nothing is eligible.
-- active: quests already held (their groups are skipped); drawn: def id -> times drawn today.
function Quests.draw(cfg: any, ctx: Ctx, active: { Quest }, drawn: { [string]: number }): (Quest?, Def?)
	local busyGroups: { [string]: boolean } = {}
	local byId = Quests.defById(cfg)
	for _, q in active do
		local d = byId[q.def]
		busyGroups[(d and d.group) or q.def] = true
	end
	local cands: { Def } = {}
	local weights: { number } = {}
	local total = 0
	for _, d in cfg.pool do
		local times = drawn[d.id] or 0
		local cap = if d.repeatable then cfg.repeatCap else 1
		if times < cap and busyGroups[d.group or d.id] ~= true and Quests.eligible(d, ctx) then
			local w = d.weight / (1 + times)
			table.insert(cands, d)
			table.insert(weights, w)
			total += w
		end
	end
	if #cands == 0 or total <= 0 then
		return nil, nil
	end
	local pick = ctx.rng() * total
	local chosen = cands[#cands]
	for i, w in weights do
		pick -= w
		if pick < 0 then
			chosen = cands[i]
			break
		end
	end
	local tier = cfg.tiers[chosen.tier]
	-- QA round 3 issue 5: a new quest starts at zero, always. Progress is a field of THIS quest only; nothing is carried
	-- over from the quest that held the slot, and `fresh` re-asserts it for any caller that builds one by hand.
	local quest: Quest = {
		id = "", def = chosen.id, kind = chosen.kind, tier = chosen.tier, target = Quests.targetFor(chosen, ctx), progress = 0,
		fraction = tier.fraction, coins = Quests.rewardFor(tier.fraction * math.clamp(ctx.coinShare or 1, 0, 1), ctx.nextGate, cfg.minCoins),
		island = if chosen.scope == "island" then ctx.island else nil, bonus = nil,
	}
	if ctx.rng() < cfg.bonusChance then
		if ctx.equippedCount > 0 and ctx.rng() < 0.5 then
			quest.bonus = { kind = "PetXp", amount = cfg.petXpBonus[chosen.tier] }
		else
			quest.bonus = { kind = "LuckBoost", minutes = cfg.luckBonusMinutes }
		end
	end
	return quest, chosen
end

-- A quest as it must look the moment it is drawn: no progress. QuestFlow runs every draw through this before the quest
-- is stored, so a future change to `draw` (or a copied table) can never hand a slot a started quest.
function Quests.fresh(q: Quest): Quest
	q.progress = 0
	return q
end

------------------------------------------------------------------------ rotation and slots
function Quests.needsRotation(state: State, now: number): boolean
	return state.day ~= Quests.dayOf(now)
end

function Quests.isDone(q: Quest): boolean
	return q.progress >= q.target
end

-- New UTC day: in-progress quests are dropped, finished ones stay until claimed (the player did the work), the
-- day's counters reset. Returns how many quests were dropped.
function Quests.rotate(state: State, now: number): number
	local keep: { Quest } = {}
	local dropped = 0
	for _, q in state.active do
		if Quests.isDone(q) then
			table.insert(keep, q)
		else
			dropped += 1
		end
	end
	state.active = keep
	state.claimedToday = 0
	state.drawn = {}
	state.day = Quests.dayOf(now)
	return dropped
end

-- Free slots that may be drawn right now: below `slots`, and claims plus held quests stay within the daily cap.
function Quests.openSlots(state: State, cfg: any): number
	local held = #state.active
	return math.max(0, math.min(cfg.slots - held, cfg.dailyClaimCap - state.claimedToday - held))
end

-- All claimed and nothing left to draw today: the "all done" state.
function Quests.allDone(state: State, cfg: any): boolean
	return #state.active == 0 and state.claimedToday >= cfg.dailyClaimCap
end

function Quests.find(state: State, questId: string): (Quest?, number?)
	for i, q in state.active do
		if q.id == questId then
			return q, i
		end
	end
	return nil, nil
end

------------------------------------------------------------------------ progress
-- 0..100 whole percent, the unit the server patches EarnCoins in (so a ticking income sends 100 patches, not 1 a second).
function Quests.step(q: Quest): number
	return math.floor(math.clamp(q.progress / q.target, 0, 1) * 100 + 1e-9)
end

-- Event: { kind = "Tame", rank, island, source, isNew } | { kind = "Chest" } | { kind = "EquipPet" } |
-- { kind = "EarnCoins", amount } | { kind = "VisitStage" } | { kind = "PetLevel", count } | { kind = "Alpha" }.
-- Returns { changed, visible, completed }: changed = any quest moved; visible = a patch is worth sending (a whole
-- number moved, a coin quest crossed a percent, or one finished); completed = quests that finished on this event.
export type Applied = { changed: boolean, visible: boolean, completed: { Quest } }
function Quests.apply(state: State, ev: { [string]: any }, cfg: any): Applied
	local out: Applied = { changed = false, visible = false, completed = {} }
	if not Quests.KINDS[ev.kind] then
		return out
	end
	local byId = Quests.defById(cfg)
	for _, q in state.active do
		if q.kind == ev.kind and q.progress < q.target then
			local d = byId[q.def]
			local gain = 0
			if d ~= nil then
				if ev.kind == "Tame" then
					local ok = ev.source ~= "Egg"
					ok = ok and (d.minRank == nil or (type(ev.rank) == "number" and ev.rank >= d.minRank))
					ok = ok and (d.newOnly ~= true or ev.isNew == true)
					ok = ok and (d.flockOnly ~= true or ev.source == "Flock")
					ok = ok and (q.island == nil or ev.island == q.island)
					gain = if ok then 1 else 0
				elseif ev.kind == "EarnCoins" then
					gain = if finitePositive(ev.amount) then ev.amount else 0
				elseif ev.kind == "PetLevel" then
					gain = if finitePositive(ev.count) then math.min(math.floor(ev.count), Quests.MAX_EVENT_COUNT) else 0
				else
					gain = 1 -- Chest, EquipPet, VisitStage, Alpha: one per event
				end
			end
			if gain > 0 then
				local before, stepBefore = q.progress, Quests.step(q)
				q.progress = math.min(q.target, q.progress + gain)
				out.changed = true
				if q.progress >= q.target then
					table.insert(out.completed, q)
					out.visible = true
				elseif q.kind == "EarnCoins" then
					if Quests.step(q) ~= stepBefore then
						out.visible = true
					end
				elseif math.floor(q.progress) ~= math.floor(before) then
					out.visible = true
				end
			end
		end
	end
	return out
end

------------------------------------------------------------------------ rewards
-- The coin reward priced at a gate: the tier fraction of it, never below minCoins.
function Quests.rewardFor(fraction: number, nextGate: number, minCoins: number): number
	return math.max(minCoins, math.floor(fraction * math.max(0, nextGate)))
end

-- Coins for a claim and the figure the UI shows. The reward is locked into the quest when it is drawn (q.coins), so
-- hoarding a quest across stages cannot reprice it against a later, bigger gate. Only a quest that was never locked
-- (an unmigrated old save) falls back to pricing against the gate it is handed.
function Quests.rewardCoins(q: Quest, nextGate: number, minCoins: number): number
	local locked = q.coins
	if type(locked) == "number" and locked == locked and locked >= 0 and locked ~= math.huge then
		return math.max(minCoins, math.floor(locked))
	end
	return Quests.rewardFor(q.fraction, nextGate, minCoins)
end

-- display9: what a claim pays and the chip shows: the locked reward, then the tree's Treasure Nose (RewardCoins,
-- the player's tree stat; 0 without it). QuestFlow claims with it and QuestModel shows it.
function Quests.paidCoins(q: Quest, nextGate: number, minCoins: number, rewardBonus: number?): number
	local coins = Quests.rewardCoins(q, nextGate, minCoins)
	local b = rewardBonus or 0
	if type(b) ~= "number" or b ~= b or b <= 0 or b == math.huge then
		return coins
	end
	return math.floor(coins * (1 + b))
end

-- Locks an old quest (saved before rewards were stored). Priced at the current gate, but when the draw-time gate is
-- recoverable it is capped there: an earn-coins quest's target is coinsFraction x the gate it was drawn at, so
-- gate at draw = target / coinsFraction. Returns the locked amount (also written to q.coins).
function Quests.lockLegacy(q: Quest, def: Def?, nextGate: number, minCoins: number): number
	local now = Quests.rewardFor(q.fraction, nextGate, minCoins)
	if def ~= nil and def.coinsFraction ~= nil and def.coinsFraction > 0 then
		local atDraw = Quests.rewardFor(q.fraction, q.target / def.coinsFraction, minCoins)
		now = math.min(now, atDraw)
	end
	q.coins = now
	return now
end

-- QA round 3 issue 6. A reward is locked when the quest is drawn, so an early quest left unclaimed pays its old, small
-- amount while a fresh draw of the same tier pays far more. The lock stays (it is never raised); a quest whose locked
-- reward has fallen below EXPIRE_BELOW of what a fresh draw of its tier pays now is "Expired".
Quests.EXPIRE_BELOW = 0.25

-- What a fresh draw of this quest's tier would pay at `nextGate` now.
function Quests.freshReward(q: Quest, nextGate: number, cfg: any): number
	local tier = cfg.tiers[q.tier]
	local fraction = if tier ~= nil then tier.fraction else q.fraction
	return Quests.rewardFor(fraction, nextGate, cfg.minCoins)
end

function Quests.isExpired(q: Quest, nextGate: number, cfg: any): boolean
	local paid = Quests.rewardCoins(q, nextGate, cfg.minCoins)
	return paid < Quests.EXPIRE_BELOW * Quests.freshReward(q, nextGate, cfg)
end

-- Removes expired quests the player has not finished (the slot is refilled by the caller). A finished one stays and
-- pays its locked amount: the work is done, so it is never taken away. Returns how many were removed.
function Quests.dropExpired(state: State, nextGate: number, cfg: any): number
	local dropped = 0
	for i = #state.active, 1, -1 do
		local q = state.active[i]
		if not Quests.isDone(q) and Quests.isExpired(q, nextGate, cfg) then
			table.remove(state.active, i)
			dropped += 1
		end
	end
	return dropped
end

-- Drawn count for a def id after a draw (the glue calls this so the repeat rules see it).
function Quests.noteDrawn(state: State, defId: string)
	state.drawn[defId] = (state.drawn[defId] or 0) + 1
end

return Quests
