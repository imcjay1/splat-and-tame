--!strict
-- Rarity ladder. Order matters (index 1 = lowest). Pure data.
--
-- How rarity is decided (agreed with the orchestrator, 10 Dec):
--   * Common to Legendary is a SPECIES property. When a creature spawns on an island, the
--     island picks a rarity with spawnWeight (over the rarities that island has), then a
--     species of that rarity. Players see what they are chasing.
--   * Mythic and Secret are rolled AT TAME TIME on any tag, egg or flock tame: the paint
--     "fights back" and the creature transforms. Chance = 1 / tameOneIn x luck.
--   * Luck multiplies spawnWeight for luckAffected rarities and the Mythic/Secret tame rolls.
--
-- cinematic: id of the client presentation (UI and Blaster build these):
--   "Pop" no camera take-over | "Flash" short zoom | "Reveal" camera pull-in + slow-mo |
--   "Mythic" full 6-8 s sequence | "Secret" full 8-10 s sequence + sky takeover + server banner

export type Rarity = {
	id: string,
	rank: number,
	displayName: string,
	colour: number, -- 0xRRGGBB, UI and paint colour the splat "settles" on
	spawnWeight: number?, -- Common..Legendary
	tameOneIn: number?, -- Mythic, Secret
	luckAffected: boolean,
	hitsToTame: number, -- paint needed at PaintStrength 1 (one hit = 1 paint)
	scale: number, -- model scale vs pack default
	cinematic: string,
	cinematicSeconds: number,
	announce: "None" | "Server", -- server-wide banner
	aura: "None" | "Ring" | "Haze" | "Full" | "Weather",
}

local Rarities: { Rarity } = {
	{ id = "Common", rank = 1, displayName = "Common", colour = 0xC9CED6, spawnWeight = 60, luckAffected = false,
		hitsToTame = 1, scale = 1.0, cinematic = "Pop", cinematicSeconds = 1.0, announce = "None", aura = "None" },
	{ id = "Uncommon", rank = 2, displayName = "Uncommon", colour = 0x5BD46B, spawnWeight = 25, luckAffected = false,
		hitsToTame = 2, scale = 1.0, cinematic = "Pop", cinematicSeconds = 1.2, announce = "None", aura = "None" },
	{ id = "Rare", rank = 3, displayName = "Rare", colour = 0x3DA5FF, spawnWeight = 10, luckAffected = true,
		hitsToTame = 3, scale = 1.1, cinematic = "Pop", cinematicSeconds = 1.5, announce = "None", aura = "None" },
	{ id = "Epic", rank = 4, displayName = "Epic", colour = 0xB45CFF, spawnWeight = 4, luckAffected = true,
		hitsToTame = 4, scale = 1.2, cinematic = "Flash", cinematicSeconds = 2.5, announce = "None", aura = "Ring" },
	{ id = "Legendary", rank = 5, displayName = "Legendary", colour = 0xFFB31A, spawnWeight = 0.8, luckAffected = true,
		hitsToTame = 6, scale = 1.5, cinematic = "Reveal", cinematicSeconds = 4.0, announce = "Server", aura = "Haze" },
	{ id = "Mythic", rank = 6, displayName = "Mythic", colour = 0xFF4FA3, tameOneIn = 5000, luckAffected = true,
		hitsToTame = 8, scale = 2.5, cinematic = "Mythic", cinematicSeconds = 7.0, announce = "Server", aura = "Full" },
	{ id = "Secret", rank = 7, displayName = "Secret", colour = 0x1B1B2F, tameOneIn = 250000, luckAffected = true,
		hitsToTame = 8, scale = 4.0, cinematic = "Secret", cinematicSeconds = 9.0, announce = "Server", aura = "Weather" },
}

return Rarities
