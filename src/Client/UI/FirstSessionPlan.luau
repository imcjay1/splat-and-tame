--!strict
-- Pass 10 first session (docs/first_session10.md): which toasts FirstSession shows and when. Pure: state in, Copy
-- toast keys and params out; no requires, no Roblox globals.
--
--   isFirst(state)        the player's first session for the budget and the arrival (stats.sessions never reaches
--                         the client, so: under ten minutes of play when the session starts, or never tamed)
--   tomorrow(...)         the tomorrow toast: the overnight egg if one is warming, otherwise tomorrow's daily gift
--   nestNews(old, new)    the starter nest toast when the server has just nested a free pod (milestones flipped)

local FirstSessionPlan = {}

FirstSessionPlan.STARTER = "ftue:starterNest"
FirstSessionPlan.OVERNIGHT = "ftue:overnightNest"

function FirstSessionPlan.isFirst(state: any, windowSeconds: number): boolean
	local stats = if type(state) == "table" then state.stats else nil
	if type(stats) ~= "table" then
		return true
	end
	return (stats.tames or 0) == 0 or (stats.playSeconds or 0) < windowSeconds
end

-- "8h", "2h 15m", "9 min" (never "0 min")
function FirstSessionPlan.duration(seconds: number): string
	local s = math.max(60, math.floor(seconds))
	local h = s // 3600
	local m = (s % 3600) // 60
	if h >= 1 then
		return if m > 0 then string.format("%dh %dm", h, m) else string.format("%dh", h)
	end
	return string.format("%d min", math.max(1, m))
end

-- The nested pod in slot 1 and its seconds left, or nil.
local function nested(state: any, tiers: { any }, now: number): (any?, number, number)
	local nest = if type(state) == "table" then state.nest else nil
	local pod = if type(nest) == "table" and type(nest.slots) == "table" then nest.slots["1"] else nil
	if type(pod) ~= "table" then
		return nil, 0, 0
	end
	for _, tier in tiers do
		if tier.id == pod.tierId then
			return pod, (pod.startedAt or now) + tier.minutes * 60 - now, tier.minutes
		end
	end
	return nil, 0, 0
end

-- What tomorrow's daily gift is, as Copy params: { day, gift } with gift one of the giftWords keys filled in.
-- daily: PlayerData.daily (streak counts today's claim once it is made); gifts: Config.Economy.dailyGift;
-- eggNames: eggId -> display name; today: the UTC day number.
function FirstSessionPlan.tomorrowGift(daily: any, gifts: { any }, eggNames: { [string]: string }, today: number, words: any): { day: number, gift: string }
	local streak = if type(daily) == "table" then daily.streak or 0 else 0
	local claimedToday = type(daily) == "table" and daily.lastClaimDay == today
	-- tomorrow's claim: streak + 1 if today is claimed, else today's claim is still to come and tomorrow is after it
	local nextStreak = if claimedToday then streak + 1 else streak + 2
	local day = ((nextStreak - 1) % math.max(1, #gifts)) + 1
	local g = gifts[day] or {}
	local text: string
	if g.kind == "LuckBoost" then
		text = string.gsub(words.luck, "{minutes}", tostring(g.minutes or 0))
	elseif g.kind == "Egg" then
		text = string.gsub(words.egg, "{name}", eggNames[g.eggId or ""] or words.podFallback)
	else
		text = words.coins
	end
	return { day = math.min(day, 7), gift = text }
end

-- The tomorrow toast: a long nest timer still running wins (it is a thing they own); else the gift.
function FirstSessionPlan.tomorrow(state: any, tiers: { any }, gifts: { any }, eggNames: { [string]: string }, now: number, words: any): (string, { [string]: any })
	local pod, left, minutes = nested(state, tiers, now)
	if pod and minutes >= 240 and left > 0 then
		return "TomorrowNest", { time = FirstSessionPlan.duration(left) }
	end
	local p = FirstSessionPlan.tomorrowGift(if type(state) == "table" then state.daily else nil, gifts, eggNames, now // 86400, words)
	return "TomorrowGift", { day = p.day, gift = p.gift }
end

-- The starter nest toast when a milestone flipped between two client states (nil when nothing new).
function FirstSessionPlan.nestNews(old: any, new: any, state: any, tiers: { any }, now: number): (string?, { [string]: any }?)
	local o = if type(old) == "table" then old else {}
	local n = if type(new) == "table" then new else {}
	local _, left = nested(state, tiers, now)
	if n[FirstSessionPlan.OVERNIGHT] == true and o[FirstSessionPlan.OVERNIGHT] ~= true then
		return "StarterNestOvernight", { time = FirstSessionPlan.duration(left) }
	end
	if n[FirstSessionPlan.STARTER] == true and o[FirstSessionPlan.STARTER] ~= true then
		return "StarterNestStarter", { time = FirstSessionPlan.duration(left) }
	end
	return nil, nil
end

return FirstSessionPlan
