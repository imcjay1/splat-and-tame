--!strict
-- The Blasters shop tab's view-model (pass 9, blasters9). Pure: Config, the tier rules (Logic/BlasterTiers), the
-- copy and the formatters are passed in, so Lune tests it (tests/blasters9_ui.spec.luau).
--   * one Paintbox card per tier, in order: a 3D preview tile (ViewportFrame, the model turning slowly), the name,
--     its paint speed against the starter (and its splash), what opens it or its price, and one button:
--     Equipped (a quiet well), Equip (blue), Buy (green with the coin), Short (grey, says the price) or Locked
--     (grey, says the stage that opens it);
--   * the layout: one row of cards inside a well when they fit, else a carousel with the next card peeking in.

local BlasterShopModel = {}

BlasterShopModel.PAD = 12 -- the well's inside padding
BlasterShopModel.MIN_CARD_W = 150
BlasterShopModel.MAX_CARD_W = 220
BlasterShopModel.PHONE_CARD_W = 150
BlasterShopModel.MIN_ART = 72 -- the 3D preview never gets smaller than this

export type Row = {
	id: string,
	order: number,
	kitId: string,
	name: string,
	paintColour: number,
	state: string, -- "equipped" | "owned" | "buy" | "short" | "locked"
	price: number,
	statText: string, -- "Paint x1.3" (and "+6% splash")
	infoText: string, -- what opens it ("Reach Windmill Rise"), its price line, or "Yours for good"
	buttonText: string,
	isNew: boolean, -- open, not bought, and its opening moment not shown yet
}

export type Rect = { x: number, y: number, w: number, h: number }
export type CardRects = { card: Rect, art: Rect, name: Rect, stat: Rect, info: Rect, button: Rect }
export type Layout = { mode: string, canvasW: number, viewW: number, wellH: number, cardW: number, cardH: number, gap: number, cards: { CardRects }, side: boolean? }
export type Sizes = { heading: number, label: number, button: number, touch: number, cardSide: number, cardBottom: number, phone: boolean }

local function render(template: string, params: { [string]: any }): string
	return (string.gsub(template, "{(%w+)}", function(k: string): string
		local v = params[k]
		return if v == nil then "{" .. k .. "}" else tostring(v)
	end))
end

-- "x1.3": one decimal, never "x1.0" for a faster tier (rounded up to the next tenth there).
function BlasterShopModel.multText(m: number): string
	local tenth = math.floor(m * 10 + 0.5) / 10
	if m > 1 and tenth <= 1 then
		tenth = 1.1
	end
	return string.format("%.1f", tenth)
end

-- config: the whole Config (Blasters, Stages, Economy); tiers: Logic/BlasterTiers; state: the ClientState (coins,
-- highestStage, blasters); copy: Copy.blasters; stageName(order) -> display name; coins(n) -> "1.2K".
function BlasterShopModel.rows(config: any, tiers: any, state: any, copy: any, stageName: (number) -> string, coins: (number) -> string): { Row }
	local out: { Row } = {}
	local seen = if state and type(state.blasters) == "table" then state.blasters.seen else nil
	for _, t in tiers.list(config.Blasters) do
		local status = tiers.status(config, state, t.id)
		local price = tiers.price(config, t)
		local mult = tiers.paintSpeed(t)
		local stat = if t.id == config.Blasters.starter then copy.starterStat else render(copy.paint, { mult = BlasterShopModel.multText(mult) })
		if (t.splash or 0) > 0 then
			stat ..= "  " .. render(copy.splash, { pct = math.floor(t.splash * 100 + 0.5) })
		end
		local state_ = string.lower(status)
		local info: string
		local button: string
		if state_ == "equipped" then
			info, button = copy.ownedLine, copy.equipped
		elseif state_ == "owned" then
			info, button = copy.ownedLine, copy.equip
		elseif state_ == "locked" then
			info, button = render(copy.opensAt, { stage = stageName(t.unlockStage) }), copy.locked
		else
			info, button = copy.buyLine, coins(price)
		end
		table.insert(out, {
			id = t.id, order = t.order, kitId = t.kitId, name = t.name, paintColour = t.paintColour, state = state_,
			price = price, statText = stat, infoText = info, buttonText = button,
			isNew = (state_ == "buy" or state_ == "short") and not (type(seen) == "table" and seen[t.id] == true),
		})
	end
	return out
