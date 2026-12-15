--!strict
-- Pets just hatched and not looked at yet (pass 9): their tile on the Pets page wears NEW until the player selects
-- it. Pure, a session store: kept for this session only (nothing is saved; a rejoin starts clean). The hatch marks,
-- the Pets page reads and clears.

local NewPets = {}

local marked: { [string]: number } = {} -- uid -> order it was marked in
local counter = 0
local listeners: { () -> () } = {}

local function changed()
	for _, fn in listeners do
		pcall(fn)
	end
end

function NewPets.mark(uids: { string })
	local any = false
	for _, uid in uids do
		if type(uid) == "string" and marked[uid] == nil then
			counter += 1
			marked[uid] = counter
			any = true
		end
	end
	if any then
		changed()
	end
end

function NewPets.isNew(uid: string?): boolean
	return uid ~= nil and marked[uid] ~= nil
end

-- The player looked at it (selected it on the Pets page). True when it was new.
function NewPets.seen(uid: string?): boolean
	if uid ~= nil and marked[uid] ~= nil then
		marked[uid] = nil
		changed()
		return true
	end
	return false
end

-- Drops uids that are no longer in the pen (released or swapped out), so the count stays honest.
function NewPets.keepOnly(present: { [string]: boolean })
	local any = false
	for uid in marked do
		if not present[uid] then
			marked[uid] = nil
			any = true
		end
	end
	if any then
		changed()
	end
end

function NewPets.count(): number
	local n = 0
	for _ in marked do
		n += 1
	end
	return n
end

function NewPets.onChanged(fn: () -> ())
	table.insert(listeners, fn)
end

function NewPets.reset()
	table.clear(marked)
	counter = 0
end

return NewPets
