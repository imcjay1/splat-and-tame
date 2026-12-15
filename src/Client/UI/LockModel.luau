--!strict
-- Locked features (pass 4): what is locked, what unlocks it, when a tap may toast and when an unlock celebrates. Pure.
-- The runtime is Locks.luau. The unlock schedule itself belongs to the design pass; this only presents it.

local LockModel = {}

LockModel.config = {
	attributePrefix = "Unlock_", -- player attribute per feature: Unlock_<featureId>
	tapToastSeconds = 2.5, -- a tap on a locked feature toasts at most this often
	celebrateAfter = 3, -- an unlock celebrates only when the lock was shown for at least this long (not on join)
	celebrateGap = 0.35, -- several features opening at once celebrate one after another
	shakeAmplitude = 8,
	confetti = 10,
	sound = "goalDone",
}

export type Requirement = { kind: string, value: any?, label: string? }
export type Entry = { locked: boolean, req: Requirement?, since: number, explicit: boolean }
export type Model = { entries: { [string]: Entry }, lastToast: { [string]: number }, celebrateAt: number }

-- The colour a face returns to when it unlocks (polish 8, item 1). Candidates in order of trust: what Locks saved
-- when it greyed the face, what Ui.lockTile saved, an explicit variant from the caller, the face's current colour
-- and the colour it was built with. The first one that is a real colour wins: never "" and never a locked look,
-- because "restoring" grey is exactly the bug (the HUD rail stayed grey after unlocking).
-- The "<feature> unlocked" toast. A name that already ends in "unlocked" (a card title such as "Pods unlocked")
-- loses that word first, so the line never says it twice (QA pass 10, v150: "Pods unlocked unlocked").
-- template: the locks copy table's unlocked line ("{feature} unlocked").
function LockModel.unlockedLine(template: string, name: string): string
	local base = string.gsub(name, "[%s%p]*[Uu][Nn][Ll][Oo][Cc][Kk][Ee][Dd][%s%p]*$", "")
	if base == "" then
		base = name
	end
	return (string.gsub(template, "{feature}", function()
		return base
	end))
end

function LockModel.isLockedLook(variant: any): boolean
	return variant == "grey" or variant == "disabled" or variant == "locked" or variant == "neutral"
end

function LockModel.restoreVariant(candidates: { any }): string?
	for i = 1, #candidates do
		local v = candidates[i]
		if type(v) == "string" and v ~= "" and not LockModel.isLockedLook(v) then
			return v
		end
	end
	return nil
end

function LockModel.new(): Model
	return { entries = {}, lastToast = {}, celebrateAt = -math.huge }
end

function LockModel.attributeName(featureId: string): string
	return LockModel.config.attributePrefix .. featureId
end

-- Reads the server's attribute value. Returns (locked, requirement); locked is nil when the value says nothing.
--   true                         unlocked
--   false                        locked, no stated requirement
--   5                            locked until Level 5
--   "Level:5" "Rebirth:1" "Tames:20" "Stage:Meadow_05" "Island:Candy"   locked until that
--   any other text               locked, shown as written ("Reach <text> to unlock")
function LockModel.parse(value: any): (boolean?, Requirement?)
	if value == true then
		return false, nil
	elseif value == false then
		return true, nil
	elseif type(value) == "number" then
		return true, { kind = "Level", value = math.floor(value) }
	elseif type(value) == "string" and value ~= "" then
		local kind, rest = string.match(value, "^(%a+):(.+)$")
		if kind and rest then
			local n = tonumber(rest)
			return true, { kind = kind :: string, value = if n then n else rest }
		end
		return true, { kind = "Text", label = value }
	end
	return nil, nil
end

-- Records a feature's state. Returns what the view should do:
--   "lock"      show the padlock
--   "celebrate" it was locked on screen and has just opened: play the unlock
--   "open"      it is open and nothing needs celebrating (first sighting, or it opened too soon after joining)
--   "none"      no change
-- `explicit` (default true): the state was stated by the server attribute, Locks.set or the resolver. false: nothing
-- has said yet and the feature is only locked by default; a lock like that opens quietly, so attributes arriving a
-- few seconds after join never set off a celebration.
function LockModel.set(m: Model, featureId: string, locked: boolean, req: Requirement?, now: number, explicit: boolean?): string
	local stated = explicit ~= false
	local e = m.entries[featureId]
	if e == nil then
		m.entries[featureId] = { locked = locked, req = req, since = now, explicit = stated }
		return if locked then "lock" else "open"
	end
	if e.locked == locked then
		e.req = if locked then req else nil
		if stated and not e.explicit then
			e.explicit, e.since = true, now -- the lock is real from now: the celebration clock starts here
		end
		return "none"
	end
	local wasSince, wasExplicit = e.since, e.explicit
	e.locked, e.req, e.since, e.explicit = locked, if locked then req else nil, now, stated
	if locked then
		return "lock"
	end
	return if wasExplicit and now - wasSince >= LockModel.config.celebrateAfter then "celebrate" else "open"
