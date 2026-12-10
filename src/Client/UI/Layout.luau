--!strict
-- Layout maths: form factor, UIScale, touch sizes and where each HUD block sits.
-- Pure and Lune-tested at iPhone 14 (390x844 points, portrait and landscape) and iPad (820x1180).
-- All rects are in DESIGN pixels: the root frame carries a UIScale of `scale`, so one design px is
-- `scale` screen px. Hence a 56 px touch target on screen is ceil(56 / scale) design px.

local Layout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Insets = { top: number, left: number, bottom: number, right: number }
export type Info = {
	form: string, -- "phone" | "tablet" | "desktop"
	landscape: boolean,
	scale: number,
	minTouch: number, -- design px for a 56 screen px target
	viewW: number, -- design px
	viewH: number,
	margin: Insets, -- design px
}

Layout.MIN_TOUCH_PX = 56

local REF: { [string]: { number } } = {
	phone_portrait = { 390, 844 },
	phone_landscape = { 844, 390 },
	tablet_portrait = { 820, 1180 },
	tablet_landscape = { 1180, 820 },
	desktop_landscape = { 1280, 720 },
	desktop_portrait = { 720, 1280 },
}
local CLAMP: { [string]: { number } } = {
	phone = { 0.7, 1.3 },
	tablet = { 0.85, 1.25 },
	desktop = { 0.8, 1.4 },
}

function Layout.classify(w: number, h: number, touch: boolean): string
	if not touch then
		return "desktop"
	end
	return if math.min(w, h) < 600 then "phone" else "tablet"
end

function Layout.scaleFor(w: number, h: number, touch: boolean): (string, number)
	local form = Layout.classify(w, h, touch)
	local ref = REF[form .. (if w >= h then "_landscape" else "_portrait")]
	local raw = math.min(w / ref[1], h / ref[2])
	local c = CLAMP[form]
	return form, math.clamp(raw, c[1], c[2])
end

function Layout.minTouch(scale: number): number
	return math.ceil(Layout.MIN_TOUCH_PX / scale)
end

-- Screen-px insets (notch, home bar) -> design-px margins, never below a small base so nothing hugs the edge.
function Layout.margins(insets: Insets?, scale: number): Insets
	local i = insets or { top = 0, left = 0, bottom = 0, right = 0 }
	local base = 8
	return {
		top = math.max(base, math.ceil(i.top / scale) + 4),
		left = math.max(base, math.ceil(i.left / scale) + 4),
		bottom = math.max(base, math.ceil(i.bottom / scale) + 4),
		right = math.max(base, math.ceil(i.right / scale) + 4),
	}
end

function Layout.compute(w: number, h: number, touch: boolean, insets: Insets?): Info
	local form, scale = Layout.scaleFor(w, h, touch)
	return {
		form = form,
		landscape = w >= h,
		scale = scale,
		minTouch = Layout.minTouch(scale),
		viewW = w / scale,
		viewH = h / scale,
		margin = Layout.margins(insets, scale),
	}
end

-- Width (screen px) of the tame card. When a 16:9 clip is cropped to 9:16 only the middle
-- h*9/16 survives, so the card never needs to be wider than that, but stays readable on small phones.
function Layout.cardWidth(w: number, h: number): number
	local crop = if w > h then h * 9 / 16 else w
	return math.clamp(crop, 240, w * 0.92)
end

-- How many square buttons of `size` (gap `gap`) fit in a column of `height`.
function Layout.fitInColumn(height: number, size: number, gap: number): number
	return math.max(1, math.floor((height + gap) / (size + gap)))
end

export type Hud = {
	coins: Rect,
	goal: Rect,
	flock: Rect,
	pen: Rect,
	side: Rect, -- bounding box of the side button block
	sideCols: number,
	sideRows: number,
	sideSize: number,
	sideGap: number,
	paint: Rect,
	toasts: Rect,
	toastRows: number,
	fireZone: Rect, -- reserved for the Blaster's thumb button; UI keeps clear
}

