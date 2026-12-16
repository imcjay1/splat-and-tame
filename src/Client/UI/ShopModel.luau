--!strict
-- Shop view-model for the Paintbox shop (pass 7, docs/ui_brand.md section 10, mocks ui7_mock_shop_*). Pure: Config,
-- the blurbs and the asset check are passed in, so Lune tests it.
--   * three tabs: Passes (game passes), Boosts (developer products), Eggs (coin-priced pods from the pod shop);
--   * one card per item: art tile in the item's colour, name, one benefit line (phones use the short copy), and the
--     price control (gold Robux button, green coin button, Owned well, or Coming soon);
--   * the layout: one row of cards inside a well on tablet and PC, a carousel with the next card peeking in on phones.
-- The server decides every purchase; this only decides what the card shows.

local ShopModel = {}

ShopModel.TABS = { "Passes", "Boosts", "Eggs", "Blasters" } -- pass 9: Blasters (BlasterShelf, the blaster tiers)
ShopModel.TAB_KIND = { Passes = "Pass", Boosts = "Product", Eggs = "Egg" } :: { [string]: string }
-- 3D icon per tab (assets/ui7/icons keys): a treasure chest, a potion, an egg.
ShopModel.TAB_ICON = { Passes = "chest", Boosts = "shop_luckboost", Eggs = "egg", Blasters = "stat_paint" } :: { [string]: string }

ShopModel.MOST_POPULAR = "DoubleCoins"
ShopModel.BEST_VALUE = "VIP"

-- Art tile colour per product (Theme7.accent keys), from the art direction in the brand book (section 10).
ShopModel.TILE = {
	DoubleCoins = "gold", AutoTag = "teal", BiggerPen = "green", VIP = "violet", PetSlots = "pink",
	LuckyLure = "green", LuckBoost30 = "teal",
} :: { [string]: string }
ShopModel.EGG_TILE = "pink"

-- The ui7 art key per product (assets/ui7/icons/manifest.json "product").
ShopModel.ART = {
	DoubleCoins = "shop_doublecoins", AutoTag = "shop_autotag", BiggerPen = "shop_biggerpen", VIP = "shop_vip",
	PetSlots = "shop_petslots", LuckyLure = "shop_luckylure", LuckBoost30 = "shop_luckboost",
} :: { [string]: string }

export type Row = {
	id: string,
	kind: string, -- "Pass" | "Product" | "Egg"
	name: string,
	blurb: string,
	price: number,
	currency: string, -- "Robux" | "Coins"
	robloxId: number,
	slot: number?, -- pod shop slot (Eggs)
	state: string, -- "buy" | "owned" | "soon" | "poor" (coins short) | "soldOut" | "locked"
	ribbon: string?, -- "popular" | "best"
	tile: string, -- Theme7.accent key for the art tile
	art: string, -- Assets key to draw
	stock: number?,
	island: string?, -- an egg's pool island (its stage chip)
	islandId: string?, -- an egg's pool island id: its tile wears that island's colours, so pods are told apart (QA ui7 m5)
	promise: string?, -- a locked pod of an island not open yet: "Opens at Sugar Shelf" (grey card, padlock, faded art)
}

-- The art to draw: the ui7 art once its id is in Assets, else the old uploaded art, else the egg / star icon (which
-- is itself a ui7 key with a shape fallback). `has(key)` is Assets.has.
function ShopModel.artKey(productId: string, has: (string) -> boolean): string
	local key = ShopModel.ART[productId]
	if key and has(key) then
		return key
	end
	local old = "shop_" .. productId
	if has(old) then
		return old
	end
	return key or "star"
end

function ShopModel.ribbon(productId: string): string?
	if productId == ShopModel.BEST_VALUE then
		return "best"
	elseif productId == ShopModel.MOST_POPULAR then
		return "popular"
	end
	return nil
end

-- Passes and Boosts rows. blurbs[id] is the card line; short[id] the phone line (falls back to the long one).
function ShopModel.products(products: { any }, passes: { [string]: boolean }?, kind: string, blurbs: { [string]: string }?,
	short: { [string]: string }?, phone: boolean, has: (string) -> boolean): { Row }
	local out: { Row } = {}
	for _, p in products do
		if p.kind == kind then
			local owned = p.kind == "Pass" and passes ~= nil and passes[p.id] == true
			local long = if blurbs and blurbs[p.id] then blurbs[p.id] else ""
			local line = if phone and short and short[p.id] then short[p.id] else long
			table.insert(out, {
				id = p.id, kind = p.kind, name = p.displayName, blurb = line, price = p.priceRobux, currency = "Robux",
				robloxId = p.robloxId, state = if owned then "owned" elseif p.robloxId <= 0 then "soon" else "buy",
				ribbon = ShopModel.ribbon(p.id), tile = ShopModel.TILE[p.id] or "blue", art = ShopModel.artKey(p.id, has),
			})
		end
	end
	return out
end

