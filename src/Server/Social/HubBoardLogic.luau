--!strict
-- Pure rules for the hub leaderboards (pass 9): Top Income, Total Tames and Rebirths, each turning through an
-- all-time page, a "this server" page and (tames) a weekly page. No requires, no Roblox globals.

local HubBoardLogic = {}

export type Row = { userId: number, score: number }
export type Entry = { key: string, value: any }

-- Words drawn on the boards. They are drawn by the server on a SurfaceGui (like the Highest Stage board), so they
-- live here and not in the client copy tables.
HubBoardLogic.TEXT = {
	titles = { TopIncome = "Top Income", TotalTames = "Total Tames", Rebirths = "Rebirths" },
	pages = { AllTime = "All time", Week = "Weekly", Server = "This server" },
	-- the empty state: a headline and what to do about it, per board
	emptyTitle = "Be the first!",
	emptyLine = {
		TopIncome = "Fill your pen to claim the top spot",
		TotalTames = "Tame creatures to claim the top spot",
		Rebirths = "Rebirth to claim the top spot",
	},
	-- under a short list (three players or fewer): how to get on it
	hint = {
		TopIncome = "Fill your pen to climb this board",
		TotalTames = "Tame creatures to climb this board",
		Rebirths = "Rebirth to climb this board",
	},
	open = "Open spot",
	empty = "Be the first on this board",
	resting = "Board is resting. Back soon.",
	offline = "Offline in Studio",
	weekNote = "Resets on Monday",
}

-- Each board's look: its header colour (Paintbox accent: gold, green, teal), the block edge under it, whether the
-- header words are ink or white, and its Icons7 key.
HubBoardLogic.LOOK = {
	TopIncome = { top = 0xFFE76A, base = 0xFFC928, edge = 0xB86E00, ink = true, icon = "coin" },
	TotalTames = { top = 0x8BEF5A, base = 0x4FD136, edge = 0x1E7A22, ink = false, icon = "tame" },
	Rebirths = { top = 0x5FE8D6, base = 0x19C7B5, edge = 0x0A6B63, ink = false, icon = "rebirth" },
} :: { [string]: { top: number, base: number, edge: number, ink: boolean, icon: string } }

-- A rarity's colour as text on an ink plate (Theme7.rarity[].onDark): the titles on the podium rows.
HubBoardLogic.ON_DARK = {
	Common = 0xE6E9EE, Uncommon = 0x86EE92, Rare = 0x7CC6FF, Epic = 0xD49BFF, Legendary = 0xFFD84D, Mythic = 0xFF8FD0, Secret = 0xE6DCFF,
} :: { [string]: number }

local function whole(n: any): number
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return math.floor(n)
end

-- Sorted rows from a store page: junk keys and scores of 0 or less are dropped.
function HubBoardLogic.rows(entries: { Entry }, limit: number): { Row }
	local out: { Row } = {}
	for _, e in entries do
		local userId = tonumber(e.key)
		local score = whole(e.value)
		if userId and userId == math.floor(userId) and userId > 0 and score > 0 then
			table.insert(out, { userId = userId, score = score })
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.userId < b.userId
	end)
	while #out > limit do
		table.remove(out)
	end
	return out
end

-- The "this server" page: the players here now, best first. Everyone with a score is listed, so a new player
-- always sees their own name on a board.
function HubBoardLogic.serverRows(live: { Row }, limit: number): { Row }
	local entries: { Entry } = {}
	for _, r in live do
		table.insert(entries, { key = tostring(r.userId), value = r.score })
	end
	return HubBoardLogic.rows(entries, limit)
end

-- A stored page with the players in this server folded in (a score that rose since the last write shows at once,
-- and the board is never blank while the store is empty or failing).
function HubBoardLogic.merge(stored: { Row }?, live: { Row }?, limit: number): { Row }
	local best: { [number]: number } = {}
	for _, list in { stored or {}, live or {} } do
		for _, r in list do
			if r.score > 0 and (best[r.userId] == nil or r.score > best[r.userId]) then
				best[r.userId] = r.score
			end
		end
	end
	local entries: { Entry } = {}
	for userId, score in best do
		table.insert(entries, { key = tostring(userId), value = score })
	end
	return HubBoardLogic.rows(entries, limit)
end

-- UpdateAsync transform: a stored score only ever goes up.
function HubBoardLogic.keepHighest(old: any, new: number): number
	return math.max(whole(old), whole(new))
end

function HubBoardLogic.shouldWrite(lastWritten: number?, score: number, lastAt: number?, now: number, gap: number, force: boolean?): boolean
	if score <= 0 or (lastWritten ~= nil and score <= lastWritten) then
		return false
	end
	if force then
		return true
	end
	return lastAt == nil or now - lastAt >= gap
end

