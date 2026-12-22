--!strict
-- Paintbox kit rules (UI pass 7): which Theme7 colours a variant key means, what colour its label is, and how big the
-- panel window and its header are on each device. Pure: tables in, tables out, so Lune tests it. UiKit draws from
-- this; screens never call it for colours, they pass a variant key to Ui.button / Ui.surface / Ui.chip.
--
-- `T` is Theme7, passed in because pure modules require nothing (tests and UiKit hand it over once via Kit7.use).

local Kit7 = {}

local T: any = nil
function Kit7.use(theme7: any)
	T = theme7
end

-- Every variant key the code base passed before pass 7, mapped to the Paintbox key that replaces it. New code uses
-- the Paintbox keys directly: green blue pink gold orange red violet teal grey paper plate card well,
-- "feature:<id>", "island:<Id>", "rarity:<Id>".
Kit7.LEGACY = {
	button = "blue", good = "green", gold = "gold", coin = "gold", bad = "red", warn = "orange", flock = "orange",
	buttonAlt = "teal", pink = "pink", neutral = "grey", disabled = "grey", white = "card",
	surface = "paper", panel = "paper", card = "card", sunk = "well", paperWell = "well", coinsPill = "plate",
	-- the roles of brand book 4.4, so a button can say what it is for
	primary = "green", secondary = "blue", premium = "gold", danger = "red", quiet = "paper", locked = "grey",
} :: { [string]: string }

-- top and bottom: the face gradient. edge: the block edge under the face. flat: the single-colour stand-in.
-- label: text colour on the face. stroked: white text carries the ink outline; ink text never does.
export type Fill = { key: string, flat: number, top: number, bottom: number, edge: number, label: number, stroked: boolean, animated: string? }

local function fromRamp(key: string, r: any): Fill
	local ink = r.label == "ink"
	return { key = key, flat = r.base, top = r.top, bottom = r.bottom, edge = r.edge, label = if ink then T.colours.ink else T.colours.white, stroked = not ink }
end

local function darken(hex: number, k: number): number
	return T.lerpHex(hex, 0x000000, k)
end

-- The fill for a variant key, or nil when the key is not one (the caller then treats it as a raw colour).
function Kit7.fill(keyIn: string): Fill?
	local c = T.colours
	local key = Kit7.LEGACY[keyIn] or keyIn
	if key == "card" then
		return { key = key, flat = c.card, top = c.card, bottom = c.card, edge = c.cardEdge, label = c.ink, stroked = false }
	elseif key == "well" then
		return { key = key, flat = c.paperWell, top = c.paperWell, bottom = c.paperWell, edge = c.paperEdge, label = c.ink, stroked = false }
	end
	local ramp = T.accent[key]
	if ramp then
		return fromRamp(key, ramp)
	end
	local kind, id = string.match(key, "^(%a+):([%w_]+)$")
	if kind == "rarity" or kind == "rarityDeep" then
		local r = T.rarity[id]
		if not r then
			return nil
		end
		local ink = r.chipLabel == "ink"
		return { key = "rarity:" .. id, flat = r.base, top = r.top, bottom = r.bottom, edge = r.edge, label = if ink then c.ink else c.white, stroked = not ink, animated = r.animated }
	elseif kind == "feature" then
		local f = fromRamp(key, T.featureRamp(id))
		return f
	elseif kind == "island" then
		local isl = T.island[id]
		if not isl then
			return nil
		end
		local ink = isl.label == "ink"
		return { key = key, flat = isl.primary, top = isl.top, bottom = isl.primary, edge = isl.deep, label = if ink then c.ink else c.white, stroked = not ink }
	end
	return nil
end

-- A raw 0xRRGGBB fill (old callers): a flat face with an edge a shade darker, and the label that reads on it.
function Kit7.flatFill(hex: number): Fill
	local light = T.luminance(hex) > 0.42
	return { key = "", flat = hex, top = hex, bottom = hex, edge = darken(hex, 0.35), label = if light then T.colours.ink else T.colours.white, stroked = not light }
end

