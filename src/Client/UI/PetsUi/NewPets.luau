--!strict
-- Pets just hatched and not looked at yet (pass 9): their tile on the Pets page wears NEW until the player taps it.
-- Pure. The saved list is the server's (PlayerData.hatch.newUids, fed in with sync); a tap hides the tag at once
-- (seen) and the caller tells the server (HatchSeen), so the tag stays gone across rejoins. mark() is the hatch's
-- own note for the moment before the state patch arrives.

local NewPets = {}

local server: { [string]: boolean } = {} -- the saved list, as last synced
local optimistic: { [string]: boolean } = {} -- marked by a hatch here, not in the saved list yet
local hidden: { [string]: boolean } = {} -- tapped here; the saved list may still have it until the patch lands
local listeners: { () -> () } = {}

local function changed()
	for _, fn in listeners do
		pcall(fn)
	end
end

function NewPets.isNew(uid: string?): boolean
	return uid ~= nil and (server[uid] == true or optimistic[uid] == true) and not hidden[uid]
end

function NewPets.mark(uids: { string })
	local any = false
	for _, uid in uids do
		if type(uid) == "string" and not optimistic[uid] and not server[uid] then
			optimistic[uid] = true
			any = true
		end
	end
	if any then
		changed()
	end
end

-- The server's saved list (state.hatch.newUids).
function NewPets.sync(uids: { string }?)
	if type(uids) ~= "table" then
		return
	end
	table.clear(server)
	for _, u in uids do
		if type(u) == "string" then
			server[u] = true
			optimistic[u] = nil -- the server has it now
		end
	end
	for u in hidden do
		if not server[u] then
			hidden[u] = nil -- the server dropped it too
		end
	end
end

-- The player looked at it (tapped it on the Pets page). True when it was new: the caller then sends HatchSeen.
function NewPets.seen(uid: string?): boolean
	if uid ~= nil and NewPets.isNew(uid) then
		optimistic[uid] = nil
		if server[uid] then
			hidden[uid] = true
		end
		changed()
		return true
	end
	return false
end

-- Drops uids that are no longer in the pen (released or swapped out), so the count stays honest.
function NewPets.keepOnly(present: { [string]: boolean })
	for uid in optimistic do
		if not present[uid] then
			optimistic[uid] = nil
		end
	end
end

function NewPets.count(): number
	local n = 0
	for u in server do
		if NewPets.isNew(u) then
			n += 1
		end
	end
	for u in optimistic do
		if not server[u] and NewPets.isNew(u) then
			n += 1
		end
	end
	return n
end

function NewPets.onChanged(fn: () -> ())
	table.insert(listeners, fn)
end

function NewPets.reset()
	table.clear(server)
	table.clear(optimistic)
	table.clear(hidden)
end

return NewPets
