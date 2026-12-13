--!strict
-- Rarity ladder. Order matters (index 1 = lowest). Pure data.
--
-- How rarity is decided (agreed with the orchestrator, 10 Dec):
--   * Common to Legendary is a SPECIES property. When a creature spawns on an island, the
--     island picks a rarity with spawnWeight (over the rarities that island has), then a
--     species of that rarity. Players see what they are chasing.
--   * Mythic and Secret are rolled AT TAME TIME on a tag, egg or flock tame: the paint
--     "fights back" and the creature transforms.
--   * Pass 4 (docs/pass4_design.md section 2): WHERE decides the odds. Config.RarityTables holds, per island and
--     band of 5 stages, the spawn weights, the ceiling (the best rarity that band can ever give) and the Mythic
--     and Secret odds (never in early Puffmeadow, 1 in 1,000 and 1 in 50,000 at the Thunderhead summit).
--     Logic/Rolls.rollTameUpgradeAt is the roll. spawnWeight below is only the island-less fallback, and
--     tameOneIn is set so high that the old island-less roll (Rolls.rollTameUpgrade) never gives one: a
--     caller that has not moved to the band roll cannot hand out a super-rare on the first lawn.
--   * Luck multiplies the weights of luckAffected rarities at or under the ceiling; on the Mythic and Secret
--     rolls it is capped per island (RarityTables.rareLuckCap).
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
	{ id = "Mythic", rank = 6, displayName = "Mythic", colour = 0xFF4FA3, tameOneIn = 1e12, luckAffected = true,
		hitsToTame = 8, scale = 2.5, cinematic = "Mythic", cinematicSeconds = 7.0, announce = "Server", aura = "Full" },
	{ id = "Secret", rank = 7, displayName = "Secret", colour = 0x1B1B2F, tameOneIn = 1e12, luckAffected = true,
		hitsToTame = 8, scale = 4.0, cinematic = "Secret", cinematicSeconds = 9.0, announce = "Server", aura = "Weather" },
}

return Rarities
