--!strict
-- Pass 10 starter nest (Config.FirstSession.starterNest, docs/first_session10.md). Pure: no requires, no Roblox
-- globals, so Lune tests load it by path. SessionService calls it inside Data's transaction (DataBridge.mutate).
--
-- Once per account: at `minute` of the first session a free pod is nested on the `tier` timer (a timer to watch,
-- then a hatch). After that pod has been collected (the slot is empty again), one more free pod goes in on
-- `thenTier` (Overnight: ready tomorrow). Both are marked in PlayerData.milestones ("ftue:starterNest",
-- "ftue:overnightNest"), so a rejoin never gives them again. A player who already filled the slot themselves
-- just waits until it is free.

local StarterNestLogic = {}

StarterNestLogic.STARTER = "ftue:starterNest"
StarterNestLogic.OVERNIGHT = "ftue:overnightNest"

-- Which grant is due now: "Starter", "Overnight" or nil. sessionMinutes: minutes since this session began;
-- firstSession: the player's first session (the starter pod is only ever offered then).
function StarterNestLogic.due(data: any, cfg: any, sessionMinutes: number, firstSession: boolean): string?
	if type(cfg) ~= "table" or cfg.enabled ~= true or type(data) ~= "table" then
		return nil
	end
	local ms = if type(data.milestones) == "table" then data.milestones else {}
	local nest = data.nest
	if type(nest) ~= "table" or type(nest.slots) ~= "table" or nest.slots["1"] ~= nil then
		return nil
	end
	if ms[StarterNestLogic.STARTER] ~= true then
		if firstSession and sessionMinutes >= cfg.minute then
			return "Starter"
		end
		return nil
	end
	if cfg.thenTier ~= nil and ms[StarterNestLogic.OVERNIGHT] ~= true then
		return "Overnight"
	end
	return nil
end

-- Nests the pod for `which` in slot 1 and marks it. Returns the tier id nested, or nil (nothing to do).
function StarterNestLogic.place(data: any, cfg: any, which: string, now: number): string?
	local tier = if which == "Starter" then cfg.tier elseif which == "Overnight" then cfg.thenTier else nil
	if type(tier) ~= "string" or type(data.nest) ~= "table" or data.nest.slots["1"] ~= nil then
		return nil
	end
	if type(data.milestones) ~= "table" then
		data.milestones = {}
	end
	local key = if which == "Starter" then StarterNestLogic.STARTER else StarterNestLogic.OVERNIGHT
	if data.milestones[key] == true then
		return nil
	end
	data.nest.slots["1"] = {
		eggId = cfg.eggId, poolIsland = cfg.poolIsland, stageOrder = math.max(1, math.floor(tonumber(data.highestStage) or 1)),
		luckBonus = 1, tierId = tier, startedAt = now,
	}
	data.milestones[key] = true
	return tier
end

return StarterNestLogic
