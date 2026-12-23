--!strict
-- Rules engine for one player's saved data. PURE: no Roblox globals and no requires. The runtime
-- (DataService) injects config, Logic modules and PlayerData, then calls these functions inside
-- DataService.act, which flushes the queued patches, events and notifies afterwards.
--
-- A "session" is { data, userId, passes, queue } built by Engine.newSession. Every function that
-- changes data records what changed in session.queue (dirty paths, events, notifies, funnel steps)
-- instead of talking to the network, so everything here is testable in Lune.
--
-- ctx = { now: number, rng: () -> number, nextUid: () -> string, paintStorm: boolean }

type Dict = { [string]: any }
-- QuestFlow: 12 Dec quests, optional (no hooks without it). Pass4: pass 4 rules (Server/Data/Pass4), optional the
-- same way so older test set-ups still build an Engine.
export type Deps = { Config: any, Logic: any, PlayerData: any, QuestFlow: any?, Pass4: any?, LuckTier: any?, StoreRules: any?, IsReady: ((creature: any) -> boolean)? }
export type ActionResult = { ok: boolean, code: string, data: any? }

local Engine = {}

-- Step 10 is Stage3Unlocked since world spec 7.5 (it was "second island unlocked"): it fires when Meadow_03 opens.
Engine.Funnel = {
	FirstShot = 3, FirstHit = 4, FirstTame = 5, FirstIncome = 6, FirstUpgrade = 8, ThirdTame = 9,
	Stage3Unlocked = 10, FiveMinutesPlayed = 11, PenFull = 12, FirstFlockTame = 13, TenMinutesPlayed = 14,
}
local STAGE3_ORDER = 3

-- SetSetting keys (anything else is ignored). alwaysSprint and autoRun: 14 Dec movement, PlayerData v4.
-- uiSmall and uiLarge: pass 9 devices, additive settings (the "UI size" option: both off is Normal, never both on).
local SETTINGS: { [string]: boolean } = { lowEffects = true, music = true, sfx = true, skipCinematics = true, reducedMotion = true, alwaysSprint = true, autoRun = true, uiSmall = true, uiLarge = true, rewardsFull = true, autoFire = true }
-- rewardsFull: 16 Dec reward bundling, additive (off = Compact reward pop-ups, the default).
-- Comeback (pass 9 welcome-back boost) is the same x2 as Invite and never stacks past it (Engine.multipliers).
local BOOST_FIELD: { [string]: string } = { Luck = "luckUntil", DoubleCoins = "doubleCoinsUntil", Invite = "inviteUntil", Comeback = "comebackUntil" }
local LEGENDARY_RANK = 5
-- Config.Unlocks feature that opens each walk-up stand.
local STAND_FEATURE: { [string]: string } = { FireRate = "StandFireRate", PaintStrength = "StandPaint", BlasterRange = "StandRange", PenSpace = "StandPen", PetRange = "StandPetRange", PetPower = "StandPetPower" }

local function ok(data: any?): ActionResult
	return { ok = true, code = "Ok", data = data }
end
local function fail(code: string): ActionResult
	return { ok = false, code = code }
end

function Engine.newSession(data: Dict, userId: number): Dict
	return {
		data = data,
		userId = userId,
		passes = {} :: { [string]: boolean },
		-- xp, levelUps and tames (pass 4) are drained by the runtime into the XpGained, LevelUp and TameResult remotes.
		queue = { dirty = {}, events = {}, notifies = {}, funnel = {}, xp = {}, levelUps = {}, tames = {} },
		sessionSeconds = 0,
		shopRestockId = -1,
		-- Transient, never saved: equipped-pet buffs after caps (Pets hands them over; Engine also derives them
		-- itself on load, equip and level-up) and the StageId the player stands in (World reports it).
		petBuffs = { Paint = 0, Coins = 0, Luck = 0, Speed = 0, Reach = 0 },
		currentStage = nil,
		-- pass 4, transient: the stat tree's summed stats (StatTreeService hands them over; empty = no tree yet).
		treeStats = {},
		-- pass 9, transient: standing bonuses other services hand over (DataService.setBonusSource), name -> { coins, luck }
		bonusSources = {},
	}
end

