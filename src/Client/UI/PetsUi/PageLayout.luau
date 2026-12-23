--!strict
-- The one-page Pets panel (owner request, 14 Dec 2026: "integrated all into one single page"; 15 Dec: everything
-- visible at once). Pure: sizes in, rects out, so Lune walks every rect at phone, tablet and PC sizes
-- (tests/ui_pets_one.spec.luau). Four modes:
--   "three"   PC and tablet landscape (body at least THREE_W wide): the team strip across the top, then three
--             columns: the grid (about 44 percent; it scrolls, it is a collection, and "Get more pets" is its first
--             tile so it is always in view), the selected pet's detail card (about 28) and the Upgrade card with the
--             fuse ladder (about 28). The strip, the detail card and the Upgrade card never scroll.
--   "phone"   landscape phones: two columns. The team strip (44 pt slots) and one filter button head the grid column;
--             the detail column runs the full height with a compact card: a 64 pt render with name, level, rarity
--             and power beside it, Equip / Level up / Release in one row, then the ladder strip (three steps and
--             the fuse button). All of that is on the first screen; the result line, Substitutes and the boosts
--             follow below it.
--   "two"     narrower PC and tablet bodies: the strip on top, the grid (60) and a scrolling detail column (40)
--             with the Upgrade card under the detail card.
--   "stacked" portrait phones (a body under STACK_W wide): the grid over the scrolling detail column.
-- Spacing (QA ui8: gaps measured on DRAWN edges): a UIStroke outline is drawn outside its frame, so every element's
-- drawn edge is its rect grown by its outline (LINE by kind; a rarity frame is up to 5). Drawn gaps are at least 8 pt
-- between any two elements and 12 pt between two cards. Text sizes are the real Theme7 tokens (PC: heading 26,
-- bodyL 20, label 16), and every text rect is at least its token's line height.

local PageLayout = {}

PageLayout.GAP = 8 -- the smallest drawn gap
PageLayout.CARD_GAP = 12 -- the smallest drawn gap between two cards
PageLayout.PAD = 16 -- inside a card
PageLayout.STACK_W = 560
PageLayout.CHIP_H = 40
PageLayout.THREE_W = 860 -- a non-phone body at least this wide gets three columns
-- outline thickness drawn outside each kind of element (Blocks7 / UiKit strokes); a tile's is the thickest rarity frame
PageLayout.LINE = { card = 3, button = 3, chip = 2, tile = 5, step = 4, text = 0, art = 0, group = 0 } :: { [string]: number }
-- layout gaps that leave the drawn gaps above (a gap plus both outlines)
local COL_GAP = 20 -- card | card: 12 + 3 + 3, rounded up to the 4 pt grid
local TILE_GAP = 18 -- tile | tile: 8 + 5 + 5
local CTRL_GAP = 14 -- button or card | button or card inside a cluster: 8 + 3 + 3
local TEXT_GAP = 14 -- text | a 5 pt framed tile: 8 + 5, rounded up

export type Rect = { x: number, y: number, w: number, h: number }
-- kind: "card" | "tile" | "step" | "button" | "chip" | "text" | "art" | "group". Children are in their parent's
-- coordinates. line: the outline drawn outside the rect (default by kind).
export type Node = { name: string, kind: string, rect: Rect, children: { Node }?, contentH: number?, line: number? }

