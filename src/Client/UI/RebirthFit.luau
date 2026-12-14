--!strict
-- Rebirth panel layout (UI polish 8, Rebirth, mock ui8_mock_rebirth.png). Pure: sizes in, rects out
-- (tests/ui8_rebirth.spec.luau walks them at six device sizes).
--   LEFT (about 44 percent), the deal card: a teal burst tile with "INCOME MULTIPLIER", "x1 -> x2" as the largest
--        text on the panel and one line under it; the cost; two now-to-after rows (income per second, the perk);
--        then ONE progress button (grey, filling teal with "3.1M / 10B coins", green "Hold to rebirth" at 100
--        percent) and the line under it. Phones keep the tile, the cost and the button; the two rows move under the
--        perks on the right.
--   RIGHT, "Pick a perk": a 2 x 2 choice grid (64 icon tile with a colour wash, name, effect in green, level), then
--        "You keep" and "Resets" as two wells of equal tiles (58 pt with 40 pt icons and a 14 pt label under each).
--        Phones scroll this column below the perks.
-- Rects are design px; a card's or button's rect is its whole footprint (face plus edge). Nothing closer than 8 pt.

local RebirthFit = {}

export type Rect = { x: number, y: number, w: number, h: number }

local function r(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

RebirthFit.GAP = 8
RebirthFit.CARD_GAP = 12
-- layout gaps that leave drawn gaps (QA ui8: measured on the outlines, which are drawn outside each frame) of at least
-- 8 pt, and 12 between cards: a 3 pt outline on both sides adds 6
local ROW_GAP = 14 -- well | well or button: 8 + 3 + 3
local CARDS = 20 -- card | card (a picked perk's outline is 4): 12 + 4 + 4
-- A4 large button, face plus edge, phone / tablet / PC
RebirthFit.LARGE = { phone = 56, tablet = 60, desktop = 64 }
-- A7 card icon tile, phone / tablet / PC
RebirthFit.ICON_TILE = { phone = 48, tablet = 56, desktop = 64 }
RebirthFit.KEEP_TILE = { phone = 52, tablet = 58, desktop = 58 }
RebirthFit.KEEP_ICON = 40

export type Deal = { caption: Rect?, now: Rect, arrow: Rect, after: Rect, line: Rect?, dealSize: number }
export type Perk = { card: Rect, tile: Rect, name: Rect, effect: Rect, level: Rect? }
export type Well = { rect: Rect, mark: Rect, title: Rect, tiles: { Rect }, labels: { Rect } }
export type Layout = {
	phone: boolean, stacked: boolean,
	left: Rect, hero: Rect, deal: Deal, cost: Rect, rows: { Rect }, button: Rect, caption: Rect?,
	right: Rect, rightContentH: number, heading: Rect, headCaption: Rect?, perks: { Perk }, keep: Well, resets: Well,
	rowsRight: boolean, -- phones: the two now-to-after rows sit in the right column
	keepTile: number,
}

local function well(x: number, y: number, n: number, tile: number, labelH: number): Well
	local pad = 12
	local g = 12 -- tile | tile: 8 + 2 + 2
	local w = pad * 2 + n * tile + (n - 1) * g
	local titleH = 24
	local tiles: { Rect } = {}
	local labels: { Rect } = {}
	local ty = pad + titleH + 12 -- the title | a tile's 2 pt outline
	for i = 1, n do
		local tx = pad + (i - 1) * (tile + g)
		tiles[i] = r(tx, ty, tile, tile)
		labels[i] = r(tx - 2, ty + tile + 10, tile + 4, labelH) -- 8 + the tile's 2 pt outline
	end
	return {
		rect = r(x, y, w, ty + tile + 10 + labelH + pad), mark = r(pad, pad, 22, titleH), title = r(pad + 22 + g, pad, w - pad * 2 - 22 - g, titleH),
		tiles = tiles, labels = labels,
	}
end

-- w, h: the panel body; form "phone" | "tablet" | "desktop"; minTouch: the touch target (design px); edge: a button's
-- block edge; cardEdge: a card's.
function RebirthFit.layout(w: number, h: number, form: string?, minTouch: number, edge: number?, cardEdge: number?): Layout
	local f = form or "phone"
	local phone = f == "phone"
	local bEdge = edge or 6
	local cEdge = cardEdge or 5
	local G = CARDS -- A1: between clusters, measured on the drawn outlines
	local g = RebirthFit.GAP
	local stacked = w < 560 -- portrait phones: the deal card over the perks
	local leftW = if stacked then w else math.floor((w - G) * 0.44)
	local pad = if phone then 12 else 16
	local inner = leftW - pad * 2
	local btnH = math.max((RebirthFit.LARGE :: any)[f] or 56, minTouch + bEdge)
	local btnW = math.min(inner, if phone then 280 else 360)
	local rowsLeft = not phone
	local rest = pad + RebirthFit.CARD_GAP + 28 + (if rowsLeft then 12 + 28 + ROW_GAP + 28 else 0) + ROW_GAP + btnH
		+ (if rowsLeft then 12 + 20 else 0) + pad + cEdge
	local heroH = math.floor(math.clamp(h - rest, 88, if stacked then 140 else 240))
	local hero = r(pad, pad, inner, heroH)
	-- inside the hero tile: the caption, the deal row (now chip, arrow, the after number), the line under it
	-- a short tile (phones) drops the caption and the line, so the deal stays the largest text on the panel
	local capH = if heroH >= 120 then 20 else 0
	local lineH = if heroH >= 132 then 20 else 0
	local top = 8 + (if capH > 0 then capH + g else 0)
	local bottom = if lineH > 0 then lineH + g + 8 else 8
	local dg = 12 -- now chip | arrow | the stroked number: 8 plus their outlines
	local dealSize = math.floor(math.clamp(heroH - top - bottom, 32, math.min(96, (inner - 2 * dg - 24) / 2.82)))
	local dy = top + math.floor((heroH - top - bottom - dealSize) / 2)
	local nowW = math.floor(dealSize * 0.9)
	local nowH = math.floor(dealSize * 0.66)
	local arrowS = math.floor(math.max(24, dealSize * 0.42))
	local afterW = math.floor(dealSize * 1.5)
	local rowW = nowW + dg + arrowS + dg + afterW
	local x0 = math.floor((inner - rowW) / 2)
	local deal: Deal = {
		caption = if capH > 0 then r(12, 8, inner - 24, capH) else nil,
		now = r(x0, dy + math.floor((dealSize - nowH) / 2), nowW, nowH),
		arrow = r(x0 + nowW + dg, dy + math.floor((dealSize - arrowS) / 2), arrowS, arrowS),
		after = r(x0 + nowW + dg + arrowS + dg, dy, afterW, dealSize),
		line = if lineH > 0 then r(12, heroH - 8 - lineH, inner - 24, lineH) else nil,
		dealSize = dealSize,
	}
	local y = pad + heroH + RebirthFit.CARD_GAP
	local cost = r(pad, y, inner, 28)
	y += 28
	local rows: { Rect } = {}
	if rowsLeft then
		y += 12 -- the cost line | a well's 3 pt outline
		rows[1] = r(pad, y, inner, 28)
		y += 28 + ROW_GAP
		rows[2] = r(pad, y, inner, 28)
		y += 28
	end
	y += ROW_GAP
	local button = r(pad + math.floor((inner - btnW) / 2), y, btnW, btnH)
	y += btnH
	local caption: Rect? = nil
	if rowsLeft then
		y += 12 -- the button's 3 pt outline | the caption
		caption = r(pad, y, inner, 20)
		y += 20
	end
	y += pad
	local left = r(0, 0, leftW, if stacked then y + cEdge else h)
	-- the right column (under the deal card on a portrait phone)
	local rx = if stacked then 0 else leftW + G
	local ry = if stacked then left.h + G else 0
	local rw = if stacked then w else w - rx
	local headH = 32
	local heading = r(0, 0, if phone then rw else math.floor(rw * 0.5), headH)
	local headCaption = if phone then nil else r(math.floor(rw * 0.5) + g, 6, rw - math.floor(rw * 0.5) - g, 24)
	local cardH = if phone then 64 else (if f == "tablet" then 92 else 80)
	local tile = (RebirthFit.ICON_TILE :: any)[f] or 48
	local cw = math.floor((rw - CARDS) / 2)
	local perks: { Perk } = {}
	local py = headH + 12 -- the heading | a perk card's 4 pt outline
	for i = 1, 4 do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local card = r(col * (cw + CARDS), py + row * (cardH + cEdge + CARDS), cw, cardH + cEdge)
		local tx = 12 + tile + 12
		local tw = cw - tx - 12
		local name, effect, level
		if phone then
			name = r(tx, 10, tw, 22)
			effect = r(tx, 10 + 22 + 4, tw, 20)
			level = nil
		else
			local block = 24 + 4 + 20 + 4 + 18
			local ty = math.floor((cardH - block) / 2)
			name = r(tx, ty, tw, 24)
			effect = r(tx, ty + 28, tw, 20)
			level = r(tx, ty + 52, tw, 18)
		end
		perks[i] = { card = card, tile = r(12, math.floor((cardH - tile) / 2), tile, tile), name = name, effect = effect, level = level }
	end
	local y2 = py + 2 * (cardH + cEdge) + CARDS + CARDS
	local rowsRight = not rowsLeft
	if rowsRight then
		rows[1] = r(0, y2, rw, 28)
		y2 += 28 + ROW_GAP
		rows[2] = r(0, y2, rw, 28)
		y2 += 28 + CARDS
	end
	local kt = (RebirthFit.KEEP_TILE :: any)[f] or 52
	local keep = well(0, y2, 4, kt, 16)
	local resets = well(keep.rect.w + CARDS, y2, 2, kt, 16)
	if resets.rect.x + resets.rect.w > rw then
		-- too narrow for both side by side: Resets goes under You keep
		resets = well(0, y2 + keep.rect.h + CARDS, 2, kt, 16)
	else
		-- the Resets well takes the rest of the row
		resets.rect.w = rw - resets.rect.x
		resets.title = r(resets.title.x, resets.title.y, resets.rect.w - resets.title.x - 12, resets.title.h)
	end
	local contentH = resets.rect.y + resets.rect.h
	return {
		phone = phone, stacked = stacked, left = left, hero = hero, deal = deal, cost = cost, rows = rows, button = button, caption = caption,
		right = r(rx, ry, rw, h - ry), rightContentH = math.max(h - ry, contentH), heading = heading, headCaption = headCaption, perks = perks,
		keep = keep, resets = resets, rowsRight = rowsRight, keepTile = kt,
	}
end

-- The layout as a rect tree for the spacing walk (PetsUi/PageLayout.violations): cards, buttons, text and art.
-- line: the outline drawn outside the rect (PetsUi/PageLayout.drawnGap measures from it)
export type Node = { name: string, kind: string, rect: Rect, children: { Node }?, contentH: number?, line: number? }
local function node(name: string, kind: string, rect: Rect, children: { Node }?, line: number?): Node
	return { name = name, kind = kind, rect = rect, children = children, line = line }
end
function RebirthFit.tree(L: Layout): Node
	local d = L.deal
	local heroKids: { Node } = { node("Now", "card", d.now), node("Arrow", "art", d.arrow), node("After", "text", d.after, nil, 4) } -- the big number's ink stroke
	if d.caption then
		table.insert(heroKids, node("Caption", "text", d.caption))
	end
	if d.line then
		table.insert(heroKids, node("Line", "text", d.line))
	end
	local leftKids: { Node } = { node("Hero", "card", L.hero, heroKids, 0), node("Cost", "text", L.cost), node("Button", "button", L.button) } -- the burst tile has no outline
	if L.caption then
		table.insert(leftKids, node("Caption", "text", L.caption))
	end
	local rightKids: { Node } = { node("Heading", "text", L.heading) }
	if L.headCaption then
		table.insert(rightKids, node("HeadCaption", "text", L.headCaption))
	end
	for i, rr in L.rows do
		table.insert(if L.rowsRight then rightKids else leftKids, node("Row" .. i, "chip", rr, nil, 3)) -- a row well, 3 pt outline
	end
	for i, p in L.perks do
		-- name, effect and level are the lines of one text block (A1 measures outlined edges)
		local last = p.level or p.effect
		local kids = { node("Tile", "tile", p.tile, nil, 2), node("Words", "text", r(p.name.x, p.name.y, p.name.w, last.y + last.h - p.name.y)) }
		table.insert(rightKids, node("Perk" .. i, "card", p.card, kids, 4)) -- the picked perk's outline is 4
	end
	for _, wl in { { "Keep", L.keep }, { "Resets", L.resets } } do
		local w = wl[2] :: Well
		local kids = { node("Mark", "art", w.mark), node("Title", "text", w.title) }
		for i, t in w.tiles do
			table.insert(kids, node("Tile" .. i, "tile", t, nil, 2))
		end
		table.insert(rightKids, node(wl[1] :: string, "card", w.rect, kids))
	end
	local right = node("Right", "group", L.right, rightKids)
	right.contentH = L.rightContentH
	return node("Page", "group", r(0, 0, math.max(L.left.w, L.right.x + L.right.w), math.max(L.left.h, L.right.y + L.right.h)), { node("Left", "card", L.left, leftKids), right })
end

return RebirthFit