-- Whether text of this colour takes the ink outline: ink and other dark text never, light text always.
-- Luckiest Guy (the hero face) has lowercase glyphs that read as mixed case ("PeTS", "AWAY eARnings": QA ui7d), so
-- hero text is always upper case. Numbers and symbols pass through; `keepCase` is for a unit like "15m" where the
-- capital would change the meaning (minutes, not millions).
function Kit7.heroCase(text: string, fontToken: string?, keepCase: boolean?): string
	if fontToken == "hero" and not keepCase then
		return string.upper(text)
	end
	return text
end

function Kit7.textStroked(colour: number): boolean
	return T.luminance(colour) > 0.18
end

-- Block measures by the old elevation number (0 flat, 1 chip, 2 button or card, 3 panel): edge height under the
-- face, how far the face travels when pressed, the ink outline, and whether the flat shadow goes under it.
export type Block = { edge: number, press: number, outline: number, shadow: boolean }
function Kit7.block(elevation: number?): Block
	local e = math.clamp(math.floor(elevation or 0), 0, 3)
	if e == 0 then
		return { edge = 0, press = 0, outline = T.outline.normal, shadow = false }
	elseif e == 1 then
		return { edge = T.edge.chip, press = T.pressDepth.chip, outline = T.outline.thin, shadow = false }
	elseif e == 2 then
		return { edge = T.edge.button, press = T.pressDepth.button, outline = T.outline.normal, shadow = false }
	end
	return { edge = T.edge.panel, press = 0, outline = T.outline.panel, shadow = true }
end

