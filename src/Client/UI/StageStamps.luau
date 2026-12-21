--!strict
-- Stage Stamps (pass 9, docs/retention9.md R5) and the Legendary pity meter (R3) on the client. Roblox runtime: reads
-- ClientState (index, stamps, pity, highestStage, lastStage) and the CurrentStage player attribute, and answers with
-- Shared/Logic/StageStamps and Logic/Rolls, so every number matches what the server claims and spawns.
--
-- For other UI (the gate approach card, ui9/prompts):
--   StageStamps.nextHint(player, stageId?) -> { stageId, need, have, total, missing, stamped }?   (stageId defaults to
--       where the player stands)
--   StageStamps.hintText(hint) -> string?   "Catch 2 more species here for a stamp" (nil when stamped or no hint)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientState = require(script.Parent.ClientState)
local ClientEvents = require(script.Parent.ClientEvents)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local StampLook = require(script.Parent.StampLook)
local Toasts = require(script.Parent.Toasts)

local StageStamps = {}

local Config = Deps.Config
local SS = Deps.StageStamps
local Rolls = Deps.Rolls
local stampCfg = Config.Retention.stamps
-- the server's rule (DataService.hasModel): a species whose model is not in the place is not asked for
local function isReady(c: any): boolean
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	return folder == nil or #folder:GetChildren() == 0 or folder:FindFirstChild(c.modelKey) ~= nil
end
local lk = { creatureById = Config.CreatureById, rarityById = Config.RarityById, maxRank = SS.maxRank(Config.RarityById, stampCfg.maxRarity), isReady = isReady }
local totalStamps: number = SS.total(Config.Stages, lk)

function StageStamps.lookups(): any
	return lk
end

function StageStamps.pointEvery(): number
	return stampCfg.pointEvery
end

local function state(): any
	return ClientState.get() or {}
end

-- The stage the player stands on (CurrentStage attribute), or nil at Home and between stages.
local function standingStageId(player: Player?): string?
	local p = player or Players.LocalPlayer
	local v = p:GetAttribute(Deps.World.PlayerAttributes.CurrentStage)
	if type(v) == "string" and v ~= "Home" and Config.StageById[v] ~= nil then
		return v
	end
	return nil
end

-- The stage the stamp strip is about: where the player stands, else the Continue stage (lastStage), else stage 1.
function StageStamps.focusStageId(player: Player?): string
	local here = standingStageId(player)
	if here then
		return here
	end
	local last = state().lastStage
	if type(last) == "string" and Config.StageById[last] ~= nil then
		return last
	end
	return Config.Stages[1].id
end

function StageStamps.progress(stageId: string): any?
	local stage = Config.StageById[stageId]
	if not stage then
		return nil
	end
	local s = state()
	return SS.progress(stage, lk, s.index, s.stamps)
end

function StageStamps.nextHint(player: Player?, stageId: string?): any?
	local id = stageId or StageStamps.focusStageId(player)
	local s = state()
	return SS.hint(Config.StageById[id], lk, s.index, s.stamps)
end

function StageStamps.hintText(hint: any?): string?
	if type(hint) ~= "table" then
		return nil
	end
	if hint.stamped or hint.need <= 0 then
		return Copy.stamps.hintDone
	end
	if hint.need == 1 then
		return Copy.stamps.hintOne
	end
	return Copy.render(Copy.stamps.hint, { n = hint.need })
end

function StageStamps.count(): number
	return SS.count(state().stamps, Config.StageById)
end

function StageStamps.total(): number
	return totalStamps
end

-- The skill point line: "Skill point in 3 stamps".
function StageStamps.pointLine(count: number?): string
	local left = SS.untilNextPoint(count or StageStamps.count(), stampCfg.pointEvery)
	if left == 1 then
		return Copy.stamps.pointInOne
	end
	return Copy.render(Copy.stamps.pointIn, { n = left })
end

------------------------------------------------------------------------ the Legendary pity meter
-- Where pity counts: the stage the player stands on, else their highest stage (the server's E.pityDue rule).
function StageStamps.pityStage(player: Player?): any
	local here = standingStageId(player)
	if here then
		return Config.StageById[here]
	end
	local s = state()
	local order = math.clamp(tonumber(s.highestStage) or 1, 1, #Config.Stages)
	return Config.Stages[order]
end

function StageStamps.pity(player: Player?): (StampLook.Pity, string)
	local stage = StageStamps.pityStage(player)
	local threshold = Rolls.pityThreshold(Config.Rarities, Config.RarityTables, stage.island, stage.index, "Legendary")
	local p = state().pity
	local count = if type(p) == "table" then p.sinceLegendary else 0
	return StampLook.pity(count, threshold), stage.island
end

function StageStamps.pityText(m: StampLook.Pity): string
	if m.due then
		return Copy.pity.due
	end
	if m.left == 1 then
		return Copy.pity.meterOne
	end
	return Copy.render(Copy.pity.meter, { n = m.left })
end

local meterSeen = false
-- Once per session, the first time the meter is drawn (Index): analytics PityMeterSeen.
function StageStamps.markMeterSeen(m: StampLook.Pity, island: string)
	if meterSeen or not m.show then
		return
	end
	meterSeen = true
	Deps.Net.send("ClientEvent", "PityMeterSeen", ClientEvents.pityMeterSeen(m.left, island))
end

function StageStamps.reportBookOpened(source: string)
	Deps.Net.send("ClientEvent", "StampBookOpened", ClientEvents.stampBookOpened(StageStamps.count(), source))
end

local started = false
-- Toast nudges while playing: "Legendary in 50 tames", "... in 10", and "A Legendary is waiting nearby" when it is
-- due. No HUD slot (the phone HUD budget and the centre box stay as they are).
function StageStamps.start()
	if started then
		return
	end
	started = true
	local last: StampLook.Pity? = nil
	ClientState.onChanged("pity", function()
		local now = StageStamps.pity(nil)
		local nudge = StampLook.pityNudge(last, now)
		last = now
		if nudge == "due" then
			Toasts.show("PityDue")
		elseif nudge == "near" then
			Toasts.show("PityNear", { n = now.left })
		end
	end)
end

return StageStamps
