--!strict
-- Which pen creatures are resting right now, from ClientState (pen, penCapacity). Roblox runtime: wires
-- Shared/Logic/Pen.earningSet and Income.ownedIncome into RestingModel (the same rule the server's Engine uses).

local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local RestingModel = require(script.Parent.RestingModel)

local PenRest = {}

local Config = Deps.Config

-- Stage income scale by stage order, as the server builds it (Engine: scales[order] = incomeScale).
local scales: { number } = {}
for _, st in Config.Stages do
	scales[st.order] = st.incomeScale
end

local function incomeOf(o: any): number
	return Deps.Income.ownedIncome(o, Config.CreatureById, Config.FinishById, Config.Economy.stage.incomeGrowth, scales)
end

function PenRest.get(state: any?): RestingModel.Result
	local s = state or ClientState.get()
	if not s then
		return { count = 0, set = {} }
	end
	return RestingModel.compute(s.pen or {}, s.penCapacity or 0, Deps.Pen.earningSet, incomeOf)
end

return PenRest
