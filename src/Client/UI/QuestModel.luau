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
function QuestModel.view(state: any, logic: any, cfg: any, nextGate: number, now: number): View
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
			coins = logic.rewardCoins(quest, nextGate, cfg.minCoins), bonus = quest.bonus,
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

------------------------------------------------------------------------ ui7 card layout
-- One quest card (UI pass 7): an icon tile on the left, the title over a striped bar, and the reward chip on the
-- right. A finished quest shows a Claim button exactly where its bar was, so nothing else on the card moves.
-- All rects are design px inside the card face.
export type Rect = { x: number, y: number, w: number, h: number }
export type CardRects = { h: number, tile: Rect, title: Rect, bar: Rect, reward: Rect }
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

QuestModel.REWARD_GAP = 20 -- clear space between the bar or Claim button and the reward chip

function QuestModel.cardRects(contentW: number, form: string?, minTouch: number?): CardRects
	local phone = form == nil or form == "phone"
	local pad = if phone then 8 else 12
	-- the action row must hold a full touch target, because the Claim button replaces the bar in place
	local actionH = math.max(if phone then 36 else 40, math.min(minTouch or 0, 56))
	local titleH = if phone then 22 else 26
	local h = pad * 2 + titleH + 4 + actionH
	local tile = h - pad * 2
	-- QA ui7 M3: the reward chip was too narrow for "216 coins + Luck" and the Claim button ran into it. The chip is
	-- wider, and the title and action column stops a clear REWARD_GAP short of it.
	local rewardW = math.clamp(math.floor(contentW * 0.28), 112, 220)
	local x = pad + tile + pad
	local midW = math.max(60, contentW - x - pad - rewardW - QuestModel.REWARD_GAP)
	return {
		h = h,
		tile = { x = pad, y = pad, w = tile, h = tile },
		title = { x = x, y = pad, w = midW, h = titleH },
		bar = { x = x, y = pad + titleH + 4, w = midW, h = actionH },
		reward = { x = contentW - pad - rewardW, y = pad + math.floor((tile - 32) / 2), w = rewardW, h = 32 },
	}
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
