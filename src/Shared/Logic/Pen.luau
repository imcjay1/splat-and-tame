--!strict
-- Pen rules. Pure. Mutates the pen array it is given (that table is the player's own data).
--
-- Policy "ReplaceWeakest": when the pen is full, a new creature that earns MORE than the weakest
-- one swaps in, and the weakest is auto-released for releaseValueSeconds x its income. Otherwise
-- the new creature itself is auto-released (penFull = true) and the pen is untouched.
-- Protected uids (equipped pets, world spec 5.1) are never the creature that gets replaced.
-- A pen can be over capacity (rebirth resets PenSpace but keeps the pen): then nothing is added,
-- swaps still work, and nothing is ever deleted silently.

export type Owned = { uid: string, creatureId: string, rarity: string, finish: string, tamedAt: number, islandId: string }
export type AddResult = {
	added: boolean, -- the new creature is now in the pen
	penFull: boolean, -- the new creature was NOT kept
	released: Owned?, -- the creature that left the pen (the weakest, or the new one itself)
	releaseCoins: number, -- coins paid for the release (0 when nothing was released)
	becameFull: boolean, -- pen went from below capacity to at/above it with this add
}

local Pen = {}

function Pen.weakestIndex(pen: { Owned }, incomeOf: (Owned) -> number, protected: { [string]: boolean }?): number?
	local idx, best = nil, math.huge
	for i, o in pen do
		local v = incomeOf(o)
		if v < best and not (protected ~= nil and protected[o.uid] == true) then
			idx, best = i, v
		end
	end
	return idx
end

function Pen.add(
	pen: { Owned },
	new: Owned,
	capacity: number,
	incomeOf: (Owned) -> number,
	releaseSeconds: number,
	protected: { [string]: boolean }?
): AddResult
	if #pen < capacity then
		table.insert(pen, new)
		return { added = true, penFull = false, released = nil, releaseCoins = 0, becameFull = #pen >= capacity }
	end
	local wi = Pen.weakestIndex(pen, incomeOf, protected)
	if wi ~= nil then
		local weakest = pen[wi]
		local weakestIncome = incomeOf(weakest)
		if incomeOf(new) > weakestIncome then
			pen[wi] = new
			return { added = true, penFull = false, released = weakest, releaseCoins = math.floor(weakestIncome * releaseSeconds), becameFull = false }
		end
	end
	return { added = false, penFull = true, released = new, releaseCoins = math.floor(incomeOf(new) * releaseSeconds), becameFull = false }
end

function Pen.remove(pen: { Owned }, uid: string): Owned?
	for i, o in pen do
		if o.uid == uid then
			table.remove(pen, i)
			return o
		end
	end
	return nil
end

return Pen
