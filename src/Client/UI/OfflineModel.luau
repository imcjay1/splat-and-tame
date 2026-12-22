--!strict
-- Welcome back card sizes (polish pass 8, "Welcome back" 1 to 4). Pure: Theme7 is passed in as `T`.
-- The card is as tall as its rows, so no band of paper is left under Collect: the module tells the panel host how
-- much body it wants (OfflineModel.want) and lays its rows out in whatever it is given (OfflineModel.layout): on a
-- short phone the pen scene, then the support line, give way before the number, the chips or the button do.

local OfflineModel = {}

local function pick(v: any, form: string): number
	return v[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

-- The host list's gap between rows as LAYOUT sees it: 12 px between drawn edges (Theme7.spacing.panel.card) plus
-- the 3 px each list row reserves above and below for its content's outline (Kit.row).
OfflineModel.GAP = 12 + 6
OfflineModel.TOP = 4 -- the host list's top padding
OfflineModel.scene = { 96, 124, 132 } -- the pen scene tile: 680 x 200 px on a 1920 PC screen is about 132 design px tall
OfflineModel.MIN_SCENE = 56
OfflineModel.CLEAR = 12 -- px kept clear each side of the amount
OfflineModel.GLYPH = 0.64 -- average width of a hero digit, as a share of its size (kept generous)

-- boost: pass 9, the welcome-back boost row (a chip-height row under the chips; 0 when there is no boost)
export type Rows = { scene: number, body: number, amount: number, chips: number, boost: number, button: number, btnH: number, chipH: number, total: number }

local function fixed(T: any, form: string): (number, number, number, number, number, number)
	local btnH: number = pick(T.component.button.height.large, form)
	local chipH: number = pick(T.component.chip.height, form)
	local amount = T.type("hero", form) + 12
	local body = T.type("bodyL", form) + 8
	-- a row holds its block's edge and outline too, so the next row never touches it (A1: outline to outline)
	return amount, body, chipH + T.component.chip.edge + 1, btnH + T.component.button.outline, btnH, chipH
end

-- The body height the card asks its window for: every row, scene included. boost (pass 9): the welcome-back boost
-- row is on the card too.
function OfflineModel.want(T: any, form: string, boost: boolean?): number
	local amount, body, chips, button = fixed(T, form)
	local extra = if boost then chips + OfflineModel.GAP else 0
	return OfflineModel.TOP + pick(OfflineModel.scene, form) + body + amount + chips + button + 4 * OfflineModel.GAP + 6 + extra
end

-- The rows for a body of h. scene and body are 0 when they do not fit. With boost (pass 9) the boost row is kept
-- like the amount and the button: the scene and the line give way first.
function OfflineModel.layout(T: any, form: string, h: number, boost: boolean?): Rows
	local amount, body, chips, button, btnH, chipH = fixed(T, form)
	local g = OfflineModel.GAP
	local boostH = if boost then chips else 0
	local need = OfflineModel.TOP + amount + chips + button + 2 * g + 6 -- + the last row's own outline room
	if boostH > 0 then
		need += boostH + g
	end
	local bodyH = if h - need >= body + g then body else 0
	if bodyH > 0 then
		need += bodyH + g
	end
	local scene = math.min(math.floor(h - need - g), pick(OfflineModel.scene, form))
	if scene < OfflineModel.MIN_SCENE then
		scene = 0
	else
		need += scene + g
	end
	return { scene = scene, body = bodyH, amount = amount, chips = chips, boost = boostH, button = button, btnH = btnH, chipH = chipH, total = need }
end

-- Text size for the amount ("+2,192,471") beside its coin, so the pair fits the row with CLEAR px each side.
-- Returns the size and the width the pair then takes.
function OfflineModel.amountFit(text: string, rowW: number, heroSize: number, coin: number, gap: number): (number, number)
	local room = rowW - 2 * OfflineModel.CLEAR - coin - gap
	local size = math.floor(math.min(heroSize, room / math.max(1, #text * OfflineModel.GLYPH)))
	size = math.max(14, size)
	-- commas, "+" and "1" are far narrower than a digit: counted as full glyphs the pair was reserved too wide, and the
	-- number (left-aligned in it) read as off-centre
	local _, commas = string.gsub(text, "[,%.]", "")
	local _, ones = string.gsub(text, "1", "")
	local glyphs = #text - commas * 0.6 - ones * 0.35
	return size, coin + gap + math.ceil(glyphs * size * OfflineModel.GLYPH)
end

-- Count-up time (A8): 0.6 s under 1K, 1.2 s above.
function OfflineModel.countSeconds(coins: number): number
	return if coins < 1000 then 0.6 else 1.2
end

return OfflineModel
