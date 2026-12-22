--!strict
-- How alive a pet card's background is, by rarity. Pure data and sums: no requires, no Roblox types (Lune-tested);
-- CardFx draws it. The rule is a ladder a child can read across a page of the Index: a Common is still, and every rank
-- after it moves more, until a Secret is a window into space.
--   Uncommon   a slow sheen now and then
--   Rare       slow rays, a few drifting sparks
--   Epic       violet rays, rising sparks, a rim of light that travels round the card
--   Legendary  two sets of gold rays turning against each other, twinkles, a gold rim, the pet breathes
--   Mythic     flowing pink and violet, paint blobs floating up, twinkles, a fast rim
--   Secret     deep space: drifting stars, a shooting star, a slow halo, an aurora rim, the pet floats

local CardFxSpec = {}

export type Look = {
	rank: number,
	sheen: number, -- seconds between two sheens (0 none)
	rays: { { colour: number, size: number, alpha: number, spin: number } }, -- spin: degrees a second
	motes: number, -- sparks that rise from the foot
	twinkles: number, -- sparks that stay and glitter
	blobs: number, -- paint blobs that float up
	sky: boolean, -- the dark sky, its stars and the shooting star
	wash: { number }?, -- colours that flow down the card
	rim: { number }?, rimSeconds: number, -- light travelling round the inside edge
	glow: number, glowAlpha: number, -- soft light behind the pet (alpha 1 = none)
	pet: number, -- how much the pet itself moves, 0..1
	spark: { number }, -- colours of motes and twinkles
}

local NONE: { any } = {}
CardFxSpec.looks = {
	Common = { rank = 1, sheen = 0, rays = NONE, motes = 0, twinkles = 0, blobs = 0, sky = false, rimSeconds = 0, glow = 0xFFFFFF, glowAlpha = 1, pet = 0, spark = NONE },
	Uncommon = { rank = 2, sheen = 7, rays = NONE, motes = 0, twinkles = 0, blobs = 0, sky = false, rimSeconds = 0, glow = 0xEFFFF0, glowAlpha = 0.8, pet = 0, spark = NONE },
	Rare = { rank = 3, sheen = 5.5, rays = { { colour = 0xFFFFFF, size = 1.9, alpha = 0.8, spin = 9 } }, motes = 3, twinkles = 0, blobs = 0, sky = false, rimSeconds = 0,
		glow = 0xD8F0FF, glowAlpha = 0.65, pet = 0, spark = { 0xFFFFFF, 0xBFE6FF } },
	Epic = { rank = 4, sheen = 4.5, rays = { { colour = 0xF0D6FF, size = 2.0, alpha = 0.68, spin = 13 } }, motes = 5, twinkles = 2, blobs = 0, sky = false,
		rim = { 0xFFFFFF, 0xC98BFF, 0x7A2BD6, 0xC98BFF, 0xFFFFFF }, rimSeconds = 4.5, glow = 0xF3DEFF, glowAlpha = 0.5, pet = 0.35, spark = { 0xFFFFFF, 0xEBC7FF } },
	Legendary = { rank = 5, sheen = 3.4, rays = { { colour = 0xFFFBE0, size = 2.1, alpha = 0.5, spin = 16 }, { colour = 0xFFD23A, size = 1.7, alpha = 0.55, spin = -11 } }, motes = 5, twinkles = 5,
		blobs = 0, sky = false, rim = { 0xFFFFFF, 0xFFE36B, 0xD97800, 0xFFE36B, 0xFFFFFF }, rimSeconds = 3.2, glow = 0xFFFDE0, glowAlpha = 0.35, pet = 0.7, spark = { 0xFFFFFF, 0xFFF3A6 } },
	Mythic = { rank = 6, sheen = 3, rays = { { colour = 0xFFE3F4, size = 2.1, alpha = 0.6, spin = -18 } }, motes = 5, twinkles = 5, blobs = 4, sky = false,
		wash = { 0xFF9AD5, 0xFF4FA3, 0xA23CFF, 0x5B6BFF, 0xFF4FA3, 0xFF9AD5 }, rim = { 0xFFFFFF, 0xFF9AD5, 0xA23CFF, 0x59D8FF, 0xFFFFFF }, rimSeconds = 2.4,
		glow = 0xFFE6F6, glowAlpha = 0.4, pet = 0.85, spark = { 0xFFFFFF, 0xFFD0EC } },
	Secret = { rank = 7, sheen = 2.8, rays = { { colour = 0x9A7BFF, size = 2.2, alpha = 0.62, spin = 10 } }, motes = 0, twinkles = 12, blobs = 0, sky = true,
		rim = { 0x7A3CFF, 0x3FE0D0, 0xFFFFFF, 0xFF4FA3, 0x7A3CFF }, rimSeconds = 2, glow = 0x7A5CFF, glowAlpha = 0.25, pet = 1, spark = { 0xFFFFFF, 0xCDBBFF, 0xA8F5EE } },
} :: { [string]: any }
CardFxSpec.SKY = { 0x2C1670, 0x140A3C, 0x07051C } -- top to foot
CardFxSpec.SHEEN_TIME = 0.75 -- seconds one sheen takes to cross
CardFxSpec.SHOOT_EVERY = 3.6 -- seconds between a Secret's shooting stars
CardFxSpec.SMALL = 46 -- px: a card narrower than this gets the rim and the sheen only, the rest would be noise

