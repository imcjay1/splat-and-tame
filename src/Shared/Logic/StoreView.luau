--!strict
-- What each store item is to this player right now: one rule, read by the shelf that draws it and by the server that
-- decides whether to prompt, so a card can never offer what the server would refuse. Pure: Config tables are passed in.
--
-- view (built by Client/UI/Store/StoreState and Server/Commerce/CommerceService):
--   owned, trial   { [passId]: true }       restricted  boolean (may not buy random items)
--   pulls          premium pod pulls        day         { utc, robux, counts }   now  server time (os.time)
--   tickets        gate tickets bought, by product id
--   offlineOffer   coins Double it adds     hasModel    (modelKey) -> boolean
--   dev            Studio only: items without a Roblox id behave as if they had one
--
-- state: "hidden" | "owned" | "trial" | "buy" | "done" (pod complete) | "stopped" (plenty for today)

export type View = {
	owned: { [string]: boolean },
	trial: { [string]: boolean },
	restricted: boolean,
	pulls: { string },
	day: { utc: number, robux: number, counts: { [string]: number } },
	now: number,
	tickets: { [string]: number },
	offlineOffer: number,
	hasModel: (string) -> boolean,
	dev: boolean?,
}
export type Row = { id: string, state: string, variant: string? }

local StoreView = {}

StoreView.DAY = 86400

local function product(cfg: any, id: string): any
	return cfg.ProductById[id]
end

-- True when every model the item shows exists.
local function modelsReady(cfg: any, view: View, id: string): boolean
	local store = cfg.Store
	local animal = store.passAnimals[id]
	if animal ~= nil then
		local def = cfg.CreatureById[animal]
		return def ~= nil and view.hasModel(def.modelKey)
	end
	if id == "MasterpiecePod" or id == "MasterpieceSet" then
		for _, animalId in store.pod.fixedOrder do
			local def = cfg.CreatureById[animalId]
			if def == nil or not view.hasModel(def.modelKey) then
				return false
			end
		end
		return view.hasModel(store.pod.modelKey)
	end
	return true
end

function StoreView.seasonOver(store: any, id: string, now: number): boolean
	local ends = store.seasonEnds[id]
	return ends ~= nil and now >= ends
end

-- Robux of repeatables bought today and how many of this kind, with yesterday's numbers read as 0.
local function today(view: View): (number, { [string]: number })
	if view.day.utc ~= math.floor(view.now / StoreView.DAY) then
		return 0, {}
	end
	return view.day.robux, view.day.counts
end

-- Has the player had plenty of this today? price = what it costs (0 when unknown).
function StoreView.stopped(store: any, view: View, id: string, price: number): boolean
	local g = store.grants[id]
	if g == nil or g.kind == "Gift" then
		return false -- passes and gifts never count
	end
	local robux, counts = today(view)
	if store.dailyRobuxStop > 0 and robux + math.max(0, price) > store.dailyRobuxStop then
		return true
	end
	local max = store.dailyCounts[id]
	return max ~= nil and (counts[id] or 0) >= max
end

function StoreView.state(cfg: any, podLogic: any, view: View, id: string): string
	local store = cfg.Store
	local p = product(cfg, id)
	if p == nil or p.retired == true then
		return "hidden"
	end
	if store.coinItems[id] == true and store.coinsForSale ~= true then
		return "hidden"
	end
	-- An owned pass is always shown as owned, even out of season or off sale.
	if p.kind == "Pass" and view.owned[id] == true then
		return "owned"
	end
	if p.robloxId <= 0 and view.dev ~= true then
		return "hidden"
	end
	if not modelsReady(cfg, view, id) then
		return "hidden"
	end
	if view.restricted and store.hiddenWhenRestricted[id] == true then
		return "hidden"
	end
	local g = store.grants[id]
	local season = if g ~= nil and g.kind == "Gift" then g.pass else id
	if StoreView.seasonOver(store, season, view.now) then
		return "hidden"
	end
	if p.kind == "Pass" then
		if id == "FullPaintbox" then
			for _, part in store.paintbox do
				if view.owned[part] ~= true then
					return "buy"
				end
			end
			return "hidden" -- they have every part already
		end
		return if view.trial[id] == true then "trial" else "buy"
	end
	if id == "MasterpiecePod" or id == "MasterpieceSet" then
		local st = podLogic.status(store.pod, view.pulls)
		if id == "MasterpieceSet" and (st.round ~= 1 or st.inRound ~= 0) then
			return "hidden" -- the set is all three at once: only while none of them is owned
		end
		if st.complete then
			return "done"
		end
	end
	if string.sub(id, 1, 10) == "GateTicket" and (view.tickets[id] or 0) >= store.gateTicketsPerIsland then
		return "hidden" -- this island's ticket has been sold to them; coins open the rest
	end
	if id == "OfflineDouble" and view.offlineOffer <= 0 then
		return "hidden"
	end
	return if StoreView.stopped(store, view, id, p.priceRobux) then "stopped" else "buy"
