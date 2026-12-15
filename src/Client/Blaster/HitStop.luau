--!strict
-- Crit hit-stop (pass 9): for 30 to 50 ms after a crit the struck creature freezes, its displayed pose
-- (PoseSmoother) and its hit wobble (CreatureHit) both hold, then carry on. Client-only and cosmetic; the server's
-- creature never stops. Off with reduced motion. A weak-keyed table, so a removed model costs nothing.

local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)

local HitStop = {}

local holds: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- No hold at all with reduced motion (FxSettings.reduced, which follows UI Motion.isReduced).
function HitStop.hold(model: Instance, seconds: number)
	if FxSettings.reduced() then
		holds[model] = nil
		return
	end
	holds[model] = os.clock() + JuiceMath.hitStopSeconds(seconds)
end

-- 0 while the model is held, else 1 (multiply a frame's dt by it).
function HitStop.scale(model: Instance?): number
	if not model then
		return 1
	end
	local untilAt = holds[model]
	if untilAt == nil then
		return 1
	end
	local k = JuiceMath.stopScale(os.clock(), untilAt)
	if k >= 1 then
		holds[model] = nil
	end
	return k
end

return HitStop