function CardFxSpec.look(rarity: string): Look
	return CardFxSpec.looks[rarity] or CardFxSpec.looks.Common
end

-- How many cards may move at once; the rarest on the screen go first, the others hold still.
function CardFxSpec.cap(form: string): number
	return if form == "phone" then 14 elseif form == "tablet" then 20 else 30
end

-- ids of the cards to move: the best `cap` of the visible ones, by rank, then in the order they were made.
function CardFxSpec.pick(list: { { id: number, rank: number } }, cap: number): { [number]: boolean }
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.id < b.id
	end)
	local out: { [number]: boolean } = {}
	for i = 1, math.min(cap, #sorted) do
		out[sorted[i].id] = true
	end
	return out
end

-- A steady scatter: the i-th spark of card `seed`, 0..1 both ways. The same card always has the same sky.
function CardFxSpec.scatter(seed: number, i: number): (number, number)
	return (seed * 0.137 + i * 0.6180340) % 1, (seed * 0.293 + i * 0.7548777 + 0.21) % 1
end

-- Where the sheen's middle is across the card (-0.4 .. 1.4), or nil while it rests. phase staggers the cards.
function CardFxSpec.sheenAt(t: number, period: number, phase: number): number?
	if period <= 0 then
		return nil
	end
	local u = (t + phase * period) % period
	if u >= CardFxSpec.SHEEN_TIME then
		return nil
	end
	local k = u / CardFxSpec.SHEEN_TIME
	return -0.4 + 1.8 * k * k * (3 - 2 * k)
end

-- A rising spark: x, y (1 the foot, 0 the top) and how solid it is (0..1).
function CardFxSpec.mote(t: number, seed: number, i: number): (number, number, number)
	local x, start = CardFxSpec.scatter(seed, i)
	local speed = 0.16 + 0.08 * ((i * 0.37) % 1)
	local u = (start + t * speed) % 1
	return 0.1 + 0.8 * x + 0.05 * math.sin(t * 1.7 + i * 2.1), 1.02 - 1.04 * u, math.sin(u * math.pi)
end

-- How bright a staying spark is, 0..1: mostly dim, with a short glint.
function CardFxSpec.twinkle(t: number, i: number): number
	local s = 0.5 + 0.5 * math.sin(t * (1.5 + (i % 4) * 0.45) + i * 2.4)
	return s * s * s
end

-- The shooting star: 0..1 along its path, or nil between two.
function CardFxSpec.shoot(t: number, phase: number): number?
	local u = (t + phase * CardFxSpec.SHOOT_EVERY) % CardFxSpec.SHOOT_EVERY
	return if u < 0.55 then u / 0.55 else nil
end

return CardFxSpec
