--!strict
-- Pure: which music track plays on each island (Music reads this; the ids for the island tracks stay in
-- UI/Sounds.luau). The hub gets its own track here when `hubId` holds a verified free library id; until then
-- the hub falls back to the meadow track, as before.

local AmbientAudio = {}

-- Island id -> Sounds key.
AmbientAudio.tracks = {
	Home = "musicHub",
	Meadow = "musicMeadow",
	Candy = "musicCandy",
	Crystal = "musicCrystal",
	Storm = "musicStorm",
} :: { [string]: string }

-- Ids for keys Sounds.luau does not carry yet (verified in Studio; "" = none).
AmbientAudio.extraIds = {
	musicHub = "rbxassetid://9038622067", -- APMOfficial "Lakefront Days (Ukulele Version)", 138 s, free library music (search_asset 12 Dec 2026)
} :: { [string]: string }

AmbientAudio.FALLBACK = "musicMeadow"

-- The Sounds key and asset id for an island. `ids` is Sounds.ids. A key with no id anywhere falls back to the
-- meadow track, so the hub is never silent.
function AmbientAudio.trackFor(islandId: string?, ids: { [string]: any }): (string, string?)
	local key = AmbientAudio.tracks[islandId or "Home"] or AmbientAudio.FALLBACK
	local id = ids[key]
	if type(id) ~= "string" or id == "" then
		id = AmbientAudio.extraIds[key]
	end
	if type(id) ~= "string" or id == "" then
		key = AmbientAudio.FALLBACK
		id = ids[key]
	end
	if type(id) ~= "string" or id == "" then
		return key, nil
	end
	return key, id
end

return AmbientAudio
