--!strict
-- The one gate every unlock announcement goes through (QA ui7 round 4, M2): unlock cards and onboarding intro cards
-- (Onboarding/UnlockCards), gate beats (StageBanner), the padlock's "<feature> unlocked" toast (Locks) and the
-- Retention side notices that restate an unlock. Keyed by featureId for the whole session; rules in UnlockAnnounceModel.
-- Roblox runtime (task.delay only).

local UnlockAnnounceModel = require(script.Parent.UnlockAnnounceModel)

local Announce = {}

local reg = UnlockAnnounceModel.new()

function Announce.announced(featureId: string): boolean
	return UnlockAnnounceModel.announced(reg, featureId)
end

-- A card, beat or intro card: true = show it now; false = it was already announced (do not show it).
function Announce.strong(featureId: string, kind: string): boolean
	return UnlockAnnounceModel.claimStrong(reg, featureId, kind, os.clock())
end

-- A toast: `show` runs once, after the hold, and only if nothing else has announced the feature by then.
function Announce.weak(featureId: string, kind: string, show: () -> ())
	local askedAt = os.clock()
	local function try()
		local verdict, left = UnlockAnnounceModel.claimWeak(reg, featureId, kind, askedAt, os.clock())
		if verdict == "go" then
			show()
		elseif verdict == "wait" then
			task.delay(left + 0.02, try)
		end
	end
	try()
end

return Announce
