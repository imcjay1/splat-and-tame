--!strict
-- The walk-up prompt and the gate approach card (pass 9, owner: "Improve all the pop up UI like when players walk up to
-- the next gate"). Pure: no requires and no Roblox globals, so Lune tests it. PromptUi draws what this returns.
--   * one prompt at a time: the nearest and most relevant one in reach (select), with a little hysteresis so two
--     stands side by side do not flicker;
--   * where it docks: bottom-centre, above the XP bar, between the thumb zones on a phone (dock, gateCard, card);
--   * the gate card's maths: how long until the player can afford it, and the one hint that unblocks it.
-- Rects are design px (the Layout space: the screen divided by the UI scale).

local PromptModel = {}

export type Rect = { x: number, y: number, w: number, h: number }

------------------------------------------------------------------------ selection
-- How much a kind matters when two prompts are in reach (studs of distance it is worth).
PromptModel.KIND_WEIGHT = {
	Gate = 6, Chest = 4, Egg = 3, Stand = 2, Daily = 3, Rebirth = 2, Forge = 2, Shrine = 2, Index = 1, Player = 0, Other = 0,
} :: { [string]: number }
PromptModel.READY_BONUS = 3 -- an action the player can take right now (affordable stand, ready gate) pulls ahead
PromptModel.HYSTERESIS = 2 -- the shown prompt keeps its place unless another beats it by this many studs

PromptModel.OFF_SCREEN_REACH = 4 -- a prompt off screen still counts this close (the player stands on it, camera away)

-- dist: studs from the player to the prompt; max: that prompt's own reach (its MaxActivationDistance plus a little
-- slack). onScreen: false when the prompt's spot is behind the camera or outside the view (nil: unknown, counts).
export type Candidate = { id: string, dist: number, max: number, kind: string?, ready: boolean?, enabled: boolean?, onScreen: boolean? }