end

-- The tier the shelf should scroll to on open: the newest one the player can act on (buy or short), else the
-- equipped one.
function BlasterShopModel.focus(rows: { Row }): number
	local best = 1
	for i, r in rows do
		if r.state == "equipped" then
			best = i
		end
	end
	for i, r in rows do
		if r.state == "buy" or r.state == "short" then
			best = i
		end
	end
	return best
end

-- The well height the Blasters tab asks for: the content band less the list's top padding (and the caption row
-- when it has one). QA pass 9, v144: the old floor of 220 made the phone shelf taller than its band at 844x390, so
-- Buy and Equip sat under the fold; a phone card now fits the band instead (layout's "side" cards).
function BlasterShopModel.wellFor(contentH: number, captionH: number, phone: boolean): number
	if phone then
		return math.max(0, contentH - 4 - captionH)
	end
	return math.max(220, contentH - captionH - 16)
end

-- The phone card when the band is short (QA pass 9, v144): the preview on the left, the name, the two lines and
-- Buy / Equip stacked on its right, tighter padding, the carousel's bar drawn over the well's bottom padding.
BlasterShopModel.SIDE = { pad = 12, top = 8, inner = 11, textGap = 12, textW = 150 } -- inner: 8 past the button's outline

-- The shelf inside a well W x H (design px). Card rects are in strip space (the carousel's canvas, or the well).
function BlasterShopModel.layout(W: number, H: number, n: number, sz: Sizes): Layout
	local count = math.max(1, n)
	local pad = BlasterShopModel.PAD
	-- 12 px between DRAWN cards: each draws its outline outside its box
	local gap = 12 + sz.cardSide * 2
	local viewW = math.max(0, W - pad * 2 - sz.cardSide * 2)
	local fitW = math.floor((viewW - gap * (count - 1)) / count)
	local mode = "row"
	local cardW = math.min(fitW, BlasterShopModel.MAX_CARD_W)
	if sz.phone or fitW < BlasterShopModel.MIN_CARD_W then
		-- phones show two and a bit so the strip reads as scrollable
		cardW = if sz.phone then math.max(BlasterShopModel.PHONE_CARD_W, math.floor((viewW - gap * 2) / 2.4)) else BlasterShopModel.MIN_CARD_W
		mode = if count * cardW + (count - 1) * gap <= viewW then "row" else "carousel"
	end
	local scrollBar = if mode == "carousel" then 10 else 0
	local top = pad + sz.cardSide
	local btnH = math.max(sz.button, sz.touch)
	local inner = 12 -- 8 px or more between the card's edge and the button's drawn outline
	local nameH = sz.heading + 4
	local lineH = sz.label + 4
	local fixed = inner + 8 + nameH + 4 + lineH + 4 + lineH + 12 + btnH + inner -- 12: 8 drawn above the button's outline
	if sz.phone and H < top + fixed + BlasterShopModel.MIN_ART + pad + sz.cardBottom + scrollBar then
		-- a short phone band: side cards that fit it, so Buy shows without scrolling
		local S = BlasterShopModel.SIDE
		local sTop = S.pad + sz.cardSide
		nameH, lineH = sz.heading + 1, sz.label + 1 -- the text rows fit their glyphs tightly (fitted labels); nav10: 3 px back for the 44 pt tab row
		local cardH = math.max(S.top + nameH + 4 + lineH + 4 + lineH + S.inner + btnH + S.inner, H - sTop - S.pad - sz.cardBottom)
		local art = math.max(BlasterShopModel.MIN_ART, math.min(cardH - S.inner * 2, 120)) -- 120: the third card peeks in
		local cw = S.inner + art + S.textGap + S.textW + S.inner
		local sgap = 12 + sz.cardSide * 2
		local sx0 = S.pad + sz.cardSide
		local cards: { CardRects } = {}
		for i = 1, count do
			local x = sx0 + (i - 1) * (cw + sgap)
			local y = sTop
			local tx = x + S.inner + art + S.textGap
			local ny = y + S.top
			local sy = ny + nameH + 4
			local iy = sy + lineH + 4
			cards[i] = {
				card = { x = x, y = y, w = cw, h = cardH },
				art = { x = x + S.inner, y = y + math.floor((cardH - art) / 2), w = art, h = art },
				name = { x = tx, y = ny, w = S.textW, h = nameH },
				stat = { x = tx, y = sy, w = S.textW, h = lineH },
				info = { x = tx, y = iy, w = S.textW, h = lineH },
				button = { x = tx, y = y + cardH - S.inner - btnH, w = S.textW, h = btnH },
			}
		end
		local stripW = count * cw + (count - 1) * sgap
		return {
			mode = "carousel", side = true, viewW = W, cardW = cw, cardH = cardH, gap = sgap, cards = cards,
			wellH = math.max(H, sTop + cardH + sz.cardBottom + S.pad),
			canvasW = stripW + sx0 * 2,
		}
	end
	-- the card grows the well when the panel is short (a landscape phone): the list scrolls, nothing squashes
	local cardH = math.max(fixed + BlasterShopModel.MIN_ART, H - top - pad - sz.cardBottom - scrollBar)
	local artH = cardH - fixed
	local stripW = count * cardW + (count - 1) * gap
	local x0 = if mode == "row" then math.floor((W - stripW) / 2) else pad + sz.cardSide
	local cards: { CardRects } = {}
	for i = 1, count do
		local x = x0 + (i - 1) * (cardW + gap)
		local y = top
		local ay = y + inner
		local ny = ay + artH + 8
		local sy = ny + nameH + 4
		local iy = sy + lineH + 4
		cards[i] = {
			card = { x = x, y = y, w = cardW, h = cardH },
			art = { x = x + inner, y = ay, w = cardW - inner * 2, h = artH },
			name = { x = x + inner, y = ny, w = cardW - inner * 2, h = nameH },
			stat = { x = x + inner, y = sy, w = cardW - inner * 2, h = lineH },
			info = { x = x + inner, y = iy, w = cardW - inner * 2, h = lineH },
			button = { x = x + inner, y = y + cardH - inner - btnH, w = cardW - inner * 2, h = btnH },
		}
	end
	return {
		mode = mode, viewW = W, cardW = cardW, cardH = cardH, gap = gap, cards = cards,
		wellH = math.max(H, top + cardH + sz.cardBottom + pad + scrollBar),
		canvasW = if mode == "carousel" then stripW + (pad + sz.cardSide) * 2 else W,
	}
end

-- Buy is two taps (QA pass 9, v144: the Sprinkler, 13.7K, was bought by the two clicks that opened the Shop and its
-- Blasters tab, the second landing on a Buy drawn under the pointer). A tap within GUARD s of the shelf being shown
-- (drawn, or moved on screen by a tab swap: v145 bought the Bubble Blaster with taps at 0.12 and 0.27 s after a tab
-- switch) is ignored; the first real tap arms it for ARM s; a second tap while armed buys, but only GAP s or more
-- after the first. shownAt: when the shelf last appeared or moved; armedAt: when it was armed (0 = not armed).
BlasterShopModel.BUY_GUARD = 0.4
BlasterShopModel.BUY_ARM = 3
BlasterShopModel.BUY_GAP = 0.25
function BlasterShopModel.buyStep(now: number, shownAt: number, armedAt: number): string
	if now - shownAt < BlasterShopModel.BUY_GUARD then
		return "ignore"
	end
	if armedAt > 0 and now - armedAt <= BlasterShopModel.BUY_ARM then
		if now - armedAt < BlasterShopModel.BUY_GAP then
			return "ignore"
		end
		return "buy"
	end
	return "arm"
end

-- The armed label: the price question where the button has room, else one word with no coin (QA pass 9, v145:
-- "Buy for 14K?" and its coin took 137 pt on a 115 pt PC button).
BlasterShopModel.CONFIRM_FULL_W = 170
function BlasterShopModel.confirmText(buttonW: number, price: string, copy: any): (string, boolean)
	if buttonW >= BlasterShopModel.CONFIRM_FULL_W then
		return (string.gsub(copy.confirmBuy, "{price}", price)), true
	end
	return copy.confirmShort, false
end

-- Which tiers changed affordability since the last look (the shelf re-renders only then, not on every coin).
function BlasterShopModel.affordKey(rows: { Row }, coins: number): string
	local parts = {}
	for _, r in rows do
		if r.state == "buy" or r.state == "short" then
			table.insert(parts, r.id .. "=" .. (if coins >= r.price then "1" else "0"))
		end
	end
	return table.concat(parts, ",")
end

return BlasterShopModel
