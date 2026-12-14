--!strict
-- What the Quests panel and the HUD quest chip show. Pure: the saved quest state, Config.Quests and the next gate
-- go in, plain rows come out (the renderers format coins and build the Roblox objects). Maths for rewards and the
-- countdown is Shared/Logic/Quests, passed in as `logic`, so the client shows exactly what the server pays.

local QuestModel = {}

export type Row = {
	id: string, def: string, kind: string, tier: string, icon: string,
	params: { [string]: any }, -- n (target), island (IslandId), for the Copy.quests.defs template
	progress: number, target: number, ratio: number, done: boolean,
	expired: boolean, -- locked reward fell below a quarter of a fresh draw's and the quest is not finished: shown as Expired
	coins: number, bonus: { kind: string, minutes: number?, amount: number? }?,
}
export type View = {
	rows: { Row },
	claimedToday: number, cap: number,
	ready: number, -- finished and waiting to be claimed
	held: number, -- quests on screen
	allDone: boolean, -- claimed the day's cap and nothing is left: show the countdown
	secondsLeft: number, hours: number, minutes: number,
	lead: Row?, -- the quest the collapsed chip shows: a finished one, else the closest to done
	known: boolean, -- false until the first snapshot has quests
}

-- Icon (Assets key) per quest kind; a few defs have their own.
-- ui7 3D icon keys only (assets/ui7/icons; the same map is Icons7.quest in the manifest).
QuestModel.kindIcons = {
	Tame = "tame", Chest = "chest", EquipPet = "pets", EarnCoins = "stat_coins", VisitStage = "island", PetLevel = "pet_level", Alpha = "alpha",
} :: { [string]: string }
QuestModel.defIcons = { NewSpecies = "index", JoinFlock = "flock", TameRare = "rare", TameEpic = "rare" } :: { [string]: string }

function QuestModel.iconFor(def: string, kind: string): string
	return QuestModel.defIcons[def] or QuestModel.kindIcons[kind] or "star"
end

-- Shown progress: whole numbers for counted quests, the real coin count for earn-coins (the renderer abbreviates).
function QuestModel.shownProgress(kind: string, progress: number, target: number): number
	local p = math.clamp(progress, 0, target)
	if kind == "EarnCoins" then
		return math.floor(p)
	end
	return math.floor(p + 1e-9)
end

-- state: ClientState (quests, highestStage). logic: Shared/Logic/Quests. cfg: Config.Quests. nextGate: the player's
-- Progress.nextGateCoins at their highest stage. now: os.time().
-- rewardBonus: the tree's RewardCoins stat (display9: the chip shows what the claim pays, Logic/Quests.paidCoins).
function QuestModel.view(state: any, logic: any, cfg: any, nextGate: number, now: number, rewardBonus: number?): View
	local q = if state ~= nil then state.quests else nil
	local secondsLeft = logic.secondsToRotation(now)
	local h, m = logic.hm(secondsLeft)
	local view: View = {
		rows = {}, claimedToday = 0, cap = cfg.dailyClaimCap, ready = 0, held = 0, allDone = false,
		secondsLeft = secondsLeft, hours = h, minutes = m, lead = nil, known = q ~= nil and (q.day or 0) > 0,
	}
	if q == nil then
		return view
	end
	view.claimedToday = q.claimedToday or 0
	for _, quest in q.active or {} do
		local done = quest.progress >= quest.target
		local row: Row = {
			id = quest.id, def = quest.def, kind = quest.kind, tier = quest.tier, icon = QuestModel.iconFor(quest.def, quest.kind),
			params = { n = quest.target, island = quest.island },
			progress = QuestModel.shownProgress(quest.kind, quest.progress, quest.target), target = quest.target,
			ratio = math.clamp(quest.progress / math.max(quest.target, 1), 0, 1), done = done,
			coins = if logic.paidCoins then logic.paidCoins(quest, nextGate, cfg.minCoins, rewardBonus) else logic.rewardCoins(quest, nextGate, cfg.minCoins),
			bonus = quest.bonus,
			expired = not done and logic.isExpired(quest, nextGate, cfg),
		}
		table.insert(view.rows, row)
		if done then
			view.ready += 1
		end
	end
	view.held = #view.rows
	view.allDone = view.known and logic.allDone(q, cfg)
	-- lead: a finished quest first, else the highest ratio; an expired one never leads while another is live
	for _, row in view.rows do
		local lead = view.lead
		if lead == nil or (lead.expired and not row.expired) or (row.expired == lead.expired and ((row.done and not lead.done) or (row.done == lead.done and row.ratio > lead.ratio))) then
			view.lead = row
		end
	end
	return view
end

export type ChipState = "hidden" | "claim" | "progress" | "alldone"

-- The chip: hidden until the player has done the opening goals (tamed `goalTames`) and the server has sent quests.
-- claim = something to collect (gold, badge), progress = quests under way, alldone = the day's cap is claimed.
function QuestModel.chipState(view: View, tames: number, goalTames: number): ChipState
	if tames < goalTames or not view.known then
		return "hidden"
	end
	if view.ready > 0 then
		return "claim"
	elseif view.allDone then
		return "alldone"
	end
	return "progress"
