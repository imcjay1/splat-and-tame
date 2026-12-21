--!strict
-- Fuse tab view-model (design section 3, "Copies and fusion"). Pure: Config and Design4 come in through the same
-- Deps as PetsModel. Says for one pet which of the three actions (Star, Shiny, Gold) exist, what they cost in copies
-- and coins, what the player has (own copies, plus other same-rarity species at 3 for 1 when Substitute is on) and
-- why an action is not possible. The server (FusePet) decides; this decides what the buttons look like.

local FuseModel = {}

FuseModel.ACTIONS = { "Star", "Shiny", "Gold" }
FuseModel.FEATURE = { Star = "Fusion", Shiny = "MakeShiny", Gold = "MakeGold" }

export type Action = {
	action: string,
	featureId: string,
	possible: boolean, -- false: not for this pet at all (reason says why)
	reason: string?, -- "MaxStars" | "AlreadyShiny" | "AlreadyGold" | "NeedShiny" | "NeedStars"
	need: number, -- copies the action spends
	haveOwn: number,
	haveSub: number, -- other same-rarity species' copies counted at the ratio (0 when substitute is off)
	have: number,
	coins: number,
	enoughCopies: boolean,
	enoughCoins: boolean,
	ready: boolean, -- possible, enough copies and coins (the lock is checked by the runtime)
	result: { star: number, look: string?, power: number }, -- what the pet becomes
}

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Copies of OTHER species of this rarity, counted at substituteRatio to 1 per species (rounded down per species,
-- as Logic/PetMath.planFuse spends them).
function FuseModel.substituteCopies(state: any, deps: any, creatureId: string, rarity: string): number
	local ratio = math.max(1, math.floor(num(deps.power.substituteRatio, 3)))
	local units = 0
	for id, n in state.copies or {} do
		local def = deps.creatureById[id]
		if id ~= creatureId and def and def.rarity == rarity then
			units += math.floor(math.max(0, math.floor(num(n, 0))) / ratio)
		end
	end
	return units
end

local function resultPower(card: any, deps: any, finish: string, star: number): number
	return deps.D4.petPower(deps.power, deps.variants, {
		rarity = card.rarity, finish = finish, petLevel = card.level, star = star, islandId = card.islandId, stageIndex = card.stageIndex, tier = card.tier,
	})
end

function FuseModel.action(card: any, state: any, deps: any, action: string, substitute: boolean, coins: number): Action
	local cfg, D4 = deps.power, deps.D4
	local shiny, gold = deps.shinyFinishId, deps.goldFinishId
	local reason: string? = nil
	local finishAfter, starAfter = card.finish, card.star
	if action == "Star" then
		if card.star >= cfg.maxStar then
			reason = "MaxStars"
		end
		starAfter = math.min(cfg.maxStar, card.star + 1)
	elseif action == "Shiny" then
		if card.finish == shiny then
			reason = "AlreadyShiny"
		elseif card.finish ~= "None" then
			reason = "AlreadyGold"
		end
		finishAfter = shiny
	else
		if card.finish ~= shiny and card.finish ~= "None" then
			reason = "AlreadyGold"
		elseif card.finish ~= shiny then
			reason = "NeedShiny"
		elseif card.star < cfg.goldMinStar then
			reason = "NeedStars"
		end
		finishAfter = gold
	end
	local need = D4.fuseCopies(cfg, action, card.rarity, card.star)
	if need == nil then
		-- Design4 has no price for an impossible action; show the price it would have so the target is visible
		need = if action == "Gold" then cfg.goldCopies[card.rarity] or 0 elseif action == "Star" then 0 else cfg.shinyCopies[card.rarity] or 0
	end
	local haveOwn = math.max(0, math.floor(num((state.copies or {})[card.creatureId], 0)))
	local haveSub = if substitute then FuseModel.substituteCopies(state, deps, card.creatureId, card.rarity) else 0
	local discount = if deps.tree then math.max(0, num(deps.tree.FuseDiscount, 0)) else 0
	local price = math.max(1, math.floor(D4.fuseCost(cfg, action, card.rarity, card.star, card.incomeScale) * (1 - math.clamp(discount, 0, 0.5)) + 0.5))
	local possible = reason == nil
	local have = haveOwn + haveSub
	local enoughCopies = have >= (need :: number)
	local enoughCoins = num(coins, 0) >= price
	local look = if finishAfter == shiny then "Shiny" elseif finishAfter == gold then "Gold" else card.look
	return {
		action = action, featureId = FuseModel.FEATURE[action], possible = possible, reason = reason,
		need = need :: number, haveOwn = haveOwn, haveSub = haveSub, have = have, coins = price,
		enoughCopies = enoughCopies, enoughCoins = enoughCoins, ready = possible and enoughCopies and enoughCoins,
		result = { star = starAfter, look = look, power = if possible then resultPower(card, deps, finishAfter, starAfter) else card.power },
	}
