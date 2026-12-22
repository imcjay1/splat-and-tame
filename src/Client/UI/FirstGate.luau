--!strict
-- The tutorial's last job (Config.Onboarding step OpenGate): the first gate, opened from the HUD goal card. One place
-- for what it costs and whether the player can pay, so the card, the arrow at it and the tap always agree.
-- onb7 (Cameron, 22 Dec: "UI with arrow pointing to it doesnt open when clicking it"): the arrow used to say "tap
-- this" before the coins were there, and the refusal was a sentence the wordless tutorial never shows.

local ClientState = require(script.Parent.ClientState) :: any
local Deps = require(script.Parent.Deps) :: any
local FeatureGateClient = require(script.Parent.FeatureGateClient) :: any
local Format = require(script.Parent.Format) :: any

local FirstGate = {}

-- The gate the goal card opens right now: nil once the tutorial is over (or when the home phase is switched off).
function FirstGate.stage(): any
	if FeatureGateClient.tutorialDone() then
		return nil
	end
	local st = ClientState.get()
	local home = (Deps.Config.FirstSession :: any).home
	local nxt = if st then Deps.StageModel.nextLocked(st, Deps.stages) else nil
	return if nxt and home and home.enabled and nxt.order == home.untilStage then nxt else nil
end

function FirstGate.ready(): boolean
	local stage = FirstGate.stage()
	return stage ~= nil and ClientState.coinsNow() >= Deps.StageModel.coinCost(stage)
end

-- The goal card while that gate is the job: "436/550" with a filling bar, then the open padlock.
function FirstGate.goal(): any
	local stage = FirstGate.stage()
	if not stage then
		return nil
	end
	local cost = Deps.StageModel.coinCost(stage)
	local have = math.min(ClientState.coinsNow(), cost)
	if have >= cost then
		return { id = "UnlockReady", text = Format.coins(cost), progress = 1, stageId = stage.id }
	end
	return { id = "SaveFor", text = Format.coins(math.floor(have)) .. "/" .. Format.coins(cost), progress = have / math.max(cost, 1), stageId = stage.id }
end

return FirstGate
