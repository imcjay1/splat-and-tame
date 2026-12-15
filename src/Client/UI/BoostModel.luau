--!strict
-- The HUD boost chip (pass 9, docs/retention9.md R2, R4, R6): which boosts are running, its text, and where it sits.
-- Pure: config, copy and the Layout module are passed in (so Lune runs it with the real Layout).
--
-- Entries, strongest first: the welcome-back double coins (with its timer), Friends Together, the group luck. The chip
-- shows as many as fit its width and "+N" for the rest; a tap opens Settings, where the invite, group and codes rows
-- explain each one.

local BoostModel = {}

export type Entry = { kind: string, text: string, short: string, endsAt: number? }
export type Inputs = {
	now: number, -- server time (workspace:GetServerTimeNow())
	comebackUntil: number?,
	friends: number?, -- FriendsHere attribute
	groupMember: boolean?, -- GroupMember attribute
}

-- "18:05" for 1085 s, "1:02:03" past an hour; never negative.
function BoostModel.clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local h, m, sec = s // 3600, (s % 3600) // 60, s % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, sec)
	end
	return string.format("%d:%02d", m, sec)
end

local function render(template: string, params: { [string]: any }): string
	-- the chip's own tiny renderer ({n|one|many} plural and {key}); Copy.render does the same at runtime
	local out = string.gsub(template, "{(%w+)|([^|}]*)|([^}]*)}", function(key: string, one: string, many: string): string
		return if params[key] == 1 then one else many
	end)
	out = string.gsub(out, "{(%w+)}", function(key: string): string
		local v = params[key]
		return if v == nil then "{" .. key .. "}" else tostring(v)
	end)
	return out
end

function BoostModel.entries(i: Inputs, cfg: any, copy: any): { Entry }
	local out: { Entry } = {}
	local untilT = i.comebackUntil or 0
	if untilT > i.now then
		local t = render(copy.comeback, { time = BoostModel.clock(untilT - i.now) })
		table.insert(out, { kind = "comeback", text = t, short = t, endsAt = untilT })
	end
	local n = math.min(math.max(math.floor(i.friends or 0), 0), cfg.friends.maxFriends)
	if n > 0 then
		local coins = math.floor(n * cfg.friends.coinsPerFriend * 100 + 0.5)
		table.insert(out, { kind = "friends", text = render(copy.friends, { n = n, coins = coins }), short = render(copy.friendsShort, { coins = coins }) })
	end
	if i.groupMember == true and type(cfg.group.groupId) == "number" and cfg.group.groupId > 0 then
		local t = render(copy.group, { luck = math.floor(cfg.group.luck * 100 + 0.5) })
		table.insert(out, { kind = "group", text = t, short = t })
	end
	return out
end

BoostModel.CHIP_H = 30
BoostModel.MIN_W = 96
BoostModel.MAX_W = 230
BoostModel.CHAR_W = 7.2 -- average label glyph width at the chip's text size (design px), kept generous
BoostModel.ICON_W = 30 -- the icon and its padding

-- The chip's text for a width: the first entry in full (or short), then "+N" for the rest.
function BoostModel.text(list: { Entry }, width: number, moreTemplate: string): string?
	if #list == 0 then
		return nil
	end
	local room = (width - BoostModel.ICON_W) / BoostModel.CHAR_W
	local more = if #list > 1 then "  " .. render(moreTemplate, { n = #list - 1 }) else ""
	local first = list[1]
	if #first.text + #more <= room then
		return first.text .. more
	end
	return first.short .. more
end