-- Positions for the always-on HUD blocks. Landscape: goal card top-left, coins top-centre, chips top-right,
-- buttons down the left. Portrait: one centred column. `buttonCount` sets the side button block.
function Layout.hud(info: Info, buttonCount: number): Hud
	local W, H, m = info.viewW, info.viewH, info.margin
	local btn = math.max(info.minTouch, 56)
	local gap = 8
	local coinsW, coinsH = math.min(260, W - m.left - m.right), 76
	local coins: Rect = { x = (W - coinsW) / 2, y = m.top, w = coinsW, h = coinsH }

	local goal: Rect, flock: Rect, pen: Rect
	local chipW, chipH = 168, 44
	local top = coins.y + coins.h + gap
	if info.landscape then
		local goalW = math.min(280, coins.x - m.left - gap)
		goal = { x = m.left, y = m.top, w = math.max(goalW, 150), h = 64 }
		flock = { x = W - m.right - chipW, y = m.top, w = chipW, h = chipH }
		pen = { x = W - m.right - chipW, y = m.top + chipH + gap, w = chipW, h = chipH }
	else
		local goalW = math.min(W - m.left - m.right, 340)
		goal = { x = (W - goalW) / 2, y = top, w = goalW, h = 64 }
		flock = { x = (W - chipW) / 2, y = goal.y + goal.h + gap, w = chipW, h = chipH }
		pen = { x = (W - chipW) / 2, y = flock.y + chipH + gap, w = chipW, h = chipH }
	end

	-- Side buttons: left column starting under the goal card (landscape) or the chips (portrait).
	local sideTop = if info.landscape then goal.y + goal.h + gap else pen.y + pen.h + gap
	local avail = H - m.bottom - sideTop
	local perCol = Layout.fitInColumn(avail, btn, gap)
	local cols = math.max(1, math.ceil(buttonCount / perCol))
	-- Row-first fill (see sideCell), so the real row count is ceil(count / cols), not the column capacity.
	local sideRows = math.ceil(buttonCount / cols)
	local side: Rect = {
		x = m.left,
		y = sideTop,
		w = cols * btn + (cols - 1) * gap,
		h = sideRows * btn + (sideRows - 1) * gap,
	}

	-- Thumb zone for firing: bottom-right on touch layouts.
	local fireZone: Rect = { x = W * 0.62, y = H * 0.50, w = W * 0.38, h = H * 0.50 }

	-- Paint meter: centred on desktop; on touch it sits in the free band between the side buttons and the
	-- fire thumb zone so a thumb on the fire button never covers it.
	local paintW = math.min(240, W - m.left - m.right)
	local paint: Rect = { x = (W - paintW) / 2, y = H * 0.58, w = paintW, h = 44 }
	if info.form ~= "desktop" then
		local freeL = side.x + side.w + gap
		local freeR = fireZone.x - gap
		paintW = math.max(100, math.min(240, freeR - freeL))
		paint = { x = freeL + math.max(0, (freeR - freeL - paintW) / 2), y = H * 0.58, w = paintW, h = 44 }
	end

	-- Toasts sit under the topmost centre block so they never cover the goal card or chips.
	local toastW = math.min(340, W - m.left - m.right)
	local toastTop = if info.landscape then coins.y + coins.h + gap else pen.y + pen.h + gap
	if not info.landscape then
		-- push the side buttons clear of the toast column in portrait by keeping them at the left edge
		toastW = math.min(toastW, W - side.x - side.w - gap - m.right)
	end
	-- Toast rows are 44 px with 6 px gaps; fewer rows on short screens so the stack stops above the fire zone.
	local toastX = if info.landscape then (W - toastW) / 2 else (W - toastW) / 2 + (side.w + gap) / 2
	local toastRows = 3 -- not `rows`: that name used to shadow the side-button row count
	if toastX + toastW > fireZone.x then
		toastRows = math.clamp(math.floor((fireZone.y - toastTop - gap + 6) / 50), 1, 3)
	end
	local toasts: Rect = { x = toastX, y = toastTop, w = toastW, h = toastRows * 44 + (toastRows - 1) * 6 }

	return {
		coins = coins, goal = goal, flock = flock, pen = pen, side = side,
		sideCols = cols, sideRows = sideRows, sideSize = btn, sideGap = gap,
		paint = paint, toasts = toasts, toastRows = toastRows, fireZone = fireZone,
	}
