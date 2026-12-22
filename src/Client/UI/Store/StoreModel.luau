--!strict
-- The Robux store's view-model: what each card shows and where everything goes. Pure (no Roblox, requires nothing: the
-- words are handed in once with StoreModel.use), so tests/robux12_ui.spec.luau covers it. What an item IS to this
-- player comes from Logic/StoreView.

local StoreModel = {}

local StoreCopy: any = nil
function StoreModel.use(copy: any)
	StoreCopy = copy
end

------------------------------------------------------------------------ art
-- icon key per item (docs/robux12.md G; the icons agent draws these). Until one exists, `fallback` is today's art.
StoreModel.ART = {
	DoubleCoins = { key = "shop_doublecoins", fallback = "coin", tile = "gold" },
	AutoTag = { key = "shop_autotag", fallback = "branch_blaster", tile = "teal" },
	BiggerPen = { key = "shop_biggerpen", fallback = "gate", tile = "green" },
	VIP = { key = "shop_vip", fallback = "crown", tile = "violet" },
	PetSlots = { key = "shop_petslots", fallback = "branch_companion", tile = "pink" },
	StarterSplash = { key = "shop_startersplash", fallback = "shop_petslots", tile = "orange" },
	Rollodillo = { key = "shop_rollodillo", fallback = "shop_petslots", tile = "teal" },
	Sledgehog = { key = "shop_sledgehog", fallback = "shop_petslots", tile = "blue" },
	FullPaintbox = { key = "shop_fullpaintbox", fallback = "chest", tile = "violet" },
	MasterpiecePod = { key = "shop_masterpiecepod", fallback = "shop_egg", tile = "pink" },
	MasterpieceSet = { key = "shop_masterpieceset", fallback = "shop_egg", tile = "violet" },
	LuckySplat1 = { key = "shop_luckysplat1", fallback = "stat_luck", tile = "green" },
	LuckySplat5 = { key = "shop_luckysplat5", fallback = "stat_luck", tile = "green" },
	LuckBoost30 = { key = "shop_luckboost", fallback = "stat_luck", tile = "teal" },
	LuckBoost120 = { key = "shop_luckboost120", fallback = "shop_luckboost", tile = "teal" },
	PaintStorm15 = { key = "shop_paintstorm", fallback = "lightning", tile = "blue" },
	CoinRush15 = { key = "shop_coinrush", fallback = "coin", tile = "gold" },
	GateTicketMeadow = { key = "shop_ticket_meadow", fallback = "gate", tile = "green" },
	GateTicketCandy = { key = "shop_ticket_candy", fallback = "gate", tile = "pink" },
	GateTicketCrystal = { key = "shop_ticket_crystal", fallback = "gate", tile = "blue" },
	GateTicketStorm = { key = "shop_ticket_storm", fallback = "gate", tile = "violet" },
	CoinHaulS = { key = "shop_coinhaul_s", fallback = "coin", tile = "gold" },
	CoinHaulM = { key = "shop_coinhaul_m", fallback = "coin", tile = "gold" },
	CoinHaulL = { key = "shop_coinhaul_l", fallback = "coin", tile = "gold" },
	OfflineDouble = { key = "shop_doubleit", fallback = "coin", tile = "teal" },
	Gift_BiggerPen = { key = "shop_gift_biggerpen", fallback = "shop_biggerpen", tile = "green" },
	Gift_DoubleCoins = { key = "shop_gift_doublecoins", fallback = "shop_doublecoins", tile = "gold" },
	Gift_AutoTag = { key = "shop_gift_autotag", fallback = "shop_autotag", tile = "teal" },
	Gift_PetSlots = { key = "shop_gift_petslots", fallback = "shop_petslots", tile = "pink" },
	Gift_VIP = { key = "shop_gift_vip", fallback = "shop_vip", tile = "violet" },
	Gift_Rollodillo = { key = "shop_gift_rollodillo", fallback = "shop_petslots", tile = "teal" },
	Gift_Sledgehog = { key = "shop_gift_sledgehog", fallback = "shop_petslots", tile = "blue" },
} :: { [string]: { key: string, fallback: string, tile: string } }

function StoreModel.art(id: string, has: (string) -> boolean): string
	local a = StoreModel.ART[id]
	if a == nil then
		return "star"
	end
	return if has(a.key) then a.key else a.fallback
end

function StoreModel.tile(id: string): string
	local a = StoreModel.ART[id]
	return if a then a.tile else "gold"
end

