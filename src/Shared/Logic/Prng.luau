--!strict
-- Small seeded generator (mulberry32). Used for deterministic tests and for per-player egg shop
-- rolls that must be identical for a given (userId, restockId). Pure.

local Prng = {}

-- 32-bit multiply that stays exact in doubles (a plain a * b can pass 2^53).
local function mul32(a: number, b: number): number
	local ah, al = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	local bh, bl = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
	return bit32.band(al * bl + bit32.lshift(bit32.band(ah * bl + al * bh, 0xFFFF), 16), 0xFFFFFFFF)
end

-- Returns a function giving floats in [0, 1).
function Prng.new(seed: number): () -> number
	local s = bit32.band(math.floor(seed), 0xFFFFFFFF)
	return function(): number
		s = bit32.band(s + 0x6D2B79F5, 0xFFFFFFFF)
		local t = mul32(bit32.bxor(s, bit32.rshift(s, 15)), bit32.bor(s, 1))
		t = bit32.bxor(t, bit32.band(t + mul32(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61)), 0xFFFFFFFF))
		return bit32.bxor(t, bit32.rshift(t, 14)) / 4294967296
	end
end

-- Mixes two integers into one seed.
function Prng.seed(a: number, b: number): number
	local h = mul32(bit32.band(math.floor(a), 0xFFFFFFFF), 73856093)
	return bit32.bxor(h, mul32(bit32.band(math.floor(b), 0xFFFFFFFF), 19349663))
end

return Prng