end

-- The one rule for "is it locked", bound or not (QA pass 4: a feature nothing had bound yet read as open, and the
-- Fusion copies leaked). First match wins: the server attribute, what client code set, what the resolver said, then
-- the default. With no default given a feature is LOCKED: the server pushes Unlock_<featureId> for every feature, so
-- a missing attribute means "not pushed yet", never "open". Returns locked, requirement, explicit.
function LockModel.resolve(attribute: any, manual: { locked: boolean, req: Requirement? }?, resolved: { locked: boolean, req: Requirement? }?, default: boolean?): (boolean, Requirement?, boolean)
	local locked, req = LockModel.parse(attribute)
	if locked ~= nil then
		return locked, req, true
	end
	if manual ~= nil then
		return manual.locked, manual.req, true
	end
	if resolved ~= nil then
		return resolved.locked, resolved.req, true
	end
	return default ~= false, nil, false
end

function LockModel.isLocked(m: Model, featureId: string, default: boolean?): boolean
	local e = m.entries[featureId]
	if e == nil then
		return default == true
	end
	return e.locked
end

function LockModel.requirement(m: Model, featureId: string): Requirement?
	local e = m.entries[featureId]
	return if e then e.req else nil
end

-- When this unlock's celebration may start: unlocks that land together play `celebrateGap` apart.
function LockModel.celebrateDelay(m: Model, now: number): number
	local at = math.max(now, m.celebrateAt + LockModel.config.celebrateGap)
	m.celebrateAt = at
	return at - now
end

-- A tap on a locked feature always shakes; the toast is rate-limited so mashing does not stack it.
function LockModel.tap(m: Model, featureId: string, now: number): { shake: boolean, toast: boolean }
	local last = m.lastToast[featureId]
	local toast = last == nil or now - last >= LockModel.config.tapToastSeconds
	if toast then
		m.lastToast[featureId] = now
	end
	return { shake = true, toast = toast }
end

-- "Level 5", "Rebirth 1", a stage or island name... `names` resolves ids to display names (optional).
function LockModel.what(req: Requirement?, copy: any, names: ((string, any) -> string?)?): string?
	if req == nil then
		return nil
	end
	if req.kind == "Text" then
		return req.label
	end
	local named = if names then names(req.kind, req.value) else nil
	if named then
		return named
	end
	local template = copy.kinds[req.kind]
	if type(template) == "string" then
		-- "{n|tame|tames}" picks the word for the count (the same rule as Copy.plural; this module requires nothing)
		local word = string.gsub(template, "{(%w+)|([^|{}]*)|([^|{}]*)}", function(_name: string, one: string, many: string): string
			return if tonumber(req.value) == 1 then one else many
		end)
		return (string.gsub(word, "{n}", tostring(req.value)))
	end
	return if req.value ~= nil then tostring(req.value) else nil
end

-- Pass 7 locked bubble (mock ui7_mock_locked_*): how far the player is toward a requirement, as have / need, or nil
-- when it is not a count. have: { level, tames, rebirths, stage (highest stage order) }; stageOrder turns a StageId
-- into its order. have is capped at need - 1 so a bar never reads full while the lock is still on.
function LockModel.progress(req: Requirement?, have: { [string]: number }, stageOrder: ((string) -> number?)?): (number?, number?)
	if req == nil then
		return nil, nil
	end
	local need: number? = nil
	local cur: number? = nil
	if req.kind == "Level" then
		need, cur = tonumber(req.value), have.level
	elseif req.kind == "Tames" then
		need, cur = tonumber(req.value), have.tames
	elseif req.kind == "Rebirth" then
		need, cur = tonumber(req.value), have.rebirths
	elseif req.kind == "Stage" then
		need = if type(req.value) == "number" then req.value elseif type(req.value) == "string" and stageOrder then stageOrder(req.value) else nil
		cur = have.stage
	end
	if need == nil or cur == nil or need <= 0 then
		return nil, nil
	end
	return math.clamp(math.floor(cur), 0, math.max(0, need - 1)), need
end

-- "Reach Level 5 to unlock", or plain "Locked" when the server gave no requirement.
function LockModel.text(req: Requirement?, copy: any, names: ((string, any) -> string?)?): string
	local what = LockModel.what(req, copy, names)
	if what == nil or what == "" then
		return copy.locked
	end
	return (string.gsub(copy.reach, "{what}", function(): string
		return what :: string
	end))
end

return LockModel