end

-- The shelf: Config.Store.sections with only what this player may see. Owned cards go to the end of their section.
-- The premium pod splits after its first set: a finished card, and the Gold round as its own separate card.
function StoreView.sections(cfg: any, podLogic: any, view: View): { { id: string, rows: { Row } } }
	local out: { { id: string, rows: { Row } } } = {}
	for _, section in cfg.Store.sections do
		local first: { Row }, last: { Row } = {}, {}
		for _, id in section.items do
			local state = StoreView.state(cfg, podLogic, view, id)
			if state == "hidden" then
				continue
			end
			local gold = id == "MasterpiecePod" and state ~= "done" and podLogic.status(cfg.Store.pod, view.pulls).round >= 2
			if gold then
				table.insert(first, { id = id, state = state, variant = "Gold" })
				table.insert(last, { id = id, state = "done", variant = "Set" })
			else
				table.insert(if state == "owned" or state == "done" then last else first, { id = id, state = state })
			end
		end
		for _, r in last do
			table.insert(first, r)
		end
		if #first > 0 then
			table.insert(out, { id = section.id, rows = first })
		end
	end
	return out
end

-- The big card: the first of Config.Store.hero the player can still buy. boxSaves: does The Full Paintbox save this
-- player money at today's prices? The Gold round is never the hero: it is an extra, not the thing to push.
function StoreView.hero(cfg: any, podLogic: any, view: View, boxSaves: boolean): string?
	for _, id in cfg.Store.hero do
		local ok = StoreView.state(cfg, podLogic, view, id) == "buy"
		if id == "FullPaintbox" and not boxSaves then
			ok = false
		elseif id == "MasterpiecePod" and podLogic.status(cfg.Store.pod, view.pulls).round >= 2 then
			ok = false
		end
		if ok then
			return id
		end
	end
	return nil
end

-- The Full Paintbox for THIS player: what they still lack, what they would pay for a second time, and what it saves
-- against buying only the missing ones at today's prices. prices[id] nil = not loaded: then nothing is claimed.
export type Paintbox = { missing: { string }, already: { string }, separately: number?, saves: number?, show: boolean }
function StoreView.paintbox(store: any, owned: { [string]: boolean }, prices: { [string]: number }): Paintbox
	local missing: { string }, already: { string } = {}, {}
	local sum: number? = 0
	for _, id in store.paintbox do
		if owned[id] == true then
			table.insert(already, id)
		else
			table.insert(missing, id)
			local price = prices[id]
			sum = if price ~= nil and sum ~= nil then sum + price else nil
		end
	end
	local box = prices.FullPaintbox
	local saves = if sum ~= nil and box ~= nil then sum - box else nil
	return { missing = missing, already = already, separately = sum, saves = saves, show = saves ~= nil and saves > 0 and #missing > 0 }
end

-- The gate ticket for a stage's island ("GateTicketMeadow"); nil when the gate costs no coins or the island is unknown.
function StoreView.ticketFor(cfg: any, stageId: string): string?
	local stage = cfg.StageById[stageId]
	if stage == nil then
		return nil
	end
	for _, req in stage.gate do
		if req.kind == "Coins" and (req.amount or 0) > 0 then
			local id = "GateTicket" .. stage.island
			return if product(cfg, id) ~= nil then id else nil
		end
	end
	return nil
end

return StoreView
