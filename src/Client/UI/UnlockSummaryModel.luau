--!strict
-- Pass 11 unlock summary (Cameron, 21 Dec: "hundreds of pop-ups one after the other ... put into one pop-up showing
-- everything you unlocked all at the same time ... low opacity, well structured, easy to close"). Pure rules, no
-- requires, no Roblox globals, so Lune tests them; UnlockSummary.luau is the runtime that draws what this decides.
--
-- Every centre reward or unlock (feature reveals, level ups, skill points, stamps, badges, stage and island unlocks,
-- blaster upgrades, quests, boosts) arrives here as a Tile instead of opening a card of its own:
--   add      collects one. Tiles within WINDOW seconds of the last one batch (MAX_HOLD caps a trickle). While the
--            panel is queued or open a new tile joins it live (it animates in). Same key = the same thing: a
--            count-kind tile (skill points, coins) adds up, anything else keeps the newer copy.
--   due      the batch has been quiet long enough to open as ONE panel.
--   tiles    what to draw: grouped by kind (highest value kind first), highest value first inside a kind.
--   layout   the panel and its grid at a view size, kept clear of an open interaction panel (the walk-up BuyPanel):
--            above it, else beside it, else nil (the panel waits until it fits).
--   idle     auto-dismiss after AUTO_CLOSE seconds with no interaction and nothing new.

local UnlockSummaryModel = {}

UnlockSummaryModel.WINDOW = 1.5 -- seconds between two items that still count as one batch
UnlockSummaryModel.MAX_HOLD = 4 -- a steady trickle still opens after this long
UnlockSummaryModel.AUTO_CLOSE = 6 -- seconds of no interaction before it closes by itself
UnlockSummaryModel.TAP_GUARD = 0.5 -- a thumb still firing cannot close it unseen (outside taps only; X always works)
UnlockSummaryModel.STAGGER = 0.06 -- seconds between tiles popping in
UnlockSummaryModel.MAX_LABEL_WORDS = 2

-- Kind -> rank (higher shows first). Unknown kinds rank with "reward".
UnlockSummaryModel.KIND_RANK = {
	jackpot = 100, island = 95, stage = 90, feature = 80, blaster = 75, level = 70, skillpoint = 65, rebirth = 60,
	egg = 55, rare = 55, unlock = 50, achievement = 45, badge = 42, stamp = 40, milestone = 38, quest = 35,
	petlevel = 32, boost = 30, coins = 20, gems = 20, reward = 10,
} :: { [string]: number }
-- Kinds whose repeats add up into one tile ("+2" skill points, coins).
UnlockSummaryModel.COUNTS = { skillpoint = true, coins = true, gems = true, quest = true, stamp = true } :: { [string]: boolean }

export type Tile = {
	key: string, -- one tile per key (a repeat replaces or adds up)
	kind: string,
	icon: string, -- an Icons7 key
	count: number?, -- the number on the tile ("+3", "x2", "12")
	countPrefix: string?, -- "+" (default for counts), "x", "Lv" or "" for a bare number
	label: string?, -- at most two words, only when no number says it
	value: number?, -- the order inside a kind (stage index, level, rarity rank)
	featureId: string?, -- a FeatureGate id: the icon flies home to its HUD button on close
	accent: number?, -- 0xRRGGBB rim colour
	at: number?, -- when it arrived (set by add)
	order: number?, -- arrival order (set by add)
}

export type State = {
	pending: { Tile },
	open: boolean, -- a panel is queued or on screen: new tiles join it
	shown: { Tile }, -- the panel's tiles once open
	byKey: { [string]: Tile },
	firstAt: number,
	lastAt: number,
	touchedAt: number, -- last interaction, open or append
	seq: number,
	panels: number, -- panels opened (tests: N items -> exactly 1)
}

-- first10 (22 Dec): the first gate opened a panel of 14 tiles two minutes into the game. In the first stages it says
-- only what the player can go and use: the new stage or island, a new HUD button, a blaster, a rare animal. The rest
-- (levels, points, stamps, stands, coins) is on the screen already.
UnlockSummaryModel.EARLY_KINDS = { jackpot = true, island = true, blaster = true, rare = true, egg = true } :: { [string]: boolean }
function UnlockSummaryModel.early(tiles: { Tile }, onHud: { [string]: boolean }): { Tile }
	local out: { Tile } = {}
	for _, t in tiles do
		if type(t) == "table" then
			local keep = UnlockSummaryModel.EARLY_KINDS[t.kind] == true
				or (t.kind == "stage" and (t.value or 0) > 1)
				or (t.kind == "feature" and t.featureId ~= nil and onHud[t.featureId] == true)
			if keep then
				table.insert(out, t)
			end
		end
	end
	return out
end

function UnlockSummaryModel.new(): State
	return { pending = {}, open = false, shown = {}, byKey = {}, firstAt = 0, lastAt = 0, touchedAt = 0, seq = 0, panels = 0 }
end

function UnlockSummaryModel.rank(kind: string): number
	return UnlockSummaryModel.KIND_RANK[kind] or UnlockSummaryModel.KIND_RANK.reward
end

-- At most MAX_LABEL_WORDS words; a longer phrase keeps its first word ("BOOSTS AND MORE" -> "BOOSTS").
function UnlockSummaryModel.label(words: string?): string?
	if words == nil then
		return nil
	end
	local list: { string } = {}
	for w in string.gmatch(words, "%S+") do
		table.insert(list, w)
	end
	if #list == 0 then
		return nil
	end
	if #list <= UnlockSummaryModel.MAX_LABEL_WORDS then
		return table.concat(list, " ")
	end
	return list[1]
end

-- A tile number: whole numbers as they are under 10 000, then K, M, B, T with at most 3 significant digits.
function UnlockSummaryModel.short(n: number): string
	local a = math.abs(n)
	if a < 10000 then
		return if n == math.floor(n) then tostring(math.floor(n)) else string.format("%.1f", n)
	end
	local units = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
	for _, u in units do
		if a >= u[1] * 0.9995 then -- 999 999 reads "1M", not "1000K"
			local v = n / u[1]
			local s = if math.abs(v) >= 100 then string.format("%d", math.floor(v + 0.5)) elseif math.abs(v) >= 10 then string.format("%.1f", math.floor(v * 10 + 0.5) / 10) else string.format("%.2f", math.floor(v * 100 + 0.5) / 100)
			s = string.gsub(string.gsub(s, "(%.%d-)0+$", "%1"), "%.$", "")
			return s .. u[2]
		end
	end
	return tostring(n)
end

-- The number line on a tile ("+3", "x2", "Lv 5"), or nil.
function UnlockSummaryModel.countText(t: Tile): string?
	local n = t.count
	if n == nil then
		return nil
	end
	local prefix = t.countPrefix
	if prefix == nil then
		prefix = if UnlockSummaryModel.COUNTS[t.kind] then "+" else ""
	end
	-- QA4 (Studio: a coin tile read "+369600"): 10 000 and up are short ("370K", "1.2M") so a tile never overflows
	local num = UnlockSummaryModel.short(n)
	if prefix == "Lv" then
		return "Lv " .. num
	end
	return prefix .. num
end

local function merge(into: Tile, t: Tile)
	if UnlockSummaryModel.COUNTS[t.kind] and into.count and t.count then
		into.count = (into.count :: number) + (t.count :: number)
	else
		into.count = t.count or into.count
		into.label = t.label or into.label
		into.icon = t.icon
		into.value = math.max(into.value or 0, t.value or 0)
	end
end

-- "pending", "append" (joined an open panel), "stack" (merged into an existing tile) or "ignored" (bad tile).
function UnlockSummaryModel.add(s: State, tile: Tile, now: number): string
	if type(tile) ~= "table" or type(tile.key) ~= "string" or type(tile.icon) ~= "string" then
		return "ignored"
	end
	local have = s.byKey[tile.key]
	if have then
		merge(have, tile)
		if s.open then
			s.touchedAt = now
		else
			s.lastAt = now
		end
		return "stack"
	end
	local t = table.clone(tile)
	s.seq += 1
	t.at = now
	t.order = s.seq
	s.byKey[t.key] = t
	if s.open then
		table.insert(s.shown, t)
		s.touchedAt = now -- the auto-close clock restarts so the new tile is seen
		return "append"
	end
	if #s.pending == 0 then
		s.firstAt = now
	end
	s.lastAt = now
	table.insert(s.pending, t)
	return "pending"
end

function UnlockSummaryModel.due(s: State, now: number): boolean
	if s.open or #s.pending == 0 then
		return false
	end
	return now - s.lastAt >= UnlockSummaryModel.WINDOW or now - s.firstAt >= UnlockSummaryModel.MAX_HOLD
end

-- Seconds until the batch is due if nothing else arrives, nil when nothing waits.
function UnlockSummaryModel.waitLeft(s: State, now: number): number?
	if s.open or #s.pending == 0 then
		return nil
	end
	return math.max(0, math.min(s.lastAt + UnlockSummaryModel.WINDOW, s.firstAt + UnlockSummaryModel.MAX_HOLD) - now)
end

-- Opens the panel with everything pending. Returns false when there was nothing.
function UnlockSummaryModel.flush(s: State, now: number): boolean
	if s.open or #s.pending == 0 then
		return false
	end
	s.open = true
	s.shown = s.pending
	s.pending = {}
	s.touchedAt = now
	s.panels += 1
	return true
end

function UnlockSummaryModel.touch(s: State, now: number)
	s.touchedAt = now
end

-- True once the open panel has had AUTO_CLOSE seconds with no interaction and nothing new.
function UnlockSummaryModel.idle(s: State, now: number): boolean
	return s.open and now - s.touchedAt >= UnlockSummaryModel.AUTO_CLOSE
end

-- The panel has left: its tiles are forgotten (a later unlock of the same key is news again).
function UnlockSummaryModel.close(s: State): { Tile }
	local was = s.shown
	s.open = false
	s.shown = {}
	for _, t in was do
		if s.byKey[t.key] == t then
			s.byKey[t.key] = nil
		end
	end
	return was
end

-- Grouped by kind (kind rank, high first), then value (high first), then arrival.
function UnlockSummaryModel.sorted(list: { Tile }): { Tile }
	local out = table.clone(list)
	table.sort(out, function(a: Tile, b: Tile): boolean
		local ra, rb = UnlockSummaryModel.rank(a.kind), UnlockSummaryModel.rank(b.kind)
		if ra ~= rb then
			return ra > rb
		end
		if a.kind ~= b.kind then
			return a.kind < b.kind
		end
		local va, vb = a.value or 0, b.value or 0
		if va ~= vb then
			return va > vb
		end
		return (a.order or 0) < (b.order or 0)
	end)
	return out
end

-- The panel's tiles in draw order.
function UnlockSummaryModel.tiles(s: State): { Tile }
	return UnlockSummaryModel.sorted(s.shown)
end

------------------------------------------------------------------------ layout
export type Rect = { x: number, y: number, w: number, h: number }
export type Lay = {
	panel: Rect,
	close: Rect, -- the X, inside the panel's top-right corner
	head: Rect, -- the header strip (icon + total), left of the X
	grid: Rect, -- the tile area (scrolls when rows > visibleRows)
	cols: number,
	rows: number,
	visibleRows: number,
	tile: number, -- tile side
	gap: number,
	scrolls: boolean,
	where: string, -- "centre", "above", "left" or "right" (of the avoided panel)
	cells: { Rect }, -- each tile's rect inside the grid's canvas
	closeSize: number, -- the X's side (at least 44 screen px)
}

UnlockSummaryModel.PAD = 14
UnlockSummaryModel.GAP = 10
UnlockSummaryModel.CLOSE = 44 -- touch target
UnlockSummaryModel.TILE_MAX = 124 -- look12: bigger tiles, the icon is the message
UnlockSummaryModel.TILE_MIN = 72 -- pass 11 QA3: 56 read as unreadable specks on a phone (p11d_05)
UnlockSummaryModel.TILE_MIN_PX = 64 -- and never under this many screen px, whatever the UI scale
UnlockSummaryModel.WORD_PX = 13 -- the tile word's text size (design px); it never shrinks below this
UnlockSummaryModel.CHAR_W = 0.72 -- average width of an upper-case hero-font character, in text sizes

-- The word under a tile's icon at a tile size: the number first, else the label if it fits at WORD_PX on one line,
-- else its first word, else nil (icon only). Never cut to "SHOOT..." (pass 11 QA3, p11d_05).
function UnlockSummaryModel.wordFits(word: string, tile: number): boolean
	return #word * UnlockSummaryModel.CHAR_W * UnlockSummaryModel.WORD_PX <= tile - 10
end
-- live11 (Studio: tiles read "YOUR" and "PICK"): the old fallback kept a phrase's first word, which says nothing.
-- Every feature and kind has one chosen word here, at most 6 letters so it fits the smallest tile; a tile with no word
-- and no number is its icon alone. tests/live11.spec.luau fails when a FeatureGate feature has no word.
UnlockSummaryModel.WORDS = {
	StandFireRate = "SPEED", Index = "INDEX", Shop = "SHOP", Goals = "GOALS", StandPaint = "SPLAT", OfflineEarnings = "AWAY",
	Quests = "QUESTS", StatTree = "SKILLS", Achievements = "MEDALS", Pets = "PETS", StandRange = "RANGE", PetUpgrade = "TRAIN",
	StandPen = "PEN", DailyGift = "GIFT", StandPetRange = "REACH", StandPetPower = "POWER", EggShop = "EGGS", TravelMap = "MAP",
	RushQuests = "RUSH", Fusion = "FUSE", WeeklyQuests = "WEEKLY", MakeShiny = "SHINY", MakeGold = "GOLD", Rebirth = "REBORN",
	luck_odds = "LUCK", skilltree = "SKILLS", map_pins = "PINS", island_portal = "PORTAL",
} :: { [string]: string }
UnlockSummaryModel.KIND_WORDS = {
	jackpot = "LUCKY", island = "ISLAND", rebirth = "REBORN", egg = "EGG", rare = "RARE", achievement = "MEDAL", badge = "BADGE",
	stamp = "STAMP", boost = "BOOST",
} :: { [string]: string }

function UnlockSummaryModel.tileWord(t: Tile, tile: number): string?
	local cands: { string } = {}
	local c = UnlockSummaryModel.countText(t)
	if c then
		table.insert(cands, c)
	end
	local l = t.label
	if l and l ~= "" and not string.find(l, "%s") then
		table.insert(cands, l) -- one word (or "x2"): it was written for the tile
	end
	local w = UnlockSummaryModel.WORDS[t.featureId or ""] or UnlockSummaryModel.KIND_WORDS[t.kind]
	if w then
		table.insert(cands, w)
	end
	for _, x in cands do
		if UnlockSummaryModel.wordFits(x, tile) then
			return x
		end
	end
	return nil
end

-- live11: a 28-tile panel covered the screen. The best MAX_TILES are drawn, then one "+N" tile for the rest (they are
-- all still unlocked; the header counts every one).
-- onb1: 8 to 4 (a new player got nine tiles at once at the first gate): one row with the "+N" tile
UnlockSummaryModel.MAX_TILES = 4
UnlockSummaryModel.MORE_KEY = "summary:more"
function UnlockSummaryModel.capped(tiles: { Tile }): { Tile }
	local n = #tiles
	if n <= UnlockSummaryModel.MAX_TILES + 1 then
		return tiles -- a "+1" tile would take the place of the tile it hides
	end
	local out: { Tile } = {}
	for i = 1, UnlockSummaryModel.MAX_TILES do
		out[i] = tiles[i]
	end
	table.insert(out, { key = UnlockSummaryModel.MORE_KEY, kind = "reward", icon = "sparkle", count = n - UnlockSummaryModel.MAX_TILES, countPrefix = "+" })
	return out
end
UnlockSummaryModel.MARGIN = 12 -- clear of the screen edge and of an avoided panel

-- The X's side in design points: CLOSE, or more when the UI is scaled down (at least 44 screen px).
function UnlockSummaryModel.closeSize(scale: number?): number
	return math.max(UnlockSummaryModel.CLOSE, math.ceil(44 / math.max(scale or 1, 0.01)))
end

local function fits(region: Rect, n: number, tile: number, maxCols: number, C: number): (number, number, number, number, number)
	local P, G = UnlockSummaryModel.PAD, UnlockSummaryModel.GAP
	local colsRoom = math.max(1, math.floor((region.w - 2 * P + G) / (tile + G)))
	local cols = math.max(1, math.min(n, maxCols, colsRoom))
	local rows = math.ceil(n / cols)
	local headH = C
	local roomRows = math.floor((region.h - (P + headH + G + P) + G) / (tile + G))
	local visible = math.min(rows, roomRows)
	local w = math.max(2 * P + cols * tile + (cols - 1) * G, 2 * P + C + 120)
	local h = P + headH + G + math.max(visible, 0) * (tile + G) - G + P
	return cols, rows, visible, w, h
end

-- Best layout for n tiles in a region: the biggest tile that shows every row, else the smallest tile with scrolling.
local function inRegion(region: Rect, n: number, compact: boolean, C: number, tileMin: number): (Lay?)
	if region.w <= 0 or region.h <= 0 then
		return nil
	end
	local maxCols = if compact then 5 else 6
	local best: { number }? = nil
	local tile = UnlockSummaryModel.TILE_MAX
	while tile >= tileMin do
		local cols, rows, visible, w, h = fits(region, n, tile, maxCols, C)
		if visible >= rows and w <= region.w then
			best = { tile, cols, rows, visible, w, h }
			break
		end
		tile -= 4
	end
	if not best then
		local t = tileMin
		local cols, rows, visible, w, h = fits(region, n, t, maxCols, C)
		if visible < 1 or w > region.w then
			return nil
		end
		best = { t, cols, rows, visible, w, h }
	end
	local b = best :: { number }
	local tile2, cols, rows, visible, w, h = b[1], b[2], b[3], b[4], b[5], b[6]
	local P, G = UnlockSummaryModel.PAD, UnlockSummaryModel.GAP
	local px = math.floor(region.x + (region.w - w) / 2)
	local py = math.floor(region.y + (region.h - h) / 2)
	local gridW = cols * tile2 + (cols - 1) * G
	local cells: { Rect } = {}
	for i = 1, n do
		local r = math.floor((i - 1) / cols)
		local c = (i - 1) % cols
		-- the last row is centred under the full rows
		local inRow = if r == rows - 1 then n - r * cols else cols
		local rowW = inRow * tile2 + (inRow - 1) * G
		local x0 = math.floor((gridW - rowW) / 2)
		table.insert(cells, { x = x0 + c * (tile2 + G), y = r * (tile2 + G), w = tile2, h = tile2 })
	end
	return {
		panel = { x = px, y = py, w = w, h = h },
		close = { x = w - P - C + 6, y = P - 6, w = C, h = C },
		head = { x = P, y = P, w = w - 2 * P - C - 4, h = C },
		grid = { x = math.floor((w - gridW) / 2), y = P + C + G, w = gridW, h = visible * (tile2 + G) - G },
		cols = cols, rows = rows, visibleRows = visible, tile = tile2, gap = G, scrolls = visible < rows,
		where = "centre", cells = cells, closeSize = C,
	}
end

-- The panel at a view size (design points). `top` is the HUD's safe top (nothing above it), `avoid` an open
-- interaction panel's rect in the same units. Nil when it cannot fit anywhere clear of `avoid` (wait for it).
function UnlockSummaryModel.layout(viewW: number, viewH: number, n: number, top: number?, avoid: Rect?, compact: boolean?, scale: number?): Lay?
	local M = UnlockSummaryModel.MARGIN
	local C = UnlockSummaryModel.closeSize(scale)
	local tileMin = math.max(UnlockSummaryModel.TILE_MIN, math.ceil(UnlockSummaryModel.TILE_MIN_PX / math.max(scale or 1, 0.01)))
	local t = math.max(M, top or M)
	local full: Rect = { x = M, y = t, w = viewW - 2 * M, h = viewH - t - M }
	local cmp = compact == true
	if not avoid then
		return inRegion(full, math.max(1, n), cmp, C, tileMin)
	end
	local a = avoid :: Rect
	local regions: { { any } } = {
		{ "above", { x = M, y = t, w = viewW - 2 * M, h = a.y - M - t } },
		{ "left", { x = M, y = t, w = a.x - 2 * M, h = viewH - t - M } },
		{ "right", { x = a.x + a.w + M, y = t, w = viewW - (a.x + a.w) - 2 * M, h = viewH - t - M } },
	}
	local fallback: Lay? = nil
	for _, r in regions do
		local lay = inRegion(r[2], math.max(1, n), cmp, C, tileMin)
		if lay then
			lay.where = r[1]
			if not lay.scrolls then
				return lay
			end
			fallback = fallback or lay
		end
	end
	return fallback
end

function UnlockSummaryModel.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function UnlockSummaryModel.inside(r: Rect, x: number, y: number): boolean
	return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

-- Close requests: the X, a tap outside the panel (after TAP_GUARD), the idle timer, gamepad B. "close" or "ignore".
UnlockSummaryModel.CLOSE_KEYS = { ButtonB = true } :: { [string]: boolean }
function UnlockSummaryModel.closeFor(source: string, open: boolean, shownFor: number): string
	if not open then
		return "ignore"
	end
	if source == "x" or source == "auto" or source == "pad_b" then
		return "close"
	end
	if source == "outside" then
		return if shownFor >= UnlockSummaryModel.TAP_GUARD then "close" else "ignore"
	end
	return "ignore"
end

-- Which tiles fly home on close: one per feature with a HUD target, in draw order.
function UnlockSummaryModel.flyers(list: { Tile }): { Tile }
	local out: { Tile } = {}
	local seen: { [string]: boolean } = {}
	for _, t in UnlockSummaryModel.sorted(list) do
		if t.featureId and not seen[t.featureId] then
			seen[t.featureId] = true
			table.insert(out, t)
		end
	end
	return out
end

return UnlockSummaryModel
