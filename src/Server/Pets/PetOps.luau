--!strict
-- All-or-nothing spending for pet upgrades and fusion. Pure: the store (coins, copies, the pet) is
-- passed in, so tests can break any step and check nothing is lost and nothing is gained for free.
--
-- DataService offers three separate writes (spendCopies, trySpend, setPetProgress). A fuse needs all
-- three or none, so PetOps.commit:
--   1. snapshots what it is about to touch (coins, the copies it will spend, the pet's fields);
--   2. takes the copies, then the coins, then writes the pet LAST, checking after EACH step that the
--      store really did what it reported (a store that says "ok" without spending would be a free upgrade);
--   3. if the copies or coins step fails, gives back what was taken; if the pet write does not land,
--      refunds both. The pet itself never needs undoing: it is one field, written last, so it either
--      landed (the commit stands, fully paid) or it did not change.
-- Payment comes before the pet changes, so no failure can leave an upgrade that was not paid for.
-- Nothing here yields. PetService also holds a per-player lock around the call, so two requests for
-- the same player can never interleave.

local PetOps = {}

export type Store = {
	getCoins: () -> number,
	getCopies: (creatureId: string) -> number,
	getPet: (uid: string) -> { [string]: any }?, -- the live pen entry (read only) or nil
	spendCopies: (spend: { [string]: number }) -> boolean,
	addCopies: (creatureId: string, n: number) -> (),
	trySpend: (coins: number, reason: string) -> boolean,
	refund: (coins: number, reason: string) -> (),
	setProgress: (uid: string, patch: { [string]: any }) -> any,
}

export type Tx = {
	uid: string,
	coins: number, -- 0 = no coin cost
	reason: string, -- CoinReason: "PetUpgrade" | "Fuse"
	spend: { [string]: number }?, -- CreatureId -> copies
	patch: { [string]: any }, -- pen entry fields to set: petLevel, star, finish
}

export type Result = { ok: boolean, code: string, step: string? }

local FIELDS = { "petLevel", "star", "finish" }

local function call(fn: (...any) -> ...any, ...: any): (boolean, any)
	return pcall(fn, ...)
end

local function isNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Gives back the copies and coins taken so far. The pet is never part of an undo: it is written LAST
-- and as ONE field, so a failed commit has by definition not changed it (DataService.setPetProgress
-- refuses decreases, so there would be no way to put a star or level back anyway). Each refund is
-- independent, so one failing never stops the other. Returns false if a refund itself failed.
local function rollback(store: Store, tx: Tx, snap: any): boolean
	local clean = true
	for id, before in snap.copies do
		local okNow, now = call(store.getCopies, id)
		if okNow and isNumber(now) and now < before then
			local ok = call(store.addCopies, id, before - now)
			clean = clean and ok
		elseif not okNow then
			clean = false
		end
	end
	local okCoins, coins = call(store.getCoins)
	if okCoins and isNumber(coins) and coins < snap.coins then
		local ok = call(store.refund, snap.coins - coins, tx.reason)
		clean = clean and ok
	elseif not okCoins then
		clean = false
	end
	return clean
end

local function validTx(tx: Tx): boolean
	if type(tx.uid) ~= "string" or tx.uid == "" or type(tx.patch) ~= "table" or next(tx.patch) == nil then
		return false
	end
	-- Exactly one field: a single write cannot half-land, which is what lets the pet stay out of the undo.
	if next(tx.patch, (next(tx.patch))) ~= nil then
		return false
	end
	if not isNumber(tx.coins) or tx.coins < 0 then
		return false
	end
	for field in tx.patch do
		if table.find(FIELDS, field) == nil then
			return false
		end
	end
	if tx.spend ~= nil then
		for id, n in tx.spend do
			if type(id) ~= "string" or not isNumber(n) or n < 1 or n ~= math.floor(n) then
				return false
			end
		end
	end
	return true
end

-- Runs the transaction. ok = everything was spent and the pet has the patch. Not ok = the store is as
-- it was before the call (step names the write that failed; code is the ResultCode to answer with).
function PetOps.commit(store: Store, tx: Tx): Result
	if not validTx(tx) then
		return { ok = false, code = "Invalid", step = "validate" }
	end

	------------------------------------------------------------------ snapshot and pre-checks
	local okPet, pet = call(store.getPet, tx.uid)
	if not okPet or type(pet) ~= "table" then
		return { ok = false, code = "Invalid", step = "pet" }
	end
	local okCoins, coinsBefore = call(store.getCoins)
	if not okCoins or not isNumber(coinsBefore) then
		return { ok = false, code = "Busy", step = "coins" }
	end
	local snap = { coins = coinsBefore, copies = {} :: { [string]: number }, pet = {} :: { [string]: any } }
	for _, field in FIELDS do
		snap.pet[field] = pet[field]
	end
	local spend = tx.spend or {}
	for id, n in spend do
		local okHave, have = call(store.getCopies, id)
		if not okHave or not isNumber(have) or have < n then
			return { ok = false, code = "NotEnoughCopies", step = "copies" }
		end
		snap.copies[id] = have
	end
	if coinsBefore < tx.coins then
		return { ok = false, code = "NotEnoughCoins", step = "coins" }
	end

	local function undo(code: string, step: string): Result
		if not rollback(store, tx, snap) then
			-- A refund call itself failed (DataService threw). Reported so PetService can log it.
			return { ok = false, code = code, step = step .. ":refund" }
		end
		return { ok = false, code = code, step = step }
	end

	------------------------------------------------------------------ 1. copies
	if next(spend) ~= nil then
		local okCall, took = call(store.spendCopies, table.clone(spend))
		if not okCall or took ~= true then
			return undo("NotEnoughCopies", "spendCopies")
		end
		for id, n in spend do
			local okNow, now = call(store.getCopies, id)
			if not okNow or not isNumber(now) or now ~= snap.copies[id] - n then
				return undo("Busy", "spendCopies")
			end
		end
	end

	------------------------------------------------------------------ 2. coins
	if tx.coins > 0 then
		local okCall, paid = call(store.trySpend, tx.coins, tx.reason)
		if not okCall or paid ~= true then
			return undo("NotEnoughCoins", "trySpend")
		end
		local okNow, now = call(store.getCoins)
		-- Whole-coin stores round; anything short of the price by a coin or more was not a real spend.
		if not okNow or not isNumber(now) or now > snap.coins - tx.coins + 0.5 then
			return undo("Busy", "trySpend")
		end
	end

	------------------------------------------------------------------ 3. the pet
	-- What the pet holds afterwards decides, not what the call reported: a write that landed is a paid
	-- upgrade even if the call then errored, and a reported success that did not land is undone.
	call(store.setProgress, tx.uid, table.clone(tx.patch))
	local okAfter, after = call(store.getPet, tx.uid)
	if not okAfter or type(after) ~= "table" then
		return undo("Invalid", "setProgress")
	end
	for field, value in tx.patch do
		if after[field] ~= value then
			return undo("Invalid", "setProgress")
		end
	end
	return { ok = true, code = "Ok" }
end

------------------------------------------------------------------------ per-player lock
-- Mutating pet remotes run one at a time per player. Nothing in a commit yields today; the lock keeps
-- that true if a store ever does.
export type Locks = { [any]: boolean }

function PetOps.newLocks(): Locks
	return {}
end

-- Returns fn's result, or Busy when the key is already held or fn threw (the error text comes back as a
-- second value for the caller to log; it is never part of the result a client sees).
function PetOps.withLock(locks: Locks, key: any, fn: () -> any): (any, string?)
	if locks[key] then
		return { ok = false, code = "Busy" }, nil
	end
	locks[key] = true
	local ok, result = pcall(fn)
	locks[key] = nil
	if not ok then
		return { ok = false, code = "Busy" }, tostring(result)
	end
	return result, nil
end

return PetOps
