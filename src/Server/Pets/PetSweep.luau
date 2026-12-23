--!strict
-- "Fuse all" and "Level all": one press does every pet in the pen, as far as the copies, the XP and the coins go
-- (Cameron, 23 Dec: "pressed and confirmed like 100x ... it should do the entire inventory in 1 clean sweep"). Pure: the
-- order the pets are taken in and the loop; PetService passes the single-pet rules in, so a sweep can do nothing that
-- pressing the buttons one at a time could not. Lune-tested (tests/pets_sweep.spec.luau).

local PetSweep = {}

PetSweep.OPS = { FuseAll = true, LevelAll = true } :: { [string]: boolean }
PetSweep.MAX_STEPS = 4000 -- a full pen of pets taken from nothing to the top is well under this

export type Pet = { uid: string, power: number, equipped: boolean }
export type Step = { ok: boolean, code: string, cost: number, amount: number? } -- amount: levels in one step
export type Out = {
	steps: number, -- fusions, or levels, done
	pets: number, -- different pets that gained something
	spent: number,
	short: boolean, -- some pet could have gone further with more coins
	touched: { [string]: boolean },
}

-- The team first, then the strongest, so coins and shared copies go where the player feels them.
function PetSweep.order(pets: { Pet }): { string }
	local list = table.clone(pets)
	table.sort(list, function(a, b)
		if a.equipped ~= b.equipped then
			return a.equipped
		end
		if a.power ~= b.power then
			return a.power > b.power
		end
		return a.uid < b.uid
	end)
	local out: { string } = {}
	for _, p in list do
		table.insert(out, p.uid)
	end
	return out
end

-- Runs every try in `tries` on a pet again and again until none of them does anything, then moves to the next pet.
-- A pet that is short of coins never stops the sweep: a cheaper one after it may still go.
function PetSweep.run(uids: { string }, tries: { (string) -> Step }): Out
	local out: Out = { steps = 0, pets = 0, spent = 0, short = false, touched = {} }
	local budget = PetSweep.MAX_STEPS
	for _, uid in uids do
		local again = true
		while again and budget > 0 do
			again = false
			for _, try in tries do
				local r = try(uid)
				budget -= 1
				if r.ok then
					again = true
					out.steps += r.amount or 1
					out.spent += r.cost
					if not out.touched[uid] then
						out.touched[uid] = true
						out.pets += 1
					end
				elseif r.code == "NotEnoughCoins" then
					out.short = true
				end
			end
		end
	end
	return out
end

return PetSweep
