--!strict
-- Pending-art filter. A species with no model asset must never reach the world as a grey box, so the
-- spawners ask this module which species are ready and skip the rest. Pure: the caller scans
-- ReplicatedStorage.CreatureModels and hands in the set of model keys that exist, so adding a model to
-- the place is the only step needed to turn a species on (no code or config change).

local ArtReady = {}

export type Creature = { id: string, modelKey: string }

-- present: set of modelKeys that exist as Models under ReplicatedStorage.CreatureModels.
-- Returns:
--   ready     set of creature ids that may spawn
--   missing   sorted creature ids that may not (no model yet)
--   unchecked true when `present` is empty. An empty or absent CreatureModels folder means this place
--             carries no creature art at all (a bare dev place), where excluding everything would stop the
--             game rather than fix it, so every species is allowed (grey boxes, as before) and the caller
--             warns once.
function ArtReady.evaluate(creatures: { Creature }, present: { [string]: boolean }): ({ [string]: boolean }, { string }, boolean)
	local ready: { [string]: boolean } = {}
	local missing: { string } = {}
	local unchecked = next(present) == nil
	for _, c in creatures do
		if unchecked or present[c.modelKey] then
			ready[c.id] = true
		else
			table.insert(missing, c.id)
		end
	end
	table.sort(missing)
	return ready, missing, unchecked
end

-- Ids in `missing` that have not been reported yet; marks them reported. This is how "log it once"
-- stays once however often the scan runs.
function ArtReady.takeUnlogged(missing: { string }, logged: { [string]: boolean }): { string }
	local fresh: { string } = {}
	for _, id in missing do
		if not logged[id] then
			logged[id] = true
			table.insert(fresh, id)
		end
	end
	return fresh
end

-- Stable text key for the missing list, so callers can tell cheaply that the set changed (a model was
-- added or removed) and rebuild their cached roll tables.
function ArtReady.signature(missing: { string }): string
	return table.concat(missing, ",")
end

-- Creatures that are ready, in the original order.
function ArtReady.filter(creatures: { any }, ready: { [string]: boolean }): { any }
	local out = {}
	for _, c in creatures do
		if ready[c.id] then
			table.insert(out, c)
		end
	end
	return out
end

return ArtReady
