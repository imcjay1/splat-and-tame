--!strict
-- The Stage Stamp moment (pass 9, docs/retention9.md R5). 16 Dec reward bundling: a stamp is no longer its own centre
-- card; it is one reward item for RewardCard, which batches it with whatever lands beside it (a level up, an
-- achievement, a door unlock) into a single "Rewards" card, or a short chip in Compact mode. While onboarding is still
-- running (the quiet first minutes, R1) a stamp is a toast instead. Roblox runtime.

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local RewardCard = require(script.Parent.RewardCard)
local Toasts = require(script.Parent.Toasts)

local StampMoment = {}

local Config = Deps.Config

local function onboardingRunning(): boolean
	local s = ClientState.get()
	local o = if s then s.onboarding else nil
	return type(o) == "table" and o.done == false
end

-- The reward as one card row: the island's stage, the skill point line (or the first stamp's one-line intro), the coins.
function StampMoment.item(params: any): RewardCard.Item?
	local stage = Config.StageById[params.stageId]
	if not stage then
		return nil
	end
	local line: string
	if type(params.points) == "number" and params.points > 0 then
		line = stage.displayName .. ". " .. Copy.rewards.stampPoint
	elseif params.total == 1 then
		line = Copy.render(Copy.stamps.momentIntro, { every = Config.Retention.stamps.pointEvery })
	else
		line = stage.displayName
	end
	return {
		id = "stamp:" .. params.stageId, kind = "stamp", icon = "medal", title = Copy.rewards.stampTitle, line = line,
		coins = if type(params.coins) == "number" and params.coins > 0 then params.coins else nil,
	}
end

-- Plays the moment for a StageStamp notify ({ stageId, total, points, coins, xp, untilPoint }). During onboarding it is
-- a toast.
function StampMoment.play(params: any)
	if type(params) ~= "table" or type(params.stageId) ~= "string" then
		return
	end
	local stage = Config.StageById[params.stageId]
	if not stage then
		return
	end
	if onboardingRunning() then
		Toasts.show("StageStamp", { stage = stage.displayName })
		return
	end
	local item = StampMoment.item(params)
	if item then
		RewardCard.submit(item)
	end
end

-- StageStampBackfill { count, total, points }: one toast for the stamps an older save qualified for on load.
function StampMoment.backfill(params: any)
	if type(params) ~= "table" or type(params.count) ~= "number" or params.count <= 0 then
		return
	end
	if type(params.points) == "number" and params.points > 0 then
		Toasts.show("StageStampBackfillPoints", { count = params.count, points = params.points })
	else
		Toasts.show("StageStampBackfill", { count = params.count })
	end
end

return StampMoment