-- Whether `c` may show at all: enabled, within its OWN reach (never a shared or larger radius), and on screen unless
-- the player is right on top of it. (Owner, v140: a far nest's "Open nest" card showed on the Puff Bridge.)
function PromptModel.inReach(c: Candidate): boolean
	if c.enabled == false or c.dist ~= c.dist or c.dist > c.max + 1e-6 then
		return false
	end
	return c.onScreen ~= false or c.dist <= PromptModel.OFF_SCREEN_REACH
end

function PromptModel.score(c: Candidate): number
	return c.dist - (PromptModel.KIND_WEIGHT[c.kind or "Other"] or 0) - (if c.ready then PromptModel.READY_BONUS else 0)
end

-- The one prompt to show (its id), or nil. `current` is the one showing now.
function PromptModel.select(cands: { Candidate }, current: string?): string?
	local best: Candidate? = nil
	local cur: Candidate? = nil
	for _, c in cands do
		if PromptModel.inReach(c) then
			if c.id == current then
				cur = c
			end
			if best == nil or PromptModel.score(c) < PromptModel.score(best :: Candidate) - 1e-9
				or (math.abs(PromptModel.score(c) - PromptModel.score(best :: Candidate)) <= 1e-9 and c.id < (best :: Candidate).id) then
				best = c
			end
		end
	end
	if best == nil then
		return nil
	end
	if cur and PromptModel.score(cur) <= PromptModel.score(best :: Candidate) + PromptModel.HYSTERESIS then
		return cur.id
	end
	return (best :: Candidate).id
end

------------------------------------------------------------------------ input glyph
-- What the key block says: the key on a keyboard ("E"), the face button on a gamepad ("X"), and on touch the tap word
-- (the whole card is the button). `input` is "keyboard", "gamepad" or "touch".
function PromptModel.glyph(input: string, keyName: string?, gamepadName: string?, tapWord: string): string
	if input == "touch" then
		return tapWord
	elseif input == "gamepad" then
		local g = gamepadName or "ButtonX"
		return (string.gsub(g, "^Button", ""))
	end
	local k = keyName or "E"
	return if #k == 1 then k else "E"
end

------------------------------------------------------------------------ time to afford
-- Seconds until `have` reaches `need` at `rate` coins a second: 0 when it already has, nil when it never will (no
-- income yet).
function PromptModel.timeToAfford(have: number, need: number, rate: number): number?
	if have >= need then
		return 0
	end
	if rate <= 0 or rate ~= rate then
		return nil
	end
	return (need - have) / rate
end

-- "about 20 s", "about 3 min", "about 2 h" (rounded up so it is never a promise it breaks), or the copy's `now` and
-- `never` lines. copy: { now, seconds, minutes, hours, never } with {n}.
function PromptModel.affordText(seconds: number?, copy: any): string
	if seconds == nil then
		return copy.never
	end
	if seconds <= 0 then
		return copy.now
	end
	local function fill(tpl: string, n: number): string
		return (string.gsub(tpl, "{n}", tostring(n)))
	end
	if seconds < 60 then
		return fill(copy.seconds, math.max(5, math.ceil(seconds / 5) * 5))
	elseif seconds < 3600 then
		return fill(copy.minutes, math.ceil(seconds / 60))
	end
	return fill(copy.hours, math.ceil(seconds / 3600))
end

------------------------------------------------------------------------ the gate's state and hint
export type GateState = "ready" | "coins" | "blocked"
-- ready: Hold to open. coins: everything but the coins is done (the progress button fills). blocked: another
-- requirement is missing (the hint names it).
function PromptModel.gateState(view: { ready: boolean, othersOk: boolean }): GateState
	if view.ready then
		return "ready"
	elseif view.othersOk then
		return "coins"
	end
	return "blocked"
end

-- The one hint that unblocks the gate: the first requirement other than coins that is not met, in plain words.
-- copy: { tames, tamesOne, index, upgrade, rebirths, rebirthsOne } with {n}, {island}, {upgrade}, {level}.
-- names: { island = fn(id) -> string?, upgrade = fn(id) -> string? }.
function PromptModel.hint(reqs: { any }, copy: any, names: any): string?
	local function fill(tpl: string, p: { [string]: any }): string
		local out = string.gsub(tpl, "{(%w+)}", function(k: string): string?
			local v = p[k]
			return if v ~= nil then tostring(v) else nil
		end)
		return out
	end
	for _, r in reqs do
		if not r.ok and r.kind ~= "Coins" then
			local left = math.max(1, (r.need or 0) - (r.have or 0))
			if r.kind == "Tames" then
				return fill(if left == 1 then copy.tamesOne else copy.tames, { n = left })
			elseif r.kind == "IndexSpecies" then
				return fill(copy.index, { n = left, island = (names.island and names.island(r.islandId or "")) or "" })
			elseif r.kind == "Upgrade" then
				return fill(copy.upgrade, { upgrade = (names.upgrade and names.upgrade(r.upgradeId or "")) or "", level = r.need })
			elseif r.kind == "Rebirths" then
				return fill(if left == 1 then copy.rebirthsOne else copy.rebirths, { n = left })
			end
		end
	end
	return nil
end

-- The ONE next action for a gate that only lacks coins, with its ETA (retention9 3.8): "Need 12.4K more: about 3 min
-- of income", plus an alternative route when one is offered (Stage Stamps: "or catch 2 species here for a stamp").
-- copy: { needMore, orAlt } with {need}, {eta}, {base}, {alt}. `short` is the formatted shortfall.
function PromptModel.coinsAction(short: string, eta: string?, alt: string?, copy: any): string
	if eta == nil then
		-- no income yet: the stamp route is the action, else the copy's never line
		if alt and alt ~= "" then
			local out = string.gsub(copy.needAlt, "{need}", short)
			out = string.gsub(out, "{alt}", alt)
			return out
		end
		return copy.time.never
	end
	local base = string.gsub(copy.needMore, "{need}", short)
	base = string.gsub(base, "{eta}", eta)
	if alt and alt ~= "" then
		local out = string.gsub(copy.orAlt, "{base}", base)
		out = string.gsub(out, "{alt}", alt)
		return out
	end
	return base
end

-- Long waits (pass 9 econ retune: a Storm gate can be "about 6.5 h of income"): past LONG_ETA the card does not lead with
-- the time. It leads with the best faster route, in this order, and the time follows small ("or about 6 h of income"):
--   1. a stamp still to earn on this stage, 2. a claimable or nearly done quest or achievement, 3. an upgrade that raises
--   income (Pen Space while the pen is full, an unspent skill point), 4. a rebirth that would get there sooner.
-- routes: { stamp, task, upgrade, rebirth } as ready sentences (nil when that route is not open). Returns the lead line
-- and the small line (nil when the time leads, as it does under LONG_ETA or with no faster route).
PromptModel.LONG_ETA = 30 * 60
PromptModel.ROUTE_ORDER = { "stamp", "task", "upgrade", "rebirth" }
function PromptModel.gateNext(short: string, seconds: number?, routes: { [string]: string? }, copy: any): (string, string?)
	local eta = if seconds == nil then nil else PromptModel.affordText(seconds, copy.time)
	if seconds ~= nil and seconds <= PromptModel.LONG_ETA then
		return PromptModel.coinsAction(short, eta, PromptModel.lowerFirst(routes.stamp), copy), nil
	end
	for _, key in PromptModel.ROUTE_ORDER do
		local r = routes[key]
		if type(r) == "string" and r ~= "" then
			local small = if eta then (string.gsub(copy.orTime, "{eta}", eta)) else nil
			return r, small
		end
	end
	return PromptModel.coinsAction(short, eta, nil, copy), nil
end

-- Would a rebirth now get the player to `cost` sooner? Rebirth keeps the stages but spends the coins, and multiplies
-- income by nextMult / mult. True when cost at the new rate beats what is left at the old one.
function PromptModel.rebirthShortens(coins: number, cost: number, rate: number, mult: number, nextMult: number): boolean
	if rate <= 0 or mult <= 0 or nextMult <= mult then
		return false
	end
	local now = math.max(0, cost - coins) / rate
	local after = cost / (rate * nextMult / mult)
	return after < now
end

-- "x2" for a multiplier ratio (one decimal when it is not whole).
function PromptModel.multText(ratio: number): string
	local r = math.floor(ratio * 10 + 0.5) / 10
	return if r == math.floor(r) then string.format("%d", r) else string.format("%.1f", r)
end

-- A sentence used as the second half of another ("Catch 2 more..." -> "catch 2 more..."), or nil.
function PromptModel.lowerFirst(text: string?): string?
	if type(text) ~= "string" or text == "" then
		return nil
	end
	return string.lower(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- The full approach card shows once per gate per session (retention9 3.8); after that the gate gets the ordinary
-- compact prompt and the small in-world sign. `seen` is the set of stage ids whose full card has shown.
function PromptModel.gateVariant(seen: { [string]: boolean }, stageId: string): string
	return if seen[stageId] then "compact" else "full"
end

-- A gate prompt's hold: every gate opens with the same hold once it is ready (QA pass 9 m5); while it is not ready
-- a press is an instant "not yet" (Gates reads PromptReady and shakes the card).
PromptModel.GATE_HOLD = 0.6
function PromptModel.gateHold(state: string): number
	return if state == "ready" then PromptModel.GATE_HOLD else 0
end

-- A full card only counts as seen once the player could read it (QA pass 9 M2: walking past the prompt's range
-- showed it for 0.4 s and burned the one showing): it must stay on screen for at least GATE_FULL_MIN_READ seconds,
-- or the player must interact with it (start the hold, or trigger the prompt).
PromptModel.GATE_FULL_MIN_READ = 2.5
function PromptModel.gateFullCounts(shownSeconds: number, interacted: boolean, minSeconds: number?): boolean
	return interacted or shownSeconds >= (minSeconds or PromptModel.GATE_FULL_MIN_READ)
end

-- The reward strip: up to `max` tiles, the best creatures first (silhouettes with their rarity), then the features the
-- gate unlocks, then the pet slot. creatures: { { id, rarity } } best first; features: { featureId }.
export type RewardTile = { kind: string, id: string, rarity: string? }
function PromptModel.rewardTiles(creatures: { any }, features: { string }, petSlot: boolean, max: number): { RewardTile }
	local out: { RewardTile } = {}
	-- the slot and the features are rarer news than a creature, so they always get a place
	local extras = #features + (if petSlot then 1 else 0)
	local creatureRoom = math.max(math.min(#creatures, max - math.min(extras, max - 1)), math.min(1, #creatures))
	for i = 1, math.min(#creatures, creatureRoom) do
		table.insert(out, { kind = "creature", id = creatures[i].id, rarity = creatures[i].rarity })
	end
	for _, f in features do
		if #out >= max then
			break
		end
		table.insert(out, { kind = "feature", id = f })
	end
	if petSlot and #out < max then
		table.insert(out, { kind = "petSlot", id = "petSlot" })
	end
	return out
end

------------------------------------------------------------------------ docking
-- The dock: a band at the bottom centre, above the XP bar. On a phone it also stays between the thumbstick zone (left)
-- and the jump and fire zone (right), in the bottom half of the view, so the middle of the view stays clear.
PromptModel.GAP = 12 -- drawn edge of the card to the XP bar (Theme7.spacing: separate groups 12 pt apart)
PromptModel.EDGE = 5 -- the card's block edge, drawn under its face (Theme7.edge.hud): counted in every gap
PromptModel.PHONE_TOP_SHARE = 0.5 -- a phone card stays in the bottom half of the view (tested at every phone size)

export type DockCtx = {
	viewW: number, viewH: number, form: string, compact: boolean?, xpTop: number,
	stickRight: number?, jumpLeft: number?, margin: number?,
	scale: number?, -- the UI scale: a touch target is 44 pt on screen, so at least 44 / scale design px
}

local function touchPx(ctx: DockCtx, want: number): number
	return math.max(want, math.ceil(44 / (ctx.scale or 1)))
end

-- The band a card of `wantW` by `h` (face height, the edge drawn under it) gets: centred, above the XP bar.
-- QA4 (21 Dec, "the BuyPanel's bottom edge touches the XP bar and level badge"): the HUD's xp rect is the thin bar's
-- block, but the level badge on it is XpModel.HEIGHT (44) tall, centred on the block, with a 3 px ink outline, so it
-- stands (44 - h) / 2 + 3 above xp.y (scaled by xpScale on compact phones, where the widget is drawn smaller). Docked
-- cards measure their gap from this drawn top, not from xp.y. tests/qa11d_fixes checks XP_BADGE == XpModel.HEIGHT.
PromptModel.XP_BADGE = 44
PromptModel.XP_OUTLINE = 3
function PromptModel.xpClearTop(xp: Rect, xpScale: number?): number
	local k = xpScale or 1
	local over = math.max(0, (PromptModel.XP_BADGE * k - xp.h) / 2) + PromptModel.XP_OUTLINE * k
	-- dock() measures GAP from this line to the card's block edge; the card's own 3 px ink outline is drawn below that
	-- edge, so it comes off too: the DRAWN edges end up GAP (12 pt) apart
	return xp.y - over - PromptModel.XP_OUTLINE
end

-- How far (screen px) a docked card of height `h` at `y` goes up to stand on another card whose top edge is `top`.
-- Never off the top of the screen.
function PromptModel.lift(y: number, h: number, top: number): number
	return math.floor(math.clamp(y + h + 10 - top, 0, math.max(0, y - 8)))
end

function PromptModel.dock(ctx: DockCtx, wantW: number, h: number): Rect
	local m = ctx.margin or 8
	local left, right = m, ctx.viewW - m
	if ctx.compact then
		left = math.max(left, (ctx.stickRight or 0) + 8)
		right = math.min(right, (ctx.jumpLeft or ctx.viewW) - 8)
	end
	local w = math.min(wantW, right - left)
	local x = math.floor(left + (right - left - w) / 2)
	-- centred on the screen when the band allows it (PC), else centred in the band (phone)
	local cx = math.floor((ctx.viewW - w) / 2)
	if cx >= left and cx + w <= right then
		x = cx
	end
	local y = ctx.xpTop - PromptModel.GAP - PromptModel.EDGE - h
	return { x = x, y = math.floor(y), w = math.floor(w), h = h }
end

-- Drawn bleed (Kit7.drawn): a block's 3 px ink outline runs round its face and its edge (the edge is inside the rect
-- here); a 2 px line round a chip or tile; text has none. Every gap below is the spacing token plus the bleeds, so
-- the DRAWN edges are 8 px apart inside a card (Theme7.spacing) and 8 px or more from the card's own edge.
local B3 = { top = 3, side = 3, bottom = 3 }
local B2 = { top = 2, side = 2, bottom = 2 }
local B0 = { top = 0, side = 0, bottom = 0 }
PromptModel.BLEED = { block = B3, line = B2, text = B0 }
PromptModel.IN = 8 -- token between siblings inside a card

export type Item = { name: string, rect: Rect, bleed: { top: number, side: number, bottom: number } }

-- The ordinary prompt card: icon tile, the verb over the object, a cost chip, the key block, and a hold bar under the
-- object when the action holds. Rects inside the card face; `items` for the spacing walker.
export type CardRects = { card: Rect, icon: Rect, verb: Rect, object: Rect, cost: Rect?, key: Rect, hold: Rect?, items: { Item } }
PromptModel.CARD = { h = { 64, 68, 72 }, w = { 300, 340, 360 }, pad = 12, icon = { 40, 44, 44 }, key = { 40, 40, 40 }, costW = 96, costH = 28, holdH = 6 }

local function pick(t: { number }, form: string): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

function PromptModel.card(ctx: DockCtx, hasCost: boolean, hasHold: boolean): CardRects
	local C = PromptModel.CARD
	local IN = PromptModel.IN
	local h = pick(C.h, ctx.form) + (if hasHold then 10 else 0) -- room for the hold bar under the text column
	local card = PromptModel.dock(ctx, pick(C.w, ctx.form), h)
	local pad, ic, key = C.pad, pick(C.icon, ctx.form), pick(C.key, ctx.form)
	if hasCost and ctx.compact then
		-- a phone band is narrow: the verb runs the full text width, and the object and the cost chip share the row
		-- under it (and the hold bar, when there is one, goes under that row)
		local verbH, rowH = 26, 24
		local row2 = pad + verbH + B2.top + IN
		local hh = row2 + rowH + (if hasHold then B2.bottom + IN + C.holdH else 0) + pad
		card = PromptModel.dock(ctx, pick(C.w, ctx.form), hh)
		local iconC = { x = pad, y = math.floor((hh - ic) / 2), w = ic, h = ic }
		local keyC = { x = card.w - pad - key, y = math.floor((hh - key) / 2), w = key, h = key }
		local tx = iconC.x + ic + B3.side + IN
		local rt = keyC.x - B3.side - IN
		local cw = math.min(C.costW, math.floor((rt - tx) * 0.5))
		local costC = { x = rt - B2.side - cw, y = row2, w = cw, h = rowH }
		local R: CardRects = {
			card = card, icon = iconC, key = keyC, cost = costC,
			verb = { x = tx, y = pad, w = rt - tx, h = verbH },
			object = { x = tx, y = row2, w = math.max(20, costC.x - B2.side - IN - tx), h = rowH },
			hold = if hasHold then { x = tx, y = row2 + rowH + B2.bottom + IN, w = rt - tx, h = C.holdH } else nil,
			items = {},
		}
		for _, it in { { "icon", iconC, B3 }, { "key", keyC, B3 }, { "verb", R.verb, B0 }, { "object", R.object, B0 }, { "cost", costC, B2 } } :: { any } do
			table.insert(R.items, { name = it[1], rect = it[2], bleed = it[3] })
		end
		if R.hold then
			table.insert(R.items, { name = "hold", rect = R.hold, bleed = B0 })
		end
		return R
	end
	local iconR = { x = pad, y = math.floor((h - ic) / 2), w = ic, h = ic }
	local keyR = { x = card.w - pad - key, y = math.floor((h - key) / 2), w = key, h = key }
	local textX = iconR.x + ic + B3.side + IN
	local right = keyR.x - B3.side - IN
	local cost: Rect? = nil
	if hasCost then
		local cw = math.min(C.costW, math.floor((right - textX) * 0.45))
		cost = { x = right - B2.side - cw, y = math.floor((h - C.costH) / 2), w = cw, h = C.costH }
		right = cost.x - B2.side - IN
	end
	local textW = math.max(40, right - textX)
	local verbH, objH = (if ctx.form == "phone" then 26 else 28), (if ctx.form == "phone" then 18 else 20)
	local holdBlock = if hasHold then C.holdH + 4 else 0
	local top = math.floor((h - verbH - objH - holdBlock) / 2)
	local R: CardRects = {
		card = card, icon = iconR, key = keyR, cost = cost,
		verb = { x = textX, y = top, w = textW, h = verbH },
		object = { x = textX, y = top + verbH, w = textW, h = objH },
		hold = if hasHold then { x = textX, y = top + verbH + objH + 4, w = textW, h = C.holdH } else nil,
		items = {},
	}
	table.insert(R.items, { name = "icon", rect = iconR, bleed = B3 })
	table.insert(R.items, { name = "key", rect = keyR, bleed = B3 })
	-- the verb, object and hold bar are one text column (they stack with no gap of their own)
	table.insert(R.items, { name = "text", rect = { x = textX, y = top, w = textW, h = verbH + objH + holdBlock }, bleed = B0 })
	if cost then
		table.insert(R.items, { name = "cost", rect = cost, bleed = B2 })
	end
	return R
end

-- The gate approach card. PC and tablet: a header (stage badge, island and stage name, the time to afford), the cost
-- with its bar, the reward strip, and the action row (the button and the hint). Phone: a two-row strip (badge, name and
-- up to three reward tiles; the button and the hint), so it stays low between the thumbs.
export type GateRects = {
	card: Rect, badge: Rect, name: Rect, island: Rect?, time: Rect?, cost: Rect?, bar: Rect?, strip: Rect, tile: number, tiles: number,
	tileGap: number, button: Rect, hint: Rect, compact: boolean, items: { Item },
}
PromptModel.GATE = {
	w = { 300, 480, 520 }, pad = 12, badge = { 30, 48, 52 }, tile = { 26, 44, 48 }, tileGap = 12, cost = 28,
	button = { 44, 52, 56 }, buttonW = { 150, 240, 260 }, barMax = 320, barH = 20, timeH = 30,
}

function PromptModel.gateCard(ctx: DockCtx): GateRects
	local G = PromptModel.GATE
	local IN = PromptModel.IN
	local compact = ctx.compact == true or ctx.form == "phone"
	local pad, badge, tile = G.pad, pick(G.badge, ctx.form), pick(G.tile, ctx.form)
	local btnH, btnW = touchPx(ctx, pick(G.button, ctx.form)), pick(G.buttonW, ctx.form)
	if compact then
		local row1 = math.max(badge, tile)
		local rowGap = B3.bottom + IN + B3.top -- badge or tile above, the button's outline below
		local h = pad + row1 + rowGap + btnH + pad
		local card = PromptModel.dock(ctx, pick(G.w, ctx.form), h)
		local nameX = pad + badge + B3.side + IN
		local tiles = 3
		local stripW = tiles * tile + (tiles - 1) * G.tileGap
		while tiles > 0 and card.w - pad - stripW - B2.side - IN < nameX + 60 do
			tiles -= 1
			stripW = tiles * tile + math.max(0, tiles - 1) * G.tileGap
		end
		local strip = { x = card.w - pad - stripW, y = pad + math.floor((row1 - tile) / 2), w = stripW, h = tile }
		local bw = math.min(btnW, math.floor(card.w * 0.55))
		local btnY = pad + row1 + rowGap
		local R: GateRects = {
			card = card, compact = true, tile = tile, tiles = tiles, tileGap = G.tileGap,
			badge = { x = pad, y = pad + math.floor((row1 - badge) / 2), w = badge, h = badge },
			name = { x = nameX, y = pad, w = math.max(40, strip.x - B2.side - IN - nameX), h = row1 },
			strip = strip,
			button = { x = pad, y = btnY, w = bw, h = btnH },
			hint = { x = pad + bw + B3.side + IN, y = btnY, w = card.w - pad - (pad + bw + B3.side + IN), h = btnH },
			items = {},
		}
		table.insert(R.items, { name = "badge", rect = R.badge, bleed = B3 })
		table.insert(R.items, { name = "name", rect = R.name, bleed = B0 })
		if tiles > 0 then
			table.insert(R.items, { name = "strip", rect = strip, bleed = B2 })
		end
		table.insert(R.items, { name = "button", rect = R.button, bleed = B3 })
		table.insert(R.items, { name = "hint", rect = R.hint, bleed = B0 })
		return R
	end
	local header = badge
	local costH = G.cost
	local g1 = B3.bottom + IN + 1 -- badge to the cost row (text and a 2 px bar)
	local g2 = B2.bottom + IN + B2.top + 2 -- the bar to the tiles
	local g3 = B2.bottom + IN + B3.top + 2 -- the tiles to the button
	local h = pad + header + g1 + costH + g2 + tile + g3 + btnH + pad
	local card = PromptModel.dock(ctx, pick(G.w, ctx.form), h)
	local nameX = pad + badge + B3.side + 12
	local timeW = math.floor(card.w * 0.3)
	local timeX = card.w - pad - B2.side - timeW
	local nameW = timeX - B2.side - IN - nameX
	local costY = pad + header + g1
	local costW = math.floor(card.w * 0.34)
	local barX = pad + costW + IN + B2.side
	local stripY = costY + costH + g2
	local tiles = math.min(6, math.floor((card.w - 2 * pad - 2 * B2.side + G.tileGap) / (tile + G.tileGap)))
	local btnY = stripY + tile + g3
	local bw = math.min(btnW, math.floor(card.w * 0.5))
	local hintX = pad + bw + B3.side + 12
	local R: GateRects = {
		card = card, compact = false, tile = tile, tiles = tiles, tileGap = G.tileGap,
		badge = { x = pad, y = pad, w = badge, h = badge },
		island = { x = nameX, y = pad, w = nameW, h = 18 },
		name = { x = nameX, y = pad + 18, w = nameW, h = header - 18 },
		time = { x = timeX, y = pad + math.floor((header - G.timeH) / 2), w = timeW, h = G.timeH },
		cost = { x = pad, y = costY, w = costW, h = costH },
		bar = { x = barX, y = costY + math.floor((costH - G.barH) / 2), w = math.min(G.barMax, card.w - pad - B2.side - barX), h = G.barH },
		strip = { x = pad + B2.side, y = stripY, w = tiles * tile + (tiles - 1) * G.tileGap, h = tile },
		button = { x = pad, y = btnY, w = bw, h = btnH },
		hint = { x = hintX, y = btnY, w = card.w - pad - hintX, h = btnH },
		items = {},
	}
	for _, it in {
		-- the island line and the stage name are one title block
		{ "badge", R.badge, B3 }, { "title", { x = nameX, y = pad, w = nameW, h = header }, B0 }, { "time", R.time, B2 }, { "cost", R.cost, B0 },
		{ "bar", R.bar, B2 }, { "strip", R.strip, B2 }, { "button", R.button, B3 }, { "hint", R.hint, B0 },
	} :: { any } do
		table.insert(R.items, { name = it[1], rect = it[2], bleed = it[3] })
	end
	return R
end

-- What an ordinary prompt card shows, as one key: the card is rebuilt in place whenever this changes while it is on
-- screen (Cameron, iPad 16 Dec: the stand's buy card stayed on "Paint Power Lv 1, 60" through nine purchases
-- because it was drawn once when the prompt appeared).
function PromptModel.cardKey(action: string, object: string, cost: any, ready: any): string
	local c = if type(cost) == "number" then string.format("%d", math.floor(cost + 0.5)) else "-"
	return table.concat({ action, object, c, if ready == false then "short" else "ok" }, "|")
end

return PromptModel