------------------------------------------------------------------------ panel shell
export type Shell = {
	x: number, y: number, w: number, h: number, -- the window, design px
	anchor: string, -- "top" (phones: under Roblox's top bar row) or "centre"
	header: number, icon: number, close: number, closeInset: number,
	padding: number, gap: number, tabs: number,
	rail: number, -- width of the phone tab rail when a panel asks for one, else 0
}

-- The panel window for a screen of viewW by viewH design px. `scale` is the Layout UIScale (screen px per design
-- px); `topInset` is the engine's own inset above our gui in design px (0 when the gui already starts under it).
-- Phones: 90 percent wide, 82 percent tall, starting right under the top bar row so the close button can never sit
-- on Roblox's buttons. Tablet and PC: centred.
--
-- The block draws BELOW its face: the panel edge, the outline and the flat shadow (Kit7.shellUnder). The window
-- height leaves room for them on screen (they may use the bottom margin), so the bottom of a panel is never cut off on a phone (QA ui7 M2).
--
-- `popup` (a module with popup = true, e.g. welcome back): a compact centred card at Theme7.popupCoverage rather
-- than a full panel, never smaller than POPUP_MIN where the screen allows.
-- clearTop (design px in the panel's own frame): the panel's top never rises above it. UI.client passes the coin
-- plate's bottom edge, so the plate (the one HUD piece that stays while a panel is open) is never under the header
-- (Cameron, 14 Dec: only "18" of the count showed under the Quests header). The shell stays centred when it already
-- clears it; otherwise it starts there and gives back height before it would run off the bottom.
-- A phone panel has no flat shadow (the shell hides it): every pixel of height there is worth more than a shadow.
------------------------------------------------------------------------ polish 8: button anatomy (A4) and states
-- Button anatomy per size (brand A4), design px for a form: height is face plus edge. `sink` is how far the face
-- drops when pressed: the edge less 2, so 2 px of edge always shows.
local BUTTON = {
	large = { height = { 56, 60, 64 }, edge = 7, radius = 16, outline = 3, padX = 24 },
	medium = { height = { 48, 52, 56 }, edge = 6, radius = 14, outline = 3, padX = 20 },
	small = { height = { 40, 44, 44 }, edge = 4, radius = 12, outline = 2, padX = 16 },
}
function Kit7.pressSink(edge: number): number
	return math.max(1, math.floor(edge) - 2)
end

function Kit7.buttonSpec(size: string?, form: string?): { height: number, edge: number, radius: number, outline: number, padX: number, sink: number }
	local b = (BUTTON :: any)[size or "medium"] or BUTTON.medium
	return { height = T.pick(b.height, form or "phone"), edge = b.edge, radius = b.radius, outline = b.outline, padX = b.padX, sink = Kit7.pressSink(b.edge) }
end

-- The `progress` button state (A4): a grey face that fills from the left as the requirement fills and becomes the
-- primary button at 100 percent. `fillW` is the fill's width inside a face `faceW` by `faceH`: never thinner than
-- the face is tall (a pill, not a sliver, A6) and nothing at all at 0.
function Kit7.progressState(have: number, need: number, faceW: number?, faceH: number?): { ratio: number, complete: boolean, fillW: number }
	local ratio = if need > 0 then math.clamp(have / need, 0, 1) else 1
	local w, h = faceW or 0, faceH or 0
	local fillW = if ratio <= 0 then 0 else math.floor(math.max(math.min(h, w), w * ratio))
	return { ratio = ratio, complete = ratio >= 1, fillW = fillW }
end

-- A3: may this text carry an ink stroke? Only white (or light) text on a colour face. Never ink text, never any
-- text on paper, card or a well, and never on the ink plate.
function Kit7.strokeAllowed(textIsInk: boolean, surfaceKey: string): boolean
	local key = Kit7.LEGACY[surfaceKey] or surfaceKey
	if textIsInk or key == "paper" or key == "card" or key == "well" or key == "plate" then
		return false
	end
	return true
end

-- Settings tiles (polish 8, Settings 2): two columns on tablet and PC, one on phones; tiles 96 tall (phones 76),
-- 12 px apart. Returns the tile rects and the height they take.
function Kit7.settingsGrid(w: number, n: number, form: string?): ({ { x: number, y: number, w: number, h: number } }, number)
	local phone = form == nil or form == "phone"
	local cols = if phone or w < 520 then 1 else 2
	-- a tile's box includes its edge and it draws a 3 px outline all round: 12 px between DRAWN tiles (cards)
	local tile = Kit7.bleed("tile")
	local gap = Kit7.pad(Kit7.space("card"), tile, tile, "x")
	local th = if phone then 76 else 96
	local tw = math.floor((w - 2 * tile.side - (cols - 1) * gap) / cols)
	local out = {}
	for i = 1, n do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		out[i] = { x = tile.side + col * (tw + gap), y = tile.top + row * (th + gap), w = tw, h = th }
	end
	local rows = math.ceil(n / cols)
	return out, if n > 0 then tile.top + rows * th + (rows - 1) * gap + tile.bottom else 0
end

-- Daily's row of seven with day 7 as the prize (polish 8, Daily 1): six equal tiles and a seventh 1.4 times as wide.
function Kit7.dailyPrizeRow(innerW: number, maxH: number, gap: number): ({ { day: number, x: number, y: number, w: number, h: number } }, number)
	local unit = math.floor((innerW - 6 * gap) / 7.4)
	local last = innerW - 6 * gap - 6 * unit
	local h = math.floor(math.max(72, math.min(maxH, unit * 1.4)))
	local tiles = {}
	for day = 1, 7 do
		tiles[day] = { day = day, x = (day - 1) * (unit + gap), y = 0, w = if day == 7 then last else unit, h = h }
	end
	return tiles, h
end

-- Goals order (polish 8, Goals 4): claimable first, then the nearest to done; claimed last. Stable for ties.
function Kit7.sortGoals(rows: { any }): { any }
	local keyed = {}
	for i, r in rows do
		local ratio = if r.need and r.need > 0 then math.clamp((r.have or 0) / r.need, 0, 1) else 0
		keyed[i] = { r = r, i = i, rank = if r.claimed then 2 elseif r.ready then 0 else 1, ratio = ratio }
	end
	table.sort(keyed, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		if a.ratio ~= b.ratio then
			return a.ratio > b.ratio
		end
		return a.i < b.i
	end)
	local out = {}
	for i, k in keyed do
		out[i] = k.r
	end
	return out
end

------------------------------------------------------------------------ spacing on drawn edges (owner's rule)
-- What a component DRAWS outside its layout box, in design px: its ink outline all round, and its block edge
-- below. Two boxes 10 px apart whose cards each bleed 3 above and 8 below are drawn 1 px apart: that is how every
-- panel came to "touch" (QA round 8). Kinds: card, button (large / medium / small), chip, tab, tile, well, row.
export type Bleed = { top: number, side: number, bottom: number }
export type Rect = { x: number, y: number, w: number, h: number }

function Kit7.bleedOf(outline: number, edge: number?): Bleed
	return { top = outline, side = outline, bottom = outline + (edge or 0) }
end

function Kit7.bleed(kind: string, size: string?): Bleed
	if kind == "card" then
		return Kit7.bleedOf(T.component.card.outline, T.component.card.edge)
	elseif kind == "button" then
		local b = (BUTTON :: any)[size or "medium"] or BUTTON.medium
		return Kit7.bleedOf(b.outline, 0) -- a button's box already includes its edge (height is face plus edge)
	elseif kind == "chip" then
		return Kit7.bleedOf(T.component.chip.outline, 0)
	elseif kind == "tab" then
		return Kit7.bleedOf(T.outline.normal, 0) -- the tab row's height includes the edge
	elseif kind == "tile" then
		return Kit7.bleedOf(T.outline.normal, 0) -- a tile's box includes its edge (PetCard.block, Daily, Settings)
	elseif kind == "well" then
		return Kit7.bleedOf(T.component.well.outline, 0)
	elseif kind == "row" then
		return Kit7.bleedOf(T.outline.normal, 0) -- a list row: whatever it holds may draw a 3 px outline past it
	end
	return { top = 0, side = 0, bottom = 0 }
end

function Kit7.drawn(r: Rect, b: Bleed?): Rect
	local bl = b or { top = 0, side = 0, bottom = 0 }
	return { x = r.x - bl.side, y = r.y - bl.top, w = r.w + 2 * bl.side, h = r.h + bl.top + bl.bottom }
end

-- The gap between two drawn rects: the clear distance on the axis that separates them; negative when they overlap.
function Kit7.drawnGap(a: Rect, b: Rect): number
	local dx = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w))
	local dy = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h))
	return math.max(dx, dy)