local function r(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

local function node(name: string, kind: string, rect: Rect, children: { Node }?, line: number?): Node
	return { name = name, kind = kind, rect = rect, children = children, line = line }
end

------------------------------------------------------------------------ team strip
export type Strip = {
	rect: Rect, label: Rect, slots: { Rect }, boost: Rect, chips: { Rect }, -- chips: Sort, Show (phones only)
	best: Rect, -- pass 9: Equip best, a button with its words on tablet and PC; zero wide on phones (Panels/Pets bestTile)
	slotSize: number,
}

-- slotCount: open slots plus the one locked slot shown. phone: the compact sizes. A phone's slots are touch targets
-- of at least MIN_SLOT_PHONE (44 pt): the boost line gives up its room first when they would be smaller.
PageLayout.MIN_SLOT_PHONE = 44
PageLayout.BEST_W = 150
function PageLayout.strip(w: number, h: number, slotCount: number, phone: boolean): Strip
	local pad = if phone then 8 else PageLayout.PAD
	local right = w - pad
	local label: Rect
	local best: Rect
	local x0: number
	local boostW = if phone then 112 else 160
	local boostRight: number
	if phone then
		-- no Equip best here: it is the grid's first tile, with its name (a bare crown told nobody what it did)
		best = r(pad, 8, 0, h - 16)
		label = r(pad, 8, 0, h - 16)
		x0 = pad + 6 -- a slot's 5 pt frame inside the card
		boostRight = right
	else
		local bh = math.min(h - 16, 48)
		best = r(right - PageLayout.BEST_W, (h - bh) / 2, PageLayout.BEST_W, bh)
		label = r(pad, 8, 96, h - 16)
		x0 = label.x + 96 + TEXT_GAP
		boostRight = best.x - TEXT_GAP
	end
	local boost = r(boostRight - boostW, 8, boostW, h - 16)
	local n = math.max(1, slotCount)
	local function sizeFor(room: number): number
		return math.floor(math.min(h - 20, (room - (n - 1) * TILE_GAP) / n))
	end
	local minSlot = if phone then PageLayout.MIN_SLOT_PHONE else 28
	-- the last slot (a 5 pt framed tile) keeps TILE_GAP from the boost text or the Equip best button
	local size = sizeFor(boost.x - TILE_GAP - x0)
	if size < minSlot then
		-- the slots matter more than the boost line (the detail card says each pet's boost)
		boost = r(boostRight, 8, 0, h - 16)
		size = sizeFor(if phone then right - x0 else best.x - TILE_GAP - x0)
	end
	size = math.max(16, size)
	local slots: { Rect } = {}
	local sy = math.floor((h - size) / 2)
	for i = 1, n do
		slots[i] = r(x0 + (i - 1) * (size + TILE_GAP), sy, size, size)
	end
	return { rect = r(0, 0, w, h), label = label, slots = slots, boost = boost, best = best, chips = {}, slotSize = size }
end

------------------------------------------------------------------------ grid
-- head: room kept at the top of the scroll, above the first row (a landscape phone's Level all and Fuse all)
export type Grid = { well: Rect, pad: number, cols: number, cellW: number, cellH: number, gap: number, contentH: number, head: number? }

-- The grid well and its cells for `tiles` tiles ("Get more pets" first, then the pets). cellH includes the block edge.
function PageLayout.grid(well: Rect, tiles: number, phone: boolean, edge: number): Grid
	local pad = if phone then 14 else 16 -- a 5 pt rarity frame plus 8 of air clears the well (Kit7.SCROLL_PAD + 5, iPad 16 Dec)
	local gap = TILE_GAP
	local inner = well.w - pad * 2 - 8 -- 8 for the scroll bar
	local minCell = if phone then 84 else 100
	local cols = math.clamp(math.floor((inner + gap) / (minCell + gap)), 2, 6)
	local cellW = math.floor((inner - (cols - 1) * gap) / cols)
	local cellH = math.floor(cellW * 1.25) + edge -- a grid card is 4:5 (A5)
	local rows = math.ceil(math.max(1, tiles) / cols)
	return { well = well, pad = pad, cols = cols, cellW = cellW, cellH = cellH, gap = gap, contentH = pad * 2 + rows * cellH + (rows - 1) * gap }
end

function PageLayout.cell(g: Grid, i: number): Rect
	local col = (i - 1) % g.cols
	local row = math.floor((i - 1) / g.cols)
	return r(g.pad + col * (g.cellW + g.gap), g.pad + (g.head or 0) + row * (g.cellH + g.gap), g.cellW, g.cellH)
end

-- Inside one pet tile (w by h including the block edge): level chip top-left, equipped tick top-right, the creature,
-- the Shiny/Gold mark and the stars on one row, the name at the foot, and the action badge on the creature's
-- foot (pill: FUSE or LEVEL UP). Everything inside the tile, so no badge reaches a neighbour (the old blocks hung chips off the corners).
export type Tile = { level: Rect, tick: Rect, art: Rect, look: Rect, stars: Rect, name: Rect, badge: Rect, pill: Rect, star: number }
function PageLayout.tile(w: number, h: number, edge: number): Tile
	local face = h - edge
	local inset = 6
	local nameH = 18
	local starRow = 14
	local nameY = face - inset - nameH
	local starY = nameY - 4 - starRow
	local topH = 18
	local artY = inset + topH + 2
	local artH = math.max(16, starY - 4 - artY)
	local artW = math.min(artH, w - inset * 2)
	local star = math.max(8, math.min(12, math.floor((w - inset * 2 - starRow - 4) / 5) - 1))
	local starsW = star * 5 + 4
	local lookW = starRow
	local rowW = lookW + 4 + starsW
	local rowX = math.floor((w - rowW) / 2)
	local badge = 18
	-- the ready pill (FUSE / LEVEL UP) lies along the foot of the art, centred, never wider than the tile less its insets
	local pillH = 16
	local pillW = math.min(68, w - inset * 2)
	return {
		level = r(inset, inset, math.min(40, w - inset * 2 - topH - 8), topH),
		tick = r(w - inset - topH, inset, topH, topH),
		art = r((w - artW) / 2, artY, artW, artH),
		look = r(rowX, starY, lookW, starRow),
		stars = r(rowX + lookW + 4, starY + math.floor((starRow - star) / 2), starsW, star),
		name = r(inset, nameY, w - inset * 2, nameH),
		badge = r(inset, artY, badge, badge), -- the favourite lock, top left of the art
		pill = r(math.floor((w - pillW) / 2), artY + artH - pillH, pillW, pillH),
		star = star,
	}
end

------------------------------------------------------------------------ buttons
-- Button heights by A4 (docs/ui_polish8.md), face plus edge, phone / tablet / PC.
PageLayout.BUTTON = {
	large = { phone = 56, tablet = 60, desktop = 64 },
	medium = { phone = 48, tablet = 52, desktop = 56 },
	small = { phone = 40, tablet = 44, desktop = 44 },
}
function PageLayout.buttonH(size: string, form: string?): number
	local row = (PageLayout.BUTTON :: any)[size] or PageLayout.BUTTON.medium
	return row[form or "phone"] or row.phone
end

-- Line heights of the Theme7 tokens this page uses, by form (the token size plus room for Fredoka and Builder Sans
-- ascenders and descenders, about 1.2 x).
local LINE_H = {
	heading = { phone = 28, tablet = 30, desktop = 32 }, -- 22 / 24 / 26
	bodyL = { phone = 24, tablet = 24, desktop = 24 }, -- 18 / 19 / 20
	label = { phone = 20, tablet = 20, desktop = 20 }, -- 14 / 15 / 16
}
function PageLayout.lineH(token: string, form: string?): number
	local row = (LINE_H :: any)[token] or LINE_H.label
	return row[form or "phone"] or row.phone
end

------------------------------------------------------------------------ the Upgrade card
-- The Upgrade card (UI polish 8, section 3: Fuse is a three-step ladder, not three parallel rows):
--   the title; the ladder: three 48 px step tiles (Add star, Make Shiny, Make Gold) joined left to right, a label
--   under each; the chosen step's name and its result line (one line, it shrinks to fit); its `progress` button (grey,
--   filling as copies come in, "7 / 20 copies", then green "Fuse [coin] 400"); then the Substitutes switch with its
--   line, which may take two lines.
-- Rects are in the card; `button` is the button's whole footprint (face plus edge). `h` is the card's face height.
export type Upgrade = {
	title: Rect, steps: { Rect }, links: { Rect }, stepLabels: { Rect }, stepTitle: Rect, result: Rect, button: Rect,
	switch: Rect, switchLabel: Rect, h: number, stepSize: number,
}
function PageLayout.upgrade(w: number, form: string?): Upgrade
	local pad = PageLayout.PAD
	local inner = w - pad * 2
	local headH = PageLayout.lineH("heading", form)
	local labelH = PageLayout.lineH("label", form)
	local y = pad
	local title = r(pad, y, inner, headH)
	y += headH + 12 -- text | a 4 pt step outline: 8 + 4
	local step = 48
	local stepEdge = 5
	local slot = math.floor(inner / 3)
	local steps: { Rect } = {}
	local labels: { Rect } = {}
	for i = 1, 3 do
		local cx = pad + (i - 1) * slot + math.floor(slot / 2)
		steps[i] = r(cx - step / 2, y, step, step + stepEdge)
		labels[i] = r(pad + (i - 1) * slot + 4, y + step + stepEdge + 12, slot - 8, labelH)
	end
	-- the joins between the steps: a bar from one tile's right edge to the next one's left, clear of both outlines
	local links: { Rect } = {}
	for i = 1, 2 do
		local x0 = steps[i].x + step + 12
		local x1 = steps[i + 1].x - 12
		links[i] = r(x0, y + math.floor(step / 2) - 3, math.max(0, x1 - x0), 6)
	end
	y += step + stepEdge + 12 + labelH + 12
	local stepTitle = r(pad, y, inner, headH)
	y += headH + 4
	local result = r(pad, y, inner, labelH)
	y += labelH + 12 -- text | a 3 pt button outline
	local bh = PageLayout.buttonH("medium", form)
	local bw = math.min(inner, if form == "phone" or form == nil then 280 else 320)
	local button = r(pad + math.floor((inner - bw) / 2), y, bw, bh)
	y += bh + CTRL_GAP
	local switchLabelH = labelH * 2 -- "Use other Common copies (3 for 1)" may take two lines
	local rowH = math.max(36, switchLabelH)
	local switch = r(pad, y + math.floor((rowH - 36) / 2), 64, 36)
	local switchLabel = r(pad + 64 + 12, y + math.floor((rowH - switchLabelH) / 2), inner - 64 - 12, switchLabelH)
	y += rowH + pad
	return {
		title = title, steps = steps, links = links, stepLabels = labels, stepTitle = stepTitle, result = result, button = button,
		switch = switch, switchLabel = switchLabel, h = y, stepSize = step,
	}
end

------------------------------------------------------------------------ the detail card
-- The detail card in the shape DetailCard.build reads (PetsModel.DetailLayout plus `power`, and for the compact phone
-- card `ladder`, `extra` and `confirm`). Button rects are faces, as DetailCard expects; `h` is the card's face height
-- and `first` the height of what must be on the first screen.
export type Ladder = { steps: { Rect }, button: Rect }
export type Extra = { stepTitle: Rect, result: Rect, switch: Rect, switchLabel: Rect }
export type Detail = {
	tall: boolean, compact: boolean, art: Rect, name: Rect, rarity: Rect, level: Rect, power: Rect, xp: Rect?, stats: { Rect }, statRows: boolean,
	equip: Rect, levelUp: Rect, release: Rect, lock: Rect, h: number, first: number, edge: number, -- lock: the favourite toggle (pass 10)
	ladder: Ladder?, extra: Extra?, confirm: Rect?,
}

-- The full card (modes "three", "two", "stacked"): the name across the top (QA ui8: it was cut beside the render);
-- the render with the level, rarity and power beside it; the XP bar; Equip (large) across, then Level up (medium)
-- and Release (small); then the boost rows. fit: the column does not scroll, so the boost rows are left out when
-- they would not fit in colH.
function PageLayout.detail(w: number, minTouch: number, edge: number, phone: boolean, colH: number?, form: string?, fit: boolean?): Detail
	local pad = PageLayout.PAD
	local inner = w - pad * 2
	local f = form or (if phone then "phone" else "desktop")
	-- A4: Equip is a large button, Level up medium, Release small (heights are face plus edge; never under the
	-- touch target)
	local b1 = math.max(PageLayout.buttonH("large", f), minTouch + edge) - edge
	local b2 = math.max(PageLayout.buttonH("medium", f), minTouch + edge) - edge
	local b3 = math.max(PageLayout.buttonH("small", f), minTouch + edge) - edge
	local headH = PageLayout.lineH("heading", f)
	local labelH = PageLayout.lineH("label", f)
	local bodyH = PageLayout.lineH("bodyL", f)
	local y = pad
	local name = r(pad, y, inner, headH)
	y += headH + TEXT_GAP
	-- beside the render: the level, the rarity chip and the power, one line each
	local block = labelH + 12 + 24 + 12 + bodyH
	local art = math.max(block, 72)
	local tx = pad + art + 16 -- the 5 pt frame | the rarity chip's 2 pt outline: 8 + 5 + 2, rounded up
	local tw = inner - art - 16
	local ty = y + math.floor((art - block) / 2)
	local level = r(tx, ty, tw, labelH)
	local rarity = r(tx, ty + labelH + 12, math.min(136, tw), 24)
	local power = r(tx, ty + labelH + 12 + 24 + 12, tw, bodyH)
	local artR = r(pad, y, art, art)
	y += art + 16 -- the 5 pt frame | the XP bar's 3 pt outline: 8 + 5 + 3
	local xp = r(pad, y, inner, 24)
	y += 24 + CTRL_GAP
	-- pass 10: the favourite toggle shares the Equip row, a square at the right (never narrower than a touch target)
	local lockW = math.max(minTouch, b1)
	local equip = r(pad, y, inner - lockW - CTRL_GAP, b1)
	local lock = r(pad + inner - lockW, y, lockW, b1)
	y += b1 + edge + CTRL_GAP
	local releaseW = math.floor(math.clamp(inner * 0.34, math.max(minTouch, 72), 136))
	local levelUp = r(pad, y, inner - releaseW - CTRL_GAP, b2)
	local release = r(pad + inner - releaseW, y + math.floor((b2 - b3) / 2), releaseW, b3)
	y += b2 + edge + pad
	local first = y
	local stats: { Rect } = {}
	local statsH = (TEXT_GAP - pad) + 24 + 8 + 24 + pad
	if not fit or colH == nil or y + statsH + edge <= colH then
		y += TEXT_GAP - pad -- the boosts follow the actions, then the card's padding
		for i = 1, 2 do
			stats[i] = r(pad, y, inner, 24)
			y += 24 + if i < 2 then 8 else 0
		end
		y += pad
	end
	return {
		tall = false, compact = false, art = artR, name = name, rarity = rarity, level = level, power = power, xp = xp, stats = stats, statRows = true,
		equip = equip, levelUp = levelUp, release = release, lock = lock, h = y, first = first, edge = edge,
	}
end

-- The compact phone card (mode "phone"), padding 8: the 64 pt render with the name and level on one line and the
-- rarity and power on the next beside it; Equip, Level up and Release in one row; the ladder strip (the three
-- 40 pt steps, then the fuse button). That is the first screen. Below it: the chosen step's name and result line,
-- the Substitutes switch, and the two boost rows. confirm: where the Release confirm covers the first screen.
PageLayout.RELEASE_CLEAR = 32
PageLayout.ROOMY = 290 -- column height (design px) from which the compact head takes three lines
function PageLayout.compact(w: number, minTouch: number, edge: number, form: string?, colH: number?): Detail
	local pad = 8
	local inner = w - pad * 2
	-- onb2: with a tall column the power and the coins a second get their own line and the rarity the full width
	-- ("Gold Legend...", "..." and "..." beside each other); a short one keeps the two-line head
	local roomy = colH ~= nil and colH >= PageLayout.ROOMY
	local art = if roomy then 88 else 60
	local labelH = PageLayout.lineH("label", form)
	local y = pad
	local tx = pad + art + 16 -- the 5 pt frame | the rarity chip's 2 pt outline
	local tw = inner - art - 16
	local levelW = 48
	local name = r(tx, y + 2, tw - levelW - 8, 24)
	local level = r(tx + tw - levelW, y + 4, levelW, labelH)
	local rarityW = if roomy then math.min(170, tw) else math.min(104, math.floor(tw * 0.55))
	local rarity = r(tx, y + 2 + 24 + 10, rarityW, 24)
	local power = if roomy then r(tx, y + 2 + 24 + 8 + 24 + 8, tw, 24) else r(tx + rarityW + 12, y + 2 + 24 + 10, tw - rarityW - 12, 24)
	local artR = r(pad, y, art, art)
	y += art + 16 -- a 5 pt frame | a 3 pt button outline: 8 + 5 + 3
	local b = math.max(PageLayout.buttonH("medium", form), minTouch + edge) - edge
	local g = 14 -- button | button: 8 + 3 + 3
	-- QA pass 9 (phone): the step's title and line sat under the fold. The first screen is now the render, one action
	-- row (Equip, Level up, the fuse button) and the ladder strip with the step's title and line beside its steps;
	-- Release, the rarest action, moves under the fold with the Substitutes switch.
	local equipW = math.floor((inner - g * 2) * 0.28)
	local fuseW = math.floor((inner - g * 2) * 0.33) -- room for the padlock and "1/5" (QA pass 9 phone re-test)
	local levelW2 = inner - equipW - fuseW - g * 2
	local equip = r(pad, y, equipW, b)
	local levelUp = r(pad + equipW + g, y, levelW2, b)
	local fuseButton = r(pad + inner - fuseW, y, fuseW, b)
	y += b + edge + CTRL_GAP
	-- the ladder strip: three 40 pt steps (5 pt edge), then the step's title over its line
	local step = 40
	local rowH = math.max(step + 5, 24 + 4 + labelH * 2) -- the line may take two lines beside the steps
	local steps: { Rect } = {}
	for i = 1, 3 do
		steps[i] = r(pad + (i - 1) * (step + 16), y + math.floor((rowH - step - 5) / 2), step, step + 5)
	end
	local tx2 = pad + 3 * step + 2 * 16 + 12 -- the step's 3 pt outline (its 5 pt edge is below) | text: 8 + 3, rounded up
	local textW = pad + inner - tx2
	local stepTitle = r(tx2, y, textW, 24)
	local result = r(tx2, y + 24 + 4, textW, labelH * 2)
	local ladder = { steps = steps, button = fuseButton }
	y += rowH + 4 -- text ends the first screen: 4 of air (the card's 8 pt padding sits under the fold)
	local first = y
	-- below the first screen: Release, then the Substitutes switch and the two boost rows
	y += 10
	-- QA pass 9 phone re-test: Release started just under the fold and its top peeked out, cut by the panel edge. It
	-- starts a clear scroll below the column's first screen instead (RELEASE_CLEAR past the column height)
	if colH then
		y = math.max(y, colH + PageLayout.RELEASE_CLEAR)
	end
	local releaseW = math.max(minTouch, math.floor(inner * 0.4))
	local release = r(pad, y, releaseW, b)
	local lock = r(pad + releaseW + CTRL_GAP, y, math.max(minTouch, b), b) -- pass 10: the favourite toggle beside Release
	y += b + edge + 12
	local switchLabelH = labelH * 2
	local switch = r(pad, y + math.floor((switchLabelH - 36) / 2), 64, 36)
	local switchLabel = r(pad + 64 + 12, y, inner - 64 - 12, switchLabelH)
	y += switchLabelH + 12
	local stats: { Rect } = {}
	for i = 1, 2 do
		stats[i] = r(pad, y, inner, 24)
		y += 24 + if i < 2 then 8 else 0
	end
	y += pad
	return {
		tall = false, compact = true, art = artR, name = name, rarity = rarity, level = level, power = power, xp = nil, stats = stats, statRows = true,
		equip = equip, levelUp = levelUp, release = release, lock = lock, h = y, first = first, edge = edge,
		ladder = ladder, extra = { stepTitle = stepTitle, result = result, switch = switch, switchLabel = switchLabel },
		-- one screen tall, ending under Release (now under the fold), so it shows where the player tapped Release
		confirm = r(4, math.max(4, release.y + b + edge + 4 - (first - 8)), w - 8, first - 8),
	}
end

------------------------------------------------------------------------ the page
export type Page = {
	mode: string, stacked: boolean, phone: boolean,
	strip: Strip, chips: { Rect }, -- Sort and Show above the grid (tablet, PC, portrait phones)
	filter: Rect?, -- landscape phones: ONE compact filter button beside the strip, opening the Sort / Show menu
	gridCol: Rect, grid: Grid,
	detailCol: Rect, detail: Detail, upgradeCol: Rect?, upgrade: Upgrade?, detailContentH: number,
	bar: Bar?, -- pass 10: the multi-select action bar across the foot of the body (select mode only)
	sweep: Sweep?, -- 23 Dec: Level all and Fuse all under the grid, always there once the features are open
}
-- button faces: in body coordinates, or, on a landscape phone (inGrid), at the head of the grid's own scroll
export type Sweep = { level: Rect, fuse: Rect, inGrid: boolean }

------------------------------------------------------------------------ the multi-select bar
-- Select mode (pass 10): one bar across the foot of the body, clear of the grid and the detail column above it (both
-- are laid out in what is left). One row when the width allows 46 pt a unit, else two (portrait phones): the header
-- (Done, the count, Select all, Clear) then the six actions (Release, Fuse, Level up, Equip, Unequip, Favourite).
-- Every button is at least minTouch tall and BAR_MIN_W wide. The rects are in body coordinates, `y` is the bar's top.
export type Bar = {
	rect: Rect, h: number, rows: number,
	done: Rect, count: Rect, all: Rect, clear: Rect, actions: { Rect },
}
PageLayout.BAR_MIN_W = 44
PageLayout.BAR_ACTIONS = { "Release", "Fuse", "Level", "Equip", "Unequip", "Favourite" }

local function barParts(w: number, y: number, minTouch: number, edge: number, form: string?): Bar
	local face = math.max(PageLayout.buttonH("small", form), minTouch + edge) - edge
	local g = CTRL_GAP
	-- weights: Done 1, count 1.3, Select all 1.2, Clear 1, then six actions at 1.1
	local W = { 1, 1.3, 1.2, 1, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1 }
	local total = 0
	for _, x in W do
		total += x
	end
	local single = (w - g * (#W - 1)) / total >= 46
	local rects: { Rect } = {}
	local function rowRects(count: number, from: number, rowY: number)
		local sum = 0
		for i = from, from + count - 1 do
			sum += W[i]
		end
		local unit = (w - g * (count - 1)) / sum
		local x = 0
		for i = from, from + count - 1 do
			local bw = math.floor(unit * W[i])
			if i == from + count - 1 then
				bw = w - x -- the last button takes the remainder, so the row ends exactly on the edge
			end
			rects[i] = r(x, rowY, bw, face)
			x += bw + g
		end
	end
	local rows: number
	if single then
		rowRects(10, 1, y)
		rows = 1
	else
		rowRects(4, 1, y)
		rowRects(6, 5, y + face + edge + g)
		rows = 2
	end
	local h = rows * (face + edge) + (rows - 1) * g
	local actions: { Rect } = {}
	for i = 5, 10 do
		table.insert(actions, rects[i])
	end
	return { rect = r(0, y, w, h), h = h, rows = rows, done = rects[1], count = rects[2], all = rects[3], clear = rects[4], actions = actions }
end

function PageLayout.barHeight(w: number, minTouch: number, edge: number, form: string?): number
	return barParts(w, 0, minTouch, edge, form).h
end

-- w, h: the panel body (design px). form: "phone" | "tablet" | "desktop". tiles: pets + 1 ("Get more pets").
-- slotCount: open slots plus the one locked slot shown. edges: the button block edge and the card block edge.
local function pageCore(w: number, h: number, form: string?, minTouch: number, tiles: number, slotCount: number,
	buttonEdge: number?, cardEdge: number?, noThree: boolean?): Page
	local bEdge = buttonEdge or 6
	local cEdge = cardEdge or 5
	local G = COL_GAP
	local phone = form == nil or form == "phone"
	local stacked = w < PageLayout.STACK_W
	local mode = if stacked then "stacked" elseif phone then "phone" elseif w >= PageLayout.THREE_W and not noThree then "three" else "two"
	local chips: { Rect } = {}
	local function chipsAt(col: Rect): number
		local cw = if phone then 112 else 152
		chips[1] = r(col.x, col.y, cw, PageLayout.CHIP_H)
		chips[2] = r(col.x + cw + CTRL_GAP, col.y, cw, PageLayout.CHIP_H)
		return col.y + PageLayout.CHIP_H + CTRL_GAP
	end
	if mode == "phone" then
		-- the top of the grid column: the team strip, then one 48 pt filter button (QA ui8: Sort and Show in the strip
		-- squeezed the team slots to 20 pt; they are at least 44 now)
		local stripH = 64
		local gw = math.floor((w - G) * 0.61) -- room for five 44 pt team slots and the filter button
		local fb = 48
		local strip = PageLayout.strip(gw - CTRL_GAP - fb, stripH, slotCount, true)
		local filter = r(gw - fb, math.floor((stripH - fb) / 2), fb, fb)
		local gridCol = r(0, stripH + G, gw, h - stripH - G)
		local detailCol = r(gw + G, 0, w - gw - G, h)
		local grid = PageLayout.grid(gridCol, tiles, true, cEdge)
		local detail = PageLayout.compact(detailCol.w - 8, minTouch, bEdge, form, detailCol.h)
		return {
			mode = mode, stacked = false, phone = true, strip = strip, chips = chips, filter = filter, gridCol = gridCol, grid = grid,
			detailCol = detailCol, detail = detail, upgradeCol = nil, upgrade = nil, detailContentH = detail.h + cEdge,
		}
	end
	local stripH = if phone then 56 else 64
	local strip = PageLayout.strip(w, stripH, slotCount, phone)
	local top = stripH + G
	local colH = h - top
	if mode == "three" then
		local avail = w - G * 2
		local gw = math.floor(avail * 0.44)
		local dw = math.floor(avail * 0.28)
		local uw = avail - gw - dw
		local gridCol = r(0, top, gw, colH)
		local detailCol = r(gw + G, top, dw, colH)
		local upgradeCol = r(gw + G + dw + G, top, uw, colH)
		local wellY = chipsAt(gridCol)
		local grid = PageLayout.grid(r(0, wellY, gw, top + colH - wellY), tiles, false, cEdge)
		local detail = PageLayout.detail(dw, minTouch, bEdge, false, colH, form, true)
		local upgrade = PageLayout.upgrade(uw, form)
		return {
			mode = mode, stacked = false, phone = false, strip = strip, chips = chips, gridCol = gridCol, grid = grid,
			detailCol = detailCol, detail = detail, upgradeCol = upgradeCol, upgrade = upgrade, detailContentH = detail.h + cEdge,
		}
	end
	-- "two" and "stacked": the detail column scrolls, the Upgrade card under the detail card
	local gridCol: Rect, detailCol: Rect
	if stacked then
		local gh = math.floor(colH * 0.45)
		gridCol = r(0, top, w, gh)
		detailCol = r(0, top + gh + G, w, colH - gh - G)
	else
		local gw = math.floor((w - G) * 0.6)
		gridCol = r(0, top, gw, colH)
		detailCol = r(gw + G, top, w - gw - G, colH)
	end
	local wellY = chipsAt(gridCol)
	local grid = PageLayout.grid(r(gridCol.x, wellY, gridCol.w, gridCol.y + gridCol.h - wellY), tiles, phone, cEdge)
	local dw = detailCol.w - 8 -- room for the column's scroll bar
	local detail = PageLayout.detail(dw, minTouch, bEdge, phone, detailCol.h, form, false)
	local upgrade = PageLayout.upgrade(dw, form)
	return {
		mode = mode, stacked = stacked, phone = phone, strip = strip, chips = chips, gridCol = gridCol, grid = grid,
		detailCol = detailCol, detail = detail, upgradeCol = nil, upgrade = upgrade,
		detailContentH = detail.h + cEdge + G + upgrade.h + cEdge,
	}
end

-- barOn: select mode. The bar takes the foot of the body (w by its height) and the page above it is laid out in what
-- is left, so the grid, the strip and the detail column never run under it.
function PageLayout.page(w: number, h: number, form: string?, minTouch: number, tiles: number, slotCount: number,
	buttonEdge: number?, cardEdge: number?, barOn: boolean?, sweepOn: boolean?): Page
	if not barOn then
		local core = pageCore(w, h, form, minTouch, tiles, slotCount, buttonEdge, cardEdge)
		if sweepOn then
			-- the two buttons stand under the grid, side by side and as wide as it: the grid scrolls, so it gives the room
			local edge = buttonEdge or 6
			local face = math.max(PageLayout.buttonH("medium", form), minTouch + edge) - edge
			local well = core.grid.well
			if core.mode == "phone" then
				-- too short for a fixed row (it would leave no pets in view): the first thing in the grid instead
				local g = core.grid
				local inner = g.cols * g.cellW + (g.cols - 1) * g.gap
				local wide = math.floor((inner - CTRL_GAP) / 2)
				core.sweep = { level = r(g.pad, g.pad, wide, face), fuse = r(g.pad + wide + CTRL_GAP, g.pad, inner - wide - CTRL_GAP, face), inGrid = true }
				g.head = face + edge + TILE_GAP
				g.contentH += face + edge + TILE_GAP
				return core
			end
			local top = well.y + well.h - face - edge
			local half = math.floor((well.w - CTRL_GAP) / 2)
			core.sweep = { level = r(well.x, top, half, face), fuse = r(well.x + half + CTRL_GAP, top, well.w - half - CTRL_GAP, face), inGrid = false }
			core.grid.well = r(well.x, well.y, well.w, top - CTRL_GAP - well.y)
			core.gridCol = r(core.gridCol.x, core.gridCol.y, core.gridCol.w, core.grid.well.y + core.grid.well.h - core.gridCol.y)
		end
		return core
	end
	local bEdge = buttonEdge or 6
	local bh = PageLayout.barHeight(w, minTouch, bEdge, form)
	local above = h - bh - COL_GAP
	local p = pageCore(w, above, form, minTouch, tiles, slotCount, buttonEdge, cardEdge)
	if p.upgradeCol and p.upgrade and p.upgrade.h + (cardEdge or 5) > p.upgradeCol.h then
		-- three columns never scroll: with the bar's room gone the Upgrade card no longer fits its column, so the
		-- page falls back to two columns (the detail column scrolls, the Upgrade card under the detail card)
		p = pageCore(w, above, form, minTouch, tiles, slotCount, buttonEdge, cardEdge, true)
	end
	p.bar = barParts(w, h - bh, minTouch, bEdge, form)
	return p
end

-- Where the Upgrade card starts in the detail column's scroll ("two" and "stacked"; the Fusion Forge opens the panel
-- scrolled to it). 0 in the other modes, where it is always in view.
function PageLayout.upgradeY(p: Page, cardEdge: number?): number
	if p.upgradeCol or p.upgrade == nil then
		return 0
	end
	return p.detail.h + (cardEdge or 5) + COL_GAP
end

------------------------------------------------------------------------ what a tile's badge says
-- The small badge on a pet tile when something can be done with it now, most valuable first: a fuse (Shiny or Gold),
-- then a star, then a level. nil: nothing to do. Icon keys are ui7 icons.
function PageLayout.badge(canLevel: boolean, canStar: boolean, canFuse: boolean): string?
	if canFuse then
		return "fuse"
	elseif canStar then
		return "star"
	elseif canLevel then
		return "level_up"
	end
	return nil
end

------------------------------------------------------------------------ the rect tree (tests and the mock)
local function buttonRect(b: Rect, edge: number): Rect
	return r(b.x, b.y, b.w, b.h + edge)
end

local function upgradeKids(u: Upgrade): { Node }
	local kids: { Node } = {
		node("Title", "text", u.title), node("StepTitle", "text", u.stepTitle), node("Result", "text", u.result),
		node("Fuse", "button", u.button), node("Switch", "button", u.switch), node("SwitchLabel", "text", u.switchLabel),
	}
	for i, st in u.steps do
		table.insert(kids, node("Step" .. i, "step", st))
		table.insert(kids, node("StepLabel" .. i, "text", u.stepLabels[i]))
	end
	for i, l in u.links do
		table.insert(kids, node("Link" .. i, "art", l))
	end
	return kids
end

-- Every card, tile, button, chip and text block of the page as a tree, buttons with their block edge. `pets` tiles
-- are listed in the grid after "Get more pets" (capped, the grid scrolls).
function PageLayout.tree(p: Page, buttonEdge: number?, cardEdge: number?, pets: number?): Node
	local bEdge = buttonEdge or 6
	local cEdge = cardEdge or 5
	local s = p.strip
	local stripKids: { Node } = {}
	if s.best.w > 0 then
		table.insert(stripKids, node("EquipBest", "button", s.best))
	end
	if s.label.w > 0 then
		table.insert(stripKids, node("TeamLabel", "text", s.label))
	end
	if s.boost.w > 0 then
		table.insert(stripKids, node("Boost", "text", s.boost))
	end
	for i, sl in s.slots do
		table.insert(stripKids, node("Slot" .. i, "tile", sl))
	end
	local gridKids: { Node } = {}
	local n = math.min((pets or 11) + 2, 24)
	for i = 1, n do
		-- tile 1 is "Get more pets", tile 2 the Select toggle (pass 10), then the pets
		table.insert(gridKids, node(if i == 1 then "GetMore" elseif i == 2 then "SelectToggle" else "Pet" .. (i - 2), "tile", PageLayout.cell(p.grid, i)))
	end
	local d = p.detail
	local detailKids: { Node } = {
		node("Art", "tile", d.art), node("Name", "text", d.name), node("Level", "text", d.level), node("Rarity", "chip", d.rarity),
		node("Power", "text", d.power),
		node("Equip", "button", buttonRect(d.equip, bEdge)), node("LevelUp", "button", buttonRect(d.levelUp, bEdge)),
		node("Release", "button", buttonRect(d.release, bEdge)), node("Lock", "button", buttonRect(d.lock, bEdge)),
	}
	if d.xp then
		table.insert(detailKids, node("Xp", "chip", d.xp, nil, 3))
	end
	for i, st in d.stats do
		table.insert(detailKids, node("Stat" .. i, "text", st))
	end
	if d.ladder then
		for i, st in d.ladder.steps do
			table.insert(detailKids, node("Step" .. i, "step", st))
		end
		table.insert(detailKids, node("Fuse", "button", buttonRect(d.ladder.button, bEdge)))
	end
	if d.extra then
		local e = d.extra
		table.insert(detailKids, node("StepTitle", "text", e.stepTitle))
		table.insert(detailKids, node("Result", "text", e.result))
		table.insert(detailKids, node("Switch", "button", e.switch))
		table.insert(detailKids, node("SwitchLabel", "text", e.switchLabel))
	end
	local dcol = p.detailCol
	local dw = if p.mode == "three" then dcol.w else dcol.w - 8
	local columnKids: { Node } = { node("DetailCard", "card", r(0, 0, dw, d.h + cEdge), detailKids) }
	if p.upgrade and not p.upgradeCol then
		table.insert(columnKids, node("UpgradeCard", "card", r(0, d.h + cEdge + COL_GAP, dw, p.upgrade.h + cEdge), upgradeKids(p.upgrade)))
	end
	local gridNode = node("GridWell", "card", p.grid.well, gridKids)
	gridNode.contentH = p.grid.contentH
	local colNode = node("DetailColumn", "group", dcol, columnKids)
	colNode.contentH = math.max(dcol.h, p.detailContentH)
	local pageKids: { Node } = { node("Strip", "card", s.rect, stripKids), gridNode, colNode }
	if p.upgradeCol and p.upgrade then
		local uc = p.upgradeCol
		table.insert(pageKids, node("UpgradeColumn", "group", uc, { node("UpgradeCard", "card", r(0, 0, uc.w, p.upgrade.h + cEdge), upgradeKids(p.upgrade)) }))
	end
	for i, c in p.chips do
		table.insert(pageKids, node(if i == 1 then "Sort" else "Show", "button", c))
	end
	if p.filter then
		table.insert(pageKids, node("Filter", "button", p.filter))
	end
	if p.sweep then
		local into = if p.sweep.inGrid then gridKids else pageKids
		table.insert(into, node("LevelAll", "button", buttonRect(p.sweep.level, bEdge)))
		table.insert(into, node("FuseAll", "button", buttonRect(p.sweep.fuse, bEdge)))
	end
	local bar = p.bar
	if bar then
		table.insert(pageKids, node("BarDone", "button", buttonRect(bar.done, bEdge)))
		table.insert(pageKids, node("BarCount", "text", bar.count))
		table.insert(pageKids, node("BarAll", "button", buttonRect(bar.all, bEdge)))
		table.insert(pageKids, node("BarClear", "button", buttonRect(bar.clear, bEdge)))
		for i, a in bar.actions do
			table.insert(pageKids, node("Bar" .. PageLayout.BAR_ACTIONS[i], "button", buttonRect(a, bEdge)))
		end
	end
	local right = dcol.x + dcol.w
	if p.upgradeCol then
		right = p.upgradeCol.x + p.upgradeCol.w
	end
	local bottom = math.max(dcol.y + dcol.h, p.gridCol.y + p.gridCol.h)
	if p.sweep and not p.sweep.inGrid then
		bottom = math.max(bottom, p.sweep.level.y + p.sweep.level.h + bEdge)
	end
	if bar then
		bottom = math.max(bottom, bar.rect.y + bar.rect.h + bEdge)
	end
	return node("Page", "group", r(0, 0, math.max(s.rect.w, right), bottom), pageKids)
end

------------------------------------------------------------------------ drawn-edge spacing
-- The smallest gap between two rects (negative when they overlap): the larger of the horizontal and vertical gaps.
function PageLayout.gapBetween(a: Rect, b: Rect): number
	local dx = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w))
	local dy = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h))
	if dx < 0 and dy < 0 then
		return math.max(dx, dy) -- overlapping: how deep
	end
	return math.max(dx, dy)