end

-- Short text for the chip's collapsed label: the day's claims out of the cap.
function QuestModel.chipLabel(template: string, view: View): string
	local out = string.gsub(template, "{done}", tostring(view.claimedToday))
	out = string.gsub(out, "{cap}", tostring(view.cap))
	return out
end

-- "5h 12m" / "42m": the countdown line under all done, hours dropped when zero.
function QuestModel.countdownText(view: View, withHours: string, minutesOnly: string): string
	local function fill(tpl: string): string
		local o = string.gsub(tpl, "{h}", tostring(view.hours))
		o = string.gsub(o, "{m}", tostring(view.minutes))
		return o
	end
	return fill(if view.hours > 0 then withHours else minutesOnly)
end

-- The quest's one-line text from Copy.quests: defsOne when the target is 1, else defs; {n} and {island} filled.
-- fmtN abbreviates big numbers (earn coins); islandName turns an IslandId into its display name.
function QuestModel.text(copy: any, row: Row, fmtN: (number) -> string, islandName: (string) -> string?): string
	local tpl = (if row.params.n == 1 then copy.defsOne[row.def] else nil) or copy.defs[row.def] or copy.defs.TameHere
	local island = row.params.island
	local out = string.gsub(tpl, "{(%w+)}", function(name: string): string?
		if name == "n" then
			return fmtN(row.params.n)
		elseif name == "island" then
			return if type(island) == "string" then (islandName(island) or island) else ""
		end
		return nil
	end)
	return out
end

-- Bonus line: "Luck 5 min" or "Pet XP 40", from Copy.quests; "" with no bonus.
function QuestModel.bonusText(bonus: { kind: string, minutes: number?, amount: number? }?, copy: { luck: string, petXp: string }): string
	if bonus == nil then
		return ""
	end
	if bonus.kind == "LuckBoost" and bonus.minutes then
		return (string.gsub(copy.luck, "{minutes}", tostring(bonus.minutes)))
	elseif bonus.kind == "PetXp" and bonus.amount then
		return (string.gsub(copy.petXp, "{xp}", tostring(bonus.amount)))
	end
	return ""
end

