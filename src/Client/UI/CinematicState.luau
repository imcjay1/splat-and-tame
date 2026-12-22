--!strict
-- Who owns the screen and which animals are being revealed right now. Cinematics writes it; the pet popups and the world
-- effects read it, so nothing has to require Cinematics to know when to wait. Pure, no requires.

local CinematicState = {}

local claimed: { [string]: number } = {} -- pet uid and wild uid -> how many claims
local waiting: { [string]: number } = {} -- pet uid -> popups that want to follow this animal's reveal
local onStage = false

-- A reveal for this pet is queued or playing. wildUid: the caught creature's own uid.
function CinematicState.claim(uid: string, wildUid: any)
	claimed[uid] = (claimed[uid] or 0) + 1
	if type(wildUid) == "string" then
		claimed[wildUid] = (claimed[wildUid] or 0) + 1
	end
end

function CinematicState.release(uid: string, wildUid: any)
	for _, id in { uid, wildUid } do
		if type(id) == "string" and claimed[id] then
			claimed[id] = if claimed[id] > 1 then claimed[id] - 1 else nil :: any
		end
	end
end

function CinematicState.covers(uid: any): boolean
	return type(uid) == "string" and claimed[uid] ~= nil
end

-- True while a Legendary or better has the whole screen.
function CinematicState.setStage(on: boolean)
	onStage = on
end
function CinematicState.stage(): boolean
	return onStage
end

-- os.clock() at which the moment on now began to leave (its own end or Skip), nil before that. The world effects fold
-- away by it, so a skip ends them together with the card.
local leftAt: number? = nil
function CinematicState.setLeft(at: number?)
	leftAt = at
end
function CinematicState.left(): number?
	return leftAt
end

-- cine1 (Cameron, 22 Dec: "it doesnt turn rainbow in the animation, it waits until after"): the reveal itself turned
-- this pet Gold, Rainbow or Cosmic, so the luck popup above it afterwards would only say it twice.
local tierDone: { [string]: boolean } = {}
local tierOrder: { string } = {}
function CinematicState.showTier(uid: string)
	if not tierDone[uid] then
		tierDone[uid] = true
		table.insert(tierOrder, uid)
		if #tierOrder > 32 then
			tierDone[table.remove(tierOrder, 1) :: string] = nil
		end
	end
end
function CinematicState.tierShown(uid: any): boolean
	return type(uid) == "string" and tierDone[uid] == true
end

function CinematicState.wait(uid: string, on: boolean)
	local n = (waiting[uid] or 0) + (if on then 1 else -1)
	waiting[uid] = if n > 0 then n else nil :: any
end
-- Something wants to play on this animal straight after its reveal: it should stay instead of leaping away.
function CinematicState.wanted(uid: string): boolean
	return waiting[uid] ~= nil
end

return CinematicState