end

-- The smallest drawn gap among siblings. items: { rect, bleed?, name? }. Returns the gap and the two names
-- (math.huge when there are fewer than two items).
function Kit7.minDrawnGap(items: { { rect: Rect, bleed: Bleed?, name: string? } }): (number, string?, string?)
	local best, an, bn = math.huge, nil, nil
	local drawn = {}
	for i, it in items do
		drawn[i] = Kit7.drawn(it.rect, it.bleed)
	end
	for i = 1, #items do
		for j = i + 1, #items do
			local g = Kit7.drawnGap(drawn[i], drawn[j])
			if g < best then
				best, an, bn = g, items[i].name or tostring(i), items[j].name or tostring(j)
			end
		end
	end
	return best, an, bn
end

-- The layout padding that leaves `token` px between the DRAWN edges of two boxes. axis "y": a above b; "x": a
-- left of b.
function Kit7.pad(token: number, a: Bleed?, b: Bleed?, axis: string?): number
	local za = a or { top = 0, side = 0, bottom = 0 }
	local zb = b or za
	if axis == "x" then
		return token + za.side + zb.side
	end
	return token + za.bottom + zb.top
end

-- Panel spacing tokens (Theme7.spacing.panel).
function Kit7.space(name: string): number
	return (T.spacing.panel :: any)[name]
end

-- A list slot: the layout box a stacked item takes so that the list's padding is the drawn gap. A card `h` tall
-- takes h plus what it draws above and below; the item sits `top` px down inside its slot.
function Kit7.slot(h: number, b: Bleed): { h: number, top: number }
	return { h = h + b.top + b.bottom, top = b.top }
end