-- The ui7 art key for a hub pod or stage egg (manifest "egg": a pod per hub pod, an egg per island and stage tier),
-- else the generic shop egg. `icons` is Icons7 (passed in so this stays pure).
function ShopModel.eggArt(eggId: string?, icons: any?): string
	if icons and eggId then
		return icons.key("egg", eggId, "shop_egg")
	end
	return "shop_egg"
end

-- The ui7 icon key for an island tab (manifest "island": one per island, Home and Hub share the hub), else "island".
function ShopModel.islandIcon(islandId: string?, icons: any?): string
	if icons and islandId then
		return icons.key("island", islandId, "island")
	end
	return "island"
end

-- QA ui7 m4 (round 3): the pod shop rolls slots 1-3 from the unlocked islands' pods, so with one island open all three
-- are the same pod (Logic/EggShop.build), which drew three identical "Meadow Pod" cards. One card per pod instead: the
-- stock of its slots summed, bought from the first slot that still has stock (the server buys by slot), "best" if
-- any of them is. Order of first appearance is kept. Each card is then a different pod with its own art and name.
function ShopModel.mergePods(rows: { any }): { any }
	local out: { any } = {}
	local byId: { [string]: { any } } = {}
	local order: { string } = {}
	for _, r in rows do
		local id = r.eggId or ("slot" .. tostring(r.slot))
		if byId[id] == nil then
			byId[id] = {}
			table.insert(order, id)
		end
		table.insert(byId[id], r)
	end
	for _, id in order do
		local group = byId[id]
		local rep = group[1]
		for _, r in group do
			if (r.stock or 0) > 0 then
				rep = r
				break
			end
		end
		local merged = table.clone(rep)
		local stock, best = 0, false
		local slots: { number } = {}
		for _, r in group do
			stock += math.max(0, r.stock or 0)
			best = best or r.best == true
			table.insert(slots, r.slot)
		end
		merged.stock = stock
		merged.soldOut = stock <= 0
		merged.best = best
		merged.slots = slots
		table.insert(out, merged)
	end
	return out
end

