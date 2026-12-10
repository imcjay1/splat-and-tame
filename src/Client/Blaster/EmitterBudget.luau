--!strict
-- Effects budget for particle emitters, lights and trails that are baked into creature models
-- (FxSparks, FxSparkles, FxMist and friends). Pure: no requires, no Roblox globals.
-- The tester measured 84% of the live particle rate in those template emitters and none of it was
-- scaled by the Low effects setting, so every one of them now runs at base * scale, where base is the
-- authored Rate (stored in an attribute by the caller so the scaling never compounds).

local EmitterBudget = {}

EmitterBudget.LOW_SCALE = 0.3 -- Low effects setting: share of the authored rate that is kept
EmitterBudget.QUALITY_SCALE = 0.25 -- Roblox graphics levels 1..3
EmitterBudget.LOW_LIGHT_SCALE = 0.5 -- baked lights get half brightness on Low effects

-- Rate multiplier for one creature model.
--   low: the Low effects setting; quality: Roblox QualityLevel (nil or 0 = unknown, counts as normal);
--   strength: the model's aura strength (1 wild, 0.25 for a pen copy; 0 silences it).
-- Whichever of the low setting and the quality scale is lower wins, then the pen strength applies on top.
function EmitterBudget.scale(low: boolean, quality: number?, strength: number): number
	local s = 1
	if low then
		s = EmitterBudget.LOW_SCALE
	end
	if quality and quality >= 1 and quality <= 3 then
		s = math.min(s, EmitterBudget.QUALITY_SCALE)
	end
	return s * math.clamp(strength, 0, 1)
end

-- Rate to write for an emitter whose authored rate is base.
function EmitterBudget.rate(base: number, scale: number): number
	return math.max(0, base) * scale
end

-- Brightness multiplier for a baked light.
function EmitterBudget.lightScale(low: boolean): number
	return if low then EmitterBudget.LOW_LIGHT_SCALE else 1
end

-- Baked trails are dropped on Low effects and on a silenced model.
function EmitterBudget.trailsOn(low: boolean, strength: number): boolean
	return not low and strength > 0
end

-- Small string key for "what the budget currently is", so callers only rewrite instances on change.
function EmitterBudget.signature(low: boolean, quality: number?, strength: number): string
	return string.format("%.4f|%.2f|%s", EmitterBudget.scale(low, quality, strength), EmitterBudget.lightScale(low), tostring(EmitterBudget.trailsOn(low, strength)))
end

return EmitterBudget