------------------------------------------------------------------------ card layout (polish pass 8, card anatomy A5)
-- One quest card: an icon tile (the quest's colour washed pale), the title over a short bar, and on the right the
-- reward as a coin and a number. A finished quest swaps the reward for a Claim button that carries it ("Claim [coin]
-- 25"), so the reward is the hero of the card and nothing else moves. No element is wider than 45 percent of the card
-- (docs/ui_polish8.md, Quests item 1), and the bar is never longer than 320 px.
-- All rects are design px inside the card face. Measures are { phone, tablet, desktop }.
export type Rect = { x: number, y: number, w: number, h: number }
export type CardRects = { h: number, tile: Rect, title: Rect, bar: Rect, reward: Rect, claim: Rect }
-- The locked state of a quest tab, filling a body of w by h: a big square tile, the tab's name and the
-- requirement, stacked and centred. The card takes the whole body less the list's padding.
function QuestModel.lockedRects(w: number, h: number): { h: number, tile: { x: number, y: number, w: number, h: number }, title: { x: number, y: number, w: number, h: number }, text: { x: number, y: number, w: number, h: number } }
	local cardH = math.max(150, math.floor(h - 34))
	local titleH, textH, gap = 30, 24, 8
	local tile = math.floor(math.clamp(cardH - titleH - textH - gap * 2 - 32, 56, 128))
	local top = math.max(12, math.floor((cardH - (tile + gap + titleH + gap + textH)) / 2) - 3)
	return {
		h = cardH,
		tile = { x = math.floor((w - tile) / 2), y = top, w = tile, h = tile },
		title = { x = 12, y = top + tile + gap, w = w - 24, h = titleH },
		text = { x = 12, y = top + tile + gap + titleH + gap, w = w - 24, h = textH },
	}
end

QuestModel.REWARD_GAP = 20 -- clear space between the title and bar column and the reward or Claim column
QuestModel.MAX_SHARE = 0.45 -- no element wider than this share of the card
QuestModel.BAR_MAX = 320
QuestModel.CLAIM_MAX = 200
QuestModel.EDGE = { tile = 3, claim = 6 } -- block edges (Theme7.edge.chip, Theme7.edge.button): inside the rects

local function pick(t: { number }, form: string?): number
	return t[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

QuestModel.CARD = {
	h = { 84, 92, 100 }, pad = { 14, 12, 14 }, tile = { 48, 56, 64 }, title = { 26, 28, 30 }, bar = { 20, 22, 24 },
	reward = { 36, 38, 40 }, claim = { 48, 52, 56 },
}

function QuestModel.cardRects(contentW: number, form: string?, minTouch: number?): CardRects
	local C = QuestModel.CARD
	local h = pick(C.h, form)
	local pad = pick(C.pad, form)
	local tile = pick(C.tile, form)
	local cap = math.floor(contentW * QuestModel.MAX_SHARE)
	-- the Claim button is a full touch target even where the design size is small (a phone's minTouch is in design px)
	local claimH = math.min(h - 2 * 6, math.max(pick(C.claim, form), math.min(minTouch or 0, 60)))
	local rightW = math.min(cap, QuestModel.CLAIM_MAX, math.max(150, math.floor(contentW * 0.3)))
	local rightX = contentW - pad - rightW
	local x = pad + tile + 12
	local midW = math.max(60, rightX - QuestModel.REWARD_GAP - x)
	local titleH = pick(C.title, form)
	local barH = pick(C.bar, form)
	local stack = titleH + 6 + barH
	local top = math.floor((h - stack) / 2)
	local rewardH = pick(C.reward, form)
	return {
		h = h,
		tile = { x = pad, y = math.floor((h - tile) / 2), w = tile, h = tile },
		title = { x = x, y = top, w = math.min(midW, cap), h = titleH },
		bar = { x = x, y = top + titleH + 6, w = math.min(midW, cap, QuestModel.BAR_MAX), h = barH },
		reward = { x = rightX, y = math.floor((h - rewardH) / 2), w = rightW, h = rewardH },
		claim = { x = rightX, y = math.floor((h - claimH) / 2), w = rightW, h = claimH },
	}
end

-- Display order: claimable first, then quests under way (closest to done first), expired last. Ties keep the
-- server's order, so cards do not shuffle between renders.
function QuestModel.sorted(rows: { Row }): { Row }
	local out = table.clone(rows)
	local pos: { [Row]: number } = {}
	for i, r in rows do
		pos[r] = i
	end
	local function rank(r: Row): number
		return if r.done and not r.expired then 0 elseif r.expired then 2 else 1
	end
	table.sort(out, function(a: Row, b: Row): boolean
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then
			return ra < rb
		end
		if ra == 1 and a.ratio ~= b.ratio then
			return a.ratio > b.ratio
		end
		return pos[a] < pos[b]
	end)
	return out
end

-- The one row whose Claim breathes and shines (the first claimable in display order), or nil.
function QuestModel.heroClaim(rows: { Row }): string?
	for _, r in rows do
		if r.done and not r.expired then
			return r.id
		end
	end
	return nil
end

-- A reward as icon + number pairs: the coins first, then the bonus. `fmt` abbreviates coins; `luckShort` is the
-- "{minutes}m" template. Never words like "coins": the icon says what it is (A2).
export type RewardPart = { icon: string, text: string }
function QuestModel.rewardParts(row: Row, fmt: (number) -> string, luckShort: string): { RewardPart }
	local out: { RewardPart } = { { icon = "coin", text = fmt(row.coins) } }
	local b = row.bonus
	if b and b.kind == "LuckBoost" and b.minutes then
		table.insert(out, { icon = "stat_luck", text = (string.gsub(luckShort, "{minutes}", tostring(b.minutes))) })
	elseif b and b.kind == "PetXp" and b.amount then
		table.insert(out, { icon = "stat_xp", text = tostring(b.amount) })
	end
	return out
end

-- A colour washed toward white: `amount` of the colour, the rest white (the card icon tile at 25 percent, A5).
function QuestModel.wash(hex: number, amount: number): number
	local function ch(v: number): number
		return math.floor(v * amount + 255 * (1 - amount) + 0.5)
	end
	local r, g, b = (hex // 65536) % 256, (hex // 256) % 256, hex % 256
	return ch(r) * 65536 + ch(g) * 256 + ch(b)
end

-- A locked tab names what opens it ("Rush, Stage 6"): `def` is the Config.Unlocks row, `stageTpl` and `levelTpl`
-- the short templates ("Stage {n}", "Lv {n}"). An open tab, or one with no rule, keeps its plain name.
QuestModel.TAB_NEEDS = "{tab}, {need}"
function QuestModel.tabLabel(name: string, locked: boolean, def: any, stageTpl: string, levelTpl: string): string
	if not locked or type(def) ~= "table" then
		return name
	end
	local need: string? = nil
	if def.lock == "Level" and def.level then
		need = (string.gsub(levelTpl, "{n}", tostring(def.level)))
	elseif def.stage then
		need = (string.gsub(stageTpl, "{n}", tostring(def.stage)))
	end
	if not need then
		return name
	end
	local out = string.gsub(QuestModel.TAB_NEEDS, "{tab}", name)
	out = string.gsub(out, "{need}", need)
	return out
end

-- The Quests tabs: Today is always there; Rush and Weekly show as locked, naming what opens them, until open.
export type Tab = { id: string, feature: string?, locked: boolean }
function QuestModel.tabs(isLocked: (string) -> boolean): { Tab }
	return {
		{ id = "today", feature = nil, locked = false },
		{ id = "rush", feature = "RushQuests", locked = isLocked("RushQuests") },
		{ id = "weekly", feature = "WeeklyQuests", locked = isLocked("WeeklyQuests") },
	}
end

return QuestModel
