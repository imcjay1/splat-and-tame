--!strict
-- What a finished tame turns into. Pure: the Rolls functions are injected so Lune tests can
-- use fakes and the runtime passes ReplicatedStorage.Shared.Logic.Rolls.

local TameLogic = {}

export type Deps = {
	rarities: { any },
	creatures: { any },
	finishes: { any },
	rollTameUpgrade: (rarities: { any }, luck: number, rng: () -> number) -> string?,
	pickRareSpecies: (creatures: { any }, rarity: string, rng: () -> number) -> string?,
	rollFinish: (finishes: { any }, luck: number, rng: () -> number) -> string,
	oddsOneIn: (rarities: { any }, rarity: string, available: { string }, luck: number) -> number,
}

export type Input = {
	speciesId: string,
	speciesRarity: string,
	available: { string }, -- rarities the island has
	luck: number,
	finishLuckMultiplier: number, -- 1, or the flock bonus
	rng: () -> number,
	noUpgrade: boolean?, -- Alpha: the tame is guaranteed to be the species shot, so no Mythic or Secret roll
}

export type Plan = { creatureId: string, rarity: string, finish: string, oddsOneIn: number, upgraded: boolean }

-- The paint "fights back": Mythic or Secret may replace the species at tame time.
function TameLogic.resolve(d: Deps, i: Input): Plan
	local upgrade = if i.noUpgrade then nil else d.rollTameUpgrade(d.rarities, i.luck, i.rng)
	local creatureId, rarity = i.speciesId, i.speciesRarity
	local pick = if upgrade ~= nil then d.pickRareSpecies(d.creatures, upgrade, i.rng) else nil
	if pick ~= nil then
		creatureId = pick
		rarity = upgrade :: string
	end
	local finish = d.rollFinish(d.finishes, i.luck * i.finishLuckMultiplier, i.rng)
	local odds = d.oddsOneIn(d.rarities, rarity, i.available, i.luck)
	return {
		creatureId = creatureId,
		rarity = rarity,
		finish = finish,
		oddsOneIn = math.max(1, math.floor(odds + 0.5)),
		upgraded = pick ~= nil,
	}
end

-- Which model the reveal shows: the rolled Mythic or Secret species when it was rolled and its
-- template exists, otherwise the model the player shot (a missing template never blocks a tame).
function TameLogic.chooseRevealModel(upgraded: boolean, rolledId: string, shotId: string, templateExists: boolean): string
	if upgraded and rolledId ~= shotId and templateExists then
		return "Rolled"
	end
	return "Shot"
end

-- Studio dev hook: replace the rolled plan with a chosen Mythic or Secret species. Anything else
-- (unknown id, a lower rarity) leaves the plan untouched. oddsFn(rarity) gives the banner odds.
function TameLogic.applyForced(plan: Plan, forcedId: string?, creatures: { any }, oddsFn: (string) -> number): Plan
	if not forcedId then
		return plan
	end
	for _, c in creatures do
		if c.id == forcedId and (c.rarity == "Mythic" or c.rarity == "Secret") then
			return {
				creatureId = c.id,
				rarity = c.rarity,
				finish = plan.finish,
				oddsOneIn = math.max(1, math.floor(oddsFn(c.rarity) + 0.5)),
				upgraded = true,
			}
		end
	end
	return plan
end

return TameLogic
