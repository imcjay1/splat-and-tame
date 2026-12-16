--!strict
-- Pets panel multi-select (pass 10, Cameron 16 Dec: "you should be able to multi select to delete or fuse or upgrade").
-- Pure: the selection and what each bulk action may do with it. The server (BatchPets, LockPet) is the authority and
-- clears every pet again; this only makes the buttons honest: protected pets are never offered for Release, Fuse
-- says what is missing, Level up shows its total cost. Cards come from PetsModel (uid, equipped, atCap, xpReady,
-- upgradeCost); the favourite list is state.pets.locked.

local MultiSelect = {}

export type Sel = { on: boolean, set: { [string]: boolean } }

function MultiSelect.new(): Sel
	return { on = false, set = {} }
end

function MultiSelect.enter(sel: Sel)
	sel.on = true
end

-- Leaving the mode drops the selection.
function MultiSelect.exit(sel: Sel)
	sel.on = false
	table.clear(sel.set)
end

function MultiSelect.has(sel: Sel, uid: string): boolean
	return sel.set[uid] == true
end

-- Flips one pet; true when it is selected afterwards.
function MultiSelect.toggle(sel: Sel, uid: string): boolean
	if sel.set[uid] then
		sel.set[uid] = nil
		return false
	end
	sel.set[uid] = true
	return true
end

-- Select all: exactly the pets in `uids` (the list the grid shows after Sort and Show, so a filter limits it). It adds
-- to what is already selected only inside that list; pets outside the filter stay as they were.
function MultiSelect.selectAll(sel: Sel, uids: { string })
	for _, uid in uids do
		sel.set[uid] = true
	end
end

function MultiSelect.clear(sel: Sel)
	table.clear(sel.set)
end

function MultiSelect.count(sel: Sel): number
	local n = 0
	for _ in sel.set do
		n += 1
	end
	return n
end

-- Pets sold, fused or renamed elsewhere drop out of the selection.
function MultiSelect.prune(sel: Sel, present: { [string]: boolean })
	for uid in sel.set do
		if not present[uid] then
			sel.set[uid] = nil
		end
	end
end

-- True when every pet in `uids` is selected (the Select all button reads "all selected" and does nothing more).
function MultiSelect.allSelected(sel: Sel, uids: { string }): boolean
	if #uids == 0 then
		return false
	end
	for _, uid in uids do
		if not sel.set[uid] then
			return false
		end
	end
	return true
end

export type CardLike = {
	uid: string, equipped: boolean, atCap: boolean, xpReady: boolean, upgradeCost: number,
}

function MultiSelect.favouriteSet(list: { string }?): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, uid in list or {} do
		set[uid] = true
	end
	return set
end

-- Why a pet cannot be released: "Equipped" or "Favourite"; nil when it can.
function MultiSelect.protectedReason(card: CardLike, favourite: { [string]: boolean }): string?
	if card.equipped then
		return "Equipped"
	elseif favourite[card.uid] then
		return "Favourite"
	end
	return nil
end

-- The selected cards in `cards` order (the grid's order), so a batch always goes strongest-first when the grid is
-- sorted by power.
function MultiSelect.selected(sel: Sel, cards: { any }): { any }
	local out: { any } = {}
	for _, c in cards do
		if sel.set[c.uid] then
			table.insert(out, c)
		end
	end
	return out
end

export type ReleasePlan = { uids: { string }, protectedEquipped: number, protectedFavourite: number }

-- Release: protected pets are dropped from the list and counted, never sent.
function MultiSelect.releasePlan(selected: { CardLike }, favourite: { [string]: boolean }): ReleasePlan
	local plan: ReleasePlan = { uids = {}, protectedEquipped = 0, protectedFavourite = 0 }
	for _, c in selected do
		local why = MultiSelect.protectedReason(c, favourite)
		if why == "Equipped" then
			plan.protectedEquipped += 1
		elseif why == "Favourite" then
			plan.protectedFavourite += 1
		else
			table.insert(plan.uids, c.uid)
		end
	end
	return plan
end

export type UpgradePlan = { uids: { string }, cost: number, skippedCap: number, skippedXp: number, skippedCoins: number }

-- Level up all: one level each for every pet that is below its cap and has the XP, in order, as far as the coins
-- go (the server stops at the first pet it cannot pay, so the plan stops there too). cost is the total.
function MultiSelect.upgradePlan(selected: { CardLike }, coins: number): UpgradePlan
	local plan: UpgradePlan = { uids = {}, cost = 0, skippedCap = 0, skippedXp = 0, skippedCoins = 0 }
	local broke = false
	for _, c in selected do
		if c.atCap then
			plan.skippedCap += 1
		elseif not c.xpReady then
			plan.skippedXp += 1
		elseif broke or plan.cost + c.upgradeCost > coins then
			broke = true
			plan.skippedCoins += 1
		else
			table.insert(plan.uids, c.uid)
			plan.cost += c.upgradeCost
		end
	end
	return plan
end

export type FuseRow = {
	uid: string, creatureId: string,
	action: string?, -- the pet's next fuse action (FuseModel.primary): Star | Shiny | Gold; nil = nothing left to fuse
	need: number, -- copies it spends
	have: number, -- copies the player has for it (own, plus substitutes when that switch is on)
	coins: number,
}
export type FusePlan = {
	groups: { [string]: { string } }, -- action -> uids, each group one BatchPets call
	n: number, total: number,
	doneCoins: number,
	short: { nothing: number, copies: number, coins: number }, -- pets left out and why
	valid: boolean, -- every selected pet can be fused
}

-- Fuse: the existing rules per pet (copies of its species, coins), applied in order against one shared pool of copies
-- per species, so two pets of one species cannot both spend the same copies.
function MultiSelect.fusePlan(rows: { FuseRow }, coins: number): FusePlan
	local plan: FusePlan = { groups = {}, n = 0, total = #rows, doneCoins = 0, short = { nothing = 0, copies = 0, coins = 0 }, valid = false }
	local pool: { [string]: number } = {}
	local purse = coins
	for _, row in rows do
		local left = pool[row.creatureId]
		if left == nil then
			left = row.have
		end
		if row.action == nil then
			plan.short.nothing += 1
		elseif left < row.need then
			plan.short.copies += 1
			pool[row.creatureId] = left
		elseif purse < row.coins then
			plan.short.coins += 1
			pool[row.creatureId] = left
		else
			pool[row.creatureId] = left - row.need
			purse -= row.coins
			plan.doneCoins += row.coins
			plan.n += 1
			local g = plan.groups[row.action]
			if not g then
				g = {}
				plan.groups[row.action] = g
			end
			table.insert(g, row.uid)
		end
	end
	plan.valid = plan.total > 0 and plan.n == plan.total
	return plan
end

export type EquipPlan = { equip: number, unequip: number }

-- Equip best / Unequip over the selection: how many of each would happen (free slots limit Equip).
function MultiSelect.equipPlan(selected: { CardLike }, freeSlots: number): EquipPlan
	local out, inn = 0, 0
	for _, c in selected do
		if c.equipped then
			out += 1
		else
			inn += 1
		end
	end
	return { equip = math.min(inn, math.max(0, freeSlots)), unequip = out }
end

return MultiSelect
