--!strict
-- Server equip rules, pure. PetService feeds it the player's pen and equipped list and applies the
-- answer through DataService; nothing here touches Roblox or Data. Lune-tested.

local PetRules = {}

export type Decision = { ok: boolean, code: string, equipped: { string }? }

local MAX_UID_LENGTH = 64

local function indexOf(list: { string }, uid: string): number?
	return table.find(list, uid)
end

-- EquipPet(uid, equip). `inPen` is the set of uids in the player's pen; `total` is the slot count.
--   equip: already equipped is a no-op success; not in the pen is Invalid; no free slot is NoSlot.
--   unequip: never fails for a uid that is in the pen or still on the equipped list (a stale entry
--   must always be removable, otherwise a bad save could pin a slot forever).
function PetRules.decide(equipped: { string }, inPen: { [string]: boolean }, uid: string, equip: boolean, total: number): Decision
	if #uid == 0 or #uid > MAX_UID_LENGTH then
		return { ok = false, code = "Invalid" }
	end
	local at = indexOf(equipped, uid)
	if equip then
		if not inPen[uid] then
			return { ok = false, code = "Invalid" }
		end
		if at then
			return { ok = true, code = "Ok", equipped = table.clone(equipped) }
		end
		if #equipped >= total then
			return { ok = false, code = "NoSlot" }
		end
		local nextList = table.clone(equipped)
		table.insert(nextList, uid)
		return { ok = true, code = "Ok", equipped = nextList }
	end
	if not inPen[uid] and not at then
		return { ok = false, code = "Invalid" }
	end
	local nextList = table.clone(equipped)
	if at then
		table.remove(nextList, at)
	end
	return { ok = true, code = "Ok", equipped = nextList }
end

-- Drops uids that left the pen, duplicates, and anything past `total` slots (a refunded pass, or a
-- save from before slots were counted). Keeps order, so the oldest equips survive a trim.
function PetRules.sanitize(equipped: { string }, inPen: { [string]: boolean }, total: number): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, uid in equipped do
		if inPen[uid] and not seen[uid] and #out < total then
			seen[uid] = true
			table.insert(out, uid)
		end
	end
	return out
end

function PetRules.sameList(a: { string }, b: { string }): boolean
	if #a ~= #b then
		return false
	end
	for i, v in a do
		if b[i] ~= v then
			return false
		end
	end
	return true
end

-- The pen the display should show: equipped pets follow their owner, so they are hidden in the pen
-- (they still count in Data and keep earning; only the display list changes).
function PetRules.penWithoutEquipped(pen: { any }, equipped: { string }): { any }
	if #equipped == 0 then
		return pen
	end
	local hidden: { [string]: boolean } = {}
	for _, uid in equipped do
		hidden[uid] = true
	end
	local out: { any } = {}
	for _, owned in pen do
		if not hidden[owned.uid] then
			table.insert(out, owned)
		end
	end
	return out
end

-- Pets whose level rose between two snapshots (uid -> level). Returned in `after` order via `order`.
function PetRules.levelUps(before: { [string]: number }, after: { [string]: number }, order: { string }): { { uid: string, level: number } }
	local out = {}
	for _, uid in order do
		local a, b = after[uid], before[uid]
		if a and b and a > b then
			table.insert(out, { uid = uid, level = a })
		end
	end
	return out
end

return PetRules
