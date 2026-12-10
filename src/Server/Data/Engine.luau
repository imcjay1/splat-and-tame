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
export type Deps = { Config: any, Logic: any, PlayerData: any }
export type ActionResult = { ok: boolean, code: string, data: any? }

local Engine = {}

Engine.Funnel = {
	FirstShot = 3, FirstHit = 4, FirstTame = 5, FirstIncome = 6, ThirdTame = 8, FirstUpgrade = 9,
	SecondIslandUnlocked = 10, FiveMinutesPlayed = 11, PenFull = 12, FirstFlockTame = 13, TenMinutesPlayed = 14,
}

local SETTINGS: { [string]: boolean } = { lowEffects = true, music = true, sfx = true, skipCinematics = true, reducedMotion = true }
local BOOST_FIELD: { [string]: string } = { Luck = "luckUntil", DoubleCoins = "doubleCoinsUntil", Invite = "inviteUntil" }
local LEGENDARY_RANK = 5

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
		queue = { dirty = {}, events = {}, notifies = {}, funnel = {} },
		sessionSeconds = 0,
		shopRestockId = -1,
	}
end

function Engine.create(deps: Deps)
	local Config, L, PlayerData = deps.Config, deps.Logic, deps.PlayerData
	local E = {}

	local function touch(s: Dict, path: string)
		s.queue.dirty[path] = true
	end
	local function emit(s: Dict, name: string, payload: Dict)
		table.insert(s.queue.events, { name = name, payload = payload })
	end
	local function notify(s: Dict, key: string, params: Dict?)
		table.insert(s.queue.notifies, { key = key, params = params })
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
		return L.Costs.penCapacity(Config.UpgradeById.PenSpace, level, s.passes.BiggerPen == true)
	end

	function E.multipliers(s: Dict, now: number): Dict
		local d = s.data
		return {
			rebirth = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths),
			doubleCoins = s.passes.DoubleCoins == true,
			invite = d.boosts.inviteUntil > now,
			indexBoost = L.IndexSets.totalBoost(d.indexRewards, Config.Economy.indexSetBoost),
		}
	end

	function E.incomePerSecond(s: Dict, now: number): number
		return L.Income.total(s.data.pen, Config.CreatureById, Config.FinishById, E.multipliers(s, now))
	end

	function E.luck(s: Dict, ctx: Dict, extra: number?): number
		return L.Luck.compute({
			vip = s.passes.VIP == true,
			luckBoost = s.data.boosts.luckUntil > ctx.now,
			paintStorm = ctx.paintStorm == true,
			extra = extra,
		}, Config.Economy)
	end

	-- Income an owned creature adds to the pen right now (with all multipliers).
	local function contribution(s: Dict, owned: Dict, now: number): number
		return L.Income.total({ owned }, Config.CreatureById, Config.FinishById, E.multipliers(s, now))
	end

	function E.clientState(s: Dict, now: number): Dict
		return PlayerData.toClientState(s.data, E.incomePerSecond(s, now), E.penCapacity(s), s.passes)
	end

	-- Turns the dirty set into StatePatch entries {path, value} and clears it.
	function E.takePatches(s: Dict, now: number): { Dict }
		local dirty = s.queue.dirty
		if next(dirty) == nil then
			return {}
		end
		local cs = E.clientState(s, now)
		if dirty.pen or dirty.upgrades or dirty.rebirths or dirty.boosts or dirty.indexRewards or dirty.passes then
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
		local income = E.incomePerSecond(s, ctx.now)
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

	------------------------------------------------------------------ islands
	function E.isIslandUnlocked(s: Dict, islandId: string): boolean
		return s.data.islands[islandId] == true
	end

	-- What stands between the player and an island, for the unlock handler and the gates.
	function E.islandStatus(s: Dict, islandId: string): Dict?
		local island = Config.IslandById[islandId]
		if not island then
			return nil
		end
		local d, u = s.data, island.unlock
		local prev: Dict? = nil
		for _, other in Config.Islands do
			if other.order == island.order - 1 then
				prev = other
			end
		end
		local prevOk = prev == nil or prev.id == "Home" or d.islands[prev.id] == true
		local tamesOk = u.tames == nil or d.stats.tames >= u.tames
		local rangeOk = u.blasterRangeLevel == nil or (d.upgrades.BlasterRange or 1) >= u.blasterRangeLevel
		return {
			unlocked = d.islands[islandId] == true,
			requirementsMet = prevOk and tamesOk and rangeOk,
			coins = u.coins or 0,
			tames = u.tames,
			blasterRangeLevel = u.blasterRangeLevel,
		}
	end

	local function grantIsland(s: Dict, islandId: string, cost: number)
		s.data.islands[islandId] = true
		touch(s, "islands")
		emit(s, "IslandUnlocked", { islandId = islandId, cost = cost })
		notify(s, "IslandUnlocked", { islandId = islandId })
		local island = Config.IslandById[islandId]
		if island.order >= 2 then
			E.funnel(s, Engine.Funnel.SecondIslandUnlocked)
		end
	end

	-- Islands that cost no coins open by themselves the moment their requirements are met.
	function E.autoUnlock(s: Dict)
		for _, island in Config.Islands do
			if not s.data.islands[island.id] and (island.unlock.coins or 0) == 0 and island.id ~= "Home" then
				local st = E.islandStatus(s, island.id)
				if st and st.requirementsMet then
					grantIsland(s, island.id, 0)
				end
			end
		end
	end

	function E.unlockIsland(s: Dict, ctx: Dict, islandId: string): ActionResult
		local st = E.islandStatus(s, islandId)
		if not st or islandId == "Home" or st.unlocked then
			return fail("Invalid")
		end
		if not st.requirementsMet then
			return fail("Locked")
		end
		if s.data.coins < st.coins then
			return fail("NotEnoughCoins")
		end
		if st.coins > 0 then
			spend(s, st.coins, "IslandUnlock")
		end
		grantIsland(s, islandId, st.coins)
		return ok({ islandId = islandId, coins = s.data.coins })
	end

	------------------------------------------------------------------ upgrades
	function E.getUpgradeValue(s: Dict, upgradeId: string): number
		local u = Config.UpgradeById[upgradeId]
		if not u then
			error("Engine.getUpgradeValue: unknown upgrade " .. tostring(upgradeId))
		end
		return L.Costs.upgradeValue(u, s.data.upgrades[upgradeId] or 1)
	end

	function E.buyUpgrade(s: Dict, ctx: Dict, upgradeId: string): ActionResult
		local u = Config.UpgradeById[upgradeId]
		if not u then
			return fail("Invalid")
		end
		local level = s.data.upgrades[upgradeId] or 1
		if level >= u.maxLevel then
			return fail("MaxLevel")
		end
		local cost = L.Costs.upgradeCost(u, level + 1)
		if s.data.coins < cost then
			return fail("NotEnoughCoins")
		end
		spend(s, cost, "Upgrade")
		s.data.upgrades[upgradeId] = level + 1
		touch(s, "upgrades")
		emit(s, "UpgradeBought", { upgradeId = upgradeId, newLevel = level + 1, cost = cost })
		E.funnel(s, Engine.Funnel.FirstUpgrade)
		return ok({ upgradeId = upgradeId, newLevel = level + 1, coins = s.data.coins })
	end

	------------------------------------------------------------------ tames
	function E.grantTame(s: Dict, ctx: Dict, input: Dict): Dict
		local creature = Config.CreatureById[input.creatureId]
		assert(creature, "grantTame: unknown creatureId " .. tostring(input.creatureId))
		assert(Config.RarityById[input.rarity], "grantTame: unknown rarity " .. tostring(input.rarity))
		assert(Config.FinishById[input.finish], "grantTame: unknown finish " .. tostring(input.finish))
		assert(Config.IslandById[input.islandId], "grantTame: unknown island " .. tostring(input.islandId))
		local d, now = s.data, ctx.now

		local owned = {
			uid = input.uid or ctx.nextUid(),
			creatureId = input.creatureId,
			rarity = input.rarity,
			finish = input.finish,
			tamedAt = now,
			islandId = input.islandId,
		}

		local entry = d.index[owned.creatureId]
		local isNew = entry == nil
		if not entry then
			entry = { count = 0, firstAt = now, finishes = {} }
			d.index[owned.creatureId] = entry
		end
		entry.count += 1
		entry.finishes[owned.finish] = true
		touch(s, "index")

		local rank = Config.RarityById[owned.rarity].rank
		if rank >= LEGENDARY_RANK then
			d.pity.sinceLegendary = 0
		else
			d.pity.sinceLegendary += 1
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
		local wasFull = #d.pen >= capacity
		local res = L.Pen.add(d.pen, owned, capacity, function(o: Dict): number
			return L.Income.ownedIncome(o, Config.CreatureById, Config.FinishById)
		end, Config.Economy.releaseValueSeconds)
		touch(s, "pen")

		if res.releaseCoins > 0 then
			-- Release pays on the multiplied income, matching the ReleaseCreature remote.
			local mult = E.multipliers(s, now)
			local m = mult.rebirth * (1 + mult.indexBoost) * (if mult.doubleCoins then 2 else 1) * (if mult.invite then 2 else 1)
			E.addCoins(s, ctx, res.releaseCoins * m, "Release")
		end
		if res.becameFull then
			E.funnel(s, Engine.Funnel.PenFull)
			emit(s, "PenFull", { capacity = capacity })
			notify(s, "PenFull", { capacity = capacity })
		elseif res.penFull or (res.released ~= nil and wasFull) then
			-- Pen was already full: tell the player once more that a creature was swapped or lost.
			notify(s, "PenFull", { capacity = capacity })
		end

		local result = {
			uid = owned.uid,
			creatureId = owned.creatureId,
			rarity = owned.rarity,
			finish = owned.finish,
			oddsOneIn = input.oddsOneIn,
			luckMultiplier = input.luck,
			isNewToIndex = isNew,
			penFull = res.penFull,
			incomePerSecond = if res.added then contribution(s, owned, now) else 0,
			source = input.source,
		}

		E.funnel(s, Engine.Funnel.FirstTame)
		if d.stats.tames >= 3 then
			E.funnel(s, Engine.Funnel.ThirdTame)
		end
		if input.source == "Flock" then
			E.funnel(s, Engine.Funnel.FirstFlockTame)
		end
		emit(s, "CreatureTamed", { result = result })
		E.autoUnlock(s)
		return result
	end

	function E.release(s: Dict, ctx: Dict, uid: string): ActionResult
		local owned = L.Pen.remove(s.data.pen, uid)
		if not owned then
			return fail("Invalid")
		end
		-- Value is taken at the moment of release, with current multipliers.
		local gained = math.floor(contribution(s, owned, ctx.now) * Config.Economy.releaseValueSeconds)
		touch(s, "pen")
		E.addCoins(s, ctx, gained, "Release")
		return ok({ uid = uid, coinsGained = gained })
	end

	------------------------------------------------------------------ egg shop
	function E.eggShopState(s: Dict, ctx: Dict): Dict
		local shop = Config.Eggs.Shop
		local rid = L.EggShop.restockId(ctx.now, shop)
		local d = s.data
		if d.eggShop.restockId ~= rid then
			d.eggShop = { restockId = rid, bought = {} }
		end
		local rng = L.Prng.new(L.Prng.seed(s.userId, rid))
		local slots = L.EggShop.build(shop, Config.Eggs.Eggs, Config.Islands, d.islands, rng)
		for _, slot in slots do
			slot.stock = math.max(0, slot.stock - (d.eggShop.bought[tostring(slot.slot)] or 0))
		end
		return { slots = slots, restockAt = (rid + 1) * shop.restockSeconds }
	end

	-- The wire form: no internal fields.
	function E.eggShopWire(state: Dict): Dict
		local out = {}
		for _, slot in state.slots do
			table.insert(out, { eggId = slot.eggId, stock = slot.stock, price = slot.price })
		end
		return { slots = out, restockAt = state.restockAt }
	end

	-- One egg roll: species from the pool island at/above minRarity, then the normal Mythic/Secret
	-- tame roll and the finish roll. Returns the grantTame input (without spending anything).
	local function rollEgg(s: Dict, ctx: Dict, poolIsland: string, luckBonus: number, minRarity: string?): Dict?
		local minRank = if minRarity then Config.RarityById[minRarity].rank else 1
		local avail = L.Rolls.availableRarities(Config.Rarities, Config.Creatures, poolIsland, minRank)
		if #avail == 0 then
			return nil
		end
		local luck = E.luck(s, ctx, luckBonus)
		local rarity = L.Rolls.pickSpawnRarity(Config.Rarities, avail, luck, ctx.rng)
		local creatureId = L.Rolls.pickSpecies(Config.Creatures, poolIsland, rarity, ctx.rng)
		local upgrade = L.Rolls.rollTameUpgrade(Config.Rarities, luck, ctx.rng)
		local islandId = poolIsland
		if upgrade then
			rarity = upgrade
			creatureId = L.Rolls.pickRareSpecies(Config.Creatures, upgrade, ctx.rng)
		end
		return {
			creatureId = creatureId,
			rarity = rarity,
			finish = L.Rolls.rollFinish(Config.Finishes, luck, ctx.rng),
			islandId = islandId,
			source = "Egg",
			oddsOneIn = L.Rolls.oddsOneIn(Config.Rarities, rarity, avail, luck),
			luck = luck,
		}
	end

	function E.buyEgg(s: Dict, ctx: Dict, slotIndex: number): ActionResult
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
		local input = rollEgg(s, ctx, slot.poolIsland, slot.luckBonus, slot.minRarity)
		if not input then
			return fail("Invalid")
		end
		spend(s, slot.price, "Egg")
		local key = tostring(slot.slot)
		s.data.eggShop.bought[key] = (s.data.eggShop.bought[key] or 0) + 1
		emit(s, "EggBought", { eggId = slot.eggId, price = slot.price })
		return ok(E.grantTame(s, ctx, input))
	end

	------------------------------------------------------------------ daily gift, offline, index, rebirth
	function E.dailyStatus(s: Dict, now: number): Dict
		return L.Daily.status(s.data.daily, L.Daily.dayOf(now))
	end

	function E.claimDaily(s: Dict, ctx: Dict): ActionResult
		local today = L.Daily.dayOf(ctx.now)
		local st = L.Daily.status(s.data.daily, today)
		if not st.claimable then
			return fail("AlreadyClaimed")
		end
		local def = Config.Economy.dailyGift[st.rewardDay]
		local reward: Dict = { kind = def.kind }
		-- Commit the claim first so a failure below can never allow a second claim.
		s.data.daily.streak = st.newStreak
		s.data.daily.lastClaimDay = today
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
			reward.eggId = def.eggId
			local input = if egg then rollEgg(s, ctx, egg.island, egg.luckBonus, egg.minRarity) else nil
			if input then
				reward.tame = E.grantTame(s, ctx, input)
			end
		end
		emit(s, "DailyGiftClaimed", { day = st.rewardDay })
		return ok({ day = st.rewardDay, reward = reward, nextClaimAt = L.Daily.nextClaimAt(today) })
	end

	-- Called once when a profile loads. Computes offline earnings from lastOnlineAt.
	function E.onLoad(s: Dict, ctx: Dict)
		local d = s.data
		d.stats.sessions += 1
		if d.lastOnlineAt > 0 then
			local away = math.max(0, ctx.now - d.lastOnlineAt)
			local coins, seconds = L.Income.offline(E.incomePerSecond(s, ctx.now), away, Config.Economy)
			if coins > 0 then
				d.offline.pendingCoins += coins
				d.offline.pendingSeconds = math.min(d.offline.pendingSeconds + seconds, Config.Economy.offlineCapSeconds)
			end
		end
		E.autoUnlock(s)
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

	function E.rebirth(s: Dict, ctx: Dict): ActionResult
		local d = s.data
		local cost = L.Costs.rebirthCost(Config.Economy, d.rebirths)
		if d.coins < cost then
			return fail("NotEnoughCoins")
		end
		local before = d.coins
		d.coins = Config.Economy.startCoins
		for id in d.upgrades do
			d.upgrades[id] = 1
		end
		d.islands = { Home = true, Meadow = true }
		d.rebirths += 1
		touch(s, "coins")
		touch(s, "upgrades")
		touch(s, "islands")
		touch(s, "rebirths")
		emit(s, "CoinsChanged", { coins = d.coins, delta = d.coins - before, reason = "Rebirth" })
		local mult = L.Costs.rebirthMultiplier(Config.Economy, d.rebirths)
		emit(s, "Rebirth", { rebirths = d.rebirths, multiplier = mult })
		E.autoUnlock(s)
		return ok({ rebirths = d.rebirths, multiplier = mult })
	end

	function E.setSetting(s: Dict, key: string, value: boolean)
		if SETTINGS[key] == true and type(value) == "boolean" then
			s.data.settings[key] = value
			touch(s, "settings")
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
		for _, path in { "coins", "rebirths", "upgrades", "islands", "indexRewards", "pen", "index", "pity", "daily", "boosts", "offline", "stats", "settings" } do
			touch(s, path)
		end
		s.shopRestockId = -1
		emit(s, "CoinsChanged", { coins = 0, delta = 0, reason = "Rebirth" })
	end

	-- Dev: opens an island for free (all earlier islands too, so the order rule holds).
	function E.devUnlock(s: Dict, islandId: string): boolean
		local island = Config.IslandById[islandId]
		if not island then
			return false
		end
		for _, other in Config.Islands do
			if other.order <= island.order and not s.data.islands[other.id] then
				s.data.islands[other.id] = true
				if other.id ~= "Home" then
					emit(s, "IslandUnlocked", { islandId = other.id, cost = 0 })
				end
			end
		end
		touch(s, "islands")
		return true
	end

	------------------------------------------------------------------ commerce hooks
	function E.setPass(s: Dict, productId: string, owned: boolean)
		local p = Config.ProductById[productId]
		if not p or p.kind ~= "Pass" then
			return
		end
		s.passes[productId] = if owned then true else nil
		touch(s, "passes")
	end

	-- false if this purchase id was already processed. Keeps the newest 100 receipts.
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
		if count > 100 and oldestId ~= nil and oldestId ~= purchaseId then
			r[oldestId] = nil
		end
		return true
	end

	return E
end

return Engine