end

function FuseModel.actions(card: any, state: any, deps: any, substitute: boolean, coins: number): { Action }
	local out: { Action } = {}
	for _, a in FuseModel.ACTIONS do
		table.insert(out, FuseModel.action(card, state, deps, a, substitute, coins))
	end
	return out
end

-- The action a pet card's copies meter tracks: the first one still possible (Star, then Shiny, then Gold). nil when
-- the pet is finished (5 stars and Gold).
function FuseModel.primary(card: any, state: any, deps: any): Action?
	for _, a in FuseModel.ACTIONS do
		local act = FuseModel.action(card, state, deps, a, false, math.huge)
		if act.possible then
			return act
		end
	end
	return nil
end

-- Copies the toast and Index show for a species: have / need of the next action on the strongest owned pet of that
-- species, or the first star of that rarity when none is in the pen. nil need = nothing left to fuse.
function FuseModel.speciesNeed(cards: { any }, state: any, deps: any, creatureId: string, rarity: string): (number, number?)
	local have = math.max(0, math.floor(num((state.copies or {})[creatureId], 0)))
	local best: any = nil
	for _, c in cards do
		if c.creatureId == creatureId and (best == nil or c.power > best.power) then
			best = c
		end
	end
	if best == nil then
		local row = deps.power.starCopies[rarity]
		return have, if row then row[1] else nil
	end
	local p = FuseModel.primary(best, state, deps)
	return have, if p then p.need else nil
end

-- LayoutOrder of the Fuse tab's rows (QA ui7 M5: the main button above the fold). Tablet and PC: the chosen pet,
-- its actions, then the picker. Phone: the first action, the chosen pet, the other actions, then the picker.
function FuseModel.rowOrder(form: string?): { head: number, firstAction: number, restActions: number, pickTitle: number, picker: number }
	if form == nil or form == "phone" then
		return { firstAction = 1, head = 2, restActions = 2, pickTitle = 20, picker = 21 }
	end
	return { head = 1, firstAction = 2, restActions = 1, pickTitle = 20, picker = 21 }
end

-- The fuse ladder (UI polish 8, section 3): Add star, then Make Shiny, then Make Gold, as three steps in the detail
-- card. Each step's state: "done" (nothing left on that step: 5 stars, already Shiny or Gold), "open" (possible
-- now), "later" (needs an earlier step first: Shiny before Gold, or more stars) or "locked" (the feature's gate is
-- still closed; isLocked(featureId) is Locks). Pure.
export type Step = { action: string, featureId: string, state: string }
function FuseModel.ladder(actions: { Action }, isLocked: (string) -> boolean): { Step }
	local out: { Step } = {}
	for _, a in actions do
		local state: string
		if isLocked(a.featureId) then
			state = "locked"
		elseif a.possible then
			state = "open"
		elseif a.reason == "MaxStars" or a.reason == "AlreadyShiny" or (a.reason == "AlreadyGold") then
			state = "done"
		else
			state = "later"
		end
		table.insert(out, { action = a.action, featureId = a.featureId, state = state })
	end
	return out
end

-- Which step the card shows: the player's pick unless that step is done (a later or locked pick shows what it needs),
-- else the first step that is ready to fuse, else the first open step, else the first locked one (it names its gate),
-- else nil (every step done).
function FuseModel.pickStep(steps: { Step }, actions: { Action }, preferred: string?): string?
	local byAction: { [string]: Action } = {}
	for _, a in actions do
		byAction[a.action] = a
	end
	for _, st in steps do
		if st.action == preferred and st.state ~= "done" then
			return st.action
		end
	end
	for _, st in steps do
		local a = byAction[st.action]
		if st.state == "open" and a and a.ready then
			return st.action
		end
	end
	for _, st in steps do
		if st.state == "open" then
			return st.action
		end
	end
	for _, st in steps do
		if st.state == "locked" then
			return st.action
		end
	end
	return nil
end

return FuseModel
