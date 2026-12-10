--!strict
-- Islands in travel order. Unlocks are per player. Pure data.
-- unlock: every listed requirement must be met; coins are spent on unlock.

export type Island = {
	id: string,
	order: number,
	displayName: string,
	unlock: { tames: number?, blasterRangeLevel: number?, coins: number? },
	maxAlive: number, -- wild creatures alive at once on this island (per server)
	respawnSeconds: number,
	palette: { number }, -- 0xRRGGBB, main to accent, for art and UI
	music: string, -- audio key
}

local Islands: { Island } = {
	{ id = "Home", order = 0, displayName = "Home", unlock = {}, maxAlive = 0, respawnSeconds = 0,
		palette = { 0x7BC96F, 0xF4E3B5, 0x6B4B3A }, music = "Home" },
	{ id = "Meadow", order = 1, displayName = "Puffmeadow", unlock = {}, maxAlive = 16, respawnSeconds = 3,
		palette = { 0x7BC96F, 0xFFD166, 0xFF9F6B }, music = "Meadow" },
	{ id = "Candy", order = 2, displayName = "Sugar Shelf", unlock = { tames = 3 }, maxAlive = 14, respawnSeconds = 4,
		palette = { 0xFF8FC7, 0x8FF0D0, 0xFFF1A8 }, music = "Candy" },
	{ id = "Crystal", order = 3, displayName = "Glassreach", unlock = { blasterRangeLevel = 4, coins = 1500 },
		maxAlive = 12, respawnSeconds = 5, palette = { 0x9AD8FF, 0xC9B6FF, 0xFFFFFF }, music = "Crystal" },
	{ id = "Storm", order = 4, displayName = "Thunderhead", unlock = { blasterRangeLevel = 8, coins = 40000 },
		maxAlive = 10, respawnSeconds = 6, palette = { 0x3C4A5C, 0x3FE0D0, 0xFFE14D }, music = "Storm" },
}

return Islands
