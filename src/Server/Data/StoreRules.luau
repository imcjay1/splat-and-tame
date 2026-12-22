--!strict
-- The Robux store's rules on one player's save (docs/robux12.md E). PURE like Engine: Engine.create installs these on E.
--
-- Bank first. storeGrant is the only way a receipt reaches a save, and it does two things in one step: it writes what was
-- bought and it records the purchase id. Nothing it does depends on the world (a character, a free pen slot, an open
-- server), so it cannot fail half way. Using what was banked (a gate, a server boost, a gift) is a second step.
--
-- Passes are never saved. s.passRaw is what Roblox said this session; refreshPasses turns it, gifts and The Full Paintbox
-- into s.passes (benefits run: owned or on trial) and s.passOwned (really owned: exclusive animals and once-only contents).
--
-- Session fields: passRaw { [id]: { owned, active } }, passOwned, passTrial, oncePending, storeRestricted (nil = not known
-- yet, read as restricted), oddsSeen.

type Dict = { [string]: any }

local StoreRules = {}

local DAY = 86400

-- host: { Config, Logic, PlayerData, touch, emit, notify }
function StoreRules.install(E: Dict, host: Dict)
	local Config, L, PlayerData = host.Config, host.Logic, host.PlayerData
	local touch, emit, notify = host.touch, host.emit, host.notify
	local Store = Config.Store
	local animalById: { [string]: Dict } = {}
	for _, a in Config.StoreAnimals do
		animalById[a.id] = a
	end
	local ISLAND_RANK = { Meadow = 1, Candy = 2, Crystal = 3, Storm = 4 } :: { [string]: number }

	local function st(s: Dict): Dict
		if type(s.data.store) ~= "table" then
			s.data.store = PlayerData.emptyStore()
		end
		return s.data.store
	end
	E.store = st

	local function addToken(s: Dict, token: string, n: number)
		local t = st(s).tokens
		t[token] = (t[token] or 0) + n
		touch(s, "store")
	end
	-- Takes up to n; returns how many were there to take.
	local function takeToken(s: Dict, token: string, n: number): number
		local t = st(s).tokens
		local have = t[token] or 0
		local got = math.min(have, n)
		if got > 0 then
			t[token] = if have - got > 0 then have - got else nil
			touch(s, "store")
		end
		return got
	end
	E.storeAddToken = addToken
	E.storeTakeToken = takeToken

	-------------------------------------------------------------------- exclusive animals
	local function uidOf(id: string): string
		return "x_" .. id
	end

	local function entryOf(s: Dict, id: string): (Dict?, number?)
		local uid = uidOf(id)
		for i, o in s.data.pen do
			if o.uid == uid then
				return o, i
			end
		end
		return nil, nil
	end

	-- Puts an exclusive animal in the pen (once) or brings its Gold version in line.
	local function placeAnimal(s: Dict, id: string, now: number)
		local rec = st(s).animals[id]
		local def = animalById[id]
		if rec == nil or def == nil then
			return
		end
		local finish = if rec.gold then Store.exclusives.goldFinish else "None"
		local o = entryOf(s, id)
		if o ~= nil then
			if o.finish ~= finish then
				o.finish = finish
				touch(s, "pen")
			end
			return
		end
		table.insert(s.data.pen, {
			uid = uidOf(id), creatureId = id, rarity = def.rarity, finish = finish, tamedAt = now, islandId = "Home",
			stageOrder = s.data.highestStage, petXp = rec.petXp or 0, petLevel = rec.petLevel or 1, star = 0, exclusive = true, baseIncome = 0,
		})
		touch(s, "pen")
	end

	-- A pass animal whose pass is gone (a refund). Its level is remembered in case the pass comes back.
	local function removeAnimal(s: Dict, id: string)
		local o, i = entryOf(s, id)
		local rec = st(s).animals[id]
		if o ~= nil and i ~= nil then
			if rec ~= nil then
				rec.petLevel, rec.petXp = o.petLevel or 1, o.petXp or 0
			end
			table.remove(s.data.pen, i)
			local kept: { string } = {}
			for _, uid in s.data.pets.equipped do
				if uid ~= o.uid then
					table.insert(kept, uid)
				end
			end
			if #kept ~= #s.data.pets.equipped then
				s.data.pets.equipped = kept
				touch(s, "pets")
				E.refreshPetBuffs(s)
			end
			touch(s, "pen")
		end
	end

	function E.exclusiveCount(s: Dict): number
		local n = 0
		for _, o in s.data.pen do
			if o.exclusive == true then
				n += 1
			end
		end
		return n
	end

	function E.isExclusive(s: Dict, uid: string): boolean
		for _, o in s.data.pen do
			if o.uid == uid then
				return o.exclusive == true
			end
		end
		return false
	end

	-- What an exclusive earns as a multiple of the best ordinary pen animal.
	function E.exclusiveShare(id: string, gold: boolean): number
		local def = animalById[id]
		return if def then def.coinShare + (if gold then Store.exclusives.goldBonus else 0) else 0
	end

	-- Rewrites every exclusive's base income and stage from the ordinary pen. `ordinary` = the ordinary creatures that are
	-- earning, `incomeOf` = their base income. Called whenever the earning pen is read, so it can never go stale.
	function E.refreshExclusives(s: Dict, ordinary: { Dict }, incomeOf: (Dict) -> number)
		local list: { Dict } = {}
		for _, o in s.data.pen do
			if o.exclusive == true then
				table.insert(list, o)
			end
		end
		if #list == 0 then
			return
		end
		local incomes: { number }, shares: { number } = {}, {}
		for _, o in ordinary do
			table.insert(incomes, incomeOf(o))
		end
		for _, o in list do
			table.insert(shares, E.exclusiveShare(o.creatureId, o.finish == Store.exclusives.goldFinish))
		end
		local base = L.Income.exclusiveShares(incomes, shares, Store.exclusives.penShareCap)
		local moved = false
		for i, o in list do
			if o.baseIncome ~= base[i] then
				o.baseIncome = base[i]
				touch(s, "pen")
			end
			if o.stageOrder ~= s.data.highestStage then
				o.stageOrder = s.data.highestStage -- a pet's power follows the player's newest stage too
				moved = true
				touch(s, "pen")
			end
		end
		if moved then
			E.refreshPetBuffs(s)
		end
	end

	-------------------------------------------------------------------- passes
	-- Pen slots and standing bonuses the store adds (Engine reads these where it already sums such things).
	function E.storePenSlots(s: Dict): number
		return (if s.passes.StarterSplash == true then Store.starter.penSlots else 0) + E.exclusiveCount(s)
	end
	function E.storeCoinBonus(s: Dict): number
		return if s.passes.VIP == true then Store.vip.coinBonus else 0
	end
	function E.storeOfflineHours(s: Dict): number
		return if s.passes.VIP == true then Store.vip.offlineHours else 0
	end

	local function inPaintbox(id: string): boolean
		return table.find(Store.paintbox, id) ~= nil
	end

	-- Works out what this player has from what Roblox said, the gifts in the save and The Full Paintbox. ctx may be nil
	-- (Data's setPass before the first tick): once-only contents then wait for E.storeTick.
	function E.refreshPasses(s: Dict, ctx: Dict?)
		local raw: { [string]: { owned: boolean, active: boolean, unsure: boolean? } } = s.passRaw or {}
		s.passRaw = raw
		local data = st(s)
		local box = raw.FullPaintbox
		local owned: { [string]: boolean }, active: { [string]: boolean }, trial: { [string]: boolean } = {}, {}, {}
		for _, p in Config.Products do
			if p.kind == "Pass" then
				local r = raw[p.id]
				local has = (r ~= nil and r.owned) or data.gifted[p.id] == true or (box ~= nil and box.owned and inPaintbox(p.id))
				if has then
					owned[p.id], active[p.id] = true, true
				elseif r ~= nil and r.active then
					active[p.id] = true
					trial[p.id] = if r.unsure then nil else true
				end
			end
		end
		s.passes, s.passOwned, s.passTrial = active, owned, trial
		touch(s, "passes")
		touch(s, "store")
		local now = if ctx then ctx.now else s.data.lastOnlineAt
		for passId, animalId in Store.passAnimals do
			local rec = data.animals[animalId]
			if owned[passId] then
				if rec == nil then
					data.animals[animalId] = { source = "Pass", gold = false, petLevel = 1, petXp = 0 }
					notify(s, "StoreAnimal", { creatureId = animalId })
				end
				placeAnimal(s, animalId, now)
			elseif raw[passId] ~= nil and raw[passId].unsure ~= true and rec ~= nil and rec.source == "Pass" then
				-- Only when Roblox has actually answered "no": a failed check never takes an animal away.
				removeAnimal(s, animalId)
			end
		end
		s.oncePending = owned.StarterSplash == true and data.onceGranted.StarterSplash ~= true
		if ctx then
			E.storeTick(s, ctx)
		end
	end

	-- owned = bought; active = owned or running as a free trial (MarketplaceService:GetPassOwnershipAsync). unsure: Roblox
	-- could only say "has it", not how (Commerce/PassLogic): benefits run, nothing permanent is given or taken.
	function E.setPassState(s: Dict, passId: string, owned: boolean, active: boolean, ctx: Dict?, unsure: boolean?)
		local p = Config.ProductById[passId]
		if p == nil or p.kind ~= "Pass" then
			return
		end
		s.passRaw = s.passRaw or {}
		s.passRaw[passId] = { owned = owned, active = owned or active, unsure = if unsure == true and not owned then true else nil }
		-- The end of a trial is told once, plainly, the first time we see it is over.
		local data = st(s)
		if unsure == true then
			-- nothing to say: it may be a purchase
		elseif active and not owned then
			data.trials[passId] = true
		elseif data.trials[passId] then
			data.trials[passId] = nil
			if not owned then
				notify(s, "StoreTrialEnded", { productId = passId })
			end
		end
		E.refreshPasses(s, ctx)
	end

	-- Once-only contents of passes. The flag is written in the same step as the content.
	function E.storeTick(s: Dict, ctx: Dict)
		if s.oncePending ~= true then
			return
		end
		s.oncePending = false
		local data = st(s)
		if s.passOwned ~= nil and s.passOwned.StarterSplash and data.onceGranted.StarterSplash ~= true then
			data.onceGranted.StarterSplash = true
			E.addBoost(s, ctx, "DoubleCoins", Store.starter.doubleCoinsMinutes * 60)
			touch(s, "store")
		end
	end

	-- DevHooks "storereset" (Studio only, Commerce.devReset): as if this player had never bought anything.
	function E.storeReset(s: Dict, ctx: Dict)
		for id in table.clone(st(s).animals) do
			removeAnimal(s, id)
		end
		s.data.store = PlayerData.emptyStore()
		s.passRaw = {}
		E.refreshPasses(s, ctx)
	end

	-------------------------------------------------------------------- policy
	-- restricted: PolicyService said so, or could not be read. nil (not read yet) counts as restricted everywhere.
	function E.setStorePolicy(s: Dict, restricted: boolean)
		if s.storeRestricted ~= restricted then
			s.storeRestricted = restricted
			touch(s, "store")
		end
	end
	function E.storeRestricted(s: Dict): boolean
		return s.storeRestricted ~= false
	end
	-- Coins bought with Robux make a coin pod a paid random item, so a restricted player who ever bought some may not
	-- open one. Nobody else is affected, and it can only happen once coins have been for sale.
	function E.coinPodsBlocked(s: Dict): boolean
		return st(s).coinsBought == true and s.storeRestricted == true
	end

	-- What only this session knows, for PlayerData.toClientState.
	function E.storeLive(s: Dict): Dict
		local paid: { [string]: boolean } = {}
		local owned = table.clone(s.passOwned or {})
		for id, r in s.passRaw or {} do
			if r.owned then
				paid[id] = true
			elseif r.unsure then
				owned[id] = true -- shown as theirs: never sell somebody a pass they may already have
			end
		end
		return { owned = owned, trial = s.passTrial or {}, paid = paid, restricted = E.storeRestricted(s), policyKnown = s.storeRestricted ~= nil,
			podsBlocked = E.coinPodsBlocked(s) }
	end

	-------------------------------------------------------------------- limits
	function E.storeDay(s: Dict, now: number): Dict
		local day = st(s).day
		local utc = math.floor(now / DAY)
		if day.utc ~= utc then
			day.utc, day.robux, day.counts = utc, 0, {}
			touch(s, "store")
		end
		return day
	end

	-------------------------------------------------------------------- the premium pod
	-- n pulls. Each is a new animal of the round, or its Gold version in round two. Returns what came out. A pull past the
	-- last round (a double purchase that raced the check) is kept as a token for the next pod series, never lost.
	local function pullPod(s: Dict, ctx: Dict, n: number, fixed: boolean): { Dict }
		local data = st(s)
		local out: { Dict } = {}
		for _ = 1, n do
			local id, gold = L.StorePod.draw(Store.pod, data.pod.pulls, ctx.rng, fixed)
			if id == nil then
				addToken(s, "MasterpiecePod", 1)
			else
				table.insert(data.pod.pulls, id)
				local rec = data.animals[id]
				if rec == nil then
					rec = { source = "Pod", gold = false, petLevel = 1, petXp = 0 }
					data.animals[id] = rec
				end
				if gold then
					rec.gold = true
				end
				placeAnimal(s, id, ctx.now)
				table.insert(out, { creatureId = id, gold = gold, uid = uidOf(id), number = #data.pod.pulls })
			end
		end
		touch(s, "store")
		return out
	end

	-------------------------------------------------------------------- the grant
	-- opts: { purchaseId, robux, fixedOrder: boolean? }. Codes: Ok (granted now), Already (this receipt was granted before),
	-- Invalid (nothing defined for the product: the receipt is left open and Commerce warns).
	function E.storeGrant(s: Dict, ctx: Dict, productId: string, opts: Dict): Dict
		local g = Store.grants[productId]
		if g == nil or type(opts.purchaseId) ~= "string" then
			return { ok = false, code = "Invalid" }
		end
		if s.data.receipts[opts.purchaseId] ~= nil then
			return { ok = true, code = "Already" }
		end
		local data = st(s)
		local result: Dict = { productId = productId, kind = g.kind }
		if g.kind == "Luck" then
			E.addBoost(s, ctx, "Luck", g.minutes * 60)
			result.minutes = g.minutes
		elseif g.kind == "Token" then
			addToken(s, g.token, g.count)
			result.token, result.count = g.token, g.count
			if string.sub(g.token, 1, 4) == "Gate" then
				local want = data.gateIntent
				data.gateIntent = nil
				if want ~= nil then
					result.stageId = want.stageId -- Commerce opens it next (E.useGateTicket)
				end
			end
		elseif g.kind == "Coins" then
			local coins = L.StoreHaul.amount(Config, L.EconBudget, g.size, s.data.highestStage)
			data.coinsBought = true
			E.addCoins(s, ctx, coins, "CoinHaul")
			result.coins = coins
		elseif g.kind == "Offline" then
			local coins = data.offlineOffer
			data.coinsBought = true
			if coins > 0 then
				data.offlineOffer = 0
				E.addCoins(s, ctx, coins, "OfflineDouble")
				result.coins = coins
			else
				addToken(s, "OfflineDouble", 1) -- nothing to double now: the next welcome back is doubled by itself
				result.token, result.count = "OfflineDouble", 1
			end
		elseif g.kind == "Pod" then
			result.fixed = opts.fixedOrder == true
			result.pulls = pullPod(s, ctx, g.pulls, result.fixed)
		elseif g.kind == "Gift" then
			local want = data.giftIntent
			data.giftIntent = nil
			if want ~= nil and want.productId == productId then
				data.giftsOut[opts.purchaseId] = { pass = g.pass, toUserId = want.toUserId, toName = want.toName, at = ctx.now }
				result.giftId, result.pass, result.toName = opts.purchaseId, g.pass, want.toName
			else
				addToken(s, "Gift_" .. g.pass, 1) -- no friend on record: the buyer keeps it and picks one
				result.token, result.count = "Gift_" .. g.pass, 1
			end
		else
			return { ok = false, code = "Invalid" }
		end
		touch(s, "store")
		E.markReceipt(s, ctx, opts.purchaseId)
		-- Only repeatables count toward the daily stop; a gift is for somebody else and a pass is not a receipt.
		local robux = if type(opts.robux) == "number" and opts.robux == opts.robux and opts.robux > 0 then math.min(opts.robux, 1e6) else 0
		if g.kind ~= "Gift" then
			local day = E.storeDay(s, ctx.now)
			day.robux += robux
			local key = if string.sub(productId, 1, 10) == "GateTicket" then "GateTicket" else productId
			day.counts[key] = (day.counts[key] or 0) + 1
		end
		emit(s, "StoreGranted", { result = result, robux = robux })
		return { ok = true, code = "Ok", data = result }
	end

	-------------------------------------------------------------------- using what was banked
	-- The banked ticket that opens this stage's gate: one of its island, else a dearer one. nil = none.
	function E.gateTicketFor(s: Dict, stageId: string): string?
		local stage = Config.StageById[stageId]
		if stage == nil then
			return nil
		end
		for _, island in { "Meadow", "Candy", "Crystal", "Storm" } do
			if ISLAND_RANK[island] >= (ISLAND_RANK[stage.island] or 99) and (st(s).tokens["Gate" .. island] or 0) > 0 then
				return "Gate" .. island
			end
		end
		return nil
	end

	-- Opens a gate with a banked ticket. Every rule but the coins still holds (Locked). NoTicket when none is banked.
	function E.useGateTicket(s: Dict, ctx: Dict, stageId: string): Dict
		local token = E.gateTicketFor(s, stageId)
		if token == nil then
			return { ok = false, code = "NoTicket" }
		end
		local status = E.stageStatus(s, stageId)
		if status == nil or status.unlocked then
			return { ok = false, code = "Invalid" }
		end
		if not status.requirementsMet or not status.previousUnlocked then
			return { ok = false, code = "Locked", data = { missing = status.missing } }
		end
		local r = E.unlockStage(s, ctx, stageId, true)
		if r.ok then
			takeToken(s, token, 1)
		end
		return r
	end

	-- Lucky Splat (LuckTier.rollLuckTier asks on every wild tag). Takes one and says how to roll: { luck, floor }.
	-- A player who may not buy random items gets the floor alone, which is a fixed result.
	function E.takeLuckySplat(s: Dict, input: Dict): Dict?
		if input.rollBand ~= true or input.source == "Egg" or input.assist == true or input.forceTier ~= nil then
			return nil -- wild tags by the player's own shot only; the first-session jackpot keeps its moment
		end
		if takeToken(s, "LuckySplat", 1) < 1 then
			return nil
		end
		notify(s, "LuckySplatUsed", { left = st(s).tokens.LuckySplat or 0 })
		return { luck = if E.storeRestricted(s) then 1 else Store.luckySplat.luck, floor = Store.luckySplat.floorTier }
	end

	-------------------------------------------------------------------- odds, before any purchase
	-- What the odds page shows for a random item, from the same maths the roll uses:
	--   Pod   rows { id, p, gold } of the next pod; fixed = true when it is the disclosed order instead of chance
	--   Splat rows { id, p } of the aura on the next tag
	--   Luck  rows { id, p, now } of the aura on every tag, with and without the item; luck and luckNow beside them
	function E.storeOdds(s: Dict, ctx: Dict, itemId: string): Dict?
		local g = Store.grants[itemId]
		if g == nil or Store.random[itemId] ~= true then
			return nil
		end
		local restricted = E.storeRestricted(s)
		if g.kind == "Pod" then
			local pulls = st(s).pod.pulls
			local status = L.StorePod.status(Store.pod, pulls)
			local rows: { Dict } = {}
			if restricted or g.pulls > 1 then
				for _, id in L.StorePod.remaining(Store.pod, pulls) do
					table.insert(rows, { id = id, p = 1, gold = status.gold })
				end
			else
				rows = L.StorePod.odds(Store.pod, pulls)
			end
			return { kind = "Pod", rows = rows, fixed = restricted or g.pulls > 1, left = status.left, size = status.size, round = status.round, pulls = g.pulls }
		end
		if E.tierLuck == nil then
			return nil
		end
		local cfg = Config.LuckTiers
		local luckNow = E.tierLuck(s, ctx)
		local now = L.Luck.tierChances(luckNow, cfg)
		local rows: { Dict } = {}
		if g.kind == "Token" and g.token == "LuckySplat" then
			local floor = Store.luckySplat.floorTier
			local after = L.Luck.tierChances(math.min(cfg.luckCap, luckNow * Store.luckySplat.luck), cfg)
			local under = 0
			for i, tier in cfg.tiers do
				if i < L.Luck.tierIndex(floor, cfg) then
					under += after[tier.id]
				end
			end
			for i = #cfg.tiers, 1, -1 do
				local tier = cfg.tiers[i]
				if i >= L.Luck.tierIndex(floor, cfg) then
					local p = after[tier.id] + (if tier.id == floor then under else 0)
					if restricted then
						p = if tier.id == floor then 1 else 0 -- the fixed version: what is bought is the floor, nothing else
					end
					if p > 0 then
						table.insert(rows, { id = tier.id, p = p })
					end
				end
			end
			return { kind = "Splat", rows = rows, fixed = restricted, luck = Store.luckySplat.luck }
		end
		-- a luck boost or a Paint Storm: the same roll with that source switched on
		local after = luckNow
		if g.kind == "Luck" then
			local boosts = s.data.boosts
			local saved = boosts.luckUntil
			boosts.luckUntil = math.max(saved, ctx.now + 60)
			after = E.tierLuck(s, ctx)
			boosts.luckUntil = saved
		else
			local storm = table.clone(ctx)
			storm.paintStorm = true
			after = E.tierLuck(s, storm)
		end
		local chances = L.Luck.tierChances(after, cfg)
		for i = #cfg.tiers, 1, -1 do
			local id = cfg.tiers[i].id
			table.insert(rows, { id = id, p = chances[id], now = now[id] })
		end
		return { kind = "Luck", rows = rows, luck = after, luckNow = luckNow, cap = cfg.luckCap }
	end

	-- The welcome-back card (Engine.onLoad): what Double it would add. A banked one is used at once.
	function E.noteOffline(s: Dict, ctx: Dict, coins: number, seconds: number)
		local data = st(s)
		data.offlineOffer = L.StoreHaul.offline(Config, L.EconBudget, coins, seconds, s.data.highestStage)
		if data.offlineOffer > 0 and takeToken(s, "OfflineDouble", 1) == 1 then
			E.addCoins(s, ctx, data.offlineOffer, "OfflineDouble")
			data.offlineOffer = 0
		end
		touch(s, "store")
	end

	-------------------------------------------------------------------- gifts
	-- A mailbox message applied to this save, once per gift id. Codes: Ok (now owned), Seen (applied before), Owned (they
	-- already own it: Commerce sends it back to the buyer, and only then calls markGiftSeen), Invalid.
	function E.receiveGift(s: Dict, ctx: Dict, giftId: string, passId: string, fromName: string): Dict
		local data = st(s)
		if data.giftsSeen[giftId] ~= nil then
			return { ok = true, code = "Seen" }
		end
		local p = Config.ProductById[passId]
		if p == nil or p.kind ~= "Pass" then
			return { ok = false, code = "Invalid" }
		end
		if s.passOwned ~= nil and s.passOwned[passId] then
			return { ok = true, code = "Owned" }
		end
		data.giftsSeen[giftId] = ctx.now
		data.gifted[passId] = true
		E.refreshPasses(s, ctx)
		notify(s, "StoreGiftIn", { productId = passId, name = fromName })
		emit(s, "GiftReceived", { passId = passId, giftId = giftId })
		return { ok = true, code = "Ok" }
	end

	function E.markGiftSeen(s: Dict, ctx: Dict, giftId: string)
		st(s).giftsSeen[giftId] = ctx.now
	end

	-- A gift that came back (the friend owned it already): the buyer keeps it as a token for somebody else.
	function E.returnGift(s: Dict, ctx: Dict, giftId: string, passId: string, friendName: string): Dict
		local data = st(s)
		if data.giftsSeen[giftId] ~= nil then
			return { ok = true, code = "Seen" }
		end
		data.giftsSeen[giftId] = ctx.now
		addToken(s, "Gift_" .. passId, 1)
		notify(s, "StoreGiftBack", { productId = passId, name = friendName })
		return { ok = true, code = "Ok" }
	end

	-- Spends a banked gift token on a friend: it goes out exactly like a paid one. giftId must be new.
	function E.sendBankedGift(s: Dict, ctx: Dict, passId: string, toUserId: number, toName: string, giftId: string): Dict
		if takeToken(s, "Gift_" .. passId, 1) < 1 then
			return { ok = false, code = "NoTicket" }
		end
		st(s).giftsOut[giftId] = { pass = passId, toUserId = toUserId, toName = toName, at = ctx.now }
		return { ok = true, code = "Ok", data = { giftId = giftId } }
	end

	-- The mailbox has the message: it is no longer ours to deliver.
	function E.giftDelivered(s: Dict, giftId: string)
		st(s).giftsOut[giftId] = nil
	end
end

return StoreRules
