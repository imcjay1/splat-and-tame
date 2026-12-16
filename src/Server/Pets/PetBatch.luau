--!strict
-- Pass 10 Pets panel multi-select: the pure checks behind the BatchPets remote. A batch is a list of pet uids and one
-- operation; every uid is cleared on its own, so one bad uid never sinks the rest. Pure (no requires, no Roblox
-- globals): Lune tests load it by path (tests/pets_batch.spec.luau). The server stays the authority: the client's own
-- protected-pet filter (PetsUi/MultiSelect) is only there so the buttons tell the truth.

local PetBatch = {}

PetBatch.MAX = 50 -- uids per call: more than a pen holds on any screen the player can select at once
PetBatch.OPS = { Release = true, Fuse = true, Upgrade = true, Equip = true, Unequip = true, Favourite = true, Unfavourite = true } :: { [string]: boolean }
PetBatch.FUSE_ACTIONS = { Star = true, Shiny = true, Gold = true } :: { [string]: boolean }

-- The uids as a clean list: a table of 1..MAX distinct strings of at most 64 characters. nil, "Invalid" otherwise.
function PetBatch.clean(uids: any): ({ string }?, string?)
	if type(uids) ~= "table" then
		return nil, "Invalid"
	end
	local list: { string } = {}
	local seen: { [string]: boolean } = {}
	local n = 0
	for k, uid in uids do
		n += 1
		if type(k) ~= "number" or n > PetBatch.MAX or type(uid) ~= "string" or uid == "" or #uid > 64 then
			return nil, "Invalid"
		end
		if not seen[uid] then
			seen[uid] = true
			table.insert(list, uid)
		end
	end
	if #list == 0 then
		return nil, "Invalid"
	end
	return list, nil
end

-- Which uids may go through `op`, and why the rest may not: { [uid]: code }. Codes: Invalid (not in the pen),
-- Equipped (Release or Equip on an equipped pet), Favourite (Release on a locked pet), NotEquipped (Unequip).
function PetBatch.classify(op: string, uids: { string }, owned: { [string]: boolean }, equipped: { [string]: boolean }, favourite: { [string]: boolean }): ({ string }, { [string]: string })
	local ok: { string } = {}
	local skipped: { [string]: string } = {}
	for _, uid in uids do
		if not owned[uid] then
			skipped[uid] = "Invalid"
		elseif op == "Release" and equipped[uid] then
			skipped[uid] = "Equipped"
		elseif op == "Release" and favourite[uid] then
			skipped[uid] = "Favourite"
		elseif op == "Equip" and equipped[uid] then
			skipped[uid] = "Equipped"
		elseif op == "Unequip" and not equipped[uid] then
			skipped[uid] = "NotEquipped"
		else
			table.insert(ok, uid)
		end
	end
	return ok, skipped
end

-- The equipped list after Unequip: the current list without the cleared uids, order kept.
function PetBatch.without(current: { string }, remove: { string }): { string }
	local gone: { [string]: boolean } = {}
	for _, uid in remove do
		gone[uid] = true
	end
	local out: { string } = {}
	for _, uid in current do
		if not gone[uid] then
			table.insert(out, uid)
		end
	end
	return out
end

return PetBatch
