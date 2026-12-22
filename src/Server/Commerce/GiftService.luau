--!strict
-- Gifts between players (docs/robux12.md E3). A paid gift is first written into the BUYER's save (store.giftsOut, by the
-- receipt). This carries it to the friend through a mailbox DataStore, so it arrives whether they are here, left, or
-- rejoined elsewhere. Every message has the purchase id as its key and is applied once per save (store.giftsSeen), so
-- sending or collecting twice changes nothing.
--
-- Mailbox record "u_<userId>": { [giftId] = { kind = "gift" | "back", pass, name, from, at } }

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GiftService = {}

local STORE_NAME = "StoreGifts_v1"
local ATTEMPTS = 4
local COLLECT_SECONDS = 90 -- a gift sent from another server is picked up without a rejoin

local ds: any = nil
local store: any = nil
local onSent: ((Player, string) -> ())? = nil
local memory: { [string]: any } = {} -- Studio without API access: gifts still work inside the test server
local collecting: { [Player]: boolean } = {}

local function key(userId: number): string
	return "u_" .. tostring(userId)
end

-- UpdateAsync with retries. fn may return nil for "leave it as it is". ok, value.
local function update(userId: number, fn: (any) -> any): (boolean, any)
	if store == nil then
		local value = fn(memory[key(userId)])
		if value ~= nil then
			memory[key(userId)] = value
		end
		return true, memory[key(userId)]
	end
	for attempt = 1, ATTEMPTS do
		local ok, value = pcall(function()
			return store:UpdateAsync(key(userId), fn)
		end)
		if ok then
			return true, value
		end
		if attempt == ATTEMPTS then
			warn("Commerce: gift mailbox failed: " .. tostring(value))
			return false, nil
		end
		task.wait(attempt * 2)
	end
	return false, nil
end

local function post(toUserId: number, giftId: string, message: any): boolean
	local ok = update(toUserId, function(old: any)
		local box = if type(old) == "table" then old else {}
		if box[giftId] == nil then
			box[giftId] = message
		end
		return box
	end)
	return ok
end

-- Applies everything in the player's mailbox to their save, then clears what a confirmed save now holds. Yields.
function GiftService.collect(player: Player)
	if collecting[player] then
		return
	end
	collecting[player] = true
	local ok, err = pcall(function()
		local got, box = false, nil
		if store == nil then
			got, box = true, memory[key(player.UserId)]
		else
			got, box = pcall(function()
				return store:GetAsync(key(player.UserId))
			end)
		end
		if not got or type(box) ~= "table" or next(box) == nil or ds.get(player) == nil then
			return
		end
		local E = ds.engine
		local done: { [string]: boolean } = {}
		for giftId, m in table.clone(box) do
			local res = ds.act(player, function(s: any, ctx: any)
				if m.kind == "back" then
					return E.returnGift(s, ctx, giftId, m.pass, m.name)
				end
				local r = E.receiveGift(s, ctx, giftId, m.pass, m.name)
				s.grantSeq = (s.grantSeq or 0) + 1 -- a paid thing: the mailbox is cleared only after a confirmed save
				return r
			end)
			if res.ok and res.code == "Owned" then
				-- They had it already: it goes back to the buyer, who can choose somebody else.
				if post(m.from, giftId .. "_back", { kind = "back", pass = m.pass, name = player.DisplayName, from = player.UserId, at = os.time() }) then
					ds.act(player, function(s: any, ctx: any)
						E.markGiftSeen(s, ctx, giftId)
					end)
					done[giftId] = true
				end
			elseif res.ok or res.code == "Invalid" then
				done[giftId] = true
			end
		end
		if next(done) ~= nil and ds.saveConfirmed(player, 30) then
			update(player.UserId, function(old: any)
				if type(old) ~= "table" then
					return nil
				end
				for giftId, fine in done do
					if fine then
						old[giftId] = nil
					end
				end
				return old
			end)
		end
	end)
	collecting[player] = nil
	if not ok then
		warn("Commerce: collecting gifts failed for " .. player.Name .. ": " .. tostring(err))
	end
end

-- Sends one gift the buyer's save holds. Safe to call again for the same gift. Yields.
function GiftService.deliver(buyer: Player, giftId: string)
	local d = ds.get(buyer)
	local g = if d ~= nil and d.store ~= nil then d.store.giftsOut[giftId] else nil
	if g == nil then
		return
	end
	-- The buyer's save must hold the receipt before anybody else gets anything from it.
	if not ds.saveConfirmed(buyer, 30) then
		return -- tried again on the buyer's next join (GiftService.resume)
	end
	local sent = post(g.toUserId, giftId, { kind = "gift", pass = g.pass, name = buyer.DisplayName, from = buyer.UserId, at = os.time() })
	if not sent then
		return
	end
	ds.act(buyer, function(s: any)
		ds.engine.giftDelivered(s, giftId)
		s.queue.notifies[#s.queue.notifies + 1] = { key = "StoreGiftSent", params = { productId = g.pass, name = g.toName } }
	end)
	if onSent ~= nil then
		onSent(buyer, g.pass)
	end
	local friend = Players:GetPlayerByUserId(g.toUserId)
	if friend ~= nil then
		task.spawn(GiftService.collect, friend)
	end
end

-- On join: collect what is waiting, and send anything a crash left unsent.
function GiftService.resume(player: Player)
	GiftService.collect(player)
	local d = ds.get(player)
	if d ~= nil and d.store ~= nil then
		for giftId in table.clone(d.store.giftsOut) do
			task.spawn(GiftService.deliver, player, giftId)
		end
	end
end

-- sent(buyer, passId): a gift is safely in the friend's mailbox.
function GiftService.start(dataService: any, sent: ((Player, string) -> ())?)
	ds, onSent = dataService, sent
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		local reach = pcall(function()
			res:GetAsync("probe")
		end)
		store = if reach or not RunService:IsStudio() then res else nil
	elseif not RunService:IsStudio() then
		warn("Commerce: no gift mailbox: " .. tostring(res))
	end
	Players.PlayerRemoving:Connect(function(player)
		collecting[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(COLLECT_SECONDS)
			for _, player in Players:GetPlayers() do
				task.spawn(GiftService.collect, player)
			end
		end
	end)
end

return GiftService