end

-- Billboard size factor for upgrade stands by camera distance (studs). Screen size shrinks slowly with
-- distance (square-root falloff) so a board is still readable at 30 studs on a phone. Pure.
-- Panel header band: the title and the close X live in it and panel content starts below it, so the X can never
-- sit on top of content. Heights are in design pixels (same units as minTouch).
export type PanelBands = { header: number, close: Rect, title: Rect, contentTop: number }
function Layout.panelBands(windowW: number, minTouch: number): PanelBands
	local pad = 8
	local header = minTouch + 14
	local close: Rect = { x = windowW - pad - minTouch, y = 6, w = minTouch, h = minTouch }
	local title: Rect = { x = 16, y = 6, w = math.max(0, close.x - 16 - pad), h = minTouch }
	return { header = header, close = close, title = title, contentTop = header }
end

-- Grid cell of side button i (1-based). One column: straight down. Several columns: fill row by row, and push the
-- short last row to the right, so the last button (Rebirth) ends bottom-right and Index/Rebirth never sit side by side.
function Layout.sideCell(i: number, count: number, cols: number): (number, number)
	if cols <= 1 then
		return 0, i - 1
	end
	local row = (i - 1) // cols
	local inRow = (i - 1) % cols
	local lastRow = (count - 1) // cols
	local lastCount = count - lastRow * cols
	if row == lastRow then
		return inRow + (cols - lastCount), row
	end
	return inRow, row
end

-- Height of a panel's content area below the header band (design px), mirroring Panels.applyLayout.
function Layout.panelContentHeight(info: Info): number
	local m = info.margin
	local h = math.min(440, info.viewH - m.top - m.bottom)
	return h - (info.minTouch + 14) - 12
end

-- Rebirth panel row heights sized from the room there is, so the button is never pushed off the bottom.
-- Tiers: full, compact, tight. Rows with height 0 are omitted. `gap` is the list padding between rows.
export type RebirthRows = { tier: string, card: number, count: number, body: number, cost: number, bar: number, button: number }
function Layout.rebirthRows(avail: number, minTouch: number): RebirthRows
	local gap = 8
	local tiers: { RebirthRows } = {
		{ tier = "full", card = 104, count = 24, body = 64, cost = 34, bar = 22, button = minTouch + 8 },
		{ tier = "compact", card = 72, count = 0, body = 48, cost = 28, bar = 14, button = minTouch },
		{ tier = "tight", card = 56, count = 0, body = 36, cost = 24, bar = 12, button = minTouch },
	}
	for _, r in tiers do
		local n, sum = 0, 0
		for _, h in { r.card, r.count, r.body, r.cost, r.bar, r.button } do
			if h > 0 then
				n += 1
				sum += h
			end
		end
		if sum + (n - 1) * gap <= avail then
			return r
		end
	end
	return tiers[3]
end

function Layout.standBoardScale(distance: number, touch: boolean): number
	local d = math.max(distance, 1)
	local f = math.clamp((12 / d) ^ 0.5, 0.6, 1.15)
	return f * (if touch then 1.15 else 1)
end

function Layout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function Layout.inside(r: Rect, w: number, h: number, m: Insets): boolean
	return r.x >= m.left - 1e-6 and r.y >= m.top - 1e-6 and r.x + r.w <= w - m.right + 1e-6 and r.y + r.h <= h - m.bottom + 1e-6
end

return Layout