-- Rects of a vertical stack of slots (what a UIListLayout does), `padding` apart, starting at `y0`. Each item:
-- { h, bleed }. Returns the item rects (the box each item DRAWS from, so Kit7.drawn applies) and the total height.
function Kit7.stack(items: { { h: number, bleed: Bleed? } }, w: number, padding: number, y0: number?): ({ Rect }, number)
	local y = y0 or 0
	local out = {}
	for i, it in items do
		local b = it.bleed or { top = 0, side = 0, bottom = 0 }
		out[i] = { x = 0, y = y + b.top, w = w, h = it.h }
		y += it.h + b.top + b.bottom + (if i < #items then padding else 0)
	end
	return out, y - (y0 or 0)
end

------------------------------------------------------------------------ pass 9: devices
-- Width for a block of running text inside `w`: capped at Theme7.maxLine, and where to put it so it is centred.
function Kit7.lineWidth(w: number): (number, number)
	local lw = math.min(w, T.maxLine)
	return lw, math.floor((w - lw) / 2)
end

-- Columns for a body: one column when it is portrait or narrow (stacked), two when there is room.
function Kit7.columns(w: number, h: number, minCol: number?): number
	local min = minCol or 300
	return if h > w or w < min * 2 + 12 then 1 else 2
end

-- A segmented control (Small | Normal | Large): `n` equal segments across `w`, 8 px apart on drawn edges, each at
-- least `minTouch` wide when the row has the room. Returns the segment rects (y 0, height h).
function Kit7.segments(w: number, h: number, n: number): { Rect }
	local seg = Kit7.bleed("tile")
	local gap = Kit7.pad(Kit7.space("sibling"), seg, seg, "x")
	local sw = math.floor((w - 2 * seg.side - (n - 1) * gap) / math.max(n, 1))
	local out = {}
	for i = 1, n do
		out[i] = { x = seg.side + (i - 1) * (sw + gap), y = 0, w = sw, h = h }
	end
	return out
end

-- A7: icon sizes per context and form (design px).
local ICON = { tab = { 26, 28, 32 }, chip = { 18, 20, 22 }, card = { 36, 42, 48 }, reward = { 44, 52, 60 }, header = { 40, 52, 60 } }
function Kit7.iconSize(context: string, form: string?): number
	return T.pick((ICON :: any)[context] or ICON.card, form or "phone")
end

-- Does a scroller with this canvas and this view (same units) need its bar? Layout rounding is not a scroll.
-- QA ui7 round 3, m3: Skills on PC ran 9 px over its window and showed a bar for it. A bar earns its place only when
-- there is a real amount to scroll to, so the slack is 16 px (the content still scrolls under that, without a bar).
-- Clip room (Cameron, iPad 16 Dec: the Pets Team row, detail card and Upgrade card lost their top and side outlines,
-- cut flat by the content group and the detail column's scroll frame that their boxes exactly filled). A box draws its
-- ink outline OUTSIDE itself (UIStroke Border) and a kit surface hangs its block edge below, so a clipping container
-- (CanvasGroup, ScrollingFrame) is grown by CLIP_PAD on every side and its content box is put back with padding:
-- anything laid out inside the band keeps every pixel it draws. SCROLL_PAD is the same for scroll areas: at least
-- 6 to 8 px of air plus the thickest outline (5, a Secret frame).
Kit7.CLIP_PAD = 8
Kit7.SCROLL_PAD = 8

-- The clipping frame for a content band `r`: grown by `pad` on every side; the content sits `pad` in from its corner.
function Kit7.clipFrame(r: Rect, pad: number?): Rect
	local m = pad or Kit7.CLIP_PAD
	return { x = r.x - m, y = r.y - m, w = r.w + 2 * m, h = r.h + 2 * m }
end

-- Whether everything `items` draw (rect plus bleed) stays inside the clipping rect `clip`. Returns the worst overflow
-- in px (0 when clear) and the item that has it.
function Kit7.clipOverflow(items: { { rect: Rect, bleed: Bleed?, name: string? } }, clip: Rect): (number, string?)
	local worst, who = 0, nil
	for _, it in items do
		local d = Kit7.drawn(it.rect, it.bleed)
		local over = math.max(clip.x - d.x, clip.y - d.y, (d.x + d.w) - (clip.x + clip.w), (d.y + d.h) - (clip.y + clip.h), 0)
		if over > worst then
			worst, who = over, it.name
		end
	end
	return worst, who
end

Kit7.SCROLL_SLACK = 16

function Kit7.needsScrollBar(canvas: number, view: number): boolean
	return view > 0 and canvas - view > Kit7.SCROLL_SLACK
end

-- Corner padlock size in design px for a tile `side` px across under UIScale `scale`: 24 to 28 px on screen.
function Kit7.padlock(side: number, scale: number?): number
	local s = math.clamp(scale or 1, 0.4, 1)
	local want = math.clamp(math.floor(side * 0.42), 24, 28) / s
	return math.max(12, math.floor(math.min(want, side * 0.6)))
end

function Kit7.shellUnder(form: string?): number
	local block = T.edge.panel + T.component.panel.outline
	return if form == "phone" then block else block + T.shadow.offsetY
end
Kit7.POPUP_MIN = { w = 380, h = 300 }
Kit7.PHONE_LIFT = 4
Kit7.BAR_TOP = 4 -- a phone window in the top bar row: px from the screen's top
Kit7.BAR_W = 0.97 -- ... and its share of the safe width

-- `popupBody`: a popup card that knows how tall its rows are asks for exactly that much body (polish pass 8: the
-- welcome-back card was a fixed share of the screen, which dropped its art on PC and left paper under its button).
-- `large`: the module asked for the large window (Theme7.largeCoverage); a popup ignores it.
function Kit7.shell(form: string, viewW: number, viewH: number, scale: number?, margins: { top: number, bottom: number }?, clearTop: number?, popup: boolean?, popupBody: number?, large: boolean?, barRow: boolean?): Shell
	local p = T.component.panel
	local w, h = T.panelSize(form, viewW, viewH, large == true and not popup)
	-- large screens: the panel stops growing at Theme7.panelMax and stays centred (pass 9)
	w = math.min(w, math.floor(T.panelMax.w / T.grid) * T.grid)
	h = math.min(h, math.floor(T.panelMax.h / T.grid) * T.grid)
	-- portrait (a phone or tablet held upright): the width is the scarce side, so the panel takes 94 percent of it
	if viewH > viewW then
		w = math.floor(viewW * 0.94 / T.grid) * T.grid
		if form == "phone" then
			h = viewH -- and all the height there is (it is given back below, to the margins)
		end
	end
	local m = margins or { top = 0, bottom = 0 }
	local under = Kit7.shellUnder(form)
	-- the edge and shadow are decoration, so they may sit in the bottom margin, but never off the screen
	-- A phone may lift the window by up to PHONE_LIFT px into the top margin's slack rather than lose a grid step
	-- of body height: at 844 x 390 the skill tree's nodes are exactly a touch target tall, with nothing to spare.
	local lift = if form == "phone" and not popup then Kit7.PHONE_LIFT else 0
	local maxH = viewH - (m.top - lift) - math.max(m.bottom, under)
	if popup then
		local c = T.popupCoverage[form] or T.popupCoverage.phone
		w = math.min(math.max(math.floor(viewW * c.w / T.grid) * T.grid, Kit7.POPUP_MIN.w), math.floor((viewW - 32) / T.grid) * T.grid)
		h = math.max(math.floor(viewH * c.h / T.grid) * T.grid, Kit7.POPUP_MIN.h)
		if popupBody and popupBody > 0 then
			-- header slab, its 4 px line, padding above and below the body (Kit7.bands), then the body itself
			local s0 = math.max(scale or 1, 0.01)
			local close0 = math.max(T.pick(p.close.size, form), math.ceil(T.touch.min / s0))
			local header0 = math.max(T.pick(p.header.height, form), close0 + p.close.inset)
			h = math.ceil((header0 + 4 + 2 * T.pick(p.padding, form) + popupBody) / T.grid) * T.grid
		end
	end
	if barRow and not popup then
		-- onb2: a phone in landscape gave a fifth of its height to the strip Roblox's buttons sit in. The window now
		-- starts up there (its header runs behind them, the title starts past them) and takes the whole height.
		m = { top = Kit7.BAR_TOP, bottom = m.bottom }
		lift = 0
		maxH = viewH - m.top - math.max(m.bottom, under)
		h = maxH
		w = math.floor(viewW * Kit7.BAR_W / T.grid) * T.grid
	end
	local x = math.floor((viewW - w) / 2)
	local y: number
	local anchor: string
	-- never off the bottom: give height back before overlapping the bottom margin
	if h > maxH then
		h = math.floor(maxH / T.grid) * T.grid
	end
	if popup then
		anchor = "centre"
		y = math.max(m.top, math.floor((viewH - h - under) / 2))
	elseif form == "phone" then
		anchor = "top"
		y = math.max(m.top - lift, math.min(m.top, viewH - under - h))
	else
		anchor = "centre"
		y = math.max(m.top, math.floor((viewH - h) / 2))
	end
	if clearTop and y < clearTop then
		y = math.ceil(clearTop)
		local roomH = viewH - math.max(m.bottom, under) - y -- the block's edge stays on screen here too
		if h > roomH then
			h = math.floor(roomH / T.grid) * T.grid
		end
	end
	local s = math.max(scale or 1, 0.01)
	local close = math.max(T.pick(p.close.size, form), math.ceil(T.touch.min / s))
	local header = math.max(T.pick(p.header.height, form), close + p.close.inset)
	return {
		x = x, y = y, w = w, h = h, anchor = anchor,
		header = header, icon = T.pick(p.header.iconSize, form), close = close, closeInset = p.close.inset,
		padding = T.pick(p.padding, form), gap = T.pick(p.gap, form), tabs = math.max(T.pick(p.tabs.height, form), math.ceil(T.touch.min / s)), -- nav10: 44 pt on a small phone too
		rail = if form == "phone" then T.touchSize(s, "min") + 8 else 0,
	}
end

-- Where the pieces sit inside the window (design px, relative to the window's top-left). `hasTabs`: a tab row under
-- the header. `rail`: the phone tab rail down the left edge instead of a row.
export type Bands = {
	closeX: number, closeY: number, iconX: number, iconY: number, titleX: number, titleW: number,
	tabsX: number, tabsY: number, tabsW: number, tabsH: number,
	contentX: number, contentY: number, contentW: number, contentH: number,
	side: { x: number, y: number, w: number, h: number }?,
}
-- sideW: a panel may keep a column at the right for a card that never scrolls (the Pets detail card). The column
-- runs from the top of the tab row to the bottom of the body, so it gets the tab row's height as well; the tabs
-- and the content keep to the left of it.
function Kit7.bands(s: Shell, hasTabs: boolean, rail: boolean?, sideW: number?): Bands
	local useRail = rail == true and s.rail > 0 and hasTabs
	local closeX = s.w - s.closeInset - s.close
	local closeY = math.floor((s.header - s.close) / 2)
	local iconX = s.padding
	local titleX = iconX + s.icon + 8
	local bodyTop = s.header + 4 + s.padding -- the 4 px ink line under the header slab
	local left = s.padding + (if useRail then s.rail + s.gap else 0)
	local tabsH = if hasTabs and not useRail then s.tabs else 0
	local contentY = bodyTop + (if tabsH > 0 then tabsH + s.gap else 0)
	local right = s.w - s.padding
	local side: { x: number, y: number, w: number, h: number }? = nil
	if sideW and sideW > 0 then
		local sw = math.min(sideW, math.floor((right - left) * 0.5))
		side = { x = right - sw, y = bodyTop, w = sw, h = s.h - bodyTop - s.padding }
		right = right - sw - s.gap
	end
	return {
		closeX = closeX, closeY = closeY,
		iconX = iconX, iconY = math.floor((s.header - s.icon) / 2) - 3, -- the icon breaks out of the top of the slab
		titleX = titleX, titleW = math.max(40, closeX - 8 - titleX),
		tabsX = if useRail then s.padding else left, tabsY = bodyTop,
		tabsW = if useRail then s.rail else right - left,
		tabsH = if useRail then s.h - bodyTop - s.padding else tabsH,
		contentX = left, contentY = contentY, contentW = right - left, contentH = s.h - contentY - s.padding,
		side = side,
	}
end

-- The phone tab rail's square tiles: as wide as the rail, but shrunk so `n` of them, `gap` apart, fit the rail's
-- height `tall` (QA pass 9: the Stage Map's fourth island tab ran off a phone screen); never under `minTouch`.
function Kit7.railSide(rail: number, tall: number, n: number, gap: number, minTouch: number): number
	if tall <= 0 or n <= 0 then
		return rail
	end
	return math.max(minTouch, math.min(rail, math.floor((tall - (n - 1) * gap) / n)))
end

-- Tab rows: natural width, left-aligned, never stretched (brand book 4.3). Returns x and width per tab and whether
-- they fit; when they do not, every tab is narrowed evenly to fit.
function Kit7.tabRow(labelWidths: { number }, available: number, gap: number, padX: number, iconW: number): { { x: number, w: number } }
	local out: { { x: number, w: number } } = {}
	local total = 0
	for _, lw in labelWidths do
		total += lw + padX * 2 + iconW
	end
	-- when the row is too wide only the TABS narrow: the gaps stay whole, or squeezed tabs would touch
	local gaps = gap * math.max(0, #labelWidths - 1)
	local k = if total + gaps > available and total > 0 then math.max(0.1, (available - gaps) / total) else 1
	local x = 0
	for i, lw in labelWidths do
		local w = math.floor((lw + padX * 2 + iconW) * k)
		out[i] = { x = math.floor(x), w = w }
		x += w + gap
	end
	return out
end

return Kit7
