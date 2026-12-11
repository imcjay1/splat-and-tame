--!strict
-- The Player attribute EquippedPets (World.PlayerAttributes.EquippedPets): one string that every
-- client reads to draw a player's pets, so no pet data needs its own remote.
--   "creatureId:rarity:finish:level;creatureId:rarity:finish:level;..."   (max 7 entries, slot order)
-- The server encodes, clients parse. The same file lives byte for byte in src/Client/Pets/PetAttr.luau;
-- tests/pets_logic.spec.luau fails if the copies drift apart. Pure: no requires, no Roblox globals.

local PetAttr = {}

export type Pet = { creatureId: string, rarity: string, finish: string, level: number }

PetAttr.MAX_ENTRIES = 7

function PetAttr.encode(pets: { Pet }): string
	local parts: { string } = {}
	for i, p in pets do
		if i > PetAttr.MAX_ENTRIES then
			break
		end
		table.insert(parts, string.format("%s:%s:%s:%d", p.creatureId, p.rarity, p.finish, math.floor(p.level)))
	end
	return table.concat(parts, ";")
end

-- Tolerant: a malformed entry is dropped, never an error (the string is replicated data).
function PetAttr.parse(text: any): { Pet }
	local out: { Pet } = {}
	if type(text) ~= "string" or text == "" then
		return out
	end
	for _, entry in string.split(text, ";") do
		local id, rarity, finish, level = string.match(entry, "^([%w_]+):([%w_]+):([%w_]+):(%d+)$")
		if id and rarity and finish and level and #out < PetAttr.MAX_ENTRIES then
			table.insert(out, { creatureId = id, rarity = rarity, finish = finish, level = tonumber(level) :: number })
		end
	end
	return out
end

-- Entries that draw the same creature, rarity and finish compare equal; level is ignored so a
-- level-up never rebuilds a model.
function PetAttr.sameLook(a: Pet, b: Pet): boolean
	return a.creatureId == b.creatureId and a.rarity == b.rarity and a.finish == b.finish
end

return PetAttr
