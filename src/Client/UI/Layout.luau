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
	compact: boolean?, -- a phone in landscape whose short side is 450 px or less: the compact HUD (Layout.hudCompact)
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
	-- 1.8 (it was 1.4): on 1440p, 4K and ultrawide the HUD stayed 1.4 times its 720p size while the screen was 2 to
	-- 3 times as big, so it shrank to a corner. It now keeps its proportion up to 1.8; past that (4K) it stops
	-- growing, so text never balloons. Panels are capped in design px as well (Kit7.shell, Theme7.panelMax).
	desktop = { 0.8, 1.8 },
}

-- The player's "UI size" (Settings; PlayerData settings.uiSmall / uiLarge): a factor on every UIScale, so the type
-- scale and the touch targets grow or shrink together. Module state, 1 by default (tests never set it).
Layout.UI_SIZES = { small = 0.9, normal = 1, large = 1.15 }
local userScale = 1
function Layout.uiSizeOf(settings: any): string
	if type(settings) == "table" then
		if settings.uiLarge == true then
			return "large"
		elseif settings.uiSmall == true then
			return "small"
		end
	end
	return "normal"
end

function Layout.setUiSize(name: string?): boolean
	local f = (Layout.UI_SIZES :: any)[name or "normal"] or 1
	local changed = f ~= userScale
	userScale = f
	return changed
end

function Layout.userScale(): number
	return userScale
end