-- The hub pods of islands the player has not opened yet, as locked pod rows for the end of the shelf (locked is a
-- promise: one open pod no longer sits alone, and the next islands show what is coming). eggs: Config.Eggs (the rare
-- pod is skipped); islandById: Config.IslandById; isOpen(islandId): the island's _01 stage is unlocked (the server's
-- rule); opens(islandName): the worded promise. Sorted by island order; a pod already on the shelf is skipped.
function ShopModel.lockedPods(eggs: { any }, islandById: { [string]: any }, isOpen: (string) -> boolean, shown: { [string]: boolean },
	opens: (string) -> string): { any }
	local out: { any } = {}
	for _, e in eggs do
		if e.minRarity == nil and not shown[e.id] and not isOpen(e.island) then
			local isl = islandById[e.island]
			local name = if isl then isl.displayName else e.island
			table.insert(out, {
				slot = 0, eggId = e.id, name = e.displayName, poolIsland = e.island, islandName = name, price = e.price, stock = 0,
				soldOut = false, canAfford = false, locked = true, best = false, confirm = {}, promise = opens(name),
				order = if isl then isl.order else 99,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.order < b.order
	end)
	return out
end

-- A locked pod's art: its low-saturation version (manifest "eggLocked"), else its own art.
function ShopModel.eggLockedArt(eggId: string?, icons: any?): string
	local own = ShopModel.eggArt(eggId, icons)
	if icons and eggId then
		return icons.key("eggLocked", eggId, own)
	end
	return own
end

-- Eggs rows from PanelModels.podRows output (the pod shop's own maths: price, stock, lock and value).
function ShopModel.eggs(pods: { any }, icons: any?): { Row }
	local out: { Row } = {}
	for _, p in pods do
		local state = if p.locked or p.promise then "locked" elseif p.soldOut then "soldOut" elseif not p.canAfford then "poor" else "buy"
		table.insert(out, {
			id = p.eggId or ("slot" .. tostring(p.slot)), kind = "Egg", name = p.name, blurb = p.promise or p.valueText or p.islandName or "",
			price = p.price, currency = "Coins", robloxId = 0, slot = p.slot, state = state,
			ribbon = if p.best and not p.promise then "best" else nil, tile = if p.promise then "grey" else ShopModel.EGG_TILE,
			art = if p.promise then ShopModel.eggLockedArt(p.eggId, icons) else ShopModel.eggArt(p.eggId, icons), stock = p.stock,
			island = p.islandName, islandId = if p.promise then nil else p.poolIsland, promise = p.promise,
		})
	end
	return out
end

-- At most two ribbons on a screen (brand book 4.5): the first two in list order keep theirs.
function ShopModel.capRibbons(rows: { Row }, max: number?): { Row }
	local left = max or 2
	for _, r in rows do
		if r.ribbon then
			if left > 0 then
				left -= 1
			else
				r.ribbon = nil
			end
		end
	end
	return rows
end

------------------------------------------------------------------------ layout
export type Layout = {
	mode: string, -- "row" (all cards fit side by side) | "carousel" (scrolls sideways, the next card peeks in)
	cardW: number,
	cardH: number,
	gap: number,
	pad: number, -- inside the well
	canvasW: number, -- scrolling width of the card strip (== viewW in row mode)
	viewW: number,
	artH: number, -- the art tile
	breakout: number, -- how far the art rises above the tile's top edge
	artSize: number, -- the art image (square)
	nameY: number, nameH: number,
	blurbY: number, blurbH: number, blurbLines: number,
	btnY: number, btnH: number, btnInset: number,
	topRoom: number, -- room above the cards for the breakout art and the ribbons
}

ShopModel.PHONE_CARD_W = 158 -- design px (brand book 10)
ShopModel.GAP = 12 + 3 + 3 -- 12 px between DRAWN cards: each draws a 3 px outline outside its box (owner's spacing rule)
ShopModel.PAD = 12
ShopModel.MIN_CARD_W = 140

-- wellW, wellH: the card well's inner size in design px. n: cards on this tab. btnH: price button height (Theme7
-- component.shopCard.priceHeight for the form, never under the touch minimum).
function ShopModel.layout(form: string, wellW: number, wellH: number, n: number, btnH: number): Layout
	local phone = form == "phone"
	local gap, pad = ShopModel.GAP, ShopModel.PAD
	local count = math.max(1, n)
	local viewW = math.max(0, wellW - pad * 2)
	local fitW = math.floor((viewW - gap * (count - 1)) / count)
	local mode: string
	local cardW: number
	if not phone and fitW >= ShopModel.MIN_CARD_W then
		mode = "row"
		cardW = math.min(fitW, 260)
	else
		mode = "carousel"
		-- a phone shows two and a bit: the next card always peeks in so the strip reads as scrollable
		cardW = if phone then math.max(ShopModel.PHONE_CARD_W, math.floor((viewW - gap * 2) / 2.4)) else ShopModel.MIN_CARD_W
		if count * cardW + (count - 1) * gap <= viewW then
			mode = "row"
		end
	end
	local topRoom = if phone then 14 else 18
	local scrollBar = if mode == "carousel" then 10 else 0
	local cardH = math.max(160, wellH - pad * 2 - topRoom - scrollBar)
	local artShare = if phone then 0.36 else 0.46
	local artH = math.floor(cardH * artShare)
	local breakout = if phone then 12 else 16
	local btnInset = 12
	local btnY = cardH - btnH - btnInset
	local nameY = artH + (if phone then 6 else 10)
	local nameH = if phone then 26 else 30
	local blurbY = nameY + nameH
	local blurbLines = if phone then 1 else 3
	local blurbH = math.max(0, math.min(btnY - 6 - blurbY, blurbLines * 18))
	local stripW = count * cardW + (count - 1) * gap
	return {
		mode = mode, cardW = cardW, cardH = cardH, gap = gap, pad = pad,
		canvasW = if mode == "carousel" then stripW + pad * 2 else viewW + pad * 2, viewW = viewW + pad * 2,
		artH = artH, breakout = breakout, artSize = math.floor(math.min(cardW * 0.86, artH + breakout - 4)),
		nameY = nameY, nameH = nameH, blurbY = blurbY, blurbH = blurbH, blurbLines = blurbLines,
		btnY = btnY, btnH = btnH, btnInset = btnInset, topRoom = topRoom,
	}
end

-- x of card i (1-based) inside the strip; in row mode the row is centred in the well.
function ShopModel.cardX(l: Layout, i: number, n: number): number
	local strip = n * l.cardW + (n - 1) * l.gap
	local x0 = if l.mode == "row" then math.floor((l.viewW - strip) / 2) else l.pad
	return x0 + (i - 1) * (l.cardW + l.gap)
end

-- The price label: "199" for Robux (the glyph is drawn separately), coins abbreviated by the caller's formatter.
function ShopModel.priceText(row: Row, coins: ((number) -> string)?): string
	if row.currency == "Coins" then
		return if coins then coins(row.price) else tostring(row.price)
	end
	return tostring(math.floor(row.price))
end

-- A button label's text size: the token's size, but never taller than 58 percent of the button face (the rest is
-- the bevel and breathing room), so hero price digits sit inside the gold block (QA ui7 M3). faceH 0 = unknown.
ShopModel.LABEL_SHARE = 0.58
function ShopModel.labelSize(tokenSize: number, faceH: number, floor: number?): number
	if faceH <= 0 then
		return tokenSize
	end
	return math.max(floor or 12, math.min(tokenSize, math.floor(faceH * ShopModel.LABEL_SHARE)))
end

-- Natural width of a price label row in design px (glyph, gap, digits), for the fit check: digits are about
-- 0.62 of the text size wide in the hero face.
function ShopModel.priceWidth(text: string, size: number): number
	return size + 6 + math.ceil(#text * size * 0.62)
end

return ShopModel
