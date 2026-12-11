--!strict
-- Logic/PetMath against world spec 5.1 and Config.Pets.
local t = require("./lib/t")
local PetMath = require("../src/Shared/Logic/PetMath")
local Pets = require("../src/Shared/Config/Pets") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }

t.test("xp: 6 + 4 x level to the next level, 1,344 to reach level 25", function()
	t.eq(PetMath.xpToNext(1, Pets), 10); t.eq(PetMath.xpToNext(2, Pets), 14); t.eq(PetMath.xpToNext(24, Pets), 102)
	t.eq(PetMath.xpToNext(25, Pets), 0, "max level needs nothing more")
	t.eq(PetMath.totalXpForLevel(1, Pets), 0); t.eq(PetMath.totalXpForLevel(2, Pets), 10)
	t.eq(PetMath.totalXpForLevel(25, Pets), 1344)
	t.eq(PetMath.totalXpForLevel(99, Pets), 1344, "clamped to the max level")
end)

t.test("levelFromXp: boundaries, cap and bad input", function()
	t.eq(PetMath.levelOf(0, Pets), 1); t.eq(PetMath.levelOf(9, Pets), 1); t.eq(PetMath.levelOf(10, Pets), 2)
	t.eq(PetMath.levelOf(23, Pets), 2); t.eq(PetMath.levelOf(24, Pets), 3)
	t.eq(PetMath.levelOf(1343, Pets), 24); t.eq(PetMath.levelOf(1344, Pets), 25)
	t.eq(PetMath.levelOf(1e9, Pets), 25)
	for _, bad in { -5, 0 / 0, math.huge } do
		t.eq(PetMath.levelOf(bad, Pets), 1)
	end
	t.eq(PetMath.levelOf(nil, Pets), 1); t.eq(PetMath.levelOf("x", Pets), 1)
	for level = 1, 25 do
		t.eq(PetMath.levelOf(PetMath.totalXpForLevel(level, Pets), Pets), level, "round trip " .. level)
	end
end)

t.test("progress reports xp into the level and to the next", function()
	local p = PetMath.progress(15, Pets)
	t.eq(p.level, 2); t.eq(p.xpIntoLevel, 5); t.eq(p.xpToNext, 14); t.eq(p.maxed, false)
	local m = PetMath.progress(5000, Pets)
	t.eq(m.level, 25); t.eq(m.maxed, true); t.eq(m.xpToNext, 0)
end)

t.test("splitXp: every equipped pet gets the full amount (5.1), nobody when none are equipped", function()
	t.eq(PetMath.splitXp(4, 3), 4); t.eq(PetMath.splitXp(7, 1), 7)
	t.eq(PetMath.splitXp(4, 0), 0); t.eq(PetMath.splitXp(-1, 3), 0); t.eq(PetMath.splitXp(0 / 0, 3), 0)
	t.eq(PetMath.splitXp(2.9, 2), 2, "whole XP only")
end)

t.test("addXp reports level changes", function()
	local xp, old, new = PetMath.addXp(8, 5, Pets)
	t.eq(xp, 13); t.eq(old, 1); t.eq(new, 2)
	local _, o2, n2 = PetMath.addXp(0, 1, Pets)
	t.eq(o2, 1); t.eq(n2, 1)
	t.eq(PetMath.addXp(nil, 3, Pets), 3)
end)

t.test("trait value: base x finish x level (section 5.1 worked example)", function()
	t.near(PetMath.traitValue("Epic", "None", 10, Pets), 0.12 * 1.36, 1e-12)
	t.near(3 * PetMath.traitValue("Epic", "None", 10, Pets), 0.4896, 1e-9)
	t.near(PetMath.traitValue("Legendary", "Stormglass", 25, Pets), 0.18 * 3 * 1.96, 1e-12)
	t.near(PetMath.traitValue("Common", "None", 1, Pets), 0.03, 1e-12)
	t.eq(PetMath.traitValue("Nope", "None", 1, Pets), 0)
	t.near(PetMath.traitValue("Common", "Nope", 1, Pets), 0.03, 1e-12, "unknown finish reads as None")
	t.near(PetMath.traitValue("Common", "None", 999, Pets), 0.03 * 1.96, 1e-12, "level clamps to 25")
end)