-- The width the chip wants for its text (clamped to MIN_W .. MAX_W).
function BoostModel.want(text: string?): number
	if text == nil then
		return 0
	end
	return math.clamp(math.ceil(BoostModel.ICON_W + #text * BoostModel.CHAR_W + 12), BoostModel.MIN_W, BoostModel.MAX_W)
end

------------------------------------------------------------------------ placement
export type Rect = { x: number, y: number, w: number, h: number }

local function overlaps(a: Rect, b: Rect, gap: number): boolean
	if a.w <= 0 or a.h <= 0 or b.w <= 0 or b.h <= 0 then
		return false
	end
	return a.x < b.x + b.w + gap and b.x < a.x + a.w + gap and a.y < b.y + b.h + gap and b.y < a.y + a.h + gap
end

-- The HUD rects the chip must keep clear of (drawn bounds), as L.drawn gives them.
local function obstacles(r: any, L: any): { Rect }
	local list: { Rect } = { L.drawn(r.coins, true) }
	for _, key in { "goal", "quest", "strip", "stage", "gateChip", "side", "utility", "players", "xp", "toasts", "tip", "more" } do
		local v = r[key]
		if type(v) == "table" and (v.w or 0) > 0 and (v.h or 0) > 0 then
			table.insert(list, L.drawn(v))
		end
	end
	return list
end

-- A rect that sits clear of every obstacle by `gap`, outside the centre box and the touch keep-outs, inside the
-- margins; nil when there is no room for MIN_W.
local function clear(c: Rect, obs: { Rect }, avoid: { Rect }, gap: number, W: number, H: number, m: any): boolean
	if c.w < BoostModel.MIN_W or c.x < m.left or c.y < m.top or c.x + c.w > W - m.right or c.y + c.h > H - m.bottom then
		return false
	end
	for _, o in obs do
		if overlaps(c, o, gap) then
			return false
		end
	end
	for _, o in avoid do
		if overlaps(c, o, 0) then
			return false
		end
	end
	return true
end

-- The free cell of the compact phone's "more" fan (after `fanCount` tiles), relative to the fan's own rect; nil
-- when the grid is full. The chip folds into that cell as a 44 pt tile and opens and closes with the fan, so it adds
-- nothing to the standing phone HUD (tests/ui_phone_hud).
function BoostModel.fanCell(r: any, fanCount: number): Rect?
	local cols, rows = r.utilCols or 1, r.utilRows or 1
	local i = fanCount + 1
	if i > cols * rows then
		return nil
	end
	local c, row = (i - 1) % cols, (i - 1) // cols
	local size = r.utilSize
	return { x = c * (size + r.utilGap), y = row * (size + (r.utilGapV or r.utilGap)), w = size, h = size }
end

-- Where the chip stands on every other layout (design px), `want` px wide at most: beside the coin plate (right, then
-- left; as wide as the row allows), then under the stage strip or under the utility row (right-aligned), then under
-- the coin plate. Always clear of every HUD block by the group gap, outside the centre box and the touch keep-outs.
-- nil = no room (hidden). Compact phones use fanCell instead.
function BoostModel.place(r: any, info: any, L: any, want: number): Rect?
	if want <= 0 or r.compact then
		return nil
	end
	local W, H = info.viewW, info.viewH
	local m = L.hudMargins(info)
	local gap = L.groupPx(info)
	local h = BoostModel.CHIP_H
	local avoid: { Rect } = { r.centre }
	for _, k in r.keepOuts or {} do
		table.insert(avoid, k)
	end
	local obs = obstacles(r, L)
	local function try(x: number, y: number, w: number): Rect?
		local c = { x = x, y = y, w = math.floor(math.min(w, want)), h = h }
		return if clear(c, obs, avoid, gap, W, H, m) then c else nil
	end
	-- the room on a row: from x0 towards `dir` (1 right, -1 left) up to the first obstacle on rows y..y+h
	local function room(x0: number, y: number, dir: number): number
		local limit = if dir > 0 then W - m.right else m.left
		for _, o in obs do
			if o.y < y + h + gap and y < o.y + o.h + gap then
				if dir > 0 and o.x >= x0 then
					limit = math.min(limit, o.x - gap)
				elseif dir < 0 and o.x + o.w <= x0 then
					limit = math.max(limit, o.x + o.w + gap)
				end
			end
		end
		return math.max(0, (limit - x0) * dir)
	end
	local coin = L.drawn(r.coins, true)
	local cy = r.coins.y + (r.coins.h - h) / 2
	local rx, lx = coin.x + coin.w + gap, coin.x - gap
	local rw, lw = math.min(want, room(rx, cy, 1)), math.min(want, room(lx, cy, -1))
	local spots: { { x: number, y: number, w: number } } = { { x = rx, y = cy, w = rw }, { x = lx - lw, y = cy, w = lw } }
	for _, key in { "strip", "utility" } do
		local v = r[key]
		if type(v) == "table" and v.w > 0 and v.h > 0 then
			local d = L.drawn(v)
			table.insert(spots, { x = W - m.right - want, y = d.y + d.h + gap, w = want })
		end
	end
	table.insert(spots, { x = r.coins.x + (r.coins.w - want) / 2, y = coin.y + coin.h + gap, w = want })
	-- first a spot with the whole width, then the narrowest acceptable (the chip then shows the short text)
	for _, full in { true, false } do
		for _, sp in spots do
			if not full or sp.w >= want then
				local got = try(sp.x, sp.y, sp.w)
				if got then
					return got
				end
			end
		end
	end
	return nil
end

return BoostModel