-- The scale after the player's UI size: never so small that a touch target drops under 44 screen px's worth of
-- design room on a phone, never so large that a phone panel cannot fit (the clamp's own bounds, widened a little).
function Layout.applyUserScale(scale: number, form: string, factor: number): number
	local c = CLAMP[form]
	return math.clamp(scale * factor, c[1] * 0.9, c[2] * 1.15)
end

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
	local scale = math.clamp(raw, c[1], c[2])
	if userScale ~= 1 then
		scale = Layout.applyUserScale(scale, form, userScale)
	end
	return form, scale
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

-- The owner on an iPhone 14 (14 Dec): "The UI on phone takes up way too much of the screen". Phones up to this short
-- side get the compact HUD; bigger phones, tablets and PC keep the pass 7 layout.
Layout.COMPACT_SHORT = 450

function Layout.isCompact(form: string, w: number, h: number): boolean
	return form == "phone" and w >= h and math.min(w, h) <= Layout.COMPACT_SHORT
end

function Layout.compute(w: number, h: number, touch: boolean, insets: Insets?): Info
	local form, scale = Layout.scaleFor(w, h, touch)
	local compact = Layout.isCompact(form, w, h)
	local margin = Layout.margins(insets, scale)
	return {
		form = form,
		landscape = w >= h,
		scale = scale,
		minTouch = Layout.minTouch(scale),
		viewW = w / scale,
		viewH = h / scale,
		margin = margin,
		compact = compact,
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
	sideGap: number, -- between tiles side by side
	sideGapV: number, -- between tiles one above the other (the upper tile's block edge is drawn into it)
	paint: Rect,
	toasts: Rect,
	toastRows: number,
	fireZone: Rect, -- reserved for the Blaster's thumb button; UI keeps clear
	-- pass 7
	objective: Rect, -- = goal
	stage: Rect, -- the stage plate alone
	gateChip: Rect, -- the gold next-gate chip under it
	rail: Rect, -- = side: the main rail (Quests, Pets, Skills, Index, Map, Shop)
	utility: Rect, -- the utility row (Daily, Goals, Rebirth, Settings), a column in portrait
	utilCols: number,
	utilRows: number,
	utilSize: number,
	utilGap: number,
	utilGapV: number,
	utilDir: string, -- "row" | "column"
	players: Rect, -- the touch Players tile (zero size without it)
	xp: Rect,
	tip: Rect,
	board: Rect, -- where the player list may open
	keepOuts: { Rect },
	centre: Rect,
	-- compact phones (Layout.hudCompact); elsewhere compact is false, more and goalTab are zero and xpScale is 1
	compact: boolean,
	upright: boolean?, -- the compact HUD on a phone held upright (Layout.hudUpright)
	goalAlone: Rect?, -- upright: the objective's place while there is no stage pill beside it
	more: Rect, -- the "more" button the utility tiles fan out of
	gateIcon: boolean?, -- compact: false where the gate chip is narrowed clear of the touch tiles (no icon)
	fanOverStage: boolean?,
	fanOverMore: boolean?, -- compact: the fan also covers the "more" button, which hides while the fan is open
	fanCells: { { number } }?,
	playersDropped: boolean?, -- compact: no room for the Players tile in the fan (Hud hides it) -- compact: explicit fan cells { col, row } (cells under "more" left empty)
	utilCount: number?, -- compact: tiles in the fan (Layout.fanCell lays them out, the short last row at the right) -- compact: the fan opens over the stage pill (which hides meanwhile), see Layout.fanClear
	fire: Rect?, -- compact: the Blaster's fire button (Layout.fireButton), a keep-out for the edge arrow and the coach
	goalTab: Rect, -- the objective collapsed to its icon tab
	xpScale: number, -- UIScale on the mounted XP widget (the compact bar is drawn at half its own size)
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
Layout.QUEST_ROW_H = 40 -- ui8 A9: a row is its line (label 16, up to two lines) over a 12 px compact bar
Layout.QUEST_HEADER_H = 30
Layout.QUEST_PHONE_H = 40
function Layout.questHeight(info: Info): number
	if info.form == "phone" then
		return Layout.QUEST_PHONE_H
	end
	return Layout.QUEST_HEADER_H + 3 * Layout.QUEST_ROW_H + 3 * 4 + 6
end

-- Pass 7 (Paintbox, docs/ui_brand.md section 11): where every standing HUD piece sits, per form, in design px.
-- Landscape: main rail top-left (phone 3 x 2) or down the left edge (tablet and PC 2 x 3, under the objective and the
-- quest tracker), coin plate top centre, objective under it on phones and top-left elsewhere, stage plate and the
-- next-gate chip top-right, the utility row under the gate chip on phones and bottom-right elsewhere, the XP bar
-- bottom centre, one toast row under the objective, the tip pill above the XP bar.
-- Portrait: the rail and the utility row become columns on the two edges and the plates stack between them.
-- Rules the tests hold at 844 x 390, 844 x 332, 390 x 844, 1180 x 820 and 1280 x 720: no standing rect overlaps
-- another, a touch keep-out (Theme7.keepOut: thumbstick, jump) or the centre box (x 25 to 75 %, y 30 to 80 %).
-- The old field names stay (pill, income, coins, goal, quest, strip, side, flock, pen, paint, toasts, fireZone) so
-- every reader keeps working: coins and pill are the coin plate, goal is the objective, strip is the stage plate
-- with its gate chip, side is the main rail. flock and pen are retired as standing chips (zero size): the golden
-- flock shows in the gate chip and the pen count lives in Pets.
-- opts: { quest = true } reserves the quest tracker (tablet and PC only); { utility = n } tiles in the utility row
-- (default 4); { players = true } adds the touch Players tile.
export type HudSizes7 = {
	coinW: number, coinH: number, objW: number, objH: number, stageW: number, stageH: number, chipH: number,
	rail: number, railGap: number, util: number, utilGap: number, toastW: number, toastH: number,
	xpW: number, xpH: number, tipW: number, tipH: number, trackerW: number, gap: number,
}
Layout.HUD7 = {
	phone = { coinW = 206, coinH = 42, objW = 300, objH = 38, stageW = 232, stageH = 46, chipH = 24, rail = 56, railGap = 6,
		util = 44, utilGap = 6, toastW = 300, toastH = 44, xpW = 280, xpH = 32, tipW = 320, tipH = 44, trackerW = 0, gap = 4 },
	tablet = { coinW = 280, coinH = 58, objW = 330, objH = 56, stageW = 300, stageH = 58, chipH = 30, rail = 68, railGap = 8,
		util = 52, utilGap = 6, toastW = 420, toastH = 48, xpW = 320, xpH = 34, tipW = 360, tipH = 48, trackerW = 250, gap = 6 },
	desktop = { coinW = 300, coinH = 60, objW = 330, objH = 56, stageW = 300, stageH = 58, chipH = 30, rail = 68, railGap = 8,
		util = 52, utilGap = 8, toastW = 440, toastH = 52, xpW = 400, xpH = 34, tipW = 400, tipH = 52, trackerW = 250, gap = 6 },
} :: { [string]: HudSizes7 }
-- Spacing tokens, mirrored from Theme7.spacing (ui_spacing pins them). Gaps are between drawn bounds; these helpers
-- turn a token into the design px between two layout rects.
Layout.SPACING = {
	grid = 8,
	hudGap = { phone = 8, tablet = 12, desktop = 12 },
	groupGap = { phone = 12, tablet = 16, desktop = 16 },
	edge = { phone = 8, tablet = 12, desktop = 12 },
	tileGap = 8,
	panelGap = 12,
	hudBleed = { top = 3, side = 3, bottom = 9 },
	panelBleed = 5,
}
local BLEED = Layout.SPACING.hudBleed

-- The element gap token for this form, in design px.
function Layout.gapPx(info: Info): number
	return (Layout.SPACING.hudGap[info.form] or 12) / info.scale
end
-- Design px between two rects stacked one above the other (the upper one's edge and outline, the lower one's outline).
function Layout.vGap(info: Info): number
	return Layout.gapPx(info) + BLEED.bottom + BLEED.top
end
-- Design px between two rects side by side.
function Layout.hGap(info: Info): number
	return Layout.gapPx(info) + 2 * BLEED.side
end
-- The group gap token (ui8 A1) in design px; `phoneFallback` drops a phone to the element gap where a row has no room.
function Layout.groupPx(info: Info, phoneFallback: boolean?): number
	if info.form == "phone" and phoneFallback then
		return Layout.gapPx(info)
	end
	return (Layout.SPACING.groupGap[info.form] or 16) / info.scale
end
-- Design px between two groups stacked, and side by side.
function Layout.groupVGap(info: Info, phoneFallback: boolean?): number
	return Layout.groupPx(info, phoneFallback) + BLEED.bottom + BLEED.top
end
function Layout.groupHGap(info: Info, phoneFallback: boolean?): number
	return Layout.groupPx(info, phoneFallback) + 2 * BLEED.side
end
-- The HUD's own margins: at least the edge token from the safe area (12 on tablet and PC, 8 on phones, ui8 A1).
function Layout.hudMargins(info: Info): Insets
	local m = info.margin
	local e = (Layout.SPACING.edge[info.form] or 8) / info.scale
	-- live1: the left stack sits at least LEFT_MIN_PX screen px inside the safe area on every form (Cameron's phone
	-- showed the goal card and quest tracker running off the left edge)
	local l = math.max(m.left, e, Layout.LEFT_MIN_PX / info.scale)
	return { top = m.top, left = l, right = math.max(m.right, e), bottom = math.max(m.bottom, e) }
end

Layout.LEFT_MIN_PX = 12

-- live1: a backstop for when the HUD ScreenGui is not actually inset (ScreenInsets ignored, or a gui that starts at
-- the screen's top-left): screen-px insets that push the HUD under Roblox's top bar (`topbarY`, GuiService inset) and
-- off the left safe edge (`safeLeftX`). `guiX`/`guiY` are the gui's AbsolutePosition. nil when the gui already is. Pure.
function Layout.guardInsets(guiX: number, guiY: number, topbarY: number, safeLeftX: number): Insets?
	local top = math.max(0, topbarY - guiY)
	local left = math.max(0, safeLeftX - guiX)
	if top < 1 and left < 1 then
		return nil
	end
	return { top = top, left = left, bottom = 0, right = 0 }
end

-- live1: the quest tracker's count column ("0 / 1", "12 / 50") is a fixed width wide enough for seven glyphs at the
-- row's label size, so the counters never clip. Pure.
function Layout.questCounterW(labelSize: number): number
	return math.max(56, math.ceil(labelSize * 0.62 * 7) + 8)
end

-- live1: the tracker grows to fit its longest line (design px `contentW`), never narrower than its column `colW` and
-- never past a cap: 1.4 x the column and 42% of the view from its left edge `x`. Pure.
function Layout.questWidthFor(info: Info, x: number, colW: number, contentW: number): number
	local cap = math.max(colW, math.min(colW * 1.4, info.viewW * 0.42 - x))
	return math.floor(math.clamp(contentW, colW, cap))
end
-- boardq2: the rect the quest BLOCK takes once the tracker has widened to `w`. The block is a CanvasGroup, which clips
-- everything to its own bounds, so widening only the chip (live1) left the counters and bars cut at the old column
-- edge (Cameron's iPad, 17 Dec). Never narrower than the laid-out column. Pure.
function Layout.questBlockRect(r: Rect, w: number): Rect
	return { x = r.x, y = r.y, w = math.max(r.w, math.floor(w)), h = r.h }
end
-- Design px between tiles of the rail, the utility row and the fan: side by side, and one above the other.
function Layout.tileGapPx(info: Info): (number, number)
	local t = Layout.SPACING.tileGap / info.scale
	return t + 2 * BLEED.side, t + BLEED.bottom + BLEED.top
end
-- What a HUD rect draws on screen: the rect plus its outline and block edge (and, for the coin plate, the coin that
-- overhangs its left end).
function Layout.drawn(r: Rect, coin: boolean?): Rect
	local left = if coin then math.max(BLEED.side, r.h * 0.375) else BLEED.side
	return { x = r.x - left, y = r.y - BLEED.top, w = r.w + left + BLEED.side, h = r.h + BLEED.top + BLEED.bottom }
end

Layout.KEEP_STICK = { w = 220, h = 200 } -- mirrors Theme7.keepOut (Layout stays require-free; ui_hud7 pins them)
Layout.KEEP_JUMP = { w = 180, h = 180 }

-- Touch keep-outs in design px (empty without touch).
function Layout.keepOuts(info: Info, touch: boolean): { Rect }
	if not touch then
		return {}
	end
	local W, H, s = info.viewW, info.viewH, info.scale
	local sw, sh = Layout.KEEP_STICK.w / s, Layout.KEEP_STICK.h / s
	local jw, jh = Layout.KEEP_JUMP.w / s, Layout.KEEP_JUMP.h / s
	return { { x = 0, y = H - sh, w = sw, h = sh }, { x = W - jw, y = H - jh, w = jw, h = jh } }
end

-- The middle of the screen that standing HUD never covers.
function Layout.centreBox(info: Info): Rect
	return { x = info.viewW * 0.25, y = info.viewH * 0.30, w = info.viewW * 0.5, h = info.viewH * 0.5 }
end

-- Compact phone HUD (owner, 14 Dec: "The UI on phone takes up way too much of the screen and visibility of the actual
-- map"). Sizes are in POINTS (screen px), turned into design px by the scale, so every touch target is 44 pt on any
-- phone. Standing pieces: the icon-only rail (2 columns) top-left under Roblox's buttons, the coin plate top centre
-- with the objective pill under it (it folds to an icon tab after a few seconds), the stage pill top-right with the
-- "more" button beside it, and a thin XP bar bottom centre. On a tap only: the gate detail under the stage pill and
-- the utility fan (Daily, Goals, Rebirth, Settings, Players) under the stage pill, one at a time; toasts and tips
-- take the objective's row. Nothing standing goes in the thumbstick zone (bottom-left 40 % of the height), the jump
-- and fire zone (bottom 45 %, right 30 %) or the centre box (x 25 to 75 %, y 22 to 85 %; the XP bar may).
-- The 3D coin overlaps the coin plate's left end: it is 1.25 x the plate's height, centred 0.25 of its size in from
-- the edge, so it reaches this share of the plate's height past the plate (Hud.applyLayout draws it so).
Layout.COIN_OVERHANG = 0.375

Layout.COMPACT = {
	touch = 44, -- tiles; their gaps are the spacing tokens (Layout.tileGapPx)
	coinW = 156, coinH = 30, -- onb2: 132 to 156, "24.3K" ran under "+294/s"
	coinSeat = 132, -- it still starts where a 132 pt plate centred would, so the objective beside it keeps its room
	objMax = 260, objFrac = 0.30, -- the objective pill: at most this wide and this share of the width (brief: 40 %)
	stageW = 148, -- the stage pill (touch tall): room for a ten-letter name at 14 pt (ui8 HUD phone 2)
	gateW = 230, gateH = 28, -- the gate detail under the stage pill
	toastW = 300, toastFrac = 0.4,
	tipW = 300, tipH = 40, -- the coach tip lane (bottom band, under the centre box)
	-- the XP widget drawn at 32/44 of its size: the level badge 32 pt (ui8 HUD phone 5); its small label is hidden
	xpW = 120, xpH = 32, xpDrawn = 32 / 44, -- 120: QA ui8 coverage (the badge carries the number)
	railCols = 2, fanCols = 3,
}

-- The zones the compact HUD keeps clear, design px: the thumbstick (bottom-left), the jump and fire buttons
-- (bottom-right) and the centre of the view. Pure; the tests and Layout.hudCompact share them.
function Layout.phoneZones(info: Info): { stick: Rect, jump: Rect, centre: Rect }
	local W, H, s = info.viewW, info.viewH, info.scale
	local stickW = math.max(Layout.KEEP_STICK.w / s, W * 0.35)
	return {
		stick = { x = 0, y = H * 0.6, w = stickW, h = H * 0.4 },
		jump = { x = W * 0.7, y = H * 0.55, w = W * 0.3, h = H * 0.45 },
		centre = { x = W * 0.25, y = H * 0.22, w = W * 0.5, h = H * 0.63 },
	}
end

-- The Blaster's fire button on a touch phone, in the HUD frame's design px (the frame is the screen under Roblox's
-- 58 pt top bar). Mirrors MovementLayout.robloxJump / reticleFire (Layout stays require-free; tests/qa9_fixes pins
-- them), and spans the button's two possible heights (Reticle may sit 22 pt higher). QA pass 9 m11: the fan's second
-- row sat over this button on an iPhone 14.
Layout.TOP_BAR_PT = 58
function Layout.fireButton(info: Info): Rect
	local s = info.scale
	local w, h = info.viewW * s, info.viewH * s + Layout.TOP_BAR_PT
	local jx, jy, js
	if math.min(w, h) <= 500 then
		jx, jy, js = w - 95, h - 90, 70
	else
		jx, jy, js = w - 170, h - 210, 120
	end
	local size = math.clamp(math.floor(js * 1.25), 80, 118)
	local cx, cy = jx + js / 2 - js * 1.3, jy + js / 2 - js * 0.6
	local top = cy - size / 2 - 22
	return { x = (cx - size / 2) / s, y = (top - Layout.TOP_BAR_PT) / s, w = size / s, h = (size + 22) / s }
end

-- Is the fan's drawn rect `r` clear (8 pt and more) of the jump and fire zone and the fire button?
function Layout.fanClear(info: Info, r: Rect): boolean
	local d = Layout.drawn(r)
	local c = 8 / info.scale
	local z = Layout.phoneZones(info).jump
	local f = Layout.fireButton(info)
	local function apart(b: Rect): boolean
		return d.x + d.w + c <= b.x or b.x + b.w + c <= d.x or d.y + d.h + c <= b.y or b.y + b.h + c <= d.y
	end
	return apart(z) and apart(f)
end

function Layout.hudCompact(info: Info, buttonCount: number, opts: { quest: boolean?, utility: number?, players: boolean? }?): Hud
	local o = opts or {}
	local W, H, m, s = info.viewW, info.viewH, Layout.hudMargins(info), info.scale
	local K = Layout.COMPACT
	local function p(pt: number): number
		return pt / s
	end
	local T = p(K.touch)
	-- spacing tokens (owner, 15 Dec): tiles 8 pt apart, separate elements 8 pt apart, measured between drawn bounds
	local g, gv = Layout.tileGapPx(info)
	local hg, vg, gp = Layout.hGap(info), Layout.vGap(info), Layout.gapPx(info)
	local mainN = math.max(1, buttonCount or 6)
	local players = o.players == true
	local utilTotal = math.max(0, o.utility or 4) + (if players then 1 else 0)
	local zones = Layout.phoneZones(info)

	local railCols = math.min(K.railCols, mainN)
	local railRows = math.ceil(mainN / railCols)
	local side = { x = m.left, y = m.top, w = railCols * T + (railCols - 1) * g, h = railRows * T + (railRows - 1) * gv }

	local coins = { x = (W - p(K.coinSeat)) / 2, y = m.top, w = p(K.coinW), h = p(K.coinH) }
	-- the objective pill sits beside the coin plate, between the rail and the plate, and folds towards it. (Under the
	-- plate it would cross the centre box on every compact phone once the 8 pt gaps are kept.) QA ui7c M6: it ends
	-- short of the coin that overhangs the plate's left end.
	-- ui8 A1: the rail, the objective and the coin plate are separate groups, 12 pt apart where the row has room
	-- (8 where it has not: the objective keeps at least a fifth of the width)
	local function row(fallback: boolean): (number, number)
		local gx = Layout.groupPx(info, fallback)
		return side.x + side.w + gx + 2 * BLEED.side, coins.x - math.max(BLEED.side, coins.h * Layout.COIN_OVERHANG) - gx - BLEED.side
	end
	local railR, right = row(false)
	if right - railR < W * 0.2 then
		railR, right = row(true)
	end
	local gw = math.max(T, math.min(W * K.objFrac, p(K.objMax), right - railR))
	local goal = { x = right - gw, y = m.top, w = gw, h = T }
	local goalTab = { x = right - T, y = goal.y, w = T, h = T }

	local quest = { x = goal.x, y = goal.y + goal.h, w = goal.w, h = 0 }

	local stage = { x = W - m.right - p(K.stageW), y = m.top, w = p(K.stageW), h = T }
	local more = { x = stage.x - Layout.groupHGap(info) - T, y = m.top, w = T, h = T } -- the utility group, beside the strip
	-- the gate detail: wider than the pill where it ends above the centre box, the pill's width or the last quarter
	-- of the screen where it would not
	local chipY, chipH = stage.y + stage.h + vg, p(K.gateH)
	local chipW = math.max(stage.w, p(K.gateW))
	if chipY + chipH > zones.centre.y then
		chipW = math.max(stage.w, math.min(chipW, W - m.right - (zones.centre.x + zones.centre.w) - 1))
	end
	local gateChip = { x = W - m.right - chipW, y = chipY, w = chipW, h = chipH }
	local gateIcon = true
	if chipY + chipH > zones.centre.y then
		-- QA pass 9, v145 (667x375): here the chip sat over Sprint. Between the centre box and the touch tiles' column
		-- (one 44 pt tile and an 8 pt drawn gap from the right margin); the icon gives way so the line keeps its room
		local x0 = zones.centre.x + zones.centre.w + 1
		local x1 = W - m.right - T - 2 * BLEED.side - p(8)
		if x1 - x0 < chipW then
			gateChip = { x = x0, y = chipY, w = math.max(0, x1 - x0), h = chipH }
			gateIcon = false
		end
	end

	-- the fan: a grid right-aligned under the stage pill (it never shows with the gate detail)
	local fanCols = math.max(1, math.min(K.fanCols, utilTotal))
	local fanRows = math.max(1, math.ceil(utilTotal / fanCols))
	local fanW = fanCols * T + (fanCols - 1) * g
	-- under the stage pill a group gap (12 pt), or 8 where 12 would put the second row of tiles into the jump zone
	local fanY = stage.y + stage.h + Layout.groupVGap(info)
	if fanY + fanRows * T + (fanRows - 1) * gv > zones.jump.y then
		fanY = stage.y + stage.h + Layout.groupVGap(info, true)
	end
	local utility = { x = W - m.right - fanW, y = fanY, w = fanW, h = if utilTotal > 0 then fanRows * T + (fanRows - 1) * gv else 0 }
	-- QA pass 9 m11: on a short frame (iPhone 14) the grid's lower row reached the fire button. There the fan opens
	-- over the stage pill instead (the pill hides while the fan is open; the "more" button moves left of the fan).
	local fanOverStage = false
	local fanOverMore = false
	local fanCells: { { number } }? = nil
	local playersDropped = false
	local fire = Layout.fireButton(info)
	-- QA pass 10, v150 (844x390): with more tiles in the fan its third row reached the fire button. Every tile must
	-- clear the touch zones and the fire button (fanClear) and the centre box; the fan tries, in order: the grid under
	-- the pill, the grid over the pill, then two rows over the pill growing to the left (the short row at the right)
	local function tilesOk(u: Rect, cols: number): boolean
		local probe = { utility = u, utilCount = utilTotal, utilCols = cols, utilSize = T, utilGap = g, utilGapV = gv }
		for _, tr in Layout.fanTiles(probe) do
			if not Layout.fanClear(info, tr) then
				return false
			end
			local cz = zones.centre
			local d = tr
			if not (d.x + d.w <= cz.x or d.x >= cz.x + cz.w or d.y + d.h <= cz.y or d.y >= cz.y + cz.h) then
				return false
			end
		end
		return true
	end
	if utilTotal > 0 and not tilesOk(utility, fanCols) then
		utility.y = stage.y
		fanOverStage = true
		if not tilesOk(utility, fanCols) then
			for cols = fanCols + 1, utilTotal do
				local rows = math.ceil(utilTotal / cols)
				local w = cols * T + (cols - 1) * g
				local u = { x = W - m.right - w, y = stage.y, w = w, h = rows * T + (rows - 1) * gv }
				-- the top row keeps clear of the coin plate; it may cover the "more" button, which steps aside while the
				-- fan is open (any tap closes the fan)
				local coinRight = coins.x + coins.w + BLEED.side + Layout.groupHGap(info) + BLEED.side
				if rows <= 2 and u.x >= coinRight and tilesOk(u, cols) then
					utility, fanCols, fanRows, fanW = u, cols, rows, w
					break
				end
			end
		end
		local moreAt = math.min(stage.x, utility.x) - Layout.groupHGap(info) - T
		local coinRight = coins.x + coins.w + BLEED.side + Layout.groupHGap(info) + BLEED.side
		if moreAt >= coinRight then
			more = { x = moreAt, y = m.top, w = T, h = T }
		else
			-- QA pass 10, v156 (667x375): the fan covered "more", so it could not close the fan. "more" keeps its place
			-- and stays tappable: the fan leaves the cells under it (and any cell on fire, jump or the centre box)
			-- empty. Where the cells left are too few, the Players tile gives way (Roblox's own menu lists players).
			local cells: { { number } } = {}
			for r = 0, fanRows - 1 do
				for c = 0, fanCols - 1 do
					local tr = { x = utility.x + c * (T + g), y = utility.y + r * (T + gv), w = T, h = T }
					local cz = zones.centre
					local inCentre = not (tr.x + tr.w <= cz.x or tr.x >= cz.x + cz.w or tr.y + tr.h <= cz.y or tr.y >= cz.y + cz.h)
					local dm, dt = Layout.drawn(more), Layout.drawn(tr)
					local onMore = not (dt.x + dt.w <= dm.x or dm.x + dm.w <= dt.x or dt.y + dt.h <= dm.y or dm.y + dm.h <= dt.y)
					if Layout.fanClear(info, tr) and not inCentre and not onMore then
						table.insert(cells, { c, r })
					end
				end
			end
			if #cells < utilTotal and players then
				players = false
				playersDropped = true
				utilTotal -= 1
			end
			if #cells >= utilTotal then
				-- the last cells, so a short fan keeps to the right
				fanCells = table.move(cells, #cells - utilTotal + 1, #cells, 1, {})
			else
				fanOverMore = true -- nothing fits: "more" hides while the fan is open, as before
			end
		end
	end
	local playersTile = { x = utility.x, y = utility.y, w = 0, h = 0 }
	if players then
		local c, r = Layout.fanCell(utilTotal, utilTotal, fanCols)
		if fanCells then
			c, r = fanCells[utilTotal][1], fanCells[utilTotal][2]
		end
		playersTile = { x = utility.x + c * (T + g), y = utility.y + r * (T + gv), w = T, h = T }
	end

	local xp = { x = (W - p(K.xpW)) / 2, y = H - m.bottom - p(K.xpH), w = p(K.xpW), h = p(K.xpH) }
	-- ui8 HUD phone 3: the toast lane is under the top row (never under the coin plate), at most 62 % of the width and
	-- clear of the rail and the fan on either side
	local laneY = math.max(goal.y + goal.h, coins.y + coins.h) + Layout.groupVGap(info)
	local ghg = Layout.groupHGap(info)
	local half = math.min(W / 2 - (side.x + side.w + ghg), (utility.x - ghg) - W / 2)
	local tw = math.max(T, math.min(W * 0.62, p(K.toastW), 2 * half))
	local toasts = { x = (W - tw) / 2, y = laneY, w = tw, h = T }
	-- QA ui8 (phone coverage, centre 4.6 %): the coach's tip pill rose into the centre box. On a compact phone it has
	-- its own lane: the bottom band under the centre box, between the thumbstick and the jump zones, where the XP bar
	-- is. While the tip shows, the XP bar and the objective pill step aside (Hud.setTipShowing), so the tip costs no
	-- extra coverage and the centre stays clear.
	local cBottom = zones.centre.y + zones.centre.h
	local tipY = math.max(cBottom, H - m.bottom - p(K.tipH))
	local tipHalf = math.min(W / 2 - (zones.stick.x + zones.stick.w) - gp, zones.jump.x - gp - W / 2)
	local tipW = math.max(T, math.min(2 * tipHalf, p(K.tipW)))
	local tip = { x = (W - tipW) / 2, y = tipY, w = tipW, h = H - m.bottom - tipY }

	local fireZone: Rect = { x = W * 0.62, y = H * 0.50, w = W * 0.38, h = H * 0.50 }
	local freeL, freeR = side.x + side.w + 8, fireZone.x - 8
	local paintW = math.max(100, math.min(260, freeR - freeL))
	local paint: Rect = { x = freeL + math.max(0, (freeR - freeL - paintW) / 2), y = H * 0.58, w = paintW, h = 56 }
	local incW = math.floor(coins.w * 0.36)
	local incH = math.min(p(22), coins.h - p(6))
	local income: Rect = { x = coins.x + coins.w - incW - p(4), y = coins.y + (coins.h - incH) / 2, w = incW, h = incH }
	local boardTop = stage.y + stage.h + 8
	local boardW = math.min(300, W - m.left - m.right)
	local board: Rect = { x = W - m.right - boardW, y = boardTop, w = boardW, h = math.max(0, H - m.bottom - boardTop) }
	local zero = { x = W - m.right, y = m.top, w = 0, h = 0 }

	return {
		coins = coins, pill = coins, income = income, goal = goal, objective = goal, quest = quest, flock = zero, pen = zero,
		strip = stage, stage = stage, gateChip = gateChip, gateIcon = gateIcon,
		side = side, rail = side, sideCols = railCols, sideRows = railRows, sideSize = T, sideGap = g, sideGapV = gv,
		utility = utility, utilCols = fanCols, utilRows = fanRows, utilSize = T, utilGap = g, utilGapV = gv, utilDir = "grid", utilCount = utilTotal, fanCells = fanCells, playersDropped = playersDropped,
		players = playersTile, xp = xp, tip = tip, board = board,
		paint = paint, toasts = toasts, toastRows = 1, fireZone = fireZone,
		keepOuts = { zones.stick, zones.jump }, centre = zones.centre,
		compact = true, more = more, goalTab = goalTab, xpScale = K.xpDrawn / s, fanOverStage = fanOverStage, fanOverMore = fanOverMore, fire = fire,
	}
end

-- A phone held upright (Cameron, 22 Dec: "vertical phone, looks bad ... covering too much central screen"). The compact
-- phone HUD stood up: the icon rail down the left edge, the coin plate top centre with the objective under it, More in
-- the top right corner with the stage pill under it, and the thin XP bar at the foot between the thumbstick and jump.
-- The level bar used to lie across the middle, over the crosshair. Sizes are points, as in hudCompact; the same
-- `compact` behaviour (the objective folds to its icon, the gate detail shows on a tap, More opens the sheet).
Layout.UPRIGHT = { coinW = 172, coinH = 36, objW = 236, stageW = 148, xpW = 168, stickW = 116, jumpW = 104 }
function Layout.isUpright(info: Info): boolean
	return info.form == "phone" and not info.landscape and info.viewW * info.scale <= Layout.COMPACT_SHORT
end

function Layout.hudUpright(info: Info, buttonCount: number, opts: { quest: boolean?, utility: number?, players: boolean? }?): Hud
	local o = opts or {}
	local W, H, m, s = info.viewW, info.viewH, Layout.hudMargins(info), info.scale
	local K, U = Layout.COMPACT, Layout.UPRIGHT
	local function p(pt: number): number
		return pt / s
	end
	local T = p(K.touch)
	local g, gv = Layout.tileGapPx(info)
	local ghg, gvg = Layout.groupHGap(info), Layout.groupVGap(info)
	local zones = Layout.phoneZones(info)
	local fire = Layout.fireButton(info)

	-- the rail: one column while it ends above the thumbstick, else two
	local mainN = math.max(1, buttonCount or 6)
	local railCols = if m.top + mainN * T + (mainN - 1) * gv <= zones.stick.y then 1 else 2
	local railRows = math.ceil(mainN / railCols)
	local side = { x = m.left, y = m.top, w = railCols * T + (railCols - 1) * g, h = railRows * T + (railRows - 1) * gv }
	local more = { x = W - m.right - T, y = m.top, w = T, h = T }

	-- centred on the screen, as wide as the narrower side allows
	local left, right = side.x + side.w + ghg, more.x - ghg
	local half = math.min(W / 2 - left, right - W / 2)
	local function centred(w: number, y: number, h: number): Rect
		local ww = math.min(w, 2 * half)
		return { x = (W - ww) / 2, y = y, w = ww, h = h }
	end
	local coins = centred(p(U.coinW), m.top, p(U.coinH))
	-- the second row: the objective and the stage pill side by side. In the first minutes there is no stage pill yet and
	-- the objective has the row to itself, centred (goalAlone; Hud picks it).
	local rowY = math.max(coins.y + coins.h, more.y + more.h) + gvg
	local goalAlone = centred(p(U.objW), rowY, T)
	local stage = { x = W - m.right - p(U.stageW), y = rowY, w = p(U.stageW), h = T }
	local goalW = math.min(p(U.objW), stage.x - ghg - left)
	local goal = { x = stage.x - ghg - goalW, y = rowY, w = goalW, h = T }
	local goalTab = { x = goal.x + goal.w - T, y = goal.y, w = T, h = T }
	local quest = { x = goal.x, y = goal.y + goal.h, w = goal.w, h = 0 }
	local gateW = math.min(p(K.gateW), W - m.right - left)
	local gateChip = { x = W - m.right - gateW, y = stage.y + stage.h + Layout.vGap(info), w = gateW, h = p(K.gateH) }

	-- the utility tiles never stand here (More opens the sheet); their block still wants a place
	local utilTotal = math.max(0, o.utility or 4) + (if o.players == true then 1 else 0)
	local utility = { x = more.x, y = stage.y + stage.h + gvg, w = T, h = if utilTotal > 0 then utilTotal * T + (utilTotal - 1) * gv else 0 }
	local players = { x = utility.x, y = utility.y, w = 0, h = 0 }
	if o.players == true then
		players = { x = utility.x, y = utility.y + utility.h - T, w = T, h = T }
	end

	local toasts = centred(p(K.toastW), gateChip.y + gateChip.h + gvg, T)
	-- between the thumbstick and the jump button
	-- (the landscape keep-outs are 220 and 180 pt wide, more than an upright phone has between them)
	local keep: { Rect } = {
		{ x = 0, y = H - p(200), w = p(U.stickW), h = p(200) }, { x = W - p(U.jumpW), y = H - p(180), w = p(U.jumpW), h = p(180) },
	}
	local xp0, xp1 = keep[1].x + keep[1].w + 1, keep[2].x - 1
	local xpW = math.min(p(U.xpW), xp1 - xp0)
	local xp = { x = math.clamp((W - xpW) / 2, xp0, xp1 - xpW), y = H - m.bottom - p(K.xpH), w = xpW, h = p(K.xpH) }
	-- the coach's line: just above the fire button, under the player's feet
	local tipW = math.min(p(K.tipW), W - 2 * (m.right + p(56) + Layout.hGap(info))) -- clear of the auto-run tile at the edge
	local tip = { x = (W - tipW) / 2, y = fire.y - gvg - p(K.tipH), w = tipW, h = p(K.tipH) }

	local fireZone: Rect = { x = W * 0.62, y = H * 0.50, w = W * 0.38, h = H * 0.50 }
	local freeL, freeR = side.x + side.w + 8, fireZone.x - 8
	local paintW = math.max(100, math.min(260, freeR - freeL))
	local paint: Rect = { x = freeL + math.max(0, (freeR - freeL - paintW) / 2), y = H * 0.58, w = paintW, h = 56 }
	local incW = math.floor(coins.w * 0.36)
	local incH = math.min(p(24), coins.h - p(6))
	local income: Rect = { x = coins.x + coins.w - incW - p(5), y = coins.y + (coins.h - incH) / 2, w = incW, h = incH }
	local boardW = math.min(300, W - m.left - m.right)
	local boardTop = stage.y + stage.h + 8
	local board: Rect = { x = W - m.right - boardW, y = boardTop, w = boardW, h = math.max(0, H - m.bottom - boardTop) }
	local zero = { x = W - m.right, y = m.top, w = 0, h = 0 }
	return {
		coins = coins, pill = coins, income = income, goal = goal, objective = goal, quest = quest, flock = zero, pen = zero,
		strip = stage, stage = stage, gateChip = gateChip, gateIcon = true,
		side = side, rail = side, sideCols = railCols, sideRows = railRows, sideSize = T, sideGap = g, sideGapV = gv,
		utility = utility, utilCols = 1, utilRows = math.max(1, utilTotal), utilSize = T, utilGap = g, utilGapV = gv, utilDir = "grid", utilCount = utilTotal,
		players = players, xp = xp, tip = tip, board = board,
		paint = paint, toasts = toasts, toastRows = 1, fireZone = fireZone,
		keepOuts = keep, centre = zones.centre,
		compact = true, upright = true, more = more, goalTab = goalTab, goalAlone = goalAlone, xpScale = K.xpDrawn / s, fire = fire,
	}
end

function Layout.hud(info: Info, buttonCount: number, opts: { quest: boolean?, utility: number?, players: boolean? }?): Hud
	if info.compact then
		return Layout.hudCompact(info, buttonCount, opts)
	elseif Layout.isUpright(info) then
		return Layout.hudUpright(info, buttonCount, opts)
	end
	local o = opts or {}
	local W, H, m = info.viewW, info.viewH, Layout.hudMargins(info)
	local z = Layout.HUD7[info.form] or Layout.HUD7.phone
	local touch = info.form ~= "desktop"
	local mainN = math.max(1, buttonCount or 6)
	local utilN = math.max(0, o.utility or 4)
	local players = o.players == true and touch
	local keep = Layout.keepOuts(info, touch)
	local box = Layout.centreBox(info)
	-- used in play: 56 screen px on phones; the tablet and PC rail is 64 screen px (brand book 5)
	local rail = math.max(z.rail, math.ceil((if info.form == "phone" then 56 else 64) / info.scale))
	local util = math.max(z.util, math.ceil(48 / info.scale))
	-- spacing tokens (owner, 15 Dec: "UI elements should not be touching"): gaps between drawn bounds
	local tg, tgv = Layout.tileGapPx(info)
	local hg, vg = Layout.hGap(info), Layout.vGap(info) -- inside a group (the stage plate and its gate chip)
	local ghg, gvg = Layout.groupHGap(info), Layout.groupVGap(info) -- between groups (ui8 A1)

	local coins: Rect, goal: Rect, strip: Rect, stage: Rect, gateChip: Rect, side: Rect, utility: Rect
	local quest: Rect, xp: Rect, toasts: Rect, tip: Rect, playersTile: Rect
	local railCols, railRows, utilCols, utilRows = 1, 1, 1, 1
	local utilDir = "row"
	local utilTotal = utilN + (if players then 1 else 0)
	local utilGapUsed = tg

	if not info.landscape then
		-- portrait: rail column on the left, utility column on the right, plates stacked in the band between
		railCols, railRows = 1, mainN
		side = { x = m.left, y = m.top, w = rail, h = mainN * rail + (mainN - 1) * tgv }
		utilDir = "column"
		utilCols, utilRows = 1, utilTotal
		utility = { x = W - m.right - util, y = m.top, w = util, h = math.max(0, utilTotal * util + (utilTotal - 1) * tgv) }
		local bandL, bandR = side.x + side.w + ghg, utility.x - ghg
		local band = math.max(0, bandR - bandL)
		local function centred(w: number, y: number, h: number): Rect
			local ww = math.min(w, band)
			return { x = bandL + (band - ww) / 2, y = y, w = ww, h = h }
		end
		coins = centred(z.coinW, m.top, z.coinH)
		stage = centred(z.stageW, coins.y + coins.h + gvg, z.stageH)
		gateChip = centred(z.stageW, stage.y + stage.h + vg, z.chipH)
		goal = centred(z.objW, gateChip.y + gateChip.h + gvg, z.objH)
		xp = centred(z.xpW, goal.y + goal.h + gvg, z.xpH)
		quest = { x = goal.x, y = goal.y + goal.h, w = goal.w, h = 0 }
		toasts = centred(z.toastW, xp.y + xp.h + gvg, z.toastH)
		tip = centred(z.tipW, toasts.y + toasts.h + gvg, z.tipH)
		playersTile = { x = utility.x, y = utility.y + utility.h, w = 0, h = 0 }
		if players then
			playersTile = { x = utility.x, y = utility.y + utility.h - util, w = util, h = util }
		end
	else
		coins = { x = (W - z.coinW) / 2, y = m.top, w = z.coinW, h = z.coinH }
		stage = { x = W - m.right - z.stageW, y = m.top, w = z.stageW, h = z.stageH }
		gateChip = { x = stage.x, y = stage.y + stage.h + vg, w = stage.w, h = z.chipH }
		if info.form == "phone" then
			-- phone landscape: rail 3 x 2 top-left above the thumbstick, objective under the coin plate (ending above
			-- the centre box), utility row under the gate chip and right of the centre box, Players beside the stage plate
			railCols = math.min(3, mainN)
			railRows = math.ceil(mainN / railCols)
			side = { x = m.left, y = m.top, w = railCols * rail + (railCols - 1) * tg, h = railRows * rail + (railRows - 1) * tgv }
			local gy = coins.y + coins.h + gvg
			-- centred, unless a notch margin has pushed the rail into its way: then it starts right of the rail
			local gx = math.max((W - z.objW) / 2, side.x + side.w + ghg)
			-- and it ends a gap short of the Players tile (or the stage plate) beside it
			local rightLimit = stage.x - ghg
			if players then
				rightLimit -= math.min(util, z.stageH) + ghg
			end
			local gw = math.min(z.objW, W - m.right - gx, rightLimit - gx)
			goal = { x = gx, y = gy, w = gw, h = math.max(28, math.min(z.objH, math.floor(box.y) - gy)) }
			quest = { x = goal.x, y = goal.y + goal.h, w = goal.w, h = 0 }
			utilCols, utilRows = utilN, 1
			local ug = tg
			utilGapUsed = ug
			local uw = math.max(0, utilN * util + (utilN - 1) * ug)
			-- the phone fallback (8 pt) under the gate chip: the touch movement tiles need the room above the jump button
			utility = { x = W - m.right - uw, y = gateChip.y + gateChip.h + Layout.groupVGap(info, true), w = uw, h = if utilN > 0 then util else 0 }
			playersTile = { x = stage.x, y = stage.y, w = 0, h = 0 }
			if players then
				local pt = math.min(util, z.stageH)
				playersTile = { x = stage.x - ghg - pt, y = stage.y + (z.stageH - pt) / 2, w = pt, h = pt }
			end
			toasts = { x = goal.x + (goal.w - math.min(z.toastW, goal.w)) / 2, y = goal.y + goal.h + gvg, w = math.min(z.toastW, goal.w), h = z.toastH }
		else
			-- tablet and PC: objective and quest tracker top-left, rail under them, utility bottom-right (above the
			-- jump button on touch). ui8 A9: one column, the objective and the tracker the same width, which stops
			-- short of the centre box
			local colW = math.min(z.objW, box.x - m.left - BLEED.side - 1)
			goal = { x = m.left, y = m.top, w = colW, h = z.objH }
			local trackerH = if o.quest == true then Layout.questHeight(info) else 0
			-- three groups, each a token apart: the objective, the quest tracker, the rail (owner, 15 Dec)
			-- ui8 A9: the tracker is as wide as the objective plate, one column with the rail
			quest = { x = m.left, y = goal.y + goal.h + (if trackerH > 0 then gvg else 0), w = colW, h = trackerH }
			local railTop = (if trackerH > 0 then quest.y + quest.h else goal.y + goal.h) + gvg
			railCols = math.min(2, mainN)
			railRows = math.ceil(mainN / railCols)
			-- on a touch screen the rail must end above the thumbstick zone: a third column before it would reach it
			if touch and railTop + railRows * rail + (railRows - 1) * tgv > Layout.phoneZones(info).stick.y - vg then
				railCols = math.min(3, mainN)
				railRows = math.ceil(mainN / railCols)
			end
			side = { x = m.left, y = railTop, w = railCols * rail + (railCols - 1) * tg, h = railRows * rail + (railRows - 1) * tgv }
			utilCols, utilRows = utilTotal, 1
			local uw = math.max(0, utilTotal * util + (utilTotal - 1) * tg)
			if touch then
				-- tablet (QA ui7b N2: on an iPad the row sat on Roblox's jump button and fire touched Daily): the row
				-- hangs under the gate chip, right-aligned, far above the jump and fire zone
				utility = { x = W - m.right - uw, y = gateChip.y + gateChip.h + gvg, w = uw, h = if utilTotal > 0 then util else 0 }
			else
				-- its block edge and outline (BLEED.bottom) stay on screen with 3 px to spare (iPad 16 Dec clip test)
				utility = { x = W - m.right - uw, y = H - math.max(m.bottom, BLEED.bottom + 3) - util, w = uw, h = if utilTotal > 0 then util else 0 }
			end
			playersTile = { x = utility.x + uw, y = utility.y, w = 0, h = 0 }
			if players then
				playersTile = { x = utility.x + uw - util, y = utility.y, w = util, h = util }
			end
			toasts = { x = (W - math.min(z.toastW, W * 0.5)) / 2, y = coins.y + coins.h + gvg, w = math.min(z.toastW, W * 0.5), h = z.toastH }
		end
		xp = { x = (W - z.xpW) / 2, y = H - m.bottom - z.xpH, w = z.xpW, h = z.xpH }
		-- on touch the tip stays between the thumbstick and jump zones
		local tipW = z.tipW
		if touch and info.form == "tablet" then
			local zs = Layout.phoneZones(info)
			tipW = math.min(tipW, W - 2 * (zs.stick.w + 8))
		end
		tip = { x = (W - tipW) / 2, y = xp.y - gvg - z.tipH, w = tipW, h = z.tipH }
	end
	strip = { x = stage.x, y = stage.y, w = stage.w, h = gateChip.y + gateChip.h - stage.y }

	-- Thumb zone for firing: bottom-right on touch layouts.
	local fireZone: Rect = { x = W * 0.62, y = H * 0.50, w = W * 0.38, h = H * 0.50 }
	-- Paint meter (only while aiming): between the rail and the fire zone on touch, centred on PC.
	local paintW = math.min(260, W - m.left - m.right)
	local paint: Rect = { x = (W - paintW) / 2, y = H * 0.58, w = paintW, h = 56 }
	if touch then
		local freeL = side.x + side.w + 8
		local freeR = fireZone.x - 8
		paintW = math.max(100, math.min(260, freeR - freeL))
		paint = { x = freeL + math.max(0, (freeR - freeL - paintW) / 2), y = H * 0.58, w = paintW, h = 56 }
	end
	-- income chip: the right part of the coin plate (the +n/s chip sits inside it)
	local incW = math.floor(coins.w * 0.34)
	local income: Rect = { x = coins.x + coins.w - incW - 10, y = coins.y + (coins.h - 26) / 2, w = incW, h = 26 }
	-- leaderboard: hangs under the stage strip (phones: under the utility row)
	local boardTop = math.max(strip.y + strip.h, if info.landscape and touch then utility.y + utility.h else 0) + 8
	local board: Rect = { x = W - m.right - math.min(300, W - m.left - m.right), y = boardTop, w = math.min(300, W - m.left - m.right), h = math.max(0, H - m.bottom - boardTop) }
	-- retired chips: zero size on the right margin line, where a point can never sit inside another rect
	local zero = { x = W - m.right, y = m.top, w = 0, h = 0 }

	return {
		coins = coins, pill = coins, income = income, goal = goal, objective = goal, quest = quest, flock = zero, pen = zero,
		strip = strip, stage = stage, gateChip = gateChip,
		side = side, rail = side, sideCols = railCols, sideRows = railRows, sideSize = rail, sideGap = tg, sideGapV = tgv,
		utility = utility, utilCols = utilCols, utilRows = utilRows, utilSize = util, utilGap = utilGapUsed, utilGapV = tgv, utilDir = utilDir,
		players = playersTile, xp = xp, tip = tip, board = board,
		paint = paint, toasts = toasts, toastRows = 1, fireZone = fireZone,
		-- QA ui7b N2: tablets keep the phone's thumbstick and jump zones clear too (the stock keep-outs were too small)
		keepOuts = if touch and info.form == "tablet" then (function(): { Rect }
			local zs = Layout.phoneZones(info)
			return { zs.stick, zs.jump }
		end)() else keep,
		centre = box,
		compact = false, more = zero, goalTab = zero, xpScale = 1,
	}
end

-- A HUD block's CanvasGroup bounds: the rect plus `pad` on each side (room for punches and shadows), the pad clamped
-- at every screen edge so the bounds never leave the screen (QA ui7 B5). Returns the bounds and the inner offset.
-- The stage strip's HUD block: the union of the strip rect, the stage plate and the gate chip, so its CanvasGroup
-- never clips the Next gate bar (zero-size rects are ignored).
function Layout.stripSpan(strip: Rect, stage: Rect, chip: Rect): Rect
	local x0, y0, x1, y1 = strip.x, strip.y, strip.x + strip.w, strip.y + strip.h
	for _, r in { stage, chip } do
		if r.w > 0 and r.h > 0 then
			x0, y0 = math.min(x0, r.x), math.min(y0, r.y)
			x1, y1 = math.max(x1, r.x + r.w), math.max(y1, r.y + r.h)
		end
	end
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

function Layout.blockBounds(r: Rect, pad: number, W: number, H: number): (Rect, number, number)
	local pl = math.max(0, math.min(pad, r.x))
	local pt = math.max(0, math.min(pad, r.y))
	local pr = math.max(0, math.min(pad, W - (r.x + r.w)))
	local pb = math.max(0, math.min(pad, H - (r.y + r.h)))
	return { x = r.x - pl, y = r.y - pt, w = r.w + pl + pr, h = r.h + pt + pb }, pl, pt
end

-- Where the coin plate ends on screen (px from the top of the screen): the HUD gui sits under Roblox's top bar
-- (insetTopPx), its rects are design px at hudScale. A panel's top stays below this plus `gapPx`.
function Layout.coinPlateBottomPx(h: Hud, hudScale: number, insetTopPx: number, gapPx: number): number
	return insetTopPx + (h.coins.y + h.coins.h) * hudScale + gapPx
end

-- Where an open panel's window may start (screen px from the top) so the coin plate floats clear of it by the panel
-- gap token (owner, 15 Dec: the plate sat right on the panel's top edge): the plate's drawn bottom (its block edge
-- and outline), the gap, then the window's own outline, which is drawn above the window.
function Layout.panelClearPx(h: Hud, hudScale: number, insetTopPx: number, panelScale: number?): number
	local S = Layout.SPACING
	return insetTopPx + (h.coins.y + h.coins.h + S.hudBleed.bottom) * hudScale + S.panelGap + S.panelBleed * (panelScale or hudScale)
end

-- Phones (coordinator, 14 Dec): the panel keeps its full height and the coin plate moves INTO its header slab while it
-- is open, right-aligned just left of the close button and sized to the slab. shell: Kit7.shell (panel design px at
-- panelScale, the panel gui is the whole screen); coins: Layout.hud().coins (HUD design px at hudScale, the HUD gui
-- starts insetTopPx down). Returns the plate's new top-left in HUD design px, its scale, and its screen rect.
function Layout.plateInHeader(shell: any, panelScale: number, hudScale: number, insetTopPx: number, coins: Rect): { x: number, y: number, scale: number, screen: Rect }
	local ps = panelScale
	local headerTop, headerH = shell.y * ps, shell.header * ps
	local closeLeft = (shell.x + shell.w - shell.closeInset - shell.close) * ps
	local targetH = headerH * 0.72
	local k = targetH / math.max(1, coins.h * hudScale)
	local targetW = coins.w * hudScale * k
	local sx = closeLeft - 8 * ps - targetW
	local sy = headerTop + (headerH - targetH) / 2
	return { x = sx / hudScale, y = (sy - insetTopPx) / hudScale, scale = k, screen = { x = sx, y = sy, w = targetW, h = targetH } }
end

-- onb2: a phone toast's lane in the free part of the top bar row (right of Roblox's buttons, which end at barX screen
-- px; the row is barH px tall and sits just above the HUD's own frame, so y is negative). Falls back to `lane`.
function Layout.toastBarLane(info: Info, lane: Rect, barX: number?, barH: number?): Rect
	if not barX or not barH or barH < 40 then
		return lane
	end
	local s = info.scale
	local x0, x1 = barX / s + 8, info.viewW - info.margin.right
	if x1 - x0 < 260 then
		return lane
	end
	local w = math.min(lane.w, x1 - x0)
	-- centred over the coins when that clears the buttons
	local x = math.clamp((info.viewW - w) / 2, x0, x1 - w)
	return { x = x, y = -barH / s + 8, w = w, h = lane.h }
end

-- Cell (column, row) of tile i in a grid of `cols` columns, row-first. Pure.
function Layout.gridCell(i: number, cols: number): (number, number)
	local c = math.max(1, cols)
	return (i - 1) % c, (i - 1) // c
end

-- The fan's cell for tile i of n in `cols` columns: like gridCell, but a last row that is not full sits at the right
-- (the fan is right-aligned under the stage pill, so a short last row stays clear of what is to its left: the
-- centre box, QA pass 10, v150).
function Layout.fanCell(i: number, n: number, cols: number): (number, number)
	local c = math.max(1, cols)
	local col, row = (i - 1) % c, (i - 1) // c
	local rows = math.max(1, math.ceil(n / c))
	if row == rows - 1 then
		local inLast = n - (rows - 1) * c
		col += c - inLast
	end
	return col, row
end

-- Where utility tile i sits inside the utility block (design px offsets), exactly as Hud places it. One function for
-- Hud and the tests (QA pass 10, v155: Hud split this across an if-expression, which keeps only ONE value in Luau,
-- so the row came back nil and the fan opened as one row off the screen).
function Layout.utilOffset(rects: any, i: number): (number, number)
	local step, stepV = rects.utilSize + rects.utilGap, rects.utilSize + rects.utilGapV
	if rects.utilDir == "column" then
		return 0, (i - 1) * stepV
	elseif rects.utilDir == "grid" then
		local col, row
		if rects.fanCells and rects.fanCells[i] then
			col, row = rects.fanCells[i][1], rects.fanCells[i][2]
		elseif rects.utilCount then
			col, row = Layout.fanCell(i, rects.utilCount, rects.utilCols)
		else
			col, row = Layout.gridCell(i, rects.utilCols)
		end
		return col * step, row * stepV
	end
	return (i - 1) * step, 0
end

-- The fan's tile rects (design px) for a fan rect laid out with fanCell.
function Layout.fanTiles(hud: any): { Rect }
	local out: { Rect } = {}
	local n = hud.utilCount or 0
	for i = 1, n do
		local c, r = Layout.fanCell(i, n, hud.utilCols)
		if hud.fanCells and hud.fanCells[i] then
			c, r = hud.fanCells[i][1], hud.fanCells[i][2]
		end
		table.insert(out, { x = hud.utility.x + c * (hud.utilSize + hud.utilGap), y = hud.utility.y + r * (hud.utilSize + hud.utilGapV), w = hud.utilSize, h = hud.utilSize })
	end
	return out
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