-- Which page a board shows at `clock` seconds: they turn in order, `seconds` each.
function HubBoardLogic.pageAt(pages: { string }, clock: number, seconds: number): string
	local n = math.max(1, #pages)
	return pages[(math.floor(math.max(0, clock) / math.max(1, seconds)) % n) + 1]
end

-- The weekly page has a store of its own per week, so Monday starts it empty with nothing to delete.
function HubBoardLogic.storeName(store: string, page: string, week: number): string
	return if page == "Week" then string.format("%s_w%d", store, week) else store
end

-- "1,234", "12.4K", "3.2M": short enough for a board row.
function HubBoardLogic.short(n: number): string
	local v = math.max(0, whole(n))
	if v < 10000 then
		local s = tostring(v)
		local out = string.gsub(s, "^(%d)(%d%d%d)$", "%1,%2")
		return out
	end
	for _, unit in { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		local size, letter = unit[1] :: number, unit[2] :: string
		if v >= size then
			local x = math.floor(v / size * 10) / 10
			return (if x >= 100 or x == math.floor(x) then string.format("%d", x) else string.format("%.1f", x)) .. letter
		end
	end
	return tostring(v)
end

function HubBoardLogic.scoreText(metric: string, score: number): string
	if metric == "income" then
		return HubBoardLogic.short(score) .. "/s"
	end
	return HubBoardLogic.short(score)
end

-- Seconds until the next store read: the normal interval, doubling after each failure up to 15 minutes.
function HubBoardLogic.nextDelay(refresh: number, failures: number): number
	if failures <= 0 then
		return refresh
	end
	return math.min(refresh * 2 ^ failures, 900)
end

-- The pages a board turns through. With no DataStore (Studio without API access) only "This server" is shown:
-- it is drawn from the live server state, so a board is never blank while players are here.
function HubBoardLogic.pagesShown(pages: { string }, offline: boolean): { string }
	if offline and table.find(pages, "Server") then
		return { "Server" }
	end
	return pages
end

-- Pixels per stud for a face `studsHigh` tall, so every board is drawn on a canvas about 900 px high whatever
-- the mount's size: text is laid out in real pixels (crisp, never stretched) and reads the same on each board.
function HubBoardLogic.pixelsPerStud(studsHigh: number): number
	return math.clamp(math.floor(900 / math.max(1, studsHigh) + 0.5), 30, 150)
end

export type Rect = { x: number, y: number, w: number, h: number }
export type BigRow = { rect: Rect, medal: Rect, avatar: Rect, name: Rect, nameAlone: Rect, tag: Rect, score: Rect, nameSize: number, tagSize: number, scoreSize: number }
export type SmallRow = { rect: Rect, rank: Rect, name: Rect, score: Rect, textSize: number }
export type BoardLayout = {
	border: number,
	header: Rect, icon: Rect, title: Rect, titleSize: number, note: Rect, noteSize: number,
	podium: { BigRow }, small: { SmallRow }, smallArea: Rect, hintSize: number,
	body: Rect, emptyIcon: Rect, emptyTitle: Rect, emptyTitleSize: number, emptyLine: Rect, emptyLineSize: number,
	footer: Rect, dot: number, dotGap: number, pill: Rect, pillSize: number,
}

-- Where everything on a board face goes, in pixels, for a canvas w x h. Read from 20 to 30 studs: a header band
-- (icon, title), three large podium rows (medal, avatar, name over title, big value), rows 4 to `rows` in two
-- columns, and a footer with the page dots. Text sizes are shares of the height, so the podium names are about
-- a fifteenth of the board and nothing is smaller than a twenty-fifth.
function HubBoardLogic.layout(w: number, h: number, rows: number): BoardLayout
	local function px(f: number): number
		return math.floor(h * f + 0.5)
	end
	local border = math.max(6, px(0.012))
	local side = math.max(border + 8, math.floor(w * 0.035 + 0.5))
	local innerW = w - 2 * side
	local headerH = px(0.14)
	local iconS = headerH - 2 * px(0.02)
	local noteW = math.floor(innerW * 0.3)
	local header = { x = 0, y = 0, w = w, h = headerH }
	local icon = { x = side, y = math.floor((headerH - iconS) / 2), w = iconS, h = iconS }
	local titleX = icon.x + iconS + px(0.02)
	local out: BoardLayout = {
		border = border,
		header = header, icon = icon,
		title = { x = titleX, y = px(0.02), w = w - side - noteW - px(0.02) - titleX, h = headerH - 2 * px(0.02) }, titleSize = px(0.092),
		note = { x = w - side - noteW, y = px(0.035), w = noteW, h = headerH - 2 * px(0.035) }, noteSize = px(0.042),
		podium = {}, small = {}, smallArea = { x = 0, y = 0, w = 0, h = 0 }, hintSize = px(0.05),
		body = { x = 0, y = 0, w = 0, h = 0 }, emptyIcon = { x = 0, y = 0, w = 0, h = 0 },
		emptyTitle = { x = 0, y = 0, w = 0, h = 0 }, emptyTitleSize = px(0.11), emptyLine = { x = 0, y = 0, w = 0, h = 0 }, emptyLineSize = px(0.052),
		footer = { x = 0, y = 0, w = 0, h = 0 }, dot = px(0.03), dotGap = px(0.022), pill = { x = 0, y = 0, w = 0, h = 0 }, pillSize = px(0.044),
	}
	-- podium: three large rows
	local gap = px(0.015)
	local bigH = px(0.145)
	local y = headerH + gap + px(0.005)
	local bodyTop = y
	local pad = px(0.014)
	local nameSize, tagSize, scoreSize = px(0.066), px(0.04), px(0.086)
	for i = 1, 3 do
		local medal = bigH - 2 * pad - px(0.02)
		local av = bigH - 2 * pad
		local medalX = side + pad
		local avX = medalX + medal + pad
		local textX = avX + av + px(0.02)
		local scoreW = math.floor(innerW * 0.27)
		local scoreX = side + innerW - pad - scoreW
		local textW = scoreX - px(0.015) - textX
		local nameH = math.floor(nameSize * 1.15)
		local tagH = math.floor(tagSize * 1.35)
		local stack = nameH + px(0.006) + tagH
		local top = y + math.floor((bigH - stack) / 2)
		out.podium[i] = {
			rect = { x = side, y = y, w = innerW, h = bigH },
			medal = { x = medalX, y = y + math.floor((bigH - medal) / 2), w = medal, h = medal },
			avatar = { x = avX, y = y + pad, w = av, h = av },
			name = { x = textX, y = top, w = textW, h = nameH },
			nameAlone = { x = textX, y = y + math.floor((bigH - nameH) / 2), w = textW, h = nameH },
			tag = { x = textX, y = top + nameH + px(0.006), w = math.min(textW, math.floor(innerW * 0.34)), h = tagH },
			score = { x = scoreX, y = y + math.floor((bigH - scoreSize * 1.15) / 2), w = scoreW, h = math.floor(scoreSize * 1.15) },
			nameSize = nameSize, tagSize = tagSize, scoreSize = scoreSize,
		}
		y += bigH + gap
	end
	-- rows 4 and on: two columns, filled down the left one first
	local count = math.max(0, rows - 3)
	local perCol = math.max(1, math.ceil(count / 2))
	local footerH = px(0.08)
	local footerY = h - border - px(0.012) - footerH
	local smallGap = px(0.008)
	local areaH = footerY - gap - y
	local smallH = math.floor((areaH - (perCol - 1) * smallGap) / perCol)
	local colGap = px(0.02)
	local colW = math.floor((innerW - colGap) / 2)
	local textSize = math.min(px(0.046), math.floor(smallH * 0.78))
	out.smallArea = { x = side, y = y, w = innerW, h = areaH }
	for i = 1, count do
		local col = (i - 1) // perCol
		local row = (i - 1) % perCol
		local rx = side + col * (colW + colGap)
		local ry = y + row * (smallH + smallGap)
		local rankW = math.floor(smallH * 1.1)
		local scoreW = math.floor(colW * 0.3)
		out.small[i] = {
			rect = { x = rx, y = ry, w = colW, h = smallH },
			rank = { x = rx + px(0.006), y = ry, w = rankW, h = smallH },
			name = { x = rx + px(0.006) + rankW + px(0.008), y = ry, w = colW - rankW - scoreW - px(0.036), h = smallH },
			score = { x = rx + colW - scoreW - px(0.012), y = ry, w = scoreW, h = smallH },
			textSize = textSize,
		}
	end
	-- the empty state takes the whole body: a big icon, the headline, what to do
	local bodyH = footerY - gap - bodyTop
	out.body = { x = side, y = bodyTop, w = innerW, h = bodyH }
	local emptyIcon = px(0.3)
	local titleH = math.floor(out.emptyTitleSize * 1.15)
	local lineH = math.floor(out.emptyLineSize * 1.25)
	local stack = emptyIcon + px(0.025) + titleH + px(0.012) + lineH
	local top = bodyTop + math.floor((bodyH - stack) / 2)
	out.emptyIcon = { x = math.floor((w - emptyIcon) / 2), y = top, w = emptyIcon, h = emptyIcon }
	out.emptyTitle = { x = side, y = top + emptyIcon + px(0.025), w = innerW, h = titleH }
	out.emptyLine = { x = side, y = top + emptyIcon + px(0.025) + titleH + px(0.012), w = innerW, h = lineH }
	out.footer = { x = side, y = footerY, w = innerW, h = footerH }
	out.pill = { x = 0, y = footerY + px(0.008), w = math.floor(math.min(innerW * 0.5, h * 0.36)), h = footerH - 2 * px(0.008) }
	return out
end

-- The footer: one dot per page, the page showing drawn as a wide pill with its name. Returns each mark's x and
-- width (centred as a group in `width`), in page order.
function HubBoardLogic.dots(count: number, active: number, width: number, dot: number, gap: number, pill: number): { { x: number, w: number, on: boolean } }
	local total = 0
	for i = 1, count do
		total += (if i == active then pill else dot) + (if i > 1 then gap else 0)
	end
	local x = math.floor((width - total) / 2)
	local out = {}
	for i = 1, count do
		local wd = if i == active then pill else dot
		out[i] = { x = x, w = wd, on = i == active }
		x += wd + gap
	end
	return out
end

return HubBoardLogic