t.test("sumBuffs: adds per trait, applies the caps, always lists every trait", function()
	local none = PetMath.sumPets({}, Pets)
	for _, trait in Pets.traits do t.eq(none[trait], 0, trait) end
	local three = {}
	for _ = 1, 3 do table.insert(three, { trait = "Paint", rarity = "Epic", finish = "None", level = 10 }) end
	t.near(PetMath.sumPets(three, Pets).Paint, 0.4896, 1e-9)
	local many = {}
	for _ = 1, 7 do table.insert(many, { trait = "Speed", rarity = "Secret", finish = "Stormglass", level = 25 }) end
	t.eq(PetMath.sumPets(many, Pets).Speed, 0.4, "Speed caps at +40%")
	local luck = { { trait = "Luck", rarity = "Secret", finish = "Stormglass", level = 25 }, { trait = "Luck", rarity = "Secret", finish = "Stormglass", level = 25 } }
	t.eq(PetMath.sumPets(luck, Pets).Luck, 1.0, "Luck caps at +100%")
	local mixed = PetMath.sumPets({ { trait = "Coins", rarity = "Rare", finish = "Prism", level = 1 }, { trait = "Reach", rarity = "Common", finish = "None", level = 1 } }, Pets)
	t.near(mixed.Coins, 0.08 * 1.6, 1e-12); t.near(mixed.Reach, 0.03, 1e-12); t.eq(mixed.Paint, 0)
	t.eq(PetMath.sumPets({ { trait = "Bogus", rarity = "Epic", finish = "None", level = 1 } }, Pets).Bogus, nil)
end)

t.test("sanitiseBuffs: finite, non-negative, capped", function()
	local b = PetMath.sanitiseBuffs({ Paint = 9, Coins = -1, Luck = 0 / 0, Speed = math.huge, Reach = 0.1, Extra = 5 }, Pets)
	t.eq(b.Paint, 2.0); t.eq(b.Coins, 0); t.eq(b.Luck, 0); t.eq(b.Speed, 0); t.eq(b.Reach, 0.1); t.eq((b :: any).Extra, nil)
	t.eq(PetMath.sanitiseBuffs(nil, Pets).Paint, 0)
end)

t.test("slots: 3, 8, 15, 21, 30 from Config.Stages, pass adds 2, max 7", function()
	local orders = PetMath.slotStageOrders(Stages)
	t.eq(table.concat(orders, ","), "3,8,15,21,30")
	local visited: { [string]: boolean } = {}
	t.eq(PetMath.slotsEarned(visited, Stages, Pets), 0)
	visited.Meadow_03 = true
	t.eq(PetMath.slotsEarned(visited, Stages, Pets), 1)
	visited.Meadow_08 = true; visited.Meadow_15 = true; visited.Candy_01 = true; visited.Candy_10 = true
	t.eq(PetMath.slotsEarned(visited, Stages, Pets), 5)
	t.eq(PetMath.slotLimit(5, false, Pets), 5); t.eq(PetMath.slotLimit(5, true, Pets), 7)
	t.eq(PetMath.slotLimit(0, true, Pets), 2); t.eq(PetMath.slotLimit(99, true, Pets), 7, "stage slots never pass 5")
	t.eq(PetMath.slotLimit(-3, false, Pets), 0)
end)

t.test("walkSpeed: +40% cap is 22.4", function()
	t.eq(PetMath.walkSpeed(16, 0, Pets), 16)
	t.near(PetMath.walkSpeed(16, 0.25, Pets), 20, 1e-9)
	t.near(PetMath.walkSpeed(16, 5, Pets), 22.4, 1e-9)
end)

t.test("Pets-compatible API: levelFromXp tuple, xpForLevel, sumBuffs on values, slotTotal, bestSet", function()
	local lv, into, need = PetMath.levelFromXp(15, Pets)
	t.eq(lv, 2); t.eq(into, 5); t.eq(need, 14)
	local m1, m2, m3 = PetMath.levelFromXp(5000, Pets)
	t.eq(m1, 25); t.eq(m2, 0); t.eq(m3, 0)
	t.eq(PetMath.xpForLevel(25, Pets), 1344)
	local sum = PetMath.sumBuffs({ { trait = "Luck", value = 0.7 }, { trait = "Luck", value = 0.7 }, { trait = "Bogus", value = 1 }, { trait = "Coins", value = 0 / 0 } }, Pets)
	t.eq(sum.Luck, 1.0); t.eq(sum.Coins, 0); t.eq(sum.Bogus, nil)
	t.eq(PetMath.slotTotal(2, 0, false, Pets), 2)
	t.eq(PetMath.slotTotal(0, 3, false, Pets), 3, "visited stages floor the saved count")
	t.eq(PetMath.slotTotal(9, 9, true, Pets), Pets.slotsMax + Pets.passSlots)
	t.eq(PetMath.slotTotal(nil, 0, true, Pets), Pets.passSlots)
	local cands = {
		{ uid = "a", trait = "Luck", value = 0.8, rank = 5 },
		{ uid = "b", trait = "Luck", value = 0.8, rank = 4 },
		{ uid = "c", trait = "Coins", value = 0.3, rank = 3 },
	}
	local pick = PetMath.bestSet(cands, 2, Pets)
	t.eq(pick[1], "a"); t.eq(pick[2], "c", "second Luck pet adds only 0.2 after the cap, Coins adds 0.3")
	t.eq(#PetMath.bestSet(cands, 9, Pets), 3); t.eq(#PetMath.bestSet(cands, 0, Pets), 0)
end)

return t.finish()