end

local function lineOf(n: Node): number
	return n.line or PageLayout.LINE[n.kind] or 0
end

-- The gap between two elements' DRAWN edges: each rect grown by the outline drawn outside it.
function PageLayout.drawnGap(a: Node, b: Node): number
	local la, lb = lineOf(a), lineOf(b)
	local ra = { x = a.rect.x - la, y = a.rect.y - la, w = a.rect.w + la * 2, h = a.rect.h + la * 2 }
	local rb = { x = b.rect.x - lb, y = b.rect.y - lb, w = b.rect.w + lb * 2, h = b.rect.h + lb * 2 }
	return PageLayout.gapBetween(ra, rb)
end

-- Every pair of siblings whose drawn edges are closer than `min` (CARD_GAP when both are cards, 4 for two lines of
-- copy, which read as one text block), as "Parent: A ~ B
-- (gap)", and every child outside its parent (a scroller's children against its content height). The page's own
-- children are in page coordinates; everything else is in its parent's.
function PageLayout.violations(tree: Node, min: number): { string }
	local out: { string } = {}
	local function walk(n: Node)
		local kids = n.children or {}
		for i = 1, #kids do
			for j = i + 1, #kids do
				local ki, kj = kids[i].kind, kids[j].kind
				-- two cards keep CARD_GAP; two lines of copy are a text block and may sit 4 apart; anything else `min`
				local need = if ki == "card" and kj == "card" then math.max(min, PageLayout.CARD_GAP) elseif ki == "text" and kj == "text" then 4 else min
				local g = PageLayout.drawnGap(kids[i], kids[j])
				if g < need then
					table.insert(out, string.format("%s: %s ~ %s (%d)", n.name, kids[i].name, kids[j].name, g))
				end
			end
			local k = kids[i].rect
			local ox, oy = if n.name == "Page" then n.rect.x else 0, if n.name == "Page" then n.rect.y else 0
			if k.x < ox or k.y < oy or k.x + k.w > ox + n.rect.w or k.y + k.h > oy + (n.contentH or n.rect.h) then
				table.insert(out, string.format("%s: %s outside", n.name, kids[i].name))
			end
			walk(kids[i])
		end
	end
	walk(tree)
	return out
end

return PageLayout
