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
Layout.TOP_CLEAR = 14 -- design px between Roblox's top bar buttons and our first HUD row

function Layout.margins(insets: Insets?, scale: number): Insets
	local i = insets or { top = 0, left = 0, bottom = 0, right = 0 }
	local base = 8
	return {
		-- The HUD ScreenGui already starts under Roblox's top bar (ScreenInsets = CoreUISafeInsets), but flush against
		-- it: the goal card touched the menu and chat buttons (Cameron, 14 Dec). TOP_CLEAR keeps a visible gap.
		top = math.max(Layout.TOP_CLEAR, math.ceil(i.top / scale) + 4),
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
	coins: Rect, -- bounding box of the coins pill plus the income sub-pill that hangs below it
	pill: Rect, -- the coins pill alone
	income: Rect, -- income sub-pill (overlaps the pill's lower edge by 10)
	goal: Rect,
	flock: Rect,
	pen: Rect,
	quest: Rect, -- 12 Dec: the quest chip under the goal card (zero height unless Layout.hud was asked for it)
	strip: Rect, -- stage strip: the card plus the next-gate chip hanging below it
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

-- HUD block sizes per device class (spec 3.1), design px. Phone portrait, phone landscape, tablet, desktop.
export type HudSizes = {
	pillW: number, pillH: number, incW: number, incH: number, goalMaxW: number, goalH: number, chipW: number, chipH: number,
	btn: number, gap: number, paintW: number, paintH: number,
	stripW: number, stripH: number, -- stage strip card (the gate chip hangs STRIP_OVERHANG below it)
}
local OVERHANG = 18 -- the income sub-pill hangs at least this far below the coins pill (more when it is taller than 28)
local INCOME_OVERLAP = 10
Layout.STRIP_OVERHANG = 16 -- the next-gate chip hangs this far below the strip card
Layout.INCOME_OVERHANG = OVERHANG

function Layout.hudSizes(info: Info): HudSizes
	local touchMin = info.minTouch
	if info.form == "desktop" then
		return { pillW = 300, pillH = 76, incW = 116, incH = 30, goalMaxW = 320, goalH = 76, chipW = 196, chipH = 48,
			btn = math.max(touchMin, 68), gap = 10, paintW = 300, paintH = 60, stripW = 300, stripH = 60 }
	elseif info.form == "tablet" then
		return { pillW = 280, pillH = 72, incW = 112, incH = 30, goalMaxW = 320, goalH = 76, chipW = 188, chipH = 48,
			btn = math.max(touchMin, 68), gap = 10, paintW = 300, paintH = 60, stripW = 300, stripH = 60 }
	elseif info.landscape then
		return { pillW = 236, pillH = 60, incW = 96, incH = 26, goalMaxW = 280, goalH = 68, chipW = 168, chipH = 44,
			btn = math.max(touchMin, 56), gap = 8, paintW = 240, paintH = 52, stripW = 232, stripH = 56 }
	end
	return { pillW = 236, pillH = 64, incW = 104, incH = 28, goalMaxW = 340, goalH = 72, chipW = 176, chipH = 46,
		btn = math.max(touchMin, 60), gap = 10, paintW = 260, paintH = 56, stripW = 340, stripH = 56 }
end

-- The quest chip's reserved height under the goal card (12 Dec). Phones keep a one-line pill (the list opens as a
-- popover when tapped); tablets and desktop have room for the header and the three quests below it.
Layout.QUEST_ROW_H = 28
Layout.QUEST_HEADER_H = 36
Layout.QUEST_PHONE_H = 40
function Layout.questHeight(info: Info): number
	if info.form == "phone" then
		return Layout.QUEST_PHONE_H
	end
	return Layout.QUEST_HEADER_H + 3 * Layout.QUEST_ROW_H + 3 * 4 + 6
end

-- Positions for the always-on HUD blocks. Landscape: goal card top-left, coins top-centre, chips top-right,
-- buttons down the left. Portrait: one centred column. `buttonCount` sets the side button block.
-- opts.quest (12 Dec) reserves the quest chip right under the goal card; the blocks below move down to make room.
-- Without it the layout is exactly what it was, so older callers and tests see no change.
function Layout.hud(info: Info, buttonCount: number, opts: { quest: boolean? }?): Hud
	local W, H, m = info.viewW, info.viewH, info.margin
	local z = Layout.hudSizes(info)
	local btn, gap = z.btn, z.gap
	local pillW = math.min(z.pillW, W - m.left - m.right)
	local pill: Rect = { x = (W - pillW) / 2, y = m.top, w = pillW, h = z.pillH }
	local income: Rect = { x = (W - z.incW) / 2, y = pill.y + pill.h - INCOME_OVERLAP, w = z.incW, h = z.incH }
	local coins: Rect = { x = pill.x, y = pill.y, w = pill.w, h = pill.h + math.max(OVERHANG, z.incH - INCOME_OVERLAP) }

	local goal: Rect, flock: Rect, pen: Rect, strip: Rect, quest: Rect
	local chipW, chipH = z.chipW, z.chipH
	local questH = if opts ~= nil and opts.quest == true then Layout.questHeight(info) else 0
	local top = coins.y + coins.h + gap
	local stripH = z.stripH + Layout.STRIP_OVERHANG
	local sideTop: number
	if info.landscape then
		local goalW = math.min(z.goalMaxW, coins.x - m.left - gap)
		goal = { x = m.left, y = m.top, w = math.max(goalW, 150), h = z.goalH }
		flock = { x = W - m.right - chipW, y = m.top, w = chipW, h = chipH }
		pen = { x = W - m.right - chipW, y = m.top + chipH + gap, w = chipW, h = chipH }
		-- the strip sits under the chips, right-aligned, clear of the centred toast column and the fire zone
		local stripW = math.min(z.stripW, W - m.left - m.right)
		strip = Layout.clampX({ x = W - m.right - stripW, y = pen.y + pen.h + gap, w = stripW, h = stripH }, W, m)
		quest = { x = goal.x, y = goal.y + goal.h + gap, w = goal.w, h = questH }
		sideTop = goal.y + goal.h + gap + (if questH > 0 then questH + gap else 0)
	else
		local goalW = math.min(W - m.left - m.right, z.goalMaxW)
		goal = { x = (W - goalW) / 2, y = top, w = goalW, h = z.goalH }
		quest = { x = goal.x, y = goal.y + goal.h + gap, w = goal.w, h = questH }
		local belowGoal = goal.y + goal.h + gap + (if questH > 0 then questH + gap else 0)
		-- chips side by side when the pair fits: it buys back a row of height for the strip
		local pairW = chipW * 2 + gap
		if pairW <= W - m.left - m.right then
			flock = { x = (W - pairW) / 2, y = belowGoal, w = chipW, h = chipH }
			pen = { x = flock.x + chipW + gap, y = flock.y, w = chipW, h = chipH }
		else
			flock = { x = (W - chipW) / 2, y = belowGoal, w = chipW, h = chipH }
			pen = { x = (W - chipW) / 2, y = flock.y + chipH + gap, w = chipW, h = chipH }
		end
		local stripW = math.min(z.stripW, W - m.left - m.right)
		strip = Layout.clampX({ x = (W - stripW) / 2, y = pen.y + pen.h + gap, w = stripW, h = stripH }, W, m)
		sideTop = strip.y + strip.h + gap
	end

	-- Side buttons: left column starting under the goal card (landscape) or the stage strip (portrait).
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
	local paintW = math.min(z.paintW, W - m.left - m.right)
	local paint: Rect = { x = (W - paintW) / 2, y = H * 0.58, w = paintW, h = z.paintH }
	if info.form ~= "desktop" then
		local freeL = side.x + side.w + gap
		local freeR = fireZone.x - gap
		paintW = math.max(100, math.min(z.paintW, freeR - freeL))
		paint = { x = freeL + math.max(0, (freeR - freeL - paintW) / 2), y = H * 0.58, w = paintW, h = z.paintH }
	end

	-- Toasts sit under the topmost centre block so they never cover the goal card or chips.
	local toastW = math.min(340, W - m.left - m.right)
	local toastTop = if info.landscape then coins.y + coins.h + gap else strip.y + strip.h + gap
	if info.landscape then
		-- centred column: its right edge stays clear of the strip
		toastW = math.max(200, math.min(toastW, 2 * (strip.x - gap) - W))
	else
		-- push the side buttons clear of the toast column in portrait by keeping them at the left edge
		toastW = math.min(toastW, W - side.x - side.w - gap - m.right)
	end
	-- Toast rows are 52 px with 6 px gaps (two lines of text); fewer rows on short screens so the stack stops above the fire zone.
	local toastX = if info.landscape then (W - toastW) / 2 else (W - toastW) / 2 + (side.w + gap) / 2
	-- QA round 3: phones show two rows at most; a third pushed the reveal card down onto the coin header
	local toastRows = if info.form == "phone" then 2 else 3 -- not `rows`: that name used to shadow the side-button row count
	if toastX + toastW > fireZone.x then
		toastRows = math.clamp(math.floor((fireZone.y - toastTop - gap + 6) / 58), 1, 3)
	end
	local toasts: Rect = { x = toastX, y = toastTop, w = toastW, h = toastRows * 52 + (toastRows - 1) * 6 }
	-- Landscape: the toast column begins just right of the goal card, so the quest chip under the card stops short
	-- of it (never below 150 px, the width a "Quests 3/9" pill needs).
	if info.landscape and quest.h > 0 and Layout.overlaps(quest, toasts) then
		quest.w = math.max(150, toasts.x - gap - quest.x)
	end

	return {
		coins = coins, pill = pill, income = income, goal = goal, flock = flock, pen = pen, quest = quest, strip = strip, side = side,
		sideCols = cols, sideRows = sideRows, sideSize = btn, sideGap = gap,
		paint = paint, toasts = toasts, toastRows = toastRows, fireZone = fireZone,
	}
end

-- Safe area for celebrations (tier card, unlock ribbon): the design-px y below which they may draw. Clears the coins
-- pill with its income sub-pill and the first `toastRows` toast rows (QA 10 Dec issue 8). Pure.
-- Where the toast stack goes while a panel is open. The usual column (under the coins pill) lands on the panel's
-- title and tab row, so it moves to the bottom of the safe area, centred, and uses only the rows that fit below
-- `bandsBottom` (the bottom edge of the panel's header and tab bands, design px). Returns the rect and row count.
-- QA round 2: three stacked rows covered the shop and quest cards, so a panel gets ONE compact row (Toasts holds the
-- non-critical ones until it closes).
function Layout.toastsOverPanel(info: Info, h: Hud, bandsBottom: number): (Rect, number)
	local W, H, m = info.viewW, info.viewH, info.margin
	local rows = 1
	local w = math.min(h.toasts.w, W - m.left - m.right)
	local height = rows * 52 + (rows - 1) * 6
	return { x = (W - w) / 2, y = H - m.bottom - height, w = w, h = height }, rows
end

function Layout.celebrationTop(h: Hud, toastRows: number?): number
	local rows = math.clamp(toastRows or 2, 0, h.toastRows)
	local toastsBottom = h.toasts.y + (if rows > 0 then rows * 52 + (rows - 1) * 6 else 0)
	return math.max(h.coins.y + h.coins.h + 10, if rows > 0 then toastsBottom + 8 else 0)
end

-- A y in the HUD gui's design px, as design px of another gui. The HUD gui sits below the core top bar and the notch
-- (CoreUISafeInsets) while the celebration, banner and cinematic guis cover the whole screen (IgnoreGuiInset), so a
-- safe-top worked out in HUD space landed `insetPx` too high there and the reveal card covered the coin header (QA
-- round 3 issue 1). `insetPx` is the HUD gui's top offset in SCREEN px; the scales are each gui's UIScale. Pure.
function Layout.guiY(y: number, fromScale: number, insetPx: number, toScale: number): number
	return (insetPx + y * fromScale) / toScale
end

-- Same as celebrationTop, expressed in the design px of a full-screen gui. This is what Cinematics, Celebrations and
-- StageBanner use.
function Layout.celebrationTopOn(h: Hud, toastRows: number?, hudScale: number, insetPx: number, toScale: number): number
	return Layout.guiY(Layout.celebrationTop(h, toastRows), hudScale, insetPx, toScale)
end

-- Billboard size factor for upgrade stands by camera distance (studs). Screen size shrinks slowly with
-- distance (square-root falloff) so a board is still readable at 30 studs on a phone. Pure.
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

function Layout.standBoardScale(distance: number, touch: boolean): number
	local d = math.max(distance, 1)
	local f = math.clamp((12 / d) ^ 0.5, 0.6, 1.15)
	return f * (if touch then 1.15 else 1)
end

-- Slide a rect horizontally (and, if it still does not fit, narrow it) so it sits inside the safe area. The stage strip
-- goes through this: QA round 3 saw its card run past the right edge at 1199 and clip at 1482. Pure.
function Layout.clampX(r: Rect, w: number, m: Insets): Rect
	local maxW = math.max(0, w - m.left - m.right)
	local rw = math.min(r.w, maxW)
	local x = math.clamp(r.x, m.left, math.max(m.left, w - m.right - rw))
	return { x = x, y = r.y, w = rw, h = r.h }
end

-- How far (design px, positive = left) a block whose screen-px right edge is `rightPx` must move to end at `limitPx`;
-- and the same on the left edge. Used by the runtime clamp once the real AbsolutePosition is known. Pure.
function Layout.overshoot(leftPx: number, rightPx: number, minPx: number, maxPx: number, scale: number): number
	if rightPx > maxPx then
		return -(rightPx - maxPx) / scale
	elseif leftPx < minPx then
		return (minPx - leftPx) / scale
	end
	return 0
end

function Layout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function Layout.inside(r: Rect, w: number, h: number, m: Insets): boolean
	return r.x >= m.left - 1e-6 and r.y >= m.top - 1e-6 and r.x + r.w <= w - m.right + 1e-6 and r.y + r.h <= h - m.bottom + 1e-6
end

return Layout
