--!strict
-- The gate moment's sequencing (pass 7, docs/ui_brand.md section 8). Pure: Theme7.flow.gateMoment comes in as `cfg`.
-- Opening a gate is ONE Present item ("gate:<stageId>") whose beats swap inside one card:
--   1. stage beat: the stage card with a row of reward tiles (the coin reward, then one per unlock);
--   2. up to cfg.maxUnlockBeats unlock beats, one per feature the gate unlocked;
--   3. a summary beat ("Also unlocked") only when there were more unlocks than unlock beats.
-- Each beat moves on by itself (stage after stageSeconds, unlock and summary after unlockAutoSeconds) or on a tap
-- once tapGuard seconds have passed, so a firing thumb cannot skip a beat unread.

local GateMoment = {}

export type Unlock = { featureId: string, title: string, body: string?, iconKey: string?, accent: string?, button: string?, onShowMe: (() -> ())?, onClose: (() -> ())? }
export type Beat = { kind: string, unlock: Unlock?, rest: { Unlock }? }
export type Tile = { kind: string, unlock: Unlock?, more: number?, text: string? }

-- How long the gate card collects the unlocks its gate raised before it may leave the stage beat (QA ui7 B2: the
-- server's FeatureUnlocked events land a few frames after StageUnlocked; some arrive just before it).
GateMoment.COLLECT_BEFORE = 1.5 -- unlocks this many seconds before the gate opened still belong to it
GateMoment.COLLECT_AFTER = 1.2 -- and this long after

-- The stage beat waits for the collection window, but never longer than COLLECT_MAX seconds after the card opened
-- (QA pass 9 m7: the card sat on its stage beat for 21 s with four dots up, and the beats they promised never came).
GateMoment.COLLECT_MAX = 3
function GateMoment.stageHold(openedAt: number, now: number, collectUntil: number): number
	return math.max(0, math.min(collectUntil, openedAt + GateMoment.COLLECT_MAX) - now)
end

-- The beats for a gate that unlocked `unlocks` (in arrival order).
function GateMoment.beats(cfg: any, unlocks: { Unlock }): { Beat }
	local out: { Beat } = { { kind = "stage" } }
	local cap = math.max(0, cfg.maxUnlockBeats or 2)
	for i, u in unlocks do
		if i > cap then
			break
		end
		table.insert(out, { kind = "unlock", unlock = u })
	end
	if #unlocks > cap then
		local rest = {}
		for i = cap + 1, #unlocks do
			table.insert(rest, unlocks[i])
		end
		table.insert(out, { kind = "summary", rest = rest })
	end
	return out
end

-- Seconds a beat stays before moving on by itself.
function GateMoment.autoSeconds(cfg: any, beat: Beat): number
	if beat.kind == "stage" then
		return cfg.stageSeconds
	end
	return cfg.unlockAutoSeconds
end

-- Is a tap at `now` allowed on a beat that started at `startedAt`?
function GateMoment.canTap(cfg: any, startedAt: number, now: number): boolean
	return now - startedAt >= cfg.tapGuard - 1e-6
end

-- Longest the moment can take with no taps at all (the queue's own limit is 30 s).
function GateMoment.worstCase(cfg: any, unlockCount: number): number
	local total = 0
	for _, b in GateMoment.beats(cfg, table.create(unlockCount, { featureId = "", title = "" })) do
		total += GateMoment.autoSeconds(cfg, b)
	end
	return total
end

-- The stage beat's reward tiles: the coin tile first (when there is a reward), then one per unlock; at most
-- `maxTiles`, the last turning into "+N more" when there are more.
-- `lines` are the stage's other rewards as text (a pet slot, a pod): they fill the row when there are no coins, so
-- the row is never empty (QA ui7 B2, gate 3).
function GateMoment.tiles(coins: number?, unlocks: { Unlock }, maxTiles: number, lines: { string }?): { Tile }
	local out: { Tile } = {}
	if coins and coins > 0 then
		table.insert(out, { kind = "coins" })
	elseif lines and lines[1] then
		table.insert(out, { kind = "line", text = lines[1] })
	end
	local room = maxTiles - #out
	for i, u in unlocks do
		if i > room then
			break
		end
		table.insert(out, { kind = "unlock", unlock = u })
	end
	if #unlocks > room and room > 0 then
		local hidden = #unlocks - room + 1
		out[#out] = { kind = "more", more = hidden }
	end
	return out
end

-- "Next: Quests" under the card: the title of the beat after `i`, or nil on the last beat.
function GateMoment.nextTitle(beats: { Beat }, i: number, summaryTitle: string): string?
	local n = beats[i + 1]
	if not n then
		return nil
	end
	if n.kind == "unlock" and n.unlock then
		return n.unlock.title
	end
	return summaryTitle
end

------------------------------------------------------------------------ staging (polish pass 8, A11 and Gate items 1 to 3)
-- The stage every centre moment gets: the scrim at 45 percent (blur where effects allow, so the world gate sign
-- behind the card cannot be read), slow rays inside the card face, and the outer burst at 35 percent.
GateMoment.STAGE = {
	scrim = 0.45, -- scrim opacity (BackgroundTransparency 0.55)
	innerRays = 0.55, -- GroupTransparency of the rays inside the card: soft light stripes, as in the mock
	innerRaySeconds = 24, -- one slow turn
}

local function pick(t: { number }, form: string?): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

export type Row = { y: number, h: number }
export type StageLayout = {
	cardW: number, cardH: number, pad: number, tag: Row, tagW: number, title: Row, sub: Row, tiles: Row, tileIcon: number,
}

-- The stage beat, top to bottom: the "GATE OPEN" tag, the stage name (mega, fitted), the sub-line "Puffmeadow, Stage 2
-- of 20" 12 px under it in bodyL, then the reward tiles (72 tall with 52 px icons on tablet and PC, 64 and 44 on a
-- phone, A7). The card is as tall as that stack, so there is no empty band. `vw` is the design viewport width.
GateMoment.LAYOUT = {
	widthShare = { 0.78, 0.54, 0.54 }, maxW = 720, pad = { 10, 14, 14 }, tag = { 26, 30, 30 }, tagW = { 150, 170, 170 },
	title = { 44, 56, 64 }, sub = { 24, 25, 26 }, tile = { 64, 72, 72 }, icon = { 44, 52, 52 }, subGap = 12,
}
function GateMoment.stageLayout(form: string?, vw: number): StageLayout
	local L = GateMoment.LAYOUT
	local pad = pick(L.pad, form)
	local tagH, titleH, subH, tileH = pick(L.tag, form), pick(L.title, form), pick(L.sub, form), pick(L.tile, form)
	local tagY = pad
	local titleY = tagY + tagH + 4
	local subY = titleY + titleH + L.subGap
	local tilesY = subY + subH + (if form == "phone" or form == nil then 10 else 12)
	return {
		cardW = math.floor(math.min(vw * pick(L.widthShare, form), L.maxW)),
		cardH = tilesY + tileH + pad,
		pad = pad,
		tag = { y = tagY, h = tagH }, tagW = pick(L.tagW, form),
		title = { y = titleY, h = titleH },
		sub = { y = subY, h = subH },
		tiles = { y = tilesY, h = tileH },
		tileIcon = pick(L.icon, form),
	}
end

-- One reward tile's columns inside `w`: the icon at the left, then the text column (the big line and the caption).
-- QA ui7d M5: on a phone the columns were too narrow ("Paint...", "New pet..."); the card is wider there now and the
-- big line fits down to `minText` px before it would ever cut.
GateMoment.TILE = { inset = 8, gap = 8, right = 6, minText = 12, maxW = 240 }
function GateMoment.tileColumns(w: number, icon: number): { iconX: number, textX: number, textW: number }
	local T = GateMoment.TILE
	local textX = T.inset + icon + T.gap
	return { iconX = T.inset, textX = textX, textW = math.max(0, w - textX - T.right) }
end

-- Each tile's width for `n` tiles across the card's inner width (gap 8), capped at TILE.maxW.
function GateMoment.tileWidth(cardW: number, pad: number, n: number): number
	local each = math.floor((cardW - 2 * pad - 8 * (math.max(1, n) - 1)) / math.max(1, n))
	return math.min(each, GateMoment.TILE.maxW)
end

return GateMoment
