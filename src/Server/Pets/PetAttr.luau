--!strict
-- The Player attribute EquippedPets (World.PlayerAttributes.EquippedPets): one string that every
-- client reads to draw a player's pets, so no pet data needs its own remote.
--   "creatureId:rarity:finish:level:star:uid;..."   (max 7 entries, slot order)
-- Pass 4 added the 5th and 6th fields. star (0..5) drives the star pips and the fuse tier; uid is the
-- owned creature's CreatureUid, so a PetShotFx or a PetFused toast can be matched to the follower.
-- The parser still reads the old 4-field form ("creatureId:rarity:finish:level": star 0, uid "").
-- The server encodes, clients parse. The client keeps its own copy of this file
-- (src/Client/Pets/PetAttr.luau); tests/pets_logic.spec.luau fails if an updated copy drifts from
-- this one. Pure: no requires, no Roblox globals.

local PetAttr = {}

export type Pet = { creatureId: string, rarity: string, finish: string, level: number, star: number?, uid: string? }

PetAttr.MAX_ENTRIES = 7
PetAttr.MAX_STAR = 5

-- A uid goes into the string only when it cannot break the format (":" and ";" are the separators).
local function safeUid(uid: any): string
	if type(uid) == "string" and #uid <= 64 and string.match(uid, "^[%w_%-]+$") then
		return uid
	end
	return ""
end

local function cleanStar(star: any): number
	if type(star) ~= "number" or star ~= star then
		return 0
	end
	return math.clamp(math.floor(star), 0, PetAttr.MAX_STAR)
end

function PetAttr.encode(pets: { Pet }): string
	local parts: { string } = {}
	for i, p in pets do
		if i > PetAttr.MAX_ENTRIES then
			break
		end
		table.insert(parts, string.format("%s:%s:%s:%d:%d:%s", p.creatureId, p.rarity, p.finish, math.floor(p.level), cleanStar(p.star), safeUid(p.uid)))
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
		local id, rarity, finish, level, rest = string.match(entry, "^([%w_]+):([%w_]+):([%w_]+):(%d+)(.*)$")
		if id and rarity and finish and level and #out < PetAttr.MAX_ENTRIES then
			local star, uid = 0, ""
			local ok = rest == ""
			if not ok then
				local s, u = string.match(rest :: string, "^:(%d+):([%w_%-]*)$")
				if s then
					ok, star, uid = true, cleanStar(tonumber(s)), u :: string
				else
					s = string.match(rest :: string, "^:(%d+)$")
					if s then
						ok, star = true, cleanStar(tonumber(s))
					end
				end
			end
			if ok then
				table.insert(out, { creatureId = id, rarity = rarity, finish = finish, level = tonumber(level) :: number, star = star, uid = uid })
			end
		end
	end
	return out
end

-- Entries that draw the same creature, rarity and finish compare equal; level is ignored so a
-- level-up never rebuilds a model. Stars are compared separately (sameTier) because only a change
-- of fuse tier changes the model.
function PetAttr.sameLook(a: Pet, b: Pet): boolean
	return a.creatureId == b.creatureId and a.rarity == b.rarity and a.finish == b.finish
end

function PetAttr.sameStar(a: Pet, b: Pet): boolean
	return (a.star or 0) == (b.star or 0)
end

return PetAttr
