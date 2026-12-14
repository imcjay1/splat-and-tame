--!strict
-- Pass 4 rules for one player's save (docs/pass4_design.md): player XP and levels, skill points, the stat
-- tree's saved ranks, copies, pet progress, generic spend and reward calls, milestones and the read-only
-- profile view. PURE like Engine (no Roblox globals, no requires): Engine.create installs these onto E and
-- DataService wraps each one for the other roles (Contracts/Services.DataService, section 10 of the design).
--
-- Tree stats reach the rules through session.treeStats (a plain { [stat]: number } the runtime refreshes from
-- StatTreeService on load and on Events TreeStatsChanged), so nothing here depends on another role's module.

type Dict = { [string]: any }

local Pass4 = {}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

-- host: { Config, Logic, touch, emit, notify, spend, rollIslandPod }
function Pass4.install(E: Dict, host: Dict)
	local Config, L = host.Config, host.Logic
	local touch, emit, notify, spend = host.touch, host.emit, host.notify, host.spend
	local D4 = L.Design4
	local Progression, Tree, PetPower = Config.Progression, Config.StatTree, Config.PetPower
	local nodeById: { [string]: Dict } = {}
	for _, n in Tree.nodes do
		nodeById[n.id] = n
	end

	------------------------------------------------------------------ tree stats
	-- The stat tree's totals are DERIVED from the saved ranks (Design4.treeStats on data.tree.ranks), the same
	-- function StatTreeService uses, so Economy never waits for, or trusts, a hand-over. The result is cached
	-- on the session and rebuilt whenever the ranks change.
	function E.refreshTreeStats(s: Dict)
		s.treeStats = D4.treeStats(Tree, s.data.tree.ranks)
		s.treeStatsFor = s.data.tree.ranks
		-- Coins, the pet boost and luck all move with the tree.
		if E.refreshPetBuffs ~= nil then
			E.refreshPetBuffs(s)
		end
		touch(s, "tree")
	end

	-- A summed Config.StatTree stat for this player (0 when no rank feeds it).
	function E.treeStat(s: Dict, stat: string): number
		if s.treeStatsFor ~= s.data.tree.ranks then
			-- First read of the session, or the ranks table was replaced: rebuild without marking anything dirty.
			s.treeStats = D4.treeStats(Tree, s.data.tree.ranks)
			s.treeStatsFor = s.data.tree.ranks
		end
		local v = s.treeStats[stat]
		return if finite(v) and v > 0 then v else 0
	end

	-- Kept for the runtime's TreeStatsChanged listener: the tree changed, re-derive (the payload is not trusted).
	function E.setTreeStats(s: Dict, _stats: any)
		E.refreshTreeStats(s)
	end

	------------------------------------------------------------------ player level and points
	function E.level(s: Dict): (number, number, number)
		local d = s.data
		return d.level, d.xp, D4.xpToNext(Progression, d.level)
	end

	function E.points(s: Dict): (number, number, number)
		local d = s.data
		local total = D4.pointsTotal(Progression, d.level, d.rebirths, d.bonusPoints)
		local spent = D4.pointsSpent(Tree, d.tree.ranks)
		return total, spent, math.max(0, total - spent)
	end

	-- Level rewards (Progression.levelRewards): every 5th level a free pod of the island the player has
	-- reached, every 10th a luck boost on top. Returns the reward rows for the LevelUp remote.
	local function levelRewards(s: Dict, ctx: Dict, level: number): { Dict }
		local out: { Dict } = {}
		local rewards = Progression.levelRewards
		if rewards == nil then
			return out
		end
		if level % 5 == 0 and rewards.every5 ~= nil and host.rollIslandPod ~= nil then
			local eggId, tame = host.rollIslandPod(s, ctx)
			if tame ~= nil then
				table.insert(out, { kind = "Egg", eggId = eggId })
				table.insert(s.queue.tames, tame)
			end
		end
		if level % 10 == 0 and rewards.every10 ~= nil then
			E.addBoost(s, ctx, "Luck", rewards.every10.minutes * 60)
			table.insert(out, { kind = "LuckBoost", minutes = rewards.every10.minutes })
		end
		return out
	end

	-- Player XP. `amount` is the source's number BEFORE the tree's PlayerXp bonus (callers pass the Config
	-- value, times the island multiplier where the design says so); the bonus is applied here, once.
	-- Returns { amount (what was added), level, xp, levelsGained }.
	function E.addPlayerXp(s: Dict, ctx: Dict, amount: any, reason: any): Dict
		local d = s.data
		if not finite(amount) or amount <= 0 then
			return { amount = 0, level = d.level, xp = d.xp, levelsGained = 0 }
		end
		local why = if type(reason) == "string" and #reason > 0 and #reason <= 24 then reason else "Other"
		local gain = math.floor(amount * (1 + E.treeStat(s, "PlayerXp")) + 0.5)
		if gain <= 0 or d.level >= Progression.levelCap then
			return { amount = 0, level = d.level, xp = d.xp, levelsGained = 0 }
		end
		local before = d.level
		local level, xp, gained = D4.addXp(Progression, d.level, d.xp, gain)
		d.level, d.xp = level, xp
		touch(s, "xp")
		table.insert(s.queue.xp, { amount = gain, reason = why })
		emit(s, "PlayerXpGained", { amount = gain, reason = why, level = level })
		if gained > 0 then
			touch(s, "level")
			for l = before + 1, level do
				local rewards = levelRewards(s, ctx, l)
				-- Points as they stood at THIS level, so three levels in one gain read 1, 2, 3.
				local left = math.max(0, D4.pointsTotal(Progression, l, d.rebirths, d.bonusPoints) - D4.pointsSpent(Tree, d.tree.ranks))
				table.insert(s.queue.levelUps, { level = l, points = left, rewards = rewards })
				emit(s, "PlayerLevelUp", { level = l, points = left })
			end
		end
		return { amount = gain, level = level, xp = xp, levelsGained = gained }
	end

	-- Summit and weekly-chest points (level and rebirth points are derived, never stored).
	function E.addBonusPoints(s: Dict, n: any): number
		local d = s.data
		if finite(n) and n >= 1 then
			d.bonusPoints = math.min(1000, d.bonusPoints + math.floor(n))
			touch(s, "bonusPoints")
		end
		return d.bonusPoints
	end

	------------------------------------------------------------------ stat tree ranks
	-- Only known nodes with whole ranks 1..maxRank survive; nil when the set costs more points than the
	-- player holds (the stat tree owns the buy rules; this is the save's own last line of defence).
	local function cleanRanks(s: Dict, ranks: any): { [string]: number }?
		if type(ranks) ~= "table" then
			return nil
		end
		local out: { [string]: number } = {}
		for id, rank in ranks do
			local node = if type(id) == "string" then nodeById[id] else nil
			if node == nil or not finite(rank) or rank ~= math.floor(rank) or rank < 0 or rank > node.maxRank then
				return nil
			end
			if rank >= 1 then
				out[id] = rank
			end
		end
		local d = s.data
		if D4.pointsSpent(Tree, out) > D4.pointsTotal(Progression, d.level, d.rebirths, d.bonusPoints) then
			return nil
		end
		return out
	end

	-- Stat tree only. Replaces the saved ranks (a buy passes the old set plus one rank, a respec passes {}).
	-- meta (optional): { respecs, lastRespecAt } for a respec. Returns false and changes nothing when invalid.
	function E.setTreeRanks(s: Dict, ranks: any, meta: any): boolean
		local clean = cleanRanks(s, ranks)
		if clean == nil then
			return false
		end
		local tree = s.data.tree
		tree.ranks = clean
		E.refreshTreeStats(s)
		if type(meta) == "table" then
			if finite(meta.respecs) and meta.respecs >= tree.respecs then
				tree.respecs = math.floor(meta.respecs)
			end
			if finite(meta.lastRespecAt) and meta.lastRespecAt >= 0 then
				tree.lastRespecAt = math.floor(meta.lastRespecAt)
			end
		end
		touch(s, "tree")
		return true
	end

	-- One rank of one node, by the shared rule (Design4.canBuyNode). Codes: Invalid, MaxLevel,
	-- NotEnoughPoints, Locked (data.reason Requires | Level | Stage).
	function E.spendPoints(s: Dict, nodeId: any): Dict
		if type(nodeId) ~= "string" then
			return { ok = false, code = "Invalid" }
		end
		local d = s.data
		local _, _, left = E.points(s)
		local can, reason = D4.canBuyNode(Tree, d.tree.ranks, nodeId, d.level, d.highestStage, left)
		if not can then
			local code = if reason == "Invalid" then "Invalid" elseif reason == "MaxLevel" then "MaxLevel"
				elseif reason == "Points" then "NotEnoughPoints" else "Locked"
			return { ok = false, code = code, data = { reason = reason } }
		end
		local node = nodeById[nodeId]
		local rank = (d.tree.ranks[nodeId] or 0) + 1
		d.tree.ranks[nodeId] = rank
		E.refreshTreeStats(s)
		return { ok = true, code = "Ok", data = { nodeId = nodeId, rank = rank, pointsLeft = left - node.cost } }
	end

	------------------------------------------------------------------ copies
	function E.copiesOf(s: Dict, creatureId: string): number
		return s.data.copies[creatureId] or 0
	end

	-- Adds n copies of a species (cap PetPower.copiesCap). Returns the new count; unknown ids and bad
	-- amounts change nothing.
	function E.addCopies(s: Dict, creatureId: any, n: any): number
		local d = s.data
		if type(creatureId) ~= "string" or Config.CreatureById[creatureId] == nil then
			return 0
		end
		local have = d.copies[creatureId] or 0
		if not finite(n) or n < 1 then
			return have
		end
		local now = math.min(PetPower.copiesCap, have + math.floor(n))
		if now ~= have then
			d.copies[creatureId] = now
			touch(s, "copies")
			emit(s, "CopiesChanged", { creatureId = creatureId, copies = now, delta = now - have })
		end
		return now
	end

	-- All or nothing: every species in the map must hold its amount.
	function E.spendCopies(s: Dict, map: any): boolean
		if type(map) ~= "table" then
			return false
		end
		local d = s.data
		local any = false
		for creatureId, n in map do
			if type(creatureId) ~= "string" or not finite(n) or n < 0 or n ~= math.floor(n) then
				return false
			end
			if (d.copies[creatureId] or 0) < n then
				return false
			end
			any = any or n > 0
		end
		if not any then
			return true
		end
		for creatureId, n in map do
			if n > 0 then
				local left = (d.copies[creatureId] or 0) - n
				d.copies[creatureId] = if left > 0 then left else nil
				emit(s, "CopiesChanged", { creatureId = creatureId, copies = left, delta = -n })
			end
		end
		touch(s, "copies")
		return true
	end

	------------------------------------------------------------------ pet progress
	local function findOwned(s: Dict, uid: any): Dict?
		for _, o in s.data.pen do
			if o.uid == uid then
				return o
			end
		end
		return nil
	end

	-- Pets server only (it has already checked XP, copies and coins). Writes the pet's level, stars and
	-- finish, each validated against Config: star 0..maxStar and never down, level 1..cap for the new star
	-- and never down, finish a known id. Returns false and changes nothing when any field is invalid.
	function E.setPetProgress(s: Dict, uid: any, fields: any): boolean
		local owned = findOwned(s, uid)
		if owned == nil or type(fields) ~= "table" then
			return false
		end
		local star, level, finish = owned.star or 0, owned.petLevel or 1, owned.finish
		if fields.star ~= nil then
			if not finite(fields.star) or fields.star ~= math.floor(fields.star) or fields.star < star or fields.star > PetPower.maxStar then
				return false
			end
			star = fields.star
		end
		if fields.petLevel ~= nil then
			local cap = D4.petLevelCap(PetPower, owned.rarity, star)
			if not finite(fields.petLevel) or fields.petLevel ~= math.floor(fields.petLevel) or fields.petLevel < level or fields.petLevel > cap then
				return false
			end
			level = fields.petLevel
		end
		if fields.finish ~= nil then
			if type(fields.finish) ~= "string" or Config.FinishById[fields.finish] == nil then
				return false
			end
			finish = fields.finish
		end
		local finishChanged = finish ~= owned.finish
		local levelsGained = level - (owned.petLevel or 1)
		owned.star, owned.petLevel, owned.finish = star, level, finish
		if levelsGained > 0 and host.onPetLevels ~= nil then
			host.onPetLevels(s, levelsGained) -- the "level a pet" quest counts bought levels
		end
		touch(s, "pen")
		if finishChanged then
			-- A fused Shiny or Gold counts as that variant found (Index, the shiny and gold sets).
			local entry = s.data.index[owned.creatureId]
			if entry ~= nil and entry.finishes[finish] ~= true then
				entry.finishes[finish] = true
				touch(s, "index")
			end
		end
		if E.refreshPetBuffs ~= nil then
			E.refreshPetBuffs(s)
		end
		return true
	end

	------------------------------------------------------------------ spend and rewards
	-- Takes coins if the player holds them. reason is a CoinReason sink (PetUpgrade, Fuse, Respec...).
	function E.trySpend(s: Dict, coins: any, reason: any): boolean
		if not finite(coins) or coins < 0 or type(reason) ~= "string" then
			return false
		end
		if coins == 0 then
			return true
		end
		if s.data.coins < coins then
			return false
		end
		spend(s, coins, reason)
		return true
	end

	-- One reward bundle from another role (milestones, rush and weekly quests, summit, streak):
	--   coins        added with `reason` as the CoinReason (the tree's RewardCoins bonus is NOT applied here: the
	--                caller prices the reward)
	--   xp           player XP, before the tree bonus (see addPlayerXp)
	--   luckMinutes  a luck boost
	--   points       bonus skill points
	--   pod          "Shiny" (the next pod tames a Shiny), "GoldChance" (the next pod rolls Gold at
	--                Retention.weekly.chest.goldOneIn), "CurrentIsland" (a free pod now) or an egg id (a free pod now)
	-- Returns what was given: { coins?, xp?, level?, levelsGained?, luckMinutes?, points?, pod?, tame? }.
	function E.grantBundle(s: Dict, ctx: Dict, reward: any, reason: any): Dict
		local got: Dict = {}
		if type(reward) ~= "table" then
			return got
		end
		local why = if type(reason) == "string" and #reason > 0 then reason else "Milestone"
		if finite(reward.coins) and reward.coins > 0 then
			local coins = math.floor(reward.coins)
			-- Pass 9 length (docs/economy9.md): gifts and spin slices are session rewards, so past Candy_10 they pay
			-- a falling share of the gate they were priced on (EconBudget.sessionShare). Never below 1 coin.
			if (why == "Gift" or why == "Spin") and L.EconBudget ~= nil and Config.EconBudget ~= nil then
				coins = math.max(1, math.floor(coins * L.EconBudget.sessionShare(Config.EconBudget, s.data.highestStage)))
			end
			E.addCoins(s, ctx, coins, why)
			got.coins = coins
		end
		if finite(reward.luckMinutes) and reward.luckMinutes > 0 then
			E.addBoost(s, ctx, "Luck", reward.luckMinutes * 60)
			got.luckMinutes = reward.luckMinutes
		end
		if finite(reward.points) and reward.points >= 1 then
			E.addBonusPoints(s, reward.points)
			got.points = math.floor(reward.points)
		end
		if type(reward.pod) == "string" then
			local pods = s.data.pods
			if reward.pod == "Shiny" then
				pods.shiny = math.min(1000, pods.shiny + 1)
				touch(s, "pods")
				got.pod = "Shiny"
			elseif reward.pod == "GoldChance" then
				pods.goldChance = math.min(1000, pods.goldChance + 1)
				touch(s, "pods")
				got.pod = "GoldChance"
			elseif host.rollIslandPod ~= nil then
				local eggId, tame = host.rollIslandPod(s, ctx, if reward.pod == "CurrentIsland" then nil else reward.pod)
				if tame ~= nil then
					got.pod, got.tame = eggId, tame
				end
			end
		end
		-- XP last, so a level-up it causes sees the points above.
		if finite(reward.xp) and reward.xp > 0 then
			local res = E.addPlayerXp(s, ctx, reward.xp, why)
			got.xp, got.level, got.levelsGained = res.amount, res.level, res.levelsGained
		end
		return got
	end

	-- True the first time for this id ("<track>:<threshold>", e.g. "tames:100"); the caller then pays.
	function E.markMilestone(s: Dict, id: any): boolean
		if type(id) ~= "string" or #id == 0 or #id > 40 then
			return false
		end
		local m = s.data.milestones
		if m[id] == true then
			return false
		end
		m[id] = true
		touch(s, "milestones")
		return true
	end

	------------------------------------------------------------------ read-only view
	-- A deep copy of the save plus the numbers other services keep asking for. Safe to keep or change.
	function E.profileView(s: Dict, ctx: Dict): Dict
		local view = deepCopy(s.data)
		local total, spent, left = E.points(s)
		local level, xp, xpToNext = E.level(s)
		view.derived = {
			level = level, xp = xp, xpToNext = xpToNext,
			points = { total = total, spent = spent, left = left },
			incomePerSecond = E.incomePerSecond(s, ctx.now),
			penCapacity = E.penCapacity(s),
			luck = E.luck(s, ctx),
			petBuffs = E.getPetBuffs(s),
			passes = table.clone(s.passes),
			currentStage = s.currentStage,
			treeStats = table.clone(s.treeStats or {}),
		}
		return view
	end
end

return Pass4
