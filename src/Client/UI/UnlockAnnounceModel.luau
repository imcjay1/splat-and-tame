--!strict
-- One announcement per unlock, for the whole session (QA ui7 round 4, M2; report 3 M4). Pure: no requires, no Roblox
-- globals, so Lune replays a card run against it. UnlockAnnounce.luau is the runtime singleton every path asks.
--
-- Two kinds of announcer:
--   * strong: the unlock card, a gate beat, an onboarding intro card. It shows at once unless the feature was
--     already announced.
--   * weak: a toast ("Pen Space unlocked", "Your pen earns for 2h while away"). It waits `hold` seconds from when it
--     asked, so a card arriving a moment later (FeatureUnlocked lands a few frames after the Unlock_ attribute, and
--     cards queue behind each other) takes the announcement; then it plays only if nothing has announced it.
-- Whichever announces first owns the feature for the session; every later ask is refused.
--
-- Pet slots are not features (QA ui8 #21: "New pet slot unlocked" toasted three times in a card run): a slot grant is
-- keyed by its slot number, "PetSlot:<n>", and goes through the same rules, so each slot is announced once.

local UnlockAnnounceModel = {}

UnlockAnnounceModel.HOLD = 2.5 -- seconds a toast waits for a card that may be on its way

-- The registry key for pet slot number `n` (the Notify PetSlotGained `slots` the server sends).
function UnlockAnnounceModel.slotKey(n: number): string
	return "PetSlot:" .. tostring(math.floor(n))
end

export type Registry = { by: { [string]: string }, at: { [string]: number }, hold: number }

function UnlockAnnounceModel.new(hold: number?): Registry
	return { by = {}, at = {}, hold = hold or UnlockAnnounceModel.HOLD }
end

function UnlockAnnounceModel.announced(reg: Registry, featureId: string): boolean
	return reg.by[featureId] ~= nil
end

-- Who announced it ("card", "beat", "intro", "toast"...), or nil.
function UnlockAnnounceModel.owner(reg: Registry, featureId: string): string?
	return reg.by[featureId]
end

-- A card or beat asks to announce: true = show it (and it now owns the feature), false = already announced.
function UnlockAnnounceModel.claimStrong(reg: Registry, featureId: string, kind: string, now: number): boolean
	if reg.by[featureId] ~= nil then
		return false
	end
	reg.by[featureId] = kind
	reg.at[featureId] = now
	return true
end

-- A toast asks at `askedAt`; call again at `now`. Returns "skip" (announced already), "wait" (and the seconds left)
-- or "go" (it now owns the feature: show it).
function UnlockAnnounceModel.claimWeak(reg: Registry, featureId: string, kind: string, askedAt: number, now: number): (string, number)
	if reg.by[featureId] ~= nil then
		return "skip", 0
	end
	local left = askedAt + reg.hold - now
	if left > 1e-6 then
		return "wait", left
	end
	reg.by[featureId] = kind
	reg.at[featureId] = now
	return "go", 0
end

return UnlockAnnounceModel
