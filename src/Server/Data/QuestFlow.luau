--!strict
-- Quest session glue (12 Dec). PURE like Engine: no requires, no Roblox globals. Engine builds one with
-- QuestFlow.create(host) and calls the on* hooks from the few places a quest can advance. The rules (draw, advance,
-- price, rotate) are Shared/Logic/Quests; this module only reads the player's data to build the draw context,
-- queues patches, events and notifies through the host, and pays claims through Engine's own coin and boost paths.
--
-- host = { Config, Logic, E, touch, emit, notify, nextGate(order) -> number, slotLimit(session) -> number }

type Dict = { [string]: any }

local QuestFlow = {}

function QuestFlow.create(host: Dict)
	local Config, L, E = host.Config, host.Logic, host.E
	local cfg = Config.Quests
	local LQ = L.Quests
	local touch, emit, notify = host.touch, host.emit, host.notify
	local Q = {}

	local stageCount: number = #Config.Stages

	local function ok(data: any?): Dict
		return { ok = true, code = "Ok", data = data }
	end
	local function fail(code: string): Dict
		return { ok = false, code = code }
	end

	------------------------------------------------------------------ draw context
	local function buildCtx(s: Dict, ctx: Dict): Dict
		local d = s.data
		local highest = math.clamp(d.highestStage, 1, stageCount)
		local here = Config.Stages[highest]
		local equipped = d.pets.equipped
		local unlockedUnvisited, hasChest, hasAlpha, hasNewSpecies = false, false, false, false
		local index = d.index
		for _, st in Config.Stages do
			if d.stages[st.id] == true then
				if d.stageVisited[st.id] ~= true then
					unlockedUnvisited = true
				end
				if d.chests[st.id] ~= true then
					hasChest = true
				end
				if d.alphasTamed[st.id] ~= true and table.find(st.mechanics, "Alpha") then
					hasAlpha = true
				end
				if not hasNewSpecies then
					for _, id in st.species or {} do
						if index[id] == nil then
							hasNewSpecies = true
							break
						end
					end
				end
			end
		end
		local gate = host.nextGate(highest)
		-- A stage the player can plausibly open soon also counts as a visit to come (coins within reach).
		local canVisit = unlockedUnvisited or (highest < stageCount and gate > 0 and d.coins >= gate * 0.8)
		local byUid: { [string]: Dict } = {}
		for _, o in d.pen do
			byUid[o.uid] = o
		end
		local levelable = false
		for _, uid in equipped do
			local o = byUid[uid]
			-- Pass 4: a pet is levelable while its bought level is under its cap (rarity + 5 a star).
			local cap = if L.Design4 ~= nil and Config.PetPower ~= nil then L.Design4.petLevelCap(Config.PetPower, o and o.rarity or "Common", o and o.star or 0) else nil
			if o and ((cap ~= nil and (o.petLevel or 1) < cap) or (cap == nil and L.PetMath.levelOf(o.petXp, Config.Pets) < Config.Pets.maxLevel)) then
				levelable = true
				break
			end
		end
		return {
			position = L.Progress.position(highest, stageCount),
			highestStage = highest,
			island = here.island,
			nextGate = gate,
			equippedCount = #equipped,
			hasUnopenedChest = hasChest,
			canEquip = #equipped == 0 and #d.pen > 0 and host.slotLimit(s) > 0,
			hasIncome = E.incomePerSecond(s, ctx.now) > 0,
			canVisit = canVisit,
			hasNewSpecies = hasNewSpecies,
			hasLevelablePet = levelable,
			hasAlpha = hasAlpha,
			rng = ctx.rng,
			-- pass 9 length: quests are session rewards, so past Candy_10 they pay a falling share of the gate
			coinShare = if L.EconBudget ~= nil and Config.EconBudget ~= nil then L.EconBudget.sessionShare(Config.EconBudget, highest) else nil,
		}
	end

	------------------------------------------------------------------ rotation and refill
	-- Fills every open slot that something is eligible for. Returns true when a quest was added.
	local function fill(s: Dict, ctx: Dict): boolean
		local st = s.data.quests
		local added = false
		local open = LQ.openSlots(st, cfg)
		if open <= 0 then
			return false
		end
		local dctx = buildCtx(s, ctx)
		for _ = 1, open do
			local quest, def = LQ.draw(cfg, dctx, st.active, st.drawn)
			if quest == nil or def == nil then
				break
			end
			LQ.fresh(quest) -- a new quest never starts with progress (QA round 3 issue 5)
			st.counter += 1
			quest.id = "q" .. st.counter
			LQ.noteDrawn(st, def.id)
			table.insert(st.active, quest)
			added = true
		end
		return added
	end

	-- Brings the saved set up to date: rotates on a new UTC day, drops quests whose def left the pool, refills.
	function Q.ensure(s: Dict, ctx: Dict)
		local st = s.data.quests
		local changed = false
		local rotated = false
		if LQ.needsRotation(st, ctx.now) then
			local hadOld = st.day > 0
			LQ.rotate(st, ctx.now)
			changed, rotated = true, hadOld
		end
		local byId = LQ.defById(cfg)
		for i = #st.active, 1, -1 do
			if byId[st.active[i].def] == nil then
				table.remove(st.active, i)
				changed = true
			end
		end
		-- Quests saved before rewards were locked at draw time: lock them now, so they stop floating with the gate.
		local gate = nil
		for _, q in st.active do
			if q.coins == nil then
				gate = gate or host.nextGate(s.data.highestStage)
				LQ.lockLegacy(q, byId[q.def], gate, cfg.minCoins)
				changed = true
			end
		end
		-- A reward locked long ago may now be far below a fresh draw's: those quests are replaced here (QA round 3 issue 6).
		if LQ.dropExpired(st, host.nextGate(s.data.highestStage), cfg) > 0 then
			changed = true
		end
		if fill(s, ctx) then
			changed = true
		end
		if changed then
			touch(s, "quests")
		end
		if rotated then
			notify(s, "QuestsRefreshed", nil)
		end
	end

	-- Once a second from Engine.tick: the day check is one comparison; a slot with nothing eligible is retried
	-- every cfg.retrySeconds (a new chest, a pet, a stage unlocked can make something eligible).
	function Q.tick(s: Dict, ctx: Dict)
		local st = s.data.quests
		if st == nil then
			return
		end
		if LQ.needsRotation(st, ctx.now) then
			Q.ensure(s, ctx)
		elseif (s.questExpireAt or 0) <= ctx.now and #st.active > 0 then
			-- the refresh: expired quests are swapped for fresh draws every retrySeconds, and the slot is filled at once
			s.questExpireAt = ctx.now + cfg.retrySeconds
			local dropped = LQ.dropExpired(st, host.nextGate(s.data.highestStage), cfg)
			if fill(s, ctx) or dropped > 0 then
				touch(s, "quests")
			end
		elseif LQ.openSlots(st, cfg) > 0 and (s.questRetryAt or 0) <= ctx.now then
			s.questRetryAt = ctx.now + cfg.retrySeconds
			if fill(s, ctx) then
				touch(s, "quests")
			end
		end
	end
	Q.onLoad = Q.ensure

	------------------------------------------------------------------ progress hooks
	local function advance(s: Dict, ev: Dict)
		local st = s.data.quests
		if st == nil or #st.active == 0 then
			return
		end
		local applied = LQ.apply(st, ev, cfg)
		if applied.visible then
			touch(s, "quests")
		end
		for _, q in applied.completed do
			notify(s, "QuestComplete", { questId = q.id, kind = q.kind })
		end
	end

	-- result: the TameResult; input: grantTame's input (islandId is the creature's island).
	function Q.onTame(s: Dict, result: Dict, input: Dict)
		local rarity = Config.RarityById[result.rarity]
		advance(s, { kind = "Tame", rank = if rarity then rarity.rank else 0, island = input.islandId, source = result.source, isNew = result.isNewToIndex })
	end
	function Q.onCoins(s: Dict, amount: number, reason: string)
		if cfg.earnReasons[reason] == true then
			advance(s, { kind = "EarnCoins", amount = amount })
		end
	end
	function Q.onChest(s: Dict)
		advance(s, { kind = "Chest" })
	end
	function Q.onVisit(s: Dict)
		advance(s, { kind = "VisitStage" })
	end
	function Q.onAlpha(s: Dict)
		advance(s, { kind = "Alpha" })
	end
	function Q.onPetLevels(s: Dict, count: number)
		advance(s, { kind = "PetLevel", count = count })
	end
	-- Counts a pet newly added to the equipped list (an unequip, or a re-order, is not progress).
	function Q.onEquip(s: Dict, added: number)
		if added > 0 then
			advance(s, { kind = "EquipPet" })
		end
	end

	------------------------------------------------------------------ claim
	function Q.claim(s: Dict, ctx: Dict, questId: any): Dict
		local st = s.data.quests
		if type(questId) ~= "string" or st == nil then
			return fail("Invalid")
		end
		local q, i = LQ.find(st, questId)
		if q == nil or i == nil then
			return fail("Invalid")
		end
		if not LQ.isDone(q) then
			return fail("NotReady")
		end
		-- Commit first (the quest is gone and counted before anything is paid), so no failure below can pay twice.
		table.remove(st.active, i)
		st.claimedToday += 1
		st.totalClaimed += 1
		-- q.coins (locked at draw) and pass 4's Treasure Nose: Logic/Quests.paidCoins, the sum the quest chip shows
		local coins = LQ.paidCoins(q, host.nextGate(s.data.highestStage), cfg.minCoins, if host.rewardBonus ~= nil then host.rewardBonus(s) else 0)
		E.addCoins(s, ctx, coins, "Quest")
		local bonus = q.bonus
		local paid: Dict? = nil
		if bonus ~= nil then
			if bonus.kind == "PetXp" and #s.data.pets.equipped > 0 then
				E.grantPetXp(s, bonus.amount)
				paid = { kind = "PetXp", amount = bonus.amount }
			elseif bonus.kind == "PetXp" or bonus.kind == "LuckBoost" then
				-- No pet equipped any more: the XP bonus becomes the luck boost, never nothing.
				local minutes = if bonus.kind == "LuckBoost" then bonus.minutes else cfg.luckBonusMinutes
				E.addBoost(s, ctx, "Luck", minutes * 60)
				paid = { kind = "LuckBoost", minutes = minutes }
			end
		end
		fill(s, ctx)
		touch(s, "quests")
		emit(s, "QuestClaimed", {
			questId = q.id, kind = q.kind, tier = q.tier, coins = coins, totalClaimed = st.totalClaimed,
			claimedToday = st.claimedToday, cap = cfg.dailyClaimCap,
		})
		notify(s, "QuestClaimed", { coins = coins, bonusKind = if paid then paid.kind else nil })
		return ok({
			questId = q.id, tier = q.tier, coins = coins, bonus = paid, claimedToday = st.claimedToday,
			remaining = math.max(0, cfg.dailyClaimCap - st.claimedToday),
		})
	end

	return Q
end

return QuestFlow