-- The animal to stand on the big card and the item page. The pod and the Set show their last animal.
function StoreModel.animalOf(cfg: any, id: string): string?
	local own = cfg.Store.passAnimals[id]
	if own ~= nil then
		return own
	end
	if id == "MasterpiecePod" or id == "MasterpieceSet" then
		return cfg.Store.pod.fixedOrder[#cfg.Store.pod.fixedOrder]
	end
	return nil
end

-- The Index row (IndexRow): the shop animals this player may know about, each with the item that brings it. An animal
-- shows when its item can be seen in the shop or it is already owned; none = no row at all.
function StoreModel.exclusives(cfg: any, stateOf: (string) -> string, have: { [string]: any }): { { id: string, item: string, found: boolean } }
	local itemOf: { [string]: string } = {}
	for item, animal in cfg.Store.passAnimals do
		itemOf[animal] = item
	end
	for _, animal in cfg.Store.pod.fixedOrder do
		itemOf[animal] = "MasterpiecePod"
	end
	local out = {}
	for _, a in cfg.StoreAnimals do
		local item = itemOf[a.id]
		local found = have[a.id] ~= nil
		if item ~= nil and (found or stateOf(item) ~= "hidden") then
			table.insert(out, { id = a.id, item = item, found = found })
		end
	end
	return out
end

------------------------------------------------------------------------ words
-- "1.5" and "2", never "2.0".
function StoreModel.num(n: number): string
	local r = math.floor(n * 100 + 0.5) / 100
	return if r == math.floor(r) then string.format("%d", r) else (string.gsub(string.format("%.2f", r), "0+$", ""))
end

-- Every number a StoreCopy line may use for this item. haul: coins of a Coin Haul for this player.
function StoreModel.params(cfg: any, id: string, haul: ((string) -> number)?, coins: ((number) -> string)?): { [string]: any }
	local store = cfg.Store
	local animal = StoreModel.animalOf(cfg, id)
	local def = if animal then cfg.CreatureById[animal] else nil
	local g = store.grants[id]
	local out: { [string]: any } = {
		penSlots = store.starter.penSlots, doubleMinutes = store.starter.doubleCoinsMinutes,
		vipCoins = math.floor(store.vip.coinBonus * 100 + 0.5), vipHours = store.vip.offlineHours,
		splatLuck = StoreModel.num(store.luckySplat.luck), rush = StoreModel.num(store.serverBoost.coinMultiplier),
		cap = math.floor(store.exclusives.penShareCap * 100 + 0.5), season = store.seasonLabels[id] or "",
		share = if def and def.coinShare then StoreModel.num(def.coinShare) else "",
	}
	if g ~= nil and g.kind == "Coins" and haul ~= nil then
		local n = haul(g.size)
		out.haul = if coins then coins(n) else tostring(n)
	end
	return out
end

-- Name, short line and page lines of a card. variant "Gold" = the premium pod's second round.
function StoreModel.words(cfg: any, id: string, variant: string?, params: { [string]: any }): { name: string, short: string, lines: { string } }
	local p = cfg.ProductById[id]
	if variant == "Gold" then
		return { name = StoreCopy.gold.name, short = StoreCopy.gold.short, lines = table.clone(StoreCopy.gold.lines) }
	end
	local c = StoreCopy.items[id]
	local lines: { string } = {}
	for _, line in (if c then c.lines else {}) do
		table.insert(lines, StoreCopy.fill(line, params))
	end
	return { name = if p then p.displayName else id, short = if c then StoreCopy.fill(c.short, params) else "", lines = lines }
end

-- What the pod still needs, for the round on screen only. nil once it is complete.
function StoreModel.podLine(status: any): string?
	if status.complete then
		return nil
	elseif status.gold then
		return StoreCopy.fill(StoreCopy.ui.goldLeft, { n = status.left })
	elseif status.left == 1 then
		return StoreCopy.ui.podLeftOne
	end
	return StoreCopy.fill(StoreCopy.ui.podLeft, { n = status.left })
end

-- What the button under a card says and does:
--   kind  "owned" | "done" | "stopped" | "loading" | "page" (opens the item page first: odds) | "buy"
-- A price is always on the button of anything that can be bought; until the live one has loaded it cannot buy, and says
-- why (trouble, from Prices): still loading, "Tap to try again" after a failure, or not on sale on Roblox.
export type Control = { kind: string, text: string }
function StoreModel.control(row: any, price: number?, random: boolean, trouble: string?): Control
	local ui = StoreCopy.ui
	if row.state == "owned" then
		return { kind = "owned", text = ui.yours }
	elseif row.state == "done" then
		return { kind = "done", text = ui.setDone }
	elseif row.state == "stopped" then
		return { kind = "stopped", text = ui.stopped }
	elseif price == nil or price <= 0 then
		return { kind = "loading", text = if trouble == "off" then ui.offSale elseif trouble == "failed" then ui.retry else ui.loading }
	end
	return { kind = if random then "page" else "buy", text = tostring(math.floor(price)) }
end

-- The shelf after the price rule only the client can apply: The Full Paintbox shows while it saves this player money.
function StoreModel.shelf(sections: { any }, box: any): { any }
	local out = {}
	for _, s in sections do
		local rows = {}
		for _, r in s.rows do
			if r.id ~= "FullPaintbox" or r.state == "owned" or box.show then
				table.insert(rows, r)
			end
		end
		if #rows > 0 then
			table.insert(out, { id = s.id, rows = rows })
		end
	end
	return out
end

------------------------------------------------------------------------ the page
-- PC, tablet and upright phones: the big card on top, then each section as a grid; scrolls down.
-- A phone on its side: one strip that scrolls sideways, the big card first, each section named above its first card.
export type Item = { kind: string, x: number, y: number, w: number, h: number, section: number?, row: number? }
export type Page = { axis: string, items: { Item }, canvas: number, cardW: number, cardH: number, btnH: number }

StoreModel.GAP = 18 -- 12 px between drawn cards: each draws a 3 px outline outside its box
StoreModel.EDGE = 6 -- room for the outline and the block edge at the ends of the canvas
StoreModel.TITLE_H = 30
StoreModel.MIN_PRICE_H = 48

function StoreModel.page(form: string, w: number, h: number, counts: { number }, hero: boolean, touch: number): Page
	local gap, edge = StoreModel.GAP, StoreModel.EDGE
	local btnH = math.max(StoreModel.MIN_PRICE_H, touch)
	local items: { Item } = {}
	if form == "phone" and w > h then
		local titleH = 22
		local cardW, cardH = 158, h - titleH - 16 -- 16: the block edge and the scroll bar
		local x = edge
		if hero then
			table.insert(items, { kind = "hero", x = x, y = 4, w = 300, h = h - 20 })
			x += 300 + gap
		end
		for s, n in counts do
			table.insert(items, { kind = "title", x = x, y = 0, w = math.max(cardW, n * (cardW + gap) - gap), h = titleH, section = s })
			for i = 1, n do
				table.insert(items, { kind = "card", x = x, y = titleH, w = cardW, h = cardH, section = s, row = i })
				x += cardW + gap
			end
		end
		return { axis = "X", items = items, canvas = x - gap + edge, cardW = cardW, cardH = cardH, btnH = btnH }
	end
	local inner = w - edge * 2
	local minW = if form == "phone" then 140 else 172
	local cols = math.max(1, math.floor((inner + gap) / (minW + gap)))
	local cardW = math.min(230, math.floor((inner - gap * (cols - 1)) / cols))
	local cardH = if form == "phone" then 212 else 240
	local y = 4
	if hero then
		local heroH = if form == "phone" then 230 else 216
		table.insert(items, { kind = "hero", x = edge, y = y, w = inner, h = heroH })
		y += heroH + gap
	end
	for s, n in counts do
		table.insert(items, { kind = "title", x = edge, y = y, w = inner, h = StoreModel.TITLE_H, section = s })
		y += StoreModel.TITLE_H + 6
		for i = 1, n do
			local c = (i - 1) % cols
			table.insert(items, { kind = "card", x = edge + c * (cardW + gap), y = y + math.floor((i - 1) / cols) * (cardH + gap), w = cardW, h = cardH, section = s, row = i })
		end
		y += math.ceil(n / cols) * (cardH + gap)
	end
	return { axis = "Y", items = items, canvas = y + edge, cardW = cardW, cardH = cardH, btnH = btnH }
end

-- The gate ticket button beside the gate card in the prompt dock (GateButton). On its right when there is room (PC,
-- tablet); else over it, inside the same band between the thumbs. Never on the card: the coin price stays in view.
StoreModel.GATE_GAP = 14 -- 8 px between drawn edges
function StoreModel.gateButton(card: { x: number, y: number, w: number, h: number }, ctx: any, touch: number): { x: number, y: number, w: number, h: number }
	local h = math.max(StoreModel.MIN_PRICE_H, touch)
	local w = math.min(card.w, 250)
	local x = card.x + card.w + StoreModel.GATE_GAP
	if ctx.compact ~= true and x + w <= ctx.viewW - (ctx.margin or 8) then
		return { x = x, y = card.y + card.h - h, w = w, h = h }
	end
	return { x = card.x + math.floor((card.w - w) / 2), y = card.y - StoreModel.GATE_GAP - h, w = w, h = h }
end

-- What it says, always with the price in front unless a ticket is already paid for. nil: draw nothing.
function StoreModel.gateText(offer: any): string?
	if offer == nil then
		return nil
	elseif offer.saved then
		return offer.label
	end
	return if type(offer.price) == "number" and offer.price > 0 then tostring(math.floor(offer.price)) .. "  " .. offer.label else nil
end

-- Inside a card: the picture tile, the name, the line (when there is room) and the button.
export type Card = { artH: number, artSize: number, nameY: number, nameH: number, lineY: number, lineH: number, btnY: number }
function StoreModel.card(w: number, h: number, btnH: number): Card
	local btnY = h - btnH - 12
	local nameH, lineH = 26, 20
	local artH = btnY - 8 - lineH - nameH - 4
	if artH < 64 then -- a short phone card: the line goes before the picture does (it is on the item page)
		lineH = 0
		artH = btnY - 8 - nameH - 4
	end
	artH = math.max(40, artH)
	return { artH = artH, artSize = math.floor(math.min(w * 0.8, artH - 4)), nameY = artH + 4, nameH = nameH, lineY = artH + 4 + nameH, lineH = lineH, btnY = btnY }
end

return StoreModel