function Engine.create(deps: Deps)
	local Config, L, PlayerData = deps.Config, deps.Logic, deps.PlayerData
	local E: Dict = {} -- open table: Pass4 and QuestFlow add their functions to it
	local incomeGrowth: number = Config.Economy.stage.incomeGrowth
	local stageCount: number = #Config.Stages
	-- Income scale by stage order, straight from Config.Stages (it carries the island step since 12 Dec).
	local scales: { number } = {}
	for i, st in Config.Stages do
		scales[i] = st.incomeScale
	end
	-- IslandId -> { first, last } stage orders (hub pods stay inside their own island's stages).
	local islandRange: { [string]: { first: number, last: number } } = {}
	for _, st in Config.Stages do
		local r = islandRange[st.island]
		if r == nil then
			islandRange[st.island] = { first = st.order, last = st.order }
		else
			r.first = math.min(r.first, st.order)
			r.last = math.max(r.last, st.order)
		end
	end
	local rebirthCfg = Config.Economy.rebirth
	-- Pass 4 tables (docs/pass4_design.md). All optional so an Engine built from the pre pass 4 Config (older test
	-- set-ups) keeps the old rules; DataService always passes them.
	local Tables, Progression, Retention, PetPower = Config.RarityTables, Config.Progression, Config.Retention, Config.PetPower
	local D4 = L.Design4
	local pass4 = deps.Pass4 ~= nil and D4 ~= nil and Tables ~= nil and Progression ~= nil and Retention ~= nil and PetPower ~= nil
	local function perkBonus(s: Dict, perkId: string): number
		return L.Costs.perkBonus(rebirthCfg.perks, s.data.rebirthPerks, perkId)
	end
	local function nextGate(order: number): number
		return L.Progress.nextGateCoins(Config.Stages, order, Config.Economy)
	end
	-- StageId -> IslandId and stages per island, for the all-chests island bonus.
	local stageIsland: { [string]: string } = {}
	local islandStageCount: { [string]: number } = {}
	for _, st in Config.Stages do
		stageIsland[st.id] = st.island
		islandStageCount[st.island] = (islandStageCount[st.island] or 0) + 1
	end

	local function touch(s: Dict, path: string)
		s.queue.dirty[path] = true
	end
	-- A summed stat-tree stat (Pass4 installs E.treeStat; 0 without the tree).
	local function tree(s: Dict, stat: string): number
		return if E.treeStat ~= nil then E.treeStat(s, stat) else 0
	end
	local function islandXp(islandId: string?): number
		return if pass4 then (Progression.islandXp[islandId or "Meadow"] or 1) else 1
	end
	local function xp(s: Dict, ctx: Dict, amount: number, reason: string): number
		if not pass4 or amount <= 0 then
			return 0
		end
		return E.addPlayerXp(s, ctx, amount, reason).amount
	end
	local function hereIsland(s: Dict): string
		return Config.Stages[math.clamp(s.data.highestStage, 1, stageCount)].island
	end
	local function emit(s: Dict, name: string, payload: Dict)
		table.insert(s.queue.events, { name = name, payload = payload })
	end
	local function notify(s: Dict, key: string, params: Dict?)
		table.insert(s.queue.notifies, { key = key, params = params })
	end

	-- 12 Dec quests: session glue in QuestFlow, hooked below at the few places a quest can advance (`if Q then`).
	local Q: any = nil
	if deps.QuestFlow ~= nil and Config.Quests ~= nil and L.Quests ~= nil then
		Q = deps.QuestFlow.create({
			Config = Config, Logic = L, E = E, touch = touch, emit = emit, notify = notify,
			nextGate = function(order: number): number
				return L.Progress.nextGateCoins(Config.Stages, order, Config.Economy)
			end,
			rewardBonus = function(s: Dict): number
				return tree(s, "RewardCoins")
			end,
			slotLimit = function(s: Dict): number
				return L.PetMath.slotLimit(s.data.pets.slots, s.passes[Config.Pets.passProductId] == true, Config.Pets)
			end,
		})
	end

	-- Returns true if the step moved forward (and queues it for the analytics logger).
	function E.funnel(s: Dict, step: number): boolean
		if step > s.data.funnelStep then
			s.data.funnelStep = step
			table.insert(s.queue.funnel, step)
			return true
		end
		return false
	end

	------------------------------------------------------------------ derived values
	function E.penCapacity(s: Dict): number
		local level = s.data.upgrades.PenSpace or 1
		-- robux12: Starter Splash's slots, and one for each exclusive animal (they take no slot of their own)
		return L.Costs.penCapacity(Config.UpgradeById.PenSpace, level, s.passes.BiggerPen == true) + math.floor(perkBonus(s, "Pen"))
			+ (if E.storePenSlots ~= nil then E.storePenSlots(s) else 0)
	end

	local function baseIncomeOf(o: Dict): number
		return L.Income.ownedIncome(o, Config.CreatureById, Config.FinishById, incomeGrowth, scales)
	end

	-- Over capacity, only the best penCapacity creatures earn (Logic/Pen.earningSet); the rest rest.
	function E.earningPen(s: Dict): { Dict }
		local pen = s.data.pen
		local cap = E.penCapacity(s)
		local out = pen
		if #pen > cap then
			local set = L.Pen.earningSet(pen, cap, baseIncomeOf)
			out = {}
			for _, o in pen do
				if set[o.uid] then
					table.insert(out, o)
				end
			end
		end
		-- robux12: exclusive animals earn a share of the ordinary pen that is earning right now
		if E.refreshExclusives ~= nil and E.exclusiveCount(s) > 0 then
			local ordinary = {}
			for _, o in out do
				if o.exclusive ~= true then
					table.insert(ordinary, o)
				end
			end
			E.refreshExclusives(s, ordinary, baseIncomeOf)
		end
		return out
	end

	-- Uids that are resting (in the pen, over capacity, earning nothing). Empty within capacity.
	function E.restingUids(s: Dict): { string }
		local pen = s.data.pen
		local cap = E.penCapacity(s)
		local out = {}
		if #pen <= cap then
			return out
		end
		local set = L.Pen.earningSet(pen, cap, baseIncomeOf)
		for _, o in pen do
			if not set[o.uid] then
				table.insert(out, o.uid)
			end
		end
		return out
	end

	-- Island -> extra income fraction once all of its Paint Chests are open (Economy.chest.islandSetBonus).
	local function islandBonuses(s: Dict): { [string]: number }
		local opened: { [string]: number } = {}
		for stageId, isOpen in s.data.chests do
			local island = stageIsland[stageId]
			if isOpen == true and island ~= nil then
				opened[island] = (opened[island] or 0) + 1
			end
		end
		local out: { [string]: number } = {}
		for island, n in opened do
			if n >= (islandStageCount[island] or math.huge) then
				out[island] = Config.Economy.chest.islandSetBonus
			end
		end
		return out
	end

	-- The standing streak bonus counts only while the streak is alive: claimed today, or still claimable
	-- without breaking (yesterday, or one missed day the grace would forgive).
	function E.streakTier(s: Dict, now: number): Dict?
		if not pass4 then
			return nil
		end
		local daily = s.data.daily
		if daily.streak <= 0 then
			return nil
		end
		local today = L.Daily.dayOf(now)
		if daily.lastClaimDay ~= today and L.Daily.status(daily, today, Retention.streak).newStreak <= 1 then
			return nil
		end
		return D4.streakTier(Retention, daily.streak)
	end

	-- Claimed Index set steps ("<island>:<step>" keys in indexRewards, written by Retention): coins, luck and
	-- paint damage (Logic/IndexSets.stepBonus).
	function E.setBonus(s: Dict): Dict
		if not pass4 or L.IndexSets.stepBonus == nil then
			return { coins = 0, luck = 0, paintDamage = 0 }
		end
		return L.IndexSets.stepBonus(Retention.indexSets, s.data.indexRewards)
	end

	-- Pass 9: the summed standing bonuses from other services (Friends Together, the group perk), as fractions.
	function E.sourceBonus(s: Dict): (number, number)
		local coins, luck = 0, 0
		for _, b in s.bonusSources or {} do
			coins += b.coins
			luck += b.luck
		end
		return coins, luck
	end

	-- Sets (or with 0, 0 removes) one named standing bonus. Bad numbers read as 0.
	function E.setBonusSource(s: Dict, name: string, coins: number, luck: number)
		local function clean(v: number): number
			return if type(v) == "number" and v == v and v > 0 and v < 10 then v else 0
		end
		local c, l = clean(coins), clean(luck)
		s.bonusSources = s.bonusSources or {}
		s.bonusSources[name] = if c == 0 and l == 0 then nil else { coins = c, luck = l }
		touch(s, "boosts") -- income and the client's boost chip follow
	end

	function E.coinBonus(s: Dict, now: number): number
		local tier = E.streakTier(s, now)
		local sources = E.sourceBonus(s)
		return tree(s, "Coins") + (if tier then tier.coins else 0) + E.setBonus(s).coins + sources
			+ (if E.storeCoinBonus ~= nil then E.storeCoinBonus(s) else 0) -- robux12: VIP
	end

	function E.multipliers(s: Dict, now: number): Dict
		local d = s.data
		return {
			-- Rebirth multiplier x the Income perk (Economy.rebirth.perks).
			rebirth = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths) * (1 + perkBonus(s, "Income")),
			-- robux12: the timed boost is the same x2 as the pass and never stacks past it
			doubleCoins = s.passes.DoubleCoins == true or (d.boosts.doubleCoinsUntil or 0) > now,
			-- pass 9: the welcome-back boost is the same x2 and never stacks past it
			invite = d.boosts.inviteUntil > now or (d.boosts.comebackUntil or 0) > now,
			indexBoost = L.IndexSets.totalBoost(d.indexRewards, Config.Economy.indexSetBoost),
			petCoins = s.petBuffs.Coins,
			islandBonus = islandBonuses(s),
			-- Pass 4 (design 9.2): the tree's Coins, the daily streak tier and the Index set steps ADD to the
			-- pet and set bonuses in one bracket: x (1 + pets + tree + streak + sets).
			bonus = E.coinBonus(s, now),
		}
	end

	-- Income = rarity rung x Stages[stageOrder].incomeScale x finish x multipliers (world spec 4.5.1; the
	-- scale carries the 12 Dec island step). Resting creatures (over capacity) earn nothing.
	function E.incomePerSecond(s: Dict, now: number): number
		return L.Income.total(E.earningPen(s), Config.CreatureById, Config.FinishById, E.multipliers(s, now), incomeGrowth, scales)
	end

	function E.luck(s: Dict, ctx: Dict, extra: number?): number
		return L.Luck.compute({
			vip = false, -- robux12: a pass may hold nothing that changes odds, so VIP gives coins and offline hours instead
			luckBoost = s.data.boosts.luckUntil > ctx.now,
			paintStorm = ctx.paintStorm == true,
			-- The Luck rebirth perk multiplies like any other source (the global cap still applies).
			-- Pass 4: the tree's Luck and the Shiny set bonus add together, then multiply in.
			-- pass 9: a server luck event (ctx.eventLuck) multiplies too; the global cap still applies.
			-- Pass 9: friends in the server and the group perk multiply in as one (1 + sum) factor.
			extra = (extra or 1) * (ctx.eventLuck or 1) * (1 + perkBonus(s, "Luck")) * (1 + tree(s, "Luck") + E.setBonus(s).luck) * (1 + select(2, E.sourceBonus(s))),
			pet = s.petBuffs.Luck,
		}, Config.Economy)
	end

	-- Income an owned creature adds to the pen right now (with all multipliers).
	local function contribution(s: Dict, owned: Dict, now: number): number
		return L.Income.total({ owned }, Config.CreatureById, Config.FinishById, E.multipliers(s, now), incomeGrowth, scales)
	end

	-- Equipped pets are protected from auto-replace (world spec 5.1).
	local function equippedSet(s: Dict): { [string]: boolean }
		local set = {}
		for _, uid in s.data.pets.equipped do
			set[uid] = true
		end
		return set
	end

	-- Pass 10: favourite pets (pets.locked) are never released, one at a time or in a batch.
	local function lockedSet(s: Dict): { [string]: boolean }
		local set = {}
		for _, uid in s.data.pets.locked or {} do
			set[uid] = true
		end
		for _, o in s.data.pen do
			if o.exclusive == true then
				set[o.uid] = true -- robux12: a bought animal can never be released
			end
		end
		return set
	end

	function E.clientState(s: Dict, now: number): Dict
		return PlayerData.toClientState(s.data, E.incomePerSecond(s, now), E.penCapacity(s), s.passes, s.petBuffs,
			if E.storeLive ~= nil then E.storeLive(s) else nil)
	end

	-- Turns the dirty set into StatePatch entries {path, value} and clears it.
	function E.takePatches(s: Dict, now: number): { Dict }
		local dirty = s.queue.dirty
		if next(dirty) == nil then
			return {}
		end
		local cs = E.clientState(s, now)
		if dirty.pen or dirty.upgrades or dirty.rebirths or dirty.boosts or dirty.indexRewards or dirty.passes
			or dirty.chests or dirty.petBuffs or dirty.rebirthPerks or dirty.tree or dirty.daily then
			dirty.incomePerSecond = true
			dirty.penCapacity = true
		end
		local patches = {}
		for path in dirty do
			local v = (cs :: any)[path]
			if v ~= nil then
				table.insert(patches, { path = { path }, value = v })
			end
		end
		s.queue.dirty = {}
		return patches
	end

	------------------------------------------------------------------ coins
	function E.addCoins(s: Dict, ctx: Dict, amount: number, reason: string, silent: boolean?)
		if amount ~= amount or amount <= 0 or amount == math.huge then
			return
		end
		local d = s.data
		d.coins += amount
		d.lifetimeCoins += amount
		if not silent then
			touch(s, "coins")
		end
		emit(s, "CoinsChanged", { coins = d.coins, delta = amount, reason = reason })
		if Q then
			Q.onCoins(s, amount, reason)
		end
	end

	local function spend(s: Dict, amount: number, reason: string)
		s.data.coins -= amount
		touch(s, "coins")
		emit(s, "CoinsChanged", { coins = s.data.coins, delta = -amount, reason = reason })
	end

	function E.addBoost(s: Dict, ctx: Dict, boost: string, seconds: number)
		local field = BOOST_FIELD[boost]
		if not field or seconds ~= seconds or seconds <= 0 then
			error("Engine.addBoost: bad boost or seconds")
		end
		local b = s.data.boosts
		b[field] = math.max(b[field], ctx.now) + seconds
		touch(s, "boosts")
		emit(s, "BoostStarted", { boost = boost, untilTime = b[field] })
	end

	-- Seconds-per-tick income. Silent: the client interpolates from CoinsSync, no patch per second.
	function E.tick(s: Dict, ctx: Dict, dt: number): number
		local d = s.data
		d.stats.playSeconds += dt
		s.sessionSeconds += dt
		if E.storeTick ~= nil then
			E.storeTick(s, ctx) -- robux12: once-only pass contents that waited for the profile
		end
		-- pass 9: a server Coin Rush multiplies the live pen income (ctx.eventCoins, DataService.setEventMultipliers)
		local income = E.incomePerSecond(s, ctx.now) * (ctx.eventCoins or 1)
		local gained = income * dt
		if gained > 0 then
			E.addCoins(s, ctx, gained, "PenIncome", true)
			E.funnel(s, Engine.Funnel.FirstIncome)
		end
		if d.stats.playSeconds >= 300 then
			E.funnel(s, Engine.Funnel.FiveMinutesPlayed)
		end
		if d.stats.playSeconds >= 600 then
			E.funnel(s, Engine.Funnel.TenMinutesPlayed)
		end
		if Q then
			Q.tick(s, ctx)
		end
		return gained
	end

	function E.recordShot(s: Dict, hit: boolean)
		local st = s.data.stats
		st.shots += 1
		E.funnel(s, Engine.Funnel.FirstShot)
		if hit then
			st.hits += 1
			E.funnel(s, Engine.Funnel.FirstHit)
		end
	end

	------------------------------------------------------------------ islands and stages
	-- An island is unlocked when its <id>_01 stage is (world spec 4.5.6). Config.Islands.unlock is empty;
	-- `islands` stays in the save so readers written before stages (Creatures, Travel) keep working.
	function E.isIslandUnlocked(s: Dict, islandId: string): boolean
		return s.data.islands[islandId] == true
	end

	-- Brings `islands` in line with `stages`; true if anything changed.
	function E.syncIslands(s: Dict): boolean
		local changed = false
		local d = s.data
		for _, island in Config.Islands do
			if island.id ~= "Home" and island.id ~= "Meadow" then
				local open = d.stages[island.id .. "_01"] == true
				if open and d.islands[island.id] ~= true then
					d.islands[island.id] = true
					changed = true
				end
			end
		end
		if changed then
			touch(s, "islands")
		end
		return changed
	end

	local function playerView(s: Dict): Dict
		local d = s.data
		return {
			coins = d.coins, tames = d.stats.tames, rebirths = d.rebirths, upgrades = d.upgrades,
			index = d.index, stages = d.stages, level = d.level,
		}
	end

	-- Status of a stage gate for this player (pure rules in Logic/Gates). nil for an unknown stage id.
	function E.stageStatus(s: Dict, stageId: string): Dict?
		local stage = Config.StageById[stageId]
		if not stage then
			return nil
		end
		local prev = Config.Stages[stage.order - 1]
		local st = L.Gates.status(stage, if prev then prev.id else nil, playerView(s), Config.Creatures)
		return {
			unlocked = s.data.stages[stageId] == true,
			visited = s.data.stageVisited[stageId] == true,
			requirementsMet = st.requirementsMet,
			coinCost = st.coinCost,
			missing = st.missing,
			previousUnlocked = st.previousUnlocked,
		}
	end

	-- What stands between the player and an island: its first stage's gate (UnlockIsland is gone).
	function E.islandStatus(s: Dict, islandId: string): Dict?
		local island = Config.IslandById[islandId]
		if not island then
			return nil
		end
		if islandId == "Home" then
			return { unlocked = true, requirementsMet = true, coins = 0 }
		end
		local st = E.stageStatus(s, islandId .. "_01")
		if not st then
			return nil
		end
		return { unlocked = s.data.islands[islandId] == true, requirementsMet = st.requirementsMet, coins = st.coinCost }
	end

	-- The UnlockIsland remote is retired: islands open through their stage gate (UnlockStage).
	function E.unlockIsland(s: Dict, ctx: Dict, islandId: string): ActionResult
		return fail("Invalid")
	end

	-- Opens a stage's gate: previous stage unlocked, every requirement held, coins spent. Codes follow the
	-- remote: Invalid (unknown or already open), Locked (a requirement unmet; data.missing lists them, and
	-- data.previousLocked is true when the stage before is still shut), NotEnoughCoins.
	-- Pet slots are derived from the stages OPENED (d.stages), so they can never drift or double count. Raises
	-- d.pets.slots when it is behind; `announce` adds the PetSlotGained notify and the patch.
	function E.syncPetSlots(s: Dict, announce: boolean): boolean
		local d = s.data
		-- opened OR visited: a visited stage is always opened in a real save, but an old or hand-made one may only
		-- carry the visit, and that must still count
		local seen: { [string]: boolean } = table.clone(d.stageVisited)
		for id, open in d.stages do
			if open == true then
				seen[id] = true
			end
		end
		local earned = L.PetMath.slotsEarned(seen, Config.Stages, Config.Pets)
		if earned <= d.pets.slots then
			return false
		end
		d.pets.slots = earned
		if announce then
			touch(s, "pets")
			notify(s, "PetSlotGained", { slots = earned })
		end
		return true
	end

	-- paid (robux12): a Gate Ticket pays the coin part. Only StoreRules.useGateTicket passes it, after checking the ticket.
	function E.unlockStage(s: Dict, ctx: Dict, stageId: string, paid: boolean?): ActionResult
		local stage = Config.StageById[stageId]
		if not stage or s.data.stages[stageId] == true then
			return fail("Invalid")
		end
		local st = E.stageStatus(s, stageId) :: Dict
		if not st.requirementsMet then
			return { ok = false, code = "Locked", data = { missing = st.missing, previousLocked = not st.previousUnlocked } }
		end
		if paid ~= true and s.data.coins < st.coinCost then
			return fail("NotEnoughCoins")
		end
		if paid ~= true and st.coinCost > 0 then
			spend(s, st.coinCost, "StageUnlock")
		end
		local d = s.data
		d.stages[stageId] = true
		d.highestStage = math.max(d.highestStage, stage.order)
		touch(s, "stages")
		touch(s, "highestStage")
		emit(s, "StageUnlocked", { stageId = stageId, order = stage.order, cost = if paid == true then 0 else st.coinCost })
		notify(s, "StageUnlocked", { stageId = stageId })
		-- UI pass 7 (QA ui7b N4): a stage's pet slot comes with opening its gate, not with the first step inside it.
		-- The gate moment and the "Pets unlocked" card promise the slot at once, so it must exist at once.
		E.syncPetSlots(s, true)
		if stage.order >= STAGE3_ORDER then
			E.funnel(s, Engine.Funnel.Stage3Unlocked)
		end
		if stage.index == 1 and E.syncIslands(s) then
			-- Legacy listeners (egg shop pools, the island toast) still key off island unlocks.
			emit(s, "IslandUnlocked", { islandId = stage.island, cost = st.coinCost })
			notify(s, "IslandUnlocked", { islandId = stage.island })
		end
		return ok({ stageId = stageId, coins = d.coins })
	end

	-- World reports the stage the player's root is in (nil at the hub). Only an unlocked stage is kept: a
	-- player caught in a locked one is about to be moved back, so it must not become their "Continue" stage.
	function E.setCurrentStage(s: Dict, stageId: string?)
		local stage = if stageId ~= nil then Config.StageById[stageId] else nil
		if stage == nil or s.data.stages[stage.id] ~= true then
			s.currentStage = nil
			return
		end
		s.currentStage = stage.id
		if s.data.lastStage ~= stage.id then
			s.data.lastStage = stage.id
			touch(s, "lastStage")
		end
	end

	------------------------------------------------------------------ upgrades
	function E.getUpgradeValue(s: Dict, upgradeId: string): number
		local u = Config.UpgradeById[upgradeId]
		if not u then
			error("Engine.getUpgradeValue: unknown upgrade " .. tostring(upgradeId))
		end
		-- Pass 4: the STAND value only. Pet Damage, the tree and the rebirth Paint perk reach the blaster as
		-- CombatService stat providers ("Pets", "StatTree", "Perks": percents that ADD), so multiplying them in
		-- here as before would count them twice. E.damageBonus is the Perks provider's number.
		return L.Costs.upgradeValue(u, s.data.upgrades[upgradeId] or 1)
	end

	-- The "Perks" stat provider (CombatService.registerStatProvider): damage percent from the rebirth Paint
	-- perk and the Gold Index sets. Fractions add with the other providers.
	function E.damageBonus(s: Dict): number
		return perkBonus(s, "Paint") + E.setBonus(s).paintDamage
	end

	function E.buyUpgrade(s: Dict, ctx: Dict, upgradeId: string, count: number?): ActionResult
		local u = Config.UpgradeById[upgradeId]
		if not u then
			return fail("Invalid")
		end
		-- Pass 4: each stand opens with progress (Config.Unlocks; the same rule UnlockService publishes).
		local feature = STAND_FEATURE[upgradeId]
		if pass4 and feature ~= nil and Config.Unlocks ~= nil
			and not D4.featureUnlocked(Config.Unlocks, feature, s.data.highestStage, s.data.level, s.data.stats.tames) then
			return { ok = false, code = "Locked", data = { featureId = feature } }
		end
		local level = s.data.upgrades[upgradeId] or 1
		if level >= u.maxLevel then
			return fail("MaxLevel")
		end
		-- count: nil or 1 buys one, n > 1 buys n (all or nothing, stops at max level), 0 buys as many as the coins pay
		-- for (Max). One server call, the exact total charged once (stand panel, 16 Dec).
		local want = if type(count) == "number" and count == count then math.max(0, math.floor(count)) else 1
		local n, cost = L.Costs.bulkBuy(u, level, s.data.coins, want, true)
		if n < 1 then
			return fail("NotEnoughCoins")
		end
		spend(s, cost, "Upgrade")
		s.data.upgrades[upgradeId] = level + n
		touch(s, "upgrades")
		emit(s, "UpgradeBought", { upgradeId = upgradeId, newLevel = level + n, cost = cost, count = n })
		E.funnel(s, Engine.Funnel.FirstUpgrade)
		return ok({ upgradeId = upgradeId, newLevel = level + n, coins = s.data.coins, count = n, spent = cost })
	end

	------------------------------------------------------------------ tames
	-- A species with no model must never be rolled. deps.IsReady answers that; without it (tests) all are ready.
	local function rollable(): { any }
		local isReady = deps.IsReady
		if isReady == nil then
			return Config.Creatures
		end
		local out = {}
		for _, c in Config.Creatures do
			if isReady(c) then
				table.insert(out, c)
			end
		end
		return out
	end

	-- A stage's weights and species without the unready ones; a rarity left with no species drops out.
	local function readyStage(weights: { [string]: number }, species: { string }): ({ [string]: number }, { string })
		local isReady = deps.IsReady
		if isReady == nil then
			return weights, species
		end
		local list: { string } = {}
		local has: { [string]: boolean } = {}
		for _, id in species do
			local c = Config.CreatureById[id]
			if c and isReady(c) then
				table.insert(list, id)
				has[c.rarity] = true
			end
		end
		local out: { [string]: number } = {}
		for rarity, w in weights do
			if has[rarity] then
				out[rarity] = w
			end
		end
		return out, list
	end

	-- Stage the tame counts for (world spec 4.5.1): the caller's stageOrder when it is a real stage, else a
	-- hub egg: the player's highest stage minus Economy.stage.hubEggStageOffset, never below stage 1.
	local function tameStageOrder(s: Dict, requested: any): number
		if type(requested) == "number" and requested == requested and requested ~= math.huge and requested ~= -math.huge then
			return math.max(1, math.min(stageCount, math.floor(requested)))
		end
		return math.max(1, s.data.highestStage - Config.Economy.stage.hubEggStageOffset)
	end

	local grantReward -- forward: index milestones grant through the same reward code as first entries

	-- Index rewards on a tame (Economy, 12 Dec): a first catch pays Economy.index.firstCatchGateFraction of the
	-- player's current gate, and every milestoneEvery species found grants the next milestone reward once.
	local function indexRewards(s: Dict, ctx: Dict, rarity: string, isNew: boolean)
		if not isNew then
			return
		end
		local d = s.data
		local base = L.Progress.indexRewardBase(Config.Stages, d.highestStage, Config.Economy)
		local coins = L.Progress.firstCatchCoins(rarity, base, Config.Economy)
		if coins > 0 then
			E.addCoins(s, ctx, coins, "IndexReward")
		end
		local reached = math.floor(L.Progress.indexCount(Config.Creatures, d.index) / Config.Economy.index.milestoneEvery)
		local granted = if type(d.indexMilestone) == "number" then d.indexMilestone else 0
		while granted < reached do
			granted += 1
			d.indexMilestone = granted
			touch(s, "indexMilestone")
			local r = L.Progress.milestoneReward(granted, Config.Economy)
			local got = grantReward(s, ctx, r, nil, base)
			notify(s, "IndexMilestone", { milestone = granted, species = granted * Config.Economy.index.milestoneEvery, reward = got })
		end
	end

	------------------------------------------------------------------ Stage Stamps (pass 9, R5)
	-- Optional like the pass 4 tables: an Engine built without Logic.StageStamps or Retention.stamps has no stamps.
	local SS = L.StageStamps
	local stampCfg = if Retention ~= nil then Retention.stamps else nil
	local stampsOn = SS ~= nil and stampCfg ~= nil
	local stampLk = if stampsOn
		then { creatureById = Config.CreatureById, rarityById = Config.RarityById, maxRank = SS.maxRank(Config.RarityById, stampCfg.maxRarity), isReady = deps.IsReady }
		else nil

	-- Claims every stamp the Index now completes. `backfill` (on load, for saves from before stamps or after a stage
	-- set changed) grants the stamps and their skill points but no coins or XP, and says so in one Notify instead
	-- of one card per stamp. Returns the stage ids claimed.
	local function claimStamps(s: Dict, ctx: Dict, backfill: boolean): { string }
		if not stampsOn then
			return {}
		end
		local d = s.data
		if type(d.stamps) ~= "table" then
			d.stamps = {}
		end
		local fresh = SS.newlyComplete(Config.Stages, stampLk, d.index, d.stamps)
		if #fresh == 0 then
			return fresh
		end
		local before = SS.count(d.stamps, Config.StageById)
		local every = stampCfg.pointEvery
		local total = before
		local points = 0
		local base = L.Progress.indexRewardBase(Config.Stages, d.highestStage, Config.Economy)
		for _, stageId in fresh do
			d.stamps[stageId] = true
			total += 1
			local pts = SS.pointsBetween(total - 1, total, every)
			points += pts
			if not backfill then
				local coins = math.floor(base * stampCfg.gateFraction)
				if coins > 0 then
					E.addCoins(s, ctx, coins, "IndexReward")
				end
				local gotXp = xp(s, ctx, stampCfg.xp * islandXp(stageIsland[stageId]), "Stamp")
				notify(s, "StageStamp", { stageId = stageId, total = total, points = pts, coins = coins, xp = gotXp,
					untilPoint = SS.untilNextPoint(total, every) })
			end
			if not backfill then
				emit(s, "StageStampEarned", { stageId = stageId, total = total, points = pts, count = 1, source = "Tame" })
			end
		end
		touch(s, "stamps")
		if points > 0 then
			d.bonusPoints = math.min(1000, (d.bonusPoints or 0) + points)
			touch(s, "bonusPoints")
		end
		if backfill then
			-- one event and one toast for the lot (a veteran's first load can claim dozens)
			emit(s, "StageStampEarned", { stageId = fresh[#fresh], total = total, points = points, count = #fresh, source = "Backfill" })
			notify(s, "StageStampBackfill", { count = #fresh, total = total, points = points })
		end
		return fresh
	end

	-- The stamp hint for a stage (Logic/StageStamps.hint): nil when the stage is unknown or has no stamp set.
	function E.stampHint(s: Dict, stageId: string): Dict?
		if not stampsOn then
			return nil
		end
		return SS.hint(Config.StageById[stageId], stampLk, s.data.index, s.data.stamps)
	end

	function E.grantTame(s: Dict, ctx: Dict, input: Dict): Dict
		local creature = Config.CreatureById[input.creatureId]
		assert(creature, "grantTame: unknown creatureId " .. tostring(input.creatureId))
		assert(Config.RarityById[input.rarity], "grantTame: unknown rarity " .. tostring(input.rarity))
		assert(Config.FinishById[input.finish], "grantTame: unknown finish " .. tostring(input.finish))
		assert(Config.IslandById[input.islandId], "grantTame: unknown island " .. tostring(input.islandId))
		local d, now = s.data, ctx.now

		local order = tameStageOrder(s, input.stageOrder)
		local stage = Config.Stages[order]
		local creatureId, rarity, finish = input.creatureId, input.rarity, input.finish
		local oddsOneIn = input.oddsOneIn
		local bandUpgraded = false
		local forcedByPity = false -- the Mythic pity forced the upgrade (R3 "Guaranteed!")
		local luck = if type(input.luck) == "number" and input.luck == input.luck and input.luck > 0 then input.luck else 1
		if pass4 and input.rollBand == true and input.source ~= "Egg" then
			-- The runtime asks Economy for the authoritative rolls of a wild tame (DataService.grantTame), so
			-- the island rules hold whatever the caller rolled: the band's own Mythic and Secret odds, its
			-- ceiling, and the Shiny and Gold odds of that island.
			local island, index = stage.island, stage.index
			local rank = Config.RarityById[rarity].rank
			-- Set 3: stage-locked species need the creature to have stood on this very stage (Creatures passes
			-- tameStageId; flocks never count, and a capped stage order no longer matches)
			local here = input.source ~= "Flock" and input.tameStageId == stage.id
			-- Team Tame assists (pass 9, R7) never roll the upgrade: the finisher keeps the Mythic or Secret chance
			if rank < 6 and input.source ~= "Alpha" and input.assist ~= true then
				local every = L.Rolls.pityThreshold(Config.Rarities, Tables, island, index, "Mythic")
				local force = every > 0 and (d.pity.sinceMythic or 0) + 1 >= every
				local pool = rollable()
				local upgrade, lockedOnly, openOneIn, generalOnly = L.Rolls.rollStageUpgrade(Config.Rarities, Tables, pool, stage, here, luck, ctx.rng, force)
				local pick = if upgrade ~= nil then L.Rolls.pickRareSpecies(pool, upgrade, ctx.rng, island, if here and not generalOnly then stage.id else nil, lockedOnly) else nil
				if pick ~= nil then
					rarity, creatureId = upgrade :: string, pick
					oddsOneIn = openOneIn or L.Rolls.bandOddsOneIn(Config.Rarities, Tables, stage.rarityWeights, rarity, island, index, luck)
					bandUpgraded = true
					forcedByPity = force
				end
			end
			-- Ceiling backstop: nothing above the band's best rarity is ever handed out, from any source (a
			-- lure, a pity spawn, a flock or an old island-less roll). It becomes the best the stage can give.
			local def = Config.CreatureById[creatureId]
			local lockedHere = here and L.Rolls.lockedTo(def, stage.id)
			local strayed = def.rareStages ~= nil and not lockedHere
			if input.allowAboveCeiling ~= true and (strayed or (not lockedHere and not L.Rolls.allowedAt(Config.Rarities, Tables, island, index, rarity))) then
				local id, r = L.Rolls.pickAtOrBelow(Config.Rarities, rollable(), stage.species, L.Rolls.ceilingRank(Config.Rarities, Tables, island, index), ctx.rng)
				if id ~= nil and r ~= nil then
					creatureId, rarity, bandUpgraded, forcedByPity = id, r, false, false
					oddsOneIn = L.Rolls.bandOddsOneIn(Config.Rarities, Tables, stage.rarityWeights, rarity, island, index, luck)
				end
			end
			local variantLuck = luck * (1 + tree(s, "ShinyLuck")) * (if input.source == "Flock" then Config.Economy.flock.finishLuckMultiplier else 1)
			local second = tree(s, "SecondVariantRoll") > 0 and Config.RarityById[rarity].rank >= LEGENDARY_RANK
			finish = L.Rolls.rollTameVariant(Tables, island, variantLuck, stage.finishLuck, second, ctx.rng)
		elseif input.source ~= "Egg" and type(input.stageOrder) == "number" and input.stageOrder == input.stageOrder then
			-- A caller that rolled for itself (tests, a caller that already used the band rolls): only the
			-- late-stage bonus roll (Stage.finishLuck, local stages 13 to 20) is added. Eggs roll their own.
			if stage.finishLuck ~= nil and pass4 then
				finish = L.Rolls.betterVariant(Tables, finish, L.Rolls.rollVariant(Tables, stage.island, luck * (stage.finishLuck - 1), ctx.rng))
			elseif stage.finishLuck ~= nil then
				finish = L.Rolls.stageFinishBonus(Config.Finishes, finish, luck, stage.finishLuck, ctx.rng)
			end
		end
		if pass4 and input.source == "Egg" then
			-- Banked special pods (PlayerData.pods): a Shiny Pod makes this pod's creature Shiny; a Gold chance
			-- pod rolls Gold at Retention.weekly.chest.goldOneIn. One is used per pod, Shiny first.
			local pods = d.pods
			if pods.shiny > 0 then
				pods.shiny -= 1
				finish = L.Rolls.betterVariant(Tables, finish, Tables.shinyFinishId)
				touch(s, "pods")
			elseif pods.goldChance > 0 then
				pods.goldChance -= 1
				if ctx.rng() < 1 / Retention.weekly.chest.goldOneIn then
					finish = L.Rolls.betterVariant(Tables, finish, Tables.goldFinishId)
				end
				touch(s, "pods")
			end
		end

		-- Pass 10 (Config.FirstSession.firstTameFinish): the reserved first creature of a brand-new player lands in
		-- that variant, so the first reveal sparkles. Only the account's first tame, never anything later.
		local fsCfg = (Config :: any).FirstSession
		if input.firstEver == true and d.stats.tames == 0 and fsCfg and type(fsCfg.firstTameFinish) == "string"
			and Config.FinishById[fsCfg.firstTameFinish] then
			finish = fsCfg.firstTameFinish
		end
		-- Pass 11 (Config.FirstSession.jackpot): the "lucky" moment about a minute in. The account's Nth wild tame is
		-- forced to the jackpot luck tier (Rainbow) through W3's roll (input.forceTier -> E.rollLuckTier below), once
		-- ever, marked in milestones. The client plays the jackpot reveal for it (result.jackpot).
		local jackpot = false
		local jp = fsCfg and fsCfg.jackpot
		if jp and jp.enabled == true and input.rollBand == true and input.source ~= "Egg" and input.assist ~= true
			and d.stats.tames == (jp.tame - 1) and type(d.milestones) == "table" and d.milestones[jp.milestone] ~= true then
			input.forceTier = jp.tier
			d.milestones[jp.milestone] = true
			touch(s, "milestones")
			jackpot = true
		end

		local owned = {
			uid = input.uid or ctx.nextUid(),
			creatureId = creatureId,
			rarity = rarity,
			finish = finish,
			tamedAt = now,
			islandId = input.islandId,
			stageOrder = order,
			petXp = 0,
			petLevel = 1,
			star = 0,
		}
		-- Pass 11 luck tier (Server/Data/LuckTier, Config.LuckTiers): rolled after the finish, saved on the creature.
		local tierInfo = if E.rollLuckTier ~= nil then E.rollLuckTier(s, ctx, input, luck) else nil
		if tierInfo ~= nil and tierInfo.tier ~= "Normal" then
			(owned :: any).tier = tierInfo.tier
		end

		local entry = d.index[owned.creatureId]
		local isNew = entry == nil
		if not entry then
			entry = { count = 0, firstAt = now, finishes = {} }
			d.index[owned.creatureId] = entry
		end
		-- pass 4 (ui/motion4): first time this player gets this finish of the creature. The UI plays the full reveal
		-- once per species and once per variant, and a small toast for every other catch. Read before the write below.
		local isNewFinish = owned.finish ~= "None" and entry.finishes[owned.finish] ~= true
		entry.count += 1
		entry.finishes[owned.finish] = true
		touch(s, "index")

		local rank = Config.RarityById[owned.rarity].rank
		if rank >= LEGENDARY_RANK then
			d.pity.sinceLegendary = 0
		else
			d.pity.sinceLegendary += 1
		end
		-- Mythic pity (pass 4): counts wild tames where the band has one (Glassreach, Thunderhead).
		if rank >= 6 then
			d.pity.sinceMythic = 0
		elseif pass4 and input.source ~= "Egg" and L.Rolls.pityThreshold(Config.Rarities, Tables, stage.island, stage.index, "Mythic") > 0 then
			d.pity.sinceMythic = (d.pity.sinceMythic or 0) + 1
		end
		touch(s, "pity")

		d.stats.tames += 1
		if owned.rarity == "Mythic" then
			d.stats.mythics += 1
		elseif owned.rarity == "Secret" then
			d.stats.secrets += 1
		end
		touch(s, "stats")

		local capacity = E.penCapacity(s)
		-- Pass 11 (FirstSession.penOverflow): during the first `tames` tames the pen holds `slots` extra creatures that
		-- rest (earn nothing, so pacing is unchanged; Pen.earningSet) until Pen Space is bought. No hard pen block in
		-- the first ~10 minutes and nothing is lost; the real "n/n" full signal still fires at the true capacity.
		local ov = fsCfg and fsCfg.penOverflow
		local overflow = if ov and d.stats.tames <= ov.tames then ov.slots else 0
		local before = #d.pen
		local addCap = capacity + overflow
		local wasFull = before >= addCap
		-- Stage-scaled income decides who is "weakest"; equipped pets are never replaced.
		local res = L.Pen.add(d.pen, owned, addCap, baseIncomeOf, Config.Economy.releaseValueSeconds, equippedSet(s))
		touch(s, "pen")

		if res.releaseCoins > 0 then
			-- Release pays on the multiplied income, matching the ReleaseCreature remote.
			E.addCoins(s, ctx, res.releaseCoins * L.Income.multiplier(E.multipliers(s, now)), "Release")
		end
		-- Copies (pass 4): every tame adds copies of its species whether or not it reached the pen (1, 2 for a
		-- Shiny, 5 for a Gold or better), and a creature pushed out of the pen leaves one more behind.
		local copiesGained, copies = 0, nil
		if pass4 then
			copiesGained = PetPower.copiesPerTame[owned.finish] or 1
			copies = E.addCopies(s, owned.creatureId, copiesGained)
			if res.released ~= nil and res.released ~= owned then
				E.addCopies(s, res.released.creatureId, PetPower.copiesPerRelease)
			end
		end
		-- Player XP: the rarity's XP x the island's multiplier, x5 for a species new to the Index.
		local gainedXp = 0
		if pass4 then
			local base = (Progression.tameXp[owned.rarity] or 0) * islandXp(stage.island)
			gainedXp = xp(s, ctx, base * (if isNew then Progression.firstCatchMultiplier else 1), if isNew then "FirstCatch" else "Tame")
		end
		if overflow > 0 then
			res.becameFull = before < capacity and #d.pen >= capacity
		end
		if res.becameFull then
			E.funnel(s, Engine.Funnel.PenFull)
			emit(s, "PenFull", { capacity = capacity })
			notify(s, "PenFull", { capacity = capacity })
		elseif res.penFull or (res.released ~= nil and wasFull) then
			-- Pen was already full: tell the player once more that a creature was swapped or lost.
			notify(s, "PenFull", { capacity = capacity })
		end

		local rank0 = Config.RarityById[owned.rarity].rank
		local result = {
			uid = owned.uid,
			creatureId = owned.creatureId,
			rarity = owned.rarity,
			finish = owned.finish,
			oddsOneIn = oddsOneIn,
			luckMultiplier = input.luck,
			isNewToIndex = isNew,
			isNewFinish = isNewFinish,
			isNewVariant = isNewFinish, -- the name UI/CollectRule prefers; always the same value
			copies = copies,
			copiesGained = if pass4 then copiesGained else nil,
			playerXp = if pass4 then gainedXp else nil,
			bandUpgraded = if bandUpgraded then true else nil, -- Economy rolled the Mythic or Secret (the runtime announces it)
			penFull = res.penFull,
			incomePerSecond = if res.added then contribution(s, owned, now) else 0,
			source = input.source,
			assist = if input.assist == true then true else nil, -- Team Tame helper (pass 9)
			-- R3: the pity made this Legendary or better certain (a pity spawn, or the Mythic pity's forced roll)
			guaranteed = if (input.source == "Pity" and rank0 >= LEGENDARY_RANK) or (forcedByPity and rank0 >= 6) then true else nil,
			jackpot = if jackpot then true else nil, -- pass 11: the first-session lucky moment (Config.FirstSession.jackpot)
			-- pass 11 luck tier: the tier landed, the tier luck it was rolled at, and whether it was forced (jackpot)
			tier = if tierInfo ~= nil then tierInfo.tier else nil,
			tierLuck = if tierInfo ~= nil then tierInfo.luck else nil,
			tierForced = if tierInfo ~= nil and tierInfo.forced then true else nil,
		}

		indexRewards(s, ctx, owned.rarity, isNew)
		if isNew then
			-- only a species new to the Index can complete a stage's stamp set
			claimStamps(s, ctx, false)
		end

		E.funnel(s, Engine.Funnel.FirstTame)
		if d.stats.tames >= 3 then
			E.funnel(s, Engine.Funnel.ThirdTame)
		end
		if input.source == "Flock" then
			E.funnel(s, Engine.Funnel.FirstFlockTame)
		end
		emit(s, "CreatureTamed", { result = result })
		if Q then
			Q.onTame(s, result, input)
		end
		return result
	end

	function E.release(s: Dict, ctx: Dict, uid: string): ActionResult
		if equippedSet(s)[uid] then
			-- An equipped pet is never released by accident: unequip it first (it keeps its levels).
			return fail("Locked")
		end
		if E.isExclusive ~= nil and E.isExclusive(s, uid) then
			return fail("Exclusive") -- robux12: a bought animal is never released
		end
		if lockedSet(s)[uid] then
			return fail("Favourite")
		end
		local owned = L.Pen.remove(s.data.pen, uid)
		if not owned then
			return fail("Invalid")
		end
		-- Value is taken at the moment of release, with current multipliers.
		local gained = math.floor(contribution(s, owned, ctx.now) * Config.Economy.releaseValueSeconds)
		touch(s, "pen")
		E.addCoins(s, ctx, gained, "Release")
		local copies = if pass4 then E.addCopies(s, owned.creatureId, PetPower.copiesPerRelease) else nil
		return ok({ uid = uid, coinsGained = gained, creatureId = owned.creatureId, copies = copies })
	end

	-- Pass 10 batch release: the uids PetBatch already cleared (owned, not equipped, not a favourite); E.release
	-- checks each again, so a stale list can never free a protected pet. Returns what left and what was skipped.
	function E.releaseMany(s: Dict, ctx: Dict, uids: { string }): ActionResult
		local released: { string } = {}
		local skipped: { [string]: string } = {}
		local coins = 0
		for _, uid in uids do
			local r = E.release(s, ctx, uid)
			if r.ok then
				table.insert(released, uid)
				coins += r.data.coinsGained
			else
				skipped[uid] = r.code
			end
		end
		return ok({ released = released, skipped = skipped, coinsGained = coins })
	end

	-- Pass 10 favourite toggle (pets.locked). An unknown uid is Invalid.
	function E.setPetLocked(s: Dict, _ctx: Dict, uid: string, locked: boolean): ActionResult
		local inPen = false
		for _, o in s.data.pen do
			if o.uid == uid then
				inPen = true
				break
			end
		end
		if not inPen then
			return fail("Invalid")
		end
		local list: { string } = {}
		for _, u in s.data.pets.locked or {} do
			if u ~= uid then
				table.insert(list, u)
			end
		end
		if locked then
			table.insert(list, uid)
		end
		s.data.pets.locked = list
		touch(s, "pets")
		return ok({ uid = uid, locked = locked })
	end

	------------------------------------------------------------------ egg shop
	-- Both the hub shop and the stage altars restock on the same global clock: a new window clears `bought`.
	local function refreshRestock(s: Dict, ctx: Dict): number
		local rid = L.EggShop.restockId(ctx.now, Config.Eggs.Shop)
		if s.data.eggShop.restockId ~= rid then
			s.data.eggShop = { restockId = rid, bought = {} }
		end
		return rid
	end

	local flooredWeights: (weights: { [string]: number }, minRank: number) -> { [string]: number }
	local podValue: (stage: Dict, minRank: number, luck: number) -> number
	local podOdds: (stage: Dict, minRank: number, luck: number) -> { Dict }?
	local hatched: (s: Dict, result: Dict) -> Dict

	function E.eggShopState(s: Dict, ctx: Dict): Dict
		local shop = Config.Eggs.Shop
		local rid = refreshRestock(s, ctx)
		local d = s.data
		local rng = L.Prng.new(L.Prng.seed(s.userId, rid))
		local slots = L.EggShop.build(shop, Config.Eggs.Eggs, Config.Islands, d.islands, rng)
		-- 12 Dec: prices follow progress and each pod's tame stays inside its island (Logic/EggShop).
		L.EggShop.applyProgress(slots, d.highestStage, Config.Economy.stage.hubEggStageOffset, islandRange, nextGate, shop)
		-- Expected coins per second of one creature from each pod (Logic/EggValue: the rollEgg odds, then the same
		-- stage scale, island bonus and multipliers as Income.total). Steady-state luck: a Paint Storm is not counted.
		local steady = { now = ctx.now, paintStorm = false }
		local mult = L.Income.multiplier(E.multipliers(s, ctx.now))
		local bonus = islandBonuses(s)
		for _, slot in slots do
			slot.stock = math.max(0, slot.stock - (d.eggShop.bought[tostring(slot.slot)] or 0))
			local minRank = if slot.minRarity then Config.RarityById[slot.minRarity].rank else 1
			local podLuck = E.luck(s, steady, slot.luckBonus)
			local podStage = Config.Stages[math.clamp(slot.stageOrder or 1, 1, stageCount)]
			-- Pass 4: a pod rolls its reference stage's band, so its value is read from the same weights.
			local base = if pass4 and L.EggValue.expectedStage ~= nil
				then podValue(podStage, minRank, podLuck)
				else L.EggValue.expectedBase(Config.Rarities, Config.Creatures, Config.Finishes, slot.poolIsland, minRank, podLuck)
			slot.incomeEach = L.EggValue.scaleIncome(base, slot.stageOrder or 1, scales, bonus[slot.poolIsland], mult)
			-- Pass 9: the drop table the pod shelf shows (Logic/PodOdds on the same weights and band the roll uses)
			slot.odds = podOdds(podStage, minRank, podLuck)
		end
		return { slots = slots, restockAt = (rid + 1) * shop.restockSeconds }
	end

	-- The wire form: no internal fields.
	function E.eggShopWire(state: Dict): Dict
		local out = {}
		for _, slot in state.slots do
			table.insert(out, { eggId = slot.eggId, stock = slot.stock, price = slot.price, poolIsland = slot.poolIsland, incomeEach = slot.incomeEach,
				odds = slot.odds })
		end
		return { slots = out, restockAt = state.restockAt }
	end

	-- Stage weights at or above a rarity floor (the rare slot). When the stage has nothing that high, the best
	-- rarity it does have is used: a floor never reaches past the stage's own band.
	flooredWeights = function(weights: { [string]: number }, minRank: number): { [string]: number }
		if minRank <= 1 then
			return weights
		end
		local out: { [string]: number } = {}
		local topId, topRank = nil, 0
		for id, w in weights do
			local rank = Config.RarityById[id].rank
			if rank >= minRank then
				out[id] = w
			end
			if rank > topRank then
				topId, topRank = id, rank
			end
		end
		if next(out) == nil and topId ~= nil then
			out[topId] = weights[topId]
		end
		return out
	end

	-- The rare slot's pool: weights at or above the floor and the species to pick from. A stage early in its
	-- band may not list anything that high yet (Meadow_01 has only Puff Bun), so the floor looks across the
	-- stages of the SAME band: same island, same ceiling, so the band's rule still holds.
	local function flooredPool(stage: Dict, minRank: number): ({ [string]: number }, { string })
		local own = flooredWeights(stage.rarityWeights, minRank)
		local top = next(own)
		if top ~= nil and Config.RarityById[top].rank >= minRank then
			return own, stage.species
		end
		local band = math.floor((stage.index - 1) / 5)
		local weights: { [string]: number } = {}
		local species: { string } = {}
		local seen: { [string]: boolean } = {}
		for _, st in Config.Stages do
			if st.island == stage.island and math.floor((st.index - 1) / 5) == band then
				for id, w in st.rarityWeights do
					if Config.RarityById[id].rank >= minRank then
						weights[id] = w
					end
				end
				for _, id in st.species do
					if not seen[id] then
						seen[id] = true
						table.insert(species, id)
					end
				end
			end
		end
		if next(weights) == nil then
			return own, stage.species
		end
		return weights, species
	end

	-- The variant (Shiny, Gold...) of a pod's creature: the island's odds, the tree's Glint, and for Legendary
	-- and above Master Tamer's second roll. finishLuck: the stage's late-stage bonus roll (stage pods only).
	local function eggVariant(s: Dict, ctx: Dict, islandId: string, luck: number, rarity: string, finishLuck: number?): string
		if not pass4 then
			return L.Rolls.stageFinishBonus(Config.Finishes, L.Rolls.rollFinish(Config.Finishes, luck, ctx.rng), luck, finishLuck, ctx.rng)
		end
		local second = tree(s, "SecondVariantRoll") > 0 and Config.RarityById[rarity].rank >= LEGENDARY_RANK
		return L.Rolls.rollTameVariant(Tables, islandId, luck * (1 + tree(s, "ShinyLuck")), finishLuck, second, ctx.rng)
	end

	-- Expected base income of one creature from a pod on that stage (Logic/EggValue.expectedStage on the same
	-- weights and species the roll uses).
	podValue = function(stage: Dict, minRank: number, luck: number): number
		local weights, species = stage.rarityWeights, stage.species
		if minRank > 1 then
			weights, species = flooredPool(stage, minRank)
		end
		return L.EggValue.expectedStage(Config.Rarities, Config.Creatures, Tables, { island = stage.island, index = stage.index, species = species }, weights, luck)
	end

	-- The pod's drop table for the shelf (pass 9): rarity chances and the species each can be, after the floor and
	-- the steady-state luck. nil when Logic/PodOdds is not injected (older test set-ups).
	podOdds = function(stage: Dict, minRank: number, luck: number): { Dict }?
		if L.PodOdds == nil then
			return nil
		end
		local weights, species = stage.rarityWeights, stage.species
		if minRank > 1 then
			weights, species = flooredPool(stage, minRank)
		end
		local pMythic, pSecret = 0, 0
		if pass4 then
			pMythic, pSecret = L.Rolls.bandUpgradeChances(Config.Rarities, Tables, stage.island, stage.index, luck)
		end
		weights, species = readyStage(weights, species)
		return L.PodOdds.wire(L.PodOdds.rows(Config.Rarities, rollable(), weights, species, luck, pMythic, pSecret))
	end

	-- One roll from a stage's own species list and weights, then that band's Mythic and Secret roll and the
	-- island's variant roll. Returns the grantTame input (without spending anything). Pass 4: EVERY pod rolls
	-- this way, so a pod can never give more than the band of the stage it is priced from.
	local function rollFromStage(s: Dict, ctx: Dict, stage: Dict, luckBonus: number, minRank: number, useSpotlight: boolean, useFinishLuck: boolean, altar: boolean?): Dict?
		local luck = E.luck(s, ctx, luckBonus)
		local weights, species = stage.rarityWeights, stage.species
		if minRank > 1 then
			weights, species = flooredPool(stage, minRank)
		end
		-- 16 Dec: a bought altar egg weights Rare and better up (Eggs.StageShop.rareWeightBoost)
		local shop = Config.Eggs.StageShop
		if altar and shop.rareWeightBoost then
			local floorId = shop.rareBoostMinRarity or "Rare"
			local fr = Config.RarityById[floorId]
			weights = L.EggShop.boostWeights(Config.Rarities, weights, shop.rareWeightBoost, if fr then fr.rank else 3)
		end
		if next(weights) == nil then
			return nil
		end
		weights, species = readyStage(weights, species)
		if next(weights) == nil then
			return nil
		end
		local rarity = L.Rolls.pickStageRarity(Config.Rarities, weights, luck, ctx.rng)
		local creatureId = L.Rolls.pickStageSpecies(Config.Creatures, species, rarity, if useSpotlight then stage.spotlight else nil, ctx.rng)
		local oddsOneIn
		if pass4 then
			local upgrade = L.Rolls.rollTameUpgradeAt(Config.Rarities, Tables, stage.island, stage.index, luck, ctx.rng, false)
			-- no stageId: a pod never gives a stage-locked species
			local pick = if upgrade then L.Rolls.pickRareSpecies(rollable(), upgrade, ctx.rng, stage.island) else nil
			if pick then
				rarity, creatureId = upgrade :: string, pick
			end
			oddsOneIn = L.Rolls.bandOddsOneIn(Config.Rarities, Tables, weights, rarity, stage.island, stage.index, luck)
		else
			local upgrade = L.Rolls.rollTameUpgrade(Config.Rarities, luck, ctx.rng)
			-- no stageId: a pod never gives a stage-locked species
			local pick = if upgrade then L.Rolls.pickRareSpecies(rollable(), upgrade, ctx.rng, stage.island) else nil
			if pick then
				rarity, creatureId = upgrade :: string, pick
			end
			oddsOneIn = L.Rolls.stageOddsOneIn(Config.Rarities, weights, rarity, luck)
		end
		return {
			creatureId = creatureId,
			rarity = rarity,
			finish = eggVariant(s, ctx, stage.island, luck, rarity, if useFinishLuck then stage.finishLuck else nil),
			islandId = stage.island,
			stageOrder = stage.order,
			source = "Egg",
			oddsOneIn = oddsOneIn,
			luck = luck,
		}
	end

	-- A hub pod: rolled from the stage it is priced from (the player's highest stage minus the offset, kept
	-- inside the pod island's stages), at or above minRarity.
	local function rollEgg(s: Dict, ctx: Dict, poolIsland: string, luckBonus: number, minRarity: string?, stageOrder: number?, altar: boolean?): Dict?
		local minRank = if minRarity then Config.RarityById[minRarity].rank else 1
		local order = stageOrder or L.EggShop.podStageOrder(poolIsland, s.data.highestStage, Config.Economy.stage.hubEggStageOffset, islandRange)
		local stage = Config.Stages[math.clamp(order, 1, stageCount)]
		if stage.island ~= poolIsland then
			-- A pod is never rolled outside its own island: fall back to the island's first stage.
			local r = islandRange[poolIsland]
			if r == nil then
				return nil
			end
			stage = Config.Stages[r.first]
		end
		return rollFromStage(s, ctx, stage, luckBonus, minRank, false, false, altar)
	end

	-- Pass 9 egg hatch: every opened pod counts (the Faster option unlocks after 10) and a pet that reached the pen
	-- wears NEW until the player looks at it (HatchSeen). The list keeps the newest PlayerData.HATCH_NEW_MAX.
	hatched = function(s: Dict, result: Dict): Dict
		local h = s.data.hatch
		if type(h) ~= "table" then
			return result
		end
		h.opened = (h.opened or 0) + 1
		if not result.penFull and type(result.uid) == "string" then
			table.insert(h.newUids, result.uid)
			local max = PlayerData.HATCH_NEW_MAX or 60
			while #h.newUids > max do
				table.remove(h.newUids, 1)
			end
		end
		touch(s, "hatch")
		return result
	end

	-- HatchSeen (pass 9): "pet" = the player looked at a NEW pet; "intro" = a one-time hatch intro was shown.
	E.HATCH_INTROS = { podOdds = true, autoOpen = true, nest = true, podGuide = true, podHow = true } :: { [string]: boolean }
	function E.hatchSeen(s: Dict, kind: string, id: string): ActionResult
		local h = s.data.hatch
		if type(h) ~= "table" or type(id) ~= "string" then
			return fail("Invalid")
		end
		if kind == "pet" then
			for i, u in h.newUids do
				if u == id then
					table.remove(h.newUids, i)
					touch(s, "hatch")
					return ok({})
				end
			end
			return ok({})
		elseif kind == "intro" and E.HATCH_INTROS[id] then
			if h.intros[id] ~= true then
				h.intros[id] = true
				touch(s, "hatch")
			end
			return ok({})
		end
		return fail("Invalid")
	end

	-- robux12: coins this player bought make a coin pod a paid random item, which some accounts may not open
	-- (Data/StoreRules.coinPodsBlocked). Never true while Config.Store.coinsForSale has always been off.
	local function podsBlocked(s: Dict): boolean
		return E.coinPodsBlocked ~= nil and E.coinPodsBlocked(s)
	end

	function E.buyEgg(s: Dict, ctx: Dict, slotIndex: number): ActionResult
		if podsBlocked(s) then
			return fail("PodsBlocked")
		end
		local state = E.eggShopState(s, ctx)
		local slot = state.slots[slotIndex]
		if not slot or slotIndex ~= math.floor(slotIndex) then
			return fail("Invalid")
		end
		if slot.stock <= 0 then
			return fail("OutOfStock")
		end
		if s.data.coins < slot.price then
			return fail("NotEnoughCoins")
		end
		local input = rollEgg(s, ctx, slot.poolIsland, slot.luckBonus, slot.minRarity, slot.stageOrder)
		if not input then
			return fail("Invalid")
		end
		spend(s, slot.price, "Egg")
		local key = tostring(slot.slot)
		s.data.eggShop.bought[key] = (s.data.eggShop.bought[key] or 0) + 1
		emit(s, "EggBought", { eggId = slot.eggId, price = slot.price })
		return ok(hatched(s, E.grantTame(s, ctx, input)))
	end

	-- Pass 9 multi-open (BuyEggs): up to `count` pods of the kind in `slotIndex` (Eggs.Hatch.maxPerBuy at most), each
	-- a normal buyEgg, bought from that slot first and then from other slots that rolled the same pod (the shelf
	-- merges them into one card). Stops at the first refusal; refused only when nothing was bought. Each roll is the
	-- server's, done before the client animates anything.
	function E.buyEggs(s: Dict, ctx: Dict, slotIndex: number, count: number): ActionResult
		if podsBlocked(s) then
			return fail("PodsBlocked")
		end
		local hatch = Config.Eggs.Hatch
		local cap = if hatch then hatch.maxPerBuy else 1
		if type(count) ~= "number" or count ~= math.floor(count) or count < 1 or count > cap then
			return fail("Invalid")
		end
		local first = E.eggShopState(s, ctx).slots[slotIndex]
		if not first or slotIndex ~= math.floor(slotIndex) then
			return fail("Invalid")
		end
		local tames: { Dict } = {}
		local stopped: string? = nil
		while #tames < count do
			local state = E.eggShopState(s, ctx)
			local pick: number? = nil
			if state.slots[slotIndex].stock > 0 then
				pick = slotIndex
			else
				for i, sl in state.slots do
					if sl.eggId == first.eggId and sl.stock > 0 then
						pick = i
						break
					end
				end
			end
			if pick == nil then
				stopped = "OutOfStock"
				break
			end
			local res = E.buyEgg(s, ctx, pick)
			if not res.ok then
				stopped = res.code
				break
			end
			table.insert(tames, res.data)
		end
		if #tames == 0 then
			return fail(stopped or "Invalid")
		end
		return ok({ tames = tames, stopped = stopped })
	end

	------------------------------------------------------------------ Paint Nest (pass 9, R9)
	-- A pod bought at the pod shop can be nested instead of opened: Quick, Nap or Overnight (Retention.nest.tiers).
	-- The pod's roll inputs are saved with it; CollectNest rolls it then, with the tier's luck multiplied in (the
	-- global luck cap still applies, Logic/Luck) and the tier's rarity floor. Nothing can be paid to skip the wait.
	local function nestTier(tierId: string): Dict?
		local nest = Retention and Retention.nest
		for _, t in (if nest then nest.tiers else nil) or {} do
			if t.id == tierId then
				return t
			end
		end
		return nil
	end

	-- Slots open by progress: slotStages[i] is the Stage.order that opens slot i.
	function E.nestSlots(s: Dict): number
		local nest = Retention and Retention.nest
		local n = 0
		for _, order in (if nest then nest.slotStages else nil) or {} do
			if s.data.highestStage >= order then
				n += 1
			end
		end
		return n
	end

	function E.nestPod(s: Dict, ctx: Dict, shopSlot: number, tierId: string): ActionResult
		if podsBlocked(s) then
			return fail("PodsBlocked")
		end
		local tier = nestTier(tierId)
		if tier == nil or type(s.data.nest) ~= "table" then
			return fail("Invalid")
		end
		local state = E.eggShopState(s, ctx)
		local slot = state.slots[shopSlot]
		if not slot or shopSlot ~= math.floor(shopSlot) then
			return fail("Invalid")
		end
		local free: string? = nil
		for i = 1, E.nestSlots(s) do
			if s.data.nest.slots[tostring(i)] == nil then
				free = tostring(i)
				break
			end
		end
		if free == nil then
			return fail("NoSlot")
		end
		if slot.stock <= 0 then
			return fail("OutOfStock")
		end
		if s.data.coins < slot.price then
			return fail("NotEnoughCoins")
		end
		spend(s, slot.price, "Egg")
		local key = tostring(slot.slot)
		s.data.eggShop.bought[key] = (s.data.eggShop.bought[key] or 0) + 1
		s.data.nest.slots[free] = {
			eggId = slot.eggId, poolIsland = slot.poolIsland, stageOrder = slot.stageOrder or 1, luckBonus = slot.luckBonus or 1,
			minRarity = slot.minRarity, tierId = tier.id, startedAt = ctx.now,
		}
		touch(s, "nest")
		emit(s, "EggBought", { eggId = slot.eggId, price = slot.price })
		return ok({ slot = tonumber(free), readyAt = ctx.now + tier.minutes * 60, tierId = tier.id })
	end

	function E.collectNest(s: Dict, ctx: Dict, nestSlot: number): ActionResult
		local key = tostring(nestSlot)
		local pod = if type(s.data.nest) == "table" then s.data.nest.slots[key] else nil
		if pod == nil then
			return fail("Invalid")
		end
		local tier = nestTier(pod.tierId)
		if tier == nil then
			return fail("Invalid")
		end
		if ctx.now < pod.startedAt + tier.minutes * 60 then
			return fail("NotReady")
		end
		-- the tier's floor and the pod's own (the rare slot's), whichever is higher
		local floor = pod.minRarity
		if tier.minRarity ~= nil and (floor == nil or Config.RarityById[tier.minRarity].rank > Config.RarityById[floor].rank) then
			floor = tier.minRarity
		end
		local input = rollEgg(s, ctx, pod.poolIsland, pod.luckBonus * tier.luck, floor, pod.stageOrder)
		if not input then
			return fail("Invalid")
		end
		s.data.nest.slots[key] = nil
		touch(s, "nest")
		local result = hatched(s, E.grantTame(s, ctx, input))
		result.nestTier = tier.id
		return ok(result)
	end

	-- Altar eggs and first-entry pods: the stage's own list, with its spotlight and late-stage variant bonus.
	local function rollStageEgg(s: Dict, ctx: Dict, stage: Dict, luckBonus: number, altar: boolean?): Dict
		return rollFromStage(s, ctx, stage, luckBonus, 1, true, true, altar) :: Dict
	end

	-- Egg ids come from two lists: Eggs.StageEggs (priced at 0.4 x the gate, rolled from the stage) and the
	-- island pods in Eggs.Eggs (stage-1 altars; rolled from the island pool). stage = where it is bought or won.
	-- altar: a bought altar egg (the Rare-and-better weight boost); free first-entry pods pass nil.
	local function rollEggAt(s: Dict, ctx: Dict, eggId: string, stage: Dict, altar: boolean?): Dict?
		local stageEgg = Config.StageEggById[eggId]
		if stageEgg ~= nil then
			return rollStageEgg(s, ctx, Config.StageById[stageEgg.stageId] or stage, stageEgg.luckBonus, altar)
		end
		local egg = Config.EggById[eggId]
		if egg == nil then
			return nil
		end
		-- An island pod at that island's own altar rolls the altar's stage; anywhere else it is a hub pod.
		return rollEgg(s, ctx, egg.island, egg.luckBonus, egg.minRarity, if stage.island == egg.island then stage.order else nil, altar)
	end

	-- Altar egg on an Outpost or Summit stage (BuyStageEgg). 16 Dec: no stock and no restock, an altar never sells
	-- out; the price and the Rare-and-better boost keep it a sink.
	-- The distance check to the EggAltar is the runtime's job (Handlers); everything else is here.
	function E.buyStageEgg(s: Dict, ctx: Dict, stageId: string): ActionResult
		if podsBlocked(s) then
			return fail("PodsBlocked")
		end
		local stage = Config.StageById[stageId]
		if not stage or stage.eggId == nil then
			return fail("Invalid")
		end
		if s.data.stages[stageId] ~= true then
			return fail("Locked")
		end
		local eggId: string = stage.eggId
		local stageEgg = Config.StageEggById[eggId]
		local podEgg = Config.EggById[eggId]
		-- An island's stage-1 altar sells its pod at StageShop.priceGateFraction x that stage's gate (12 Dec: the
		-- fixed Eggs price made a Candy_01-level creature cost 2,500), never below the pod's own price.
		local price: number = if stageEgg then stageEgg.price
			elseif podEgg then math.max(podEgg.price, L.EggShop.sig2(Config.Eggs.StageShop.priceGateFraction * L.Progress.gateCoins(stage)))
			else math.huge
		if price == math.huge then
			return fail("Invalid")
		end
		if s.data.coins < price then
			return fail("NotEnoughCoins")
		end
		local input = rollEggAt(s, ctx, eggId, stage, true)
		if not input then
			return fail("Invalid")
		end
		spend(s, price, "StageEgg")
		emit(s, "EggBought", { eggId = eggId, price = price })
		return ok(hatched(s, E.grantTame(s, ctx, input)))
	end

	-- 16 Dec altar multi-open (BuyStageEggs: Open 3, Open Max, Auto): up to `count` (Eggs.Hatch.maxPerBuy at most)
	-- normal buyStageEgg calls. Stops at the first refusal; refused only when nothing was bought.
	function E.buyStageEggs(s: Dict, ctx: Dict, stageId: string, count: number): ActionResult
		if podsBlocked(s) then
			return fail("PodsBlocked")
		end
		local hatch = Config.Eggs.Hatch
		local cap = if hatch then hatch.maxPerBuy else 1
		if type(count) ~= "number" or count ~= math.floor(count) or count < 1 or count > cap then
			return fail("Invalid")
		end
		local tames: { Dict } = {}
		local stopped: string? = nil
		while #tames < count do
			local res = E.buyStageEgg(s, ctx, stageId)
			if not res.ok then
				stopped = res.code
				break
			end
			table.insert(tames, res.data)
		end
		if #tames == 0 then
			return fail(stopped or "Invalid")
		end
		return ok({ tames = tames, stopped = stopped })
	end

	-- Every equipped pet banks `amount` XP (no per-call cap: rewards are Config numbers, not hand-overs).
	-- Pass 4: banked XP only QUALIFIES a level; the level itself (pen[].petLevel) is bought with coins through
	-- the Pets server (UpgradePet -> setPetProgress), so nothing levels up here and the list is always empty.
	-- Without the pass 4 tables the old rule stands: XP levels the pet at once.
	local function grantPetXp(s: Dict, amount: number): { Dict }
		local ups: { Dict } = {}
		local equipped = s.data.pets.equipped
		local each = L.PetMath.splitXp(amount, #equipped)
		if each <= 0 then
			return ups
		end
		local byUid: { [string]: Dict } = {}
		for _, o in s.data.pen do
			byUid[o.uid] = o
		end
		for _, uid in equipped do
			local owned = byUid[uid]
			if owned then
				if pass4 then
					local had = if type(owned.petXp) == "number" and owned.petXp == owned.petXp then owned.petXp else 0
					owned.petXp = math.min(1e9, had + each)
				else
					local total, oldLevel, newLevel = L.PetMath.addXp(owned.petXp, each, Config.Pets)
					owned.petXp = total
					if newLevel > oldLevel then
						table.insert(ups, { uid = uid, level = newLevel })
						notify(s, "PetLevelUp", { uid = uid, level = newLevel })
					end
				end
			end
		end
		touch(s, "pen")
		if #ups > 0 then
			s.petBuffs = E.computePetBuffs(s)
			touch(s, "petBuffs")
			if Q then
				Q.onPetLevels(s, #ups)
			end
		end
		return ups
	end
	E.grantPetXp = grantPetXp

	-- One reward row (first-entry rewards and Index milestones share kinds). stage: where it is granted (nil
	-- for milestones); indexBase: the gate a milestone's Coins fraction applies to. Returns what was given.
	grantReward = function(s: Dict, ctx: Dict, r: Dict, stage: Dict?, indexBase: number?): Dict
		local got: Dict = { kind = r.kind }
		if r.kind == "Coins" then
			local coins
			if stage ~= nil then
				coins = math.floor(L.Progress.firstEntryCoins(stage, r, Config.Stages, Config.Economy, E.incomePerSecond(s, ctx.now)) * (1 + tree(s, "RewardCoins")))
				E.addCoins(s, ctx, coins, "StageReward")
			else
				coins = L.Progress.milestoneCoins(r, indexBase or 0)
				E.addCoins(s, ctx, coins, "IndexReward")
			end
			got.coins = coins
		elseif r.kind == "LuckBoost" then
			E.addBoost(s, ctx, "Luck", r.minutes * 60)
			got.minutes = r.minutes
		elseif r.kind == "PetXp" then
			grantPetXp(s, r.amount)
			got.amount = r.amount
		end
		return got
	end

	------------------------------------------------------------------ first entry, chests
	-- World calls this the first time a character's root enters a stage. Grants Config.Stages[..].firstEntry
	-- once (stageVisited is also "waypoint attuned"). Returns { firstVisit, reward }; reward lists what was
	-- granted: coins, egg (the eggId; the TameResult is in `tame`), luckMinutes, petSlot, alpha (creatureId,
	-- for Creatures to spawn) and badge (a Config.Badges key for the runtime to award).
	function E.markStageVisited(s: Dict, ctx: Dict, stageId: string): Dict
		local stage = Config.StageById[stageId]
		local d = s.data
		if not stage or d.stages[stageId] ~= true or d.stageVisited[stageId] == true then
			return { firstVisit = false }
		end
		d.stageVisited[stageId] = true
		touch(s, "stageVisited")
		local reward: Dict = {}
		-- Pass 11 (Config.FirstSession.firstHatch): the first egg, a free pod on entering the tutorial's last stage,
		-- floored at a high rarity so the first hatch is a big one. Once per account (milestones).
		local fh = (Config :: any).FirstSession and (Config :: any).FirstSession.firstHatch
		if fh and fh.enabled == true and fh.stageId == stageId and type(d.milestones) == "table" and d.milestones[fh.milestone] ~= true then
			local egg = Config.EggById and Config.EggById[fh.eggId]
			local input = if egg then rollEgg(s, ctx, egg.island, egg.luckBonus, fh.minRarity, fh.poolStage) else nil
			if input then
				d.milestones[fh.milestone] = true
				touch(s, "milestones")
				reward.egg = fh.eggId
				reward.firstHatch = true
				local res = hatched(s, E.grantTame(s, ctx, input))
				res.firstHatch = true
				reward.tame = res
			end
		end
		for _, r in stage.firstEntry do
			if r.kind == "Coins" then
				-- 12 Dec: a fraction of the next gate (Logic/Progress), never seconds of income.
				local got = grantReward(s, ctx, r, stage)
				reward.coins = (reward.coins or 0) + got.coins
			elseif r.kind == "PetXp" then
				grantReward(s, ctx, r, stage)
				reward.petXp = r.amount
			elseif r.kind == "Egg" then
				local input = rollEggAt(s, ctx, r.eggId, stage)
				if input then
					reward.egg = r.eggId
					reward.tame = E.grantTame(s, ctx, input)
				end
			elseif r.kind == "LuckBoost" then
				E.addBoost(s, ctx, "Luck", r.minutes * 60)
				reward.luckMinutes = r.minutes
			elseif r.kind == "PetSlot" then
				-- Already granted when the gate opened (E.syncPetSlots); this re-check only repairs an old save.
				E.syncPetSlots(s, true)
				reward.petSlot = true
			elseif r.kind == "Alpha" then
				reward.alpha = r.creatureId
			elseif r.kind == "Badge" then
				reward.badge = r.badgeKey
			end
		end
		if pass4 then
			-- Player XP for a new stage (no island multiplier: the order carries it), and on an island summit
			-- the skill points and luck every summit pays (Progression.pointsPerSummit, Retention.milestones.summit).
			reward.playerXp = xp(s, ctx, math.floor(Progression.stageUnlockBase * stage.order ^ Progression.stageUnlockExponent + 0.5), "Stage")
			if table.find(stage.mechanics, "Summit") ~= nil then
				local summit = Retention.milestones.summit
				E.addBonusPoints(s, Progression.pointsPerSummit)
				E.addBoost(s, ctx, "Luck", summit.luckMinutes * 60)
				reward.points = Progression.pointsPerSummit
				reward.luckMinutes = (reward.luckMinutes or 0) + summit.luckMinutes
			end
		end
		notify(s, "StageFirstEntry", { stageId = stageId })
		if Q then
			Q.onVisit(s)
		end
		return { firstVisit = true, reward = reward }
	end

	-- Paint Chest (world spec 4.1): the first open pays chest.incomeSeconds of current income, never below
	-- chest.min. One per stage for good: rebirth keeps `chests` (PlayerData.resetForRebirth). All 20 of an
	-- island add chest.islandSetBonus to that island's creatures (see islandBonuses). World checks proximity.
	function E.claimChest(s: Dict, ctx: Dict, stageId: string): ActionResult
		local stage = Config.StageById[stageId]
		if not stage then
			return fail("Invalid")
		end
		if s.data.stages[stageId] ~= true then
			return fail("Locked")
		end
		if s.data.chests[stageId] == true then
			return fail("AlreadyClaimed")
		end
		-- 12 Dec: a fraction of the next gate rising with stage order (Logic/Progress.chestCoins).
		local coins = math.floor(L.Progress.chestCoins(stage, Config.Stages, Config.Economy) * (1 + tree(s, "RewardCoins")))
		s.data.chests[stageId] = true
		touch(s, "chests")
		E.addCoins(s, ctx, coins, "Chest")
		if pass4 then
			xp(s, ctx, Progression.chestXp * islandXp(stage.island), "Chest")
		end
		notify(s, "ChestFound", { stageId = stageId, coins = coins })
		if Q then
			Q.onChest(s)
		end
		return ok({ stageId = stageId, coins = coins })
	end

	-- 23 Dec: the extra chests standing about a stage (`key` = "<StageId>:<n>"; World/Chests finds and numbers them). Each
	-- opens once for a share of the stage's own chest. They never count towards the 80 stage chests or the island bonus.
	function E.claimBonusChest(s: Dict, ctx: Dict, stageId: string, key: string): ActionResult
		local stage = Config.StageById[stageId]
		if not stage or type(key) ~= "string" or #key > 40 or string.sub(key, 1, #stageId + 1) ~= stageId .. ":" then
			return fail("Invalid")
		end
		if s.data.stages[stageId] ~= true then
			return fail("Locked")
		end
		local opened = s.data.bonusChests
		if opened == nil then
			opened = {}
			s.data.bonusChests = opened
		end
		if opened[key] == true then
			return fail("AlreadyClaimed")
		end
		local whole = L.Progress.chestCoins(stage, Config.Stages, Config.Economy) * (1 + tree(s, "RewardCoins"))
		local coins = math.max(1, math.floor(whole * (Config.Economy.chest.bonusShare or 0.2)))
		opened[key] = true
		touch(s, "bonusChests")
		E.addCoins(s, ctx, coins, "Chest")
		notify(s, "ChestFound", { stageId = stageId, coins = coins, key = key })
		return ok({ stageId = stageId, coins = coins, key = key })
	end

	-- Creatures reports an Alpha tame so it is not offered again (kept across rebirth, like stage progress).
	-- data.alphasTamed belongs to PlayerData v2; until the contract adds the default ({}), it is created here.
	function E.markAlphaTamed(s: Dict, stageId: string, ctx: Dict?)
		if Config.StageById[stageId] == nil then
			return
		end
		local tamed = s.data.alphasTamed
		if tamed == nil then
			tamed = {}
			s.data.alphasTamed = tamed
		end
		if tamed[stageId] ~= true then
			tamed[stageId] = true
			touch(s, "alphasTamed")
			-- 12 Dec: analytics (first Alpha ever) and quests hear about it once per stage.
			local count = 0
			for _ in tamed do
				count += 1
			end
			emit(s, "AlphaTamed", { stageId = stageId, first = count == 1 })
			if pass4 and ctx ~= nil then
				xp(s, ctx, Progression.alphaXp * islandXp(Config.StageById[stageId].island), "Alpha")
			end
			if Q then
				Q.onAlpha(s)
			end
		end
	end

	function E.isAlphaTamed(s: Dict, stageId: string): boolean
		local tamed = s.data.alphasTamed
		return tamed ~= nil and tamed[stageId] == true
	end

	------------------------------------------------------------------ pets
	local function petLevel(owned: Dict): number
		return L.PetMath.levelOf(owned.petXp, Config.Pets)
	end

	-- Buffs of the equipped pets from the save itself, capped per trait. Pass 4: from each pet's POWER
	-- (Logic/Design4.petPower and petBoosts: rarity, variant, bought level, stars, the island and stage it was
	-- tamed on), summed, scaled by the tree's Pack Bond and capped by Config.PetPower.caps. The Pets server
	-- computes the same numbers with the same functions and hands them over (setPetBuffs).
	function E.computePetBuffs(s: Dict): { [string]: number }
		local byUid: { [string]: Dict } = {}
		for _, o in s.data.pen do
			byUid[o.uid] = o
		end
		if pass4 then
			local list = {}
			for _, uid in s.data.pets.equipped do
				local owned = byUid[uid]
				local creature = if owned then Config.CreatureById[owned.creatureId] else nil
				if owned and creature then
					local st = Config.Stages[math.clamp(math.floor(owned.stageOrder or 1), 1, stageCount)]
					local power = D4.petPower(PetPower, Tables.variants, {
						rarity = owned.rarity, finish = owned.finish, petLevel = owned.petLevel or 1, star = owned.star or 0,
						islandId = st.island, stageIndex = st.index, tier = owned.tier,
					})
					table.insert(list, D4.petBoosts(PetPower, creature.petTrait, power, owned.star or 0))
				end
			end
			return D4.sumBoosts(PetPower, list, tree(s, "PetBoost"))
		end
		local entries = {}
		for _, uid in s.data.pets.equipped do
			local owned = byUid[uid]
			local creature = if owned then Config.CreatureById[owned.creatureId] else nil
			if owned and creature then
				table.insert(entries, {
					trait = creature.petTrait, rarity = owned.rarity, finish = owned.finish, level = petLevel(owned),
					islandId = owned.islandId, -- 12 Dec: Config.Pets.islandTier
				})
			end
		end
		return L.PetMath.sumPets(entries, Config.Pets)
	end

	local function applyPetBuffs(s: Dict, buffs: { [string]: number })
		s.petBuffs = buffs
		touch(s, "petBuffs")
	end

	function E.getPetBuffs(s: Dict): { [string]: number }
		return table.clone(s.petBuffs)
	end

	-- Pets hands over the summed buffs; they are sanitised and capped again here (never trust a hand-over).
	-- Pass 4: Economy's own sum from the save is used (the same shared maths as the Pets server, Design4, with
	-- Config.PetPower.caps), so a wrong or stale hand-over can never raise or lower a player's boosts.
	function E.setPetBuffs(s: Dict, buffs: any)
		local own = E.computePetBuffs(s)
		if pass4 then
			-- The save is the authority: the hand-over is the signal to re-derive, its numbers are not used.
			applyPetBuffs(s, own)
			return
		end
		local handed = L.PetMath.sanitiseBuffs(buffs, Config.Pets)
		for trait, v in own do
			if v > (handed[trait] or 0) then
				handed[trait] = v
			end
		end
		applyPetBuffs(s, handed)
	end

	-- Re-derives the buffs from the save (after a pet's level, stars or variant changed, or the tree did).
	function E.refreshPetBuffs(s: Dict)
		applyPetBuffs(s, E.computePetBuffs(s))
	end

	-- Equipped uids, in order. Every uid must be in the pen, appear once and fit the slot limit
	-- (stage slots + the PetSlots pass). Persists and re-derives the buffs.
	function E.setPetEquipped(s: Dict, ctx: Dict, uids: any): ActionResult
		if type(uids) ~= "table" then
			return fail("Invalid")
		end
		local inPen: { [string]: boolean } = {}
		for _, o in s.data.pen do
			inPen[o.uid] = true
		end
		local seen: { [string]: boolean } = {}
		local list: { string } = {}
		for _, uid in uids do
			if type(uid) ~= "string" or not inPen[uid] or seen[uid] then
				return fail("Invalid")
			end
			seen[uid] = true
			table.insert(list, uid)
		end
		local limit = L.PetMath.slotLimit(s.data.pets.slots, s.passes[Config.Pets.passProductId] == true, Config.Pets)
		if #list > limit then
			return fail("NoSlot")
		end
		local before = equippedSet(s)
		local added = 0
		for _, uid in list do
			if not before[uid] then
				added += 1
			end
		end
		s.data.pets.equipped = list
		touch(s, "pets")
		applyPetBuffs(s, E.computePetBuffs(s))
		if Q and added > 0 then
			Q.onEquip(s, added)
		end
		return ok({ equipped = table.clone(list) })
	end

	-- Every equipped pet gains `amount` XP (Pets calls it with the tamed creature's rarity rank). Returns the
	-- level-ups [{ uid, level }] so Pets can emit PetLevelUp; Economy also queues the PetLevelUp toast.
	function E.addPetXp(s: Dict, ctx: Dict, amount: any): { Dict }
		local ups: { Dict } = {}
		local equipped = s.data.pets.equipped
		if type(amount) ~= "number" then
			return ups
		end
		if L.PetMath.splitXp(math.min(amount, 100), #equipped) <= 0 then
			return ups
		end
		-- Pets' per-tame hand-over is capped at 100 (a rank is 1..7); Config rewards go through grantPetXp.
		return grantPetXp(s, math.min(amount, 100))
	end

	------------------------------------------------------------------ daily gift, offline, index, rebirth
	-- Pass 4: the streak forgives one missed day per 7 (Retention.streak) and keeps counting past 7.
	local streakCfg = if pass4 then Retention.streak else nil
	function E.dailyStatus(s: Dict, now: number): Dict
		return L.Daily.status(s.data.daily, L.Daily.dayOf(now), streakCfg)
	end

	function E.claimDaily(s: Dict, ctx: Dict): ActionResult
		local today = L.Daily.dayOf(ctx.now)
		local daily = s.data.daily
		local st = L.Daily.status(daily, today, streakCfg)
		if not st.claimable then
			return fail("AlreadyClaimed")
		end
		local def = Config.Economy.dailyGift[st.rewardDay]
		local reward: Dict = { kind = def.kind }
		-- Commit the claim first so a failure below can never allow a second claim.
		local tierBefore = if pass4 then D4.streakTier(Retention, daily.streak) else nil
		daily.streak = st.newStreak
		daily.lastClaimDay = today
		if pass4 then
			daily.best = math.max(daily.best or 0, st.newStreak)
			if st.grace then
				daily.graceDay = today
			end
		end
		touch(s, "daily")
		if def.kind == "Coins" then
			local coins = math.max(def.min or 0, math.floor(E.incomePerSecond(s, ctx.now) * def.incomeSeconds))
			E.addCoins(s, ctx, coins, "DailyGift")
			reward.coins = coins
		elseif def.kind == "LuckBoost" then
			E.addBoost(s, ctx, "Luck", def.minutes * 60)
			reward.minutes = def.minutes
		elseif def.kind == "Egg" then
			local egg = Config.EggById[def.eggId]
			local eggId = def.eggId
			if pass4 and egg ~= nil and s.data.islands[egg.island] ~= true then
				-- The gift pod of an island the player has not reached becomes their own island's pod: a
				-- day-4 player on Puffmeadow must not be handed Sugar Shelf creatures.
				for _, e in Config.Eggs.Eggs do
					if e.island == hereIsland(s) and e.minRarity == nil then
						egg, eggId = e, e.id
						break
					end
				end
			end
			reward.eggId = eggId
			local input = if egg then rollEgg(s, ctx, egg.island, egg.luckBonus, egg.minRarity, nil) else nil
			if input then
				reward.tame = E.grantTame(s, ctx, input)
			end
		end
		if pass4 then
			-- Streak extras: XP by cycle day, a Shiny Pod every 7th day, and the standing-bonus tiers.
			reward.playerXp = xp(s, ctx, Progression.dailyXp * st.rewardDay * islandXp(hereIsland(s)), "Daily")
			if st.newStreak % L.Daily.CYCLE == 0 and Retention.streak.day7 ~= nil and Retention.streak.day7.kind == "ShinyPod" then
				s.data.pods.shiny = math.min(1000, s.data.pods.shiny + 1)
				touch(s, "pods")
				reward.shinyPod = true
			end
			-- Retention shows the streak (the StreakKept and StreakTier toasts) from this event and the result.
			local tierAfter = D4.streakTier(Retention, st.newStreak)
			local newTier = if tierAfter ~= nil and (tierBefore == nil or tierAfter.days > tierBefore.days) then tierAfter.days else nil
			emit(s, "StreakChanged", { streak = st.newStreak, grace = st.grace, tierDays = newTier })
			reward.streak, reward.grace, reward.tierDays = st.newStreak, st.grace, newTier
		end
		emit(s, "DailyGiftClaimed", { day = st.rewardDay })
		return ok({ day = st.rewardDay, reward = reward, nextClaimAt = L.Daily.nextClaimAt(today) })
	end

	-- Extra offline hours that are not the tree's: the streak tier and (robux12) VIP. The 12 hour ceiling still applies.
	local function streakHours(s: Dict, tier: Dict?): number
		return (if tier then tier.offlineCapHours else 0) + (if E.storeOfflineHours ~= nil then E.storeOfflineHours(s) else 0)
	end

	-- Called once when a profile loads. Computes offline earnings from lastOnlineAt.
	function E.onLoad(s: Dict, ctx: Dict)
		local d = s.data
		d.stats.sessions += 1
		-- Tree stats and pet buffs first, so they count in the offline earnings below ("including offline").
		if E.refreshTreeStats ~= nil then
			E.refreshTreeStats(s)
		end
		s.petBuffs = E.computePetBuffs(s)
		E.syncIslands(s)
		-- Slots are derived from the stages opened; this also repairs any save where they drifted (including the
		-- saves from before UI pass 7 that opened a slot stage but never walked into it).
		E.syncPetSlots(s, false)
		if E.store ~= nil then
			E.store(s).offlineOffer = 0 -- robux12: set again below when this return earned something worth doubling
		end
		-- Stage Stamps (pass 9): a save that already completes stage sets gets those stamps and their points now.
		claimStamps(s, ctx, true)
		if Q then
			Q.onLoad(s, ctx)
		end
		if d.lastOnlineAt > 0 then
			local away = math.max(0, ctx.now - d.lastOnlineAt)
			if pass4 then
				-- Retention.offline: 30% for 2 hours (falling to lateRate past Candy_10, pass 9); Night Shift adds rate,
				-- Long Nap and the streak add hours (ceilings 60% and 12 hours). Stays shorter than
				-- Economy.offlineMinSeconds earn nothing.
				local tier = E.streakTier(s, ctx.now)
				local coins, seconds, capSeconds = 0, 0, 0
				if away >= Config.Economy.offlineMinSeconds then
					coins, seconds, capSeconds = D4.offlineCoins(Retention, E.incomePerSecond(s, ctx.now), away,
						tree(s, "OfflineRate"), tree(s, "OfflineHours"), streakHours(s, tier), d.highestStage)
				end
				if coins > 0 then
					d.offline.pendingCoins += coins
					d.offline.pendingSeconds = math.min(d.offline.pendingSeconds + seconds, capSeconds)
					if E.noteOffline ~= nil then
						E.noteOffline(s, ctx, coins, away)
					end
				end
			else
				local coins, seconds = L.Income.offline(E.incomePerSecond(s, ctx.now), away, Config.Economy)
				if coins > 0 then
					d.offline.pendingCoins += coins
					d.offline.pendingSeconds = math.min(d.offline.pendingSeconds + seconds, Config.Economy.offlineCapSeconds)
				end
			end
		end
	end

	-- The player's current offline rules: { rate, capSeconds } (for the pen board chip and the welcome-back card).
	function E.offlineRules(s: Dict, now: number): Dict
		if not pass4 then
			return { rate = Config.Economy.offlineRate, capSeconds = Config.Economy.offlineCapSeconds }
		end
		local tier = E.streakTier(s, now)
		local _, _, capSeconds, rate = D4.offlineCoins(Retention, 0, 0, tree(s, "OfflineRate"), tree(s, "OfflineHours"),
			streakHours(s, tier), s.data.highestStage)
		return { rate = rate, capSeconds = capSeconds }
	end

	-- Pity due where the player stands (their current stage, else their highest): "Legendary" when the
	-- island band's threshold of tames without one is reached, else nil. Never in a band whose ceiling is lower.
	function E.pityDue(s: Dict): string?
		local d = s.data
		local stage = (if s.currentStage ~= nil then Config.StageById[s.currentStage] else nil) or Config.Stages[math.clamp(d.highestStage, 1, stageCount)]
		if not pass4 then
			return if d.pity.sinceLegendary >= Config.Economy.pity.legendaryEvery then "Legendary" else nil
		end
		local every = L.Rolls.pityThreshold(Config.Rarities, Tables, stage.island, stage.index, "Legendary")
		return if every > 0 and d.pity.sinceLegendary >= every then "Legendary" else nil
	end

	function E.claimOffline(s: Dict, ctx: Dict): ActionResult
		local o = s.data.offline
		if o.pendingCoins <= 0 then
			return fail("NotReady")
		end
		local coins, seconds = o.pendingCoins, o.pendingSeconds
		o.pendingCoins, o.pendingSeconds = 0, 0
		touch(s, "offline")
		E.addCoins(s, ctx, coins, "Offline")
		emit(s, "OfflineEarningsClaimed", { coins = coins, seconds = seconds })
		return ok({ coins = coins, seconds = seconds })
	end

	function E.claimIndexReward(s: Dict, ctx: Dict, islandId: string): ActionResult
		local island = Config.IslandById[islandId]
		if not island or #L.IndexSets.members(Config.Creatures, islandId) == 0 then
			return fail("Invalid")
		end
		if s.data.indexRewards[islandId] then
			return fail("AlreadyClaimed")
		end
		if not L.IndexSets.isComplete(Config.Creatures, islandId, s.data.index) then
			return fail("NotReady")
		end
		s.data.indexRewards[islandId] = true
		touch(s, "indexRewards")
		emit(s, "IndexRewardClaimed", { islandId = islandId })
		return ok({ islandId = islandId, boost = Config.Economy.indexSetBoost })
	end

	local function perkDef(perkId: string): Dict?
		for _, p in rebirthCfg.perks or {} do
			if p.id == perkId then
				return p
			end
		end
		return nil
	end

	local function perkMaxed(s: Dict, p: Dict): boolean
		local levels = s.data.rebirthPerks
		return type(levels) == "table" and (levels[p.id] or 0) >= p.maxLevel
	end

	-- The perk a rebirth levels: the one asked for (Invalid if unknown, MaxLevel if maxed), else defaultPerk,
	-- else the first perk not yet maxed, else none (every perk maxed: the rebirth still goes through).
	local function choosePerk(s: Dict, perkId: any): (string?, string?)
		if perkId ~= nil then
			local p = if type(perkId) == "string" then perkDef(perkId) else nil
			if p == nil then
				return nil, "Invalid"
			end
			if perkMaxed(s, p) then
				return nil, "MaxLevel"
			end
			return p.id, nil
		end
		local def = perkDef(rebirthCfg.defaultPerk or "")
		if def and not perkMaxed(s, def) then
			return def.id, nil
		end
		for _, p in rebirthCfg.perks or {} do
			if not perkMaxed(s, p) then
				return p.id, nil
			end
		end
		return nil, nil
	end

	-- What the rebirth stand shows: cost, multiplier now and after, perk levels and whether it is open.
	function E.rebirthInfo(s: Dict): Dict
		local d = s.data
		local perks = {}
		for _, p in rebirthCfg.perks or {} do
			table.insert(perks, { id = p.id, level = (d.rebirthPerks or {})[p.id] or 0, maxLevel = p.maxLevel, perLevel = p.perLevel })
		end
		return {
			rebirths = d.rebirths,
			cost = L.Costs.rebirthCost(Config.Economy, d.rebirths),
			open = d.highestStage >= rebirthCfg.minHighestStage,
			multiplier = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths),
			nextMultiplier = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths + 1),
			perks = perks,
			defaultPerk = rebirthCfg.defaultPerk,
			keepUpgrades = rebirthCfg.keepUpgrades,
		}
	end

	-- Rebirth opens at highestStage >= Economy.rebirth.minHighestStage (40) and resets coins and upgrade levels
	-- ONLY (PlayerData.resetForRebirth): stages, waypoints, chests, pen, index and pets are kept (Cameron, 11 Dec).
	-- 12 Dec: upgrades in Economy.rebirth.keepUpgrades (Pen Space) keep their level, so the pen never drops below
	-- the creatures in it; income x multiplierGrowth; one perk levels up (perkId, or the default).
	function E.rebirth(s: Dict, ctx: Dict, perkId: any): ActionResult
		local d = s.data
		if d.highestStage < rebirthCfg.minHighestStage then
			return fail("Locked")
		end
		local perk, perkErr = choosePerk(s, perkId)
		if perkErr then
			return fail(perkErr)
		end
		local cost = L.Costs.rebirthCost(Config.Economy, d.rebirths)
		if d.coins < cost then
			return fail("NotEnoughCoins")
		end
		local before = d.coins
		local kept: { [string]: number } = {}
		for _, id in rebirthCfg.keepUpgrades or {} do
			kept[id] = d.upgrades[id]
		end
		for _, path in PlayerData.resetForRebirth(d, Config.Economy.startCoins) do
			touch(s, path)
		end
		for id, level in kept do
			d.upgrades[id] = level
		end
		d.rebirths += 1
		touch(s, "rebirths")
		if perk then
			if type(d.rebirthPerks) ~= "table" then
				d.rebirthPerks = {}
			end
			d.rebirthPerks[perk] = (d.rebirthPerks[perk] or 0) + 1
			touch(s, "rebirthPerks")
		end
		emit(s, "CoinsChanged", { coins = d.coins, delta = d.coins - before, reason = "Rebirth" })
		local mult = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths)
		emit(s, "Rebirth", { rebirths = d.rebirths, multiplier = mult, perkId = perk })
		return ok({ rebirths = d.rebirths, multiplier = mult, perkId = perk, perkLevel = if perk then d.rebirthPerks[perk] else nil })
	end

	-- 12 Dec quests: claim a finished quest (the ClaimQuest remote and DataService.claimQuest).
	function E.claimQuest(s: Dict, ctx: Dict, questId: any): ActionResult
		if Q == nil then
			return fail("Invalid")
		end
		local res = Q.claim(s, ctx, questId)
		if pass4 and res.ok and type(res.data) == "table" then
			-- Player XP by tier (Progression.questXp) x the island the player has reached.
			res.data.playerXp = xp(s, ctx, (Progression.questXp[res.data.tier] or 0) * islandXp(hereIsland(s)), "Quest")
		end
		return res
	end

	-- 12 Dec analytics firsts: true the first time ever for this key (saved in data.firsts, never sent to the
	-- client). AnalyticsService logs each retention-funnel step once through it.
	function E.markFirst(s: Dict, key: any): boolean
		if type(key) ~= "string" or #key == 0 or #key > 40 then
			return false
		end
		local firsts = s.data.firsts
		if type(firsts) ~= "table" then
			firsts = {}
			s.data.firsts = firsts
		end
		if firsts[key] == true then
			return false
		end
		firsts[key] = true
		return true
	end

	-- Onboarding only: the step machine's place (PlayerData.onboarding). The step never moves back and a
	-- finished flow never reopens.
	function E.setOnboarding(s: Dict, step: any, done: any): boolean
		local ob = s.data.onboarding
		if type(step) ~= "number" or step ~= step or step < 1 or step > 1000 then
			return false
		end
		local newStep = math.max(ob.step, math.floor(step))
		local newDone = ob.done or done == true
		if newStep ~= ob.step or newDone ~= ob.done then
			ob.step, ob.done = newStep, newDone
			touch(s, "onboarding")
		end
		return true
	end

	function E.setSetting(s: Dict, key: string, value: boolean)
		if SETTINGS[key] == true and type(value) == "boolean" then
			s.data.settings[key] = value
			-- UI size is one choice of three: turning one flag on turns the other off
			if value and key == "uiSmall" then
				s.data.settings.uiLarge = false
			elseif value and key == "uiLarge" then
				s.data.settings.uiSmall = false
			end
			touch(s, "settings")
		end
	end

	-- Pass 9 audio (PlayerData pass 9, additive): one of the four volume levels, snapped to quarters.
	function E.setVolume(s: Dict, key: string, value: number)
		if table.find(PlayerData.VOLUME_KEYS, key) and type(value) == "number" then
			local v = PlayerData.cleanVolume(value)
			if s.data.settings[key] ~= v then
				s.data.settings[key] = v
				touch(s, "settings")
			end
		end
	end

	------------------------------------------------------------------ dev (Studio only, gated by the runtime)
	-- Resets a profile in place to a brand-new one (keeps the table identity other roles may hold).
	function E.devReset(s: Dict, now: number)
		local fresh = PlayerData.default(now)
		for k in s.data do
			s.data[k] = nil
		end
		for k, v in fresh do
			s.data[k] = v
		end
		-- Every path a v2 client mirrors, so stage progress and pets reset on screen too.
		for _, path in {
			"coins", "rebirths", "upgrades", "islands", "indexRewards", "stages", "stageVisited", "chests", "bonusChests",
			"highestStage", "lastStage", "pets", "pen", "index", "pity", "daily", "boosts", "offline", "stats",
			"settings", "petBuffs", "rebirthPerks", "indexMilestone", "quests",
			-- pass 4
			"copies", "level", "xp", "tree", "bonusPoints", "milestones", "rush", "weekly", "onboarding", "unlockSeen",
			"unlockBaseline", "pods", "lastOnlineAt", "stamps",
			-- pass 9 (QA pass 9, v144: the blaster state stayed stale on the client after a reset)
			"achievements", "title", "alphasTamed", "spin", "bonuses", "hatch", "nest", "blasters", "luck", "passes", "store",
		} do
			touch(s, path)
		end
		s.petBuffs = { Paint = 0, Coins = 0, Luck = 0, Speed = 0, Reach = 0 }
		s.treeStats = {}
		-- pass 11 QA3: a reset run starts at level 1 with no XP: gains and level-ups queued before the reset are dropped,
		-- so a batched XpGained / LevelUp cannot put the old level back on screen
		local q = s.queue :: any
		if type(q) == "table" then
			if type(q.xp) == "table" then
				q.xp = {}
			end
			if type(q.levelUps) == "table" then
				q.levelUps = {}
			end
		end
		s.xpPending = nil
		s.data.level, s.data.xp, s.data.bonusPoints = 1, 0, 0
		s.currentStage = nil
		s.shopRestockId = -1
		if E.refreshPasses ~= nil then
			E.refreshPasses(s) -- robux12: the animals of passes they still own come straight back
		end
		emit(s, "CoinsChanged", { coins = 0, delta = 0, reason = "Rebirth" })
	end

	-- Dev: opens every stage up to the target (a StageId, or an IslandId = through that island's stage 1), free.
	-- Earlier stages open too so the order rule holds. Returns false for an unknown target.
	function E.devUnlock(s: Dict, target: string): boolean
		local stage = Config.StageById[target] or Config.StageById[target .. "_01"]
		if not stage then
			return false
		end
		local d = s.data
		for _, st in Config.Stages do
			if st.order <= stage.order and d.stages[st.id] ~= true then
				d.stages[st.id] = true
			end
		end
		d.highestStage = math.max(d.highestStage, stage.order)
		touch(s, "stages")
		touch(s, "highestStage")
		E.syncPetSlots(s, true)
		local before: { [string]: boolean } = table.clone(d.islands)
		E.syncIslands(s)
		for id in d.islands do
			if before[id] ~= true and id ~= "Home" then
				emit(s, "IslandUnlocked", { islandId = id, cost = 0 })
			end
		end
		return true
	end

	------------------------------------------------------------------ commerce hooks
	function E.setPass(s: Dict, productId: string, owned: boolean)
		local p = Config.ProductById[productId]
		if not p or p.kind ~= "Pass" then
			return
		end
		if E.setPassState ~= nil then
			E.setPassState(s, productId, owned, owned) -- robux12: gifts, The Full Paintbox and trials are worked out there
			return
		end
		s.passes[productId] = if owned then true else nil
		touch(s, "passes")
	end

	-- false if this purchase id was already processed. Keeps the newest PlayerData.RECEIPTS_KEPT receipts.
	function E.markReceipt(s: Dict, ctx: Dict, purchaseId: string): boolean
		local r = s.data.receipts
		if r[purchaseId] ~= nil then
			return false
		end
		r[purchaseId] = ctx.now
		local count, oldestId, oldest = 0, nil, math.huge
		for id, at in r do
			count += 1
			if at < oldest then
				oldestId, oldest = id, at
			end
		end
		if count > PlayerData.RECEIPTS_KEPT and oldestId ~= nil and oldestId ~= purchaseId then
			r[oldestId] = nil
		end
		return true
	end

	------------------------------------------------------------------ pass 4
	if deps.Pass4 ~= nil and L.Design4 ~= nil and Config.Progression ~= nil then
		-- A free pod of an island: eggId, or nil for the island the player has reached (level-up pods).
		local function rollIslandPod(s: Dict, ctx: Dict, eggId: string?): (string?, Dict?)
			local id = eggId
			if id == nil then
				local here = Config.Stages[math.clamp(s.data.highestStage, 1, stageCount)]
				for _, egg in Config.Eggs.Eggs do
					if egg.island == here.island and egg.minRarity == nil then
						id = egg.id
						break
					end
				end
			end
			local egg = if id ~= nil then Config.EggById[id] else nil
			if egg == nil then
				return nil, nil
			end
			local input = rollEgg(s, ctx, egg.island, egg.luckBonus, egg.minRarity, nil)
			if input == nil then
				return nil, nil
			end
			return id, E.grantTame(s, ctx, input)
		end
		if deps.StoreRules ~= nil and Config.Store ~= nil then
			deps.StoreRules.install(E, { Config = Config, Logic = L, PlayerData = PlayerData, touch = touch, emit = emit, notify = notify })
		end
		if deps.LuckTier ~= nil and Config.LuckTiers ~= nil then
			deps.LuckTier.install(E, { Config = Config, Logic = L, touch = touch, spend = spend, tree = tree })
		end
		deps.Pass4.install(E, {
			Config = Config, Logic = L, touch = touch, emit = emit, notify = notify, spend = spend,
			rollIslandPod = rollIslandPod,
			onPetLevels = function(s: Dict, count: number)
				if Q then
					Q.onPetLevels(s, count)
				end
			end,
		})
	end

	return E
end

return Engine
