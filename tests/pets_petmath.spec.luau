--!strict
-- Logic/PetMath. First the pass 4 maths over Config.PetPower (docs/pass4_design.md section 3), then the
-- legacy Config.Pets functions that Server/Data/Engine and the pets client still call (moved here from
-- econ_petmath when the pets server switched to PetPower).
local t = require("./lib/t")
local PetMath = require("../src/Shared/Logic/PetMath")
local Pets = require("../src/Shared/Config/Pets") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }
local PetPower = require("../src/Shared/Config/PetPower") :: any
local RarityTables = require("../src/Shared/Config/RarityTables") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../src/Shared/Config/Rarities") :: { any }
local Design4 = require("../src/Shared/Logic/Design4") :: any

local function byId(list: { any }): { [string]: any }
	local map = {}
	for _, item in list do
		map[item.id] = item
	end
	return map
end
local CTX = PetMath.context(Design4, {
	PetPower = PetPower, RarityTables = RarityTables, Pets = Pets, Stages = Stages,
	CreatureById = byId(Creatures), RarityById = byId(Rarities), Progression = Progression,
})
local function firstOf(rarity: string, trait: string?): any
	for _, c in Creatures do
		if c.rarity == rarity and (trait == nil or c.petTrait == trait) then
			return c
		end
	end
	error("no " .. rarity .. " creature")
end
local uidN = 0
local function pet(creatureId: string, fields: any?): any
	local def = CTX.creatureById[creatureId]
	uidN += 1
	local o: any = { uid = "u" .. uidN, creatureId = creatureId, rarity = def.rarity, finish = "None", islandId = "Meadow", stageOrder = 1, petXp = 0, petLevel = 1, star = 0 }
	for k, v in fields or {} do
		o[k] = v
	end
	return o
end

------------------------------------------------------------------------ pass 4: power
t.test("power: the design doc examples (Puff Bun 100, Shiny 150, Gold 250, Epic level 10 from Meadow_10 = 773)", function()
	t.eq(PetMath.powerOf(CTX, pet("PuffBun")), 100)
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { finish = "WetPaint" })), 150)
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { finish = "Prism" })), 250)
	local epic = firstOf("Epic")
	t.eq(PetMath.powerOf(CTX, pet(epic.id, { petLevel = 10, stageOrder = 10 })), 773)
end)

t.test("power: pets from later maps are always stronger (island and stage both raise it)", function()
	local last = 0
	for order = 1, #Stages do
		local p = PetMath.powerOf(CTX, pet("PuffBun", { stageOrder = order }))
		t.ok(p > last, "stage " .. order .. " is not above the stage before it")
		last = p
	end
	local common = PetMath.powerOf(CTX, pet("PuffBun", { stageOrder = 21 }))
	local uncommon = PetMath.powerOf(CTX, pet(firstOf("Uncommon").id, { stageOrder = 20 }))
	t.ok(common > uncommon, "a Sugar Shelf Common beats a Puffmeadow summit Uncommon")
	local rare = PetMath.powerOf(CTX, pet(firstOf("Rare").id, { stageOrder = 61 }))
	local legendary = PetMath.powerOf(CTX, pet(firstOf("Legendary").id, { stageOrder = 20 }))
	t.ok(rare > legendary, "a Thunderhead Rare beats a Puffmeadow Legendary")
end)

t.test("power: the stage decides the island; a missing stage falls back to islandId; bad saves are safe", function()
	local viaStage = PetMath.powerOf(CTX, pet("PuffBun", { islandId = "Home", stageOrder = 21 }))
	t.eq(viaStage, 250, "a hub pod priced from Candy_01 is a Sugar Shelf pet")
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { islandId = "Candy", stageOrder = 0 })), 250)
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { petLevel = nil, star = nil })), 100, "a pre-pass-4 pen entry is level 1, no stars")
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { petLevel = 0 / 0, star = -3, stageOrder = 0 / 0 })), 100)
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { petLevel = 9999 })), PetMath.powerOf(CTX, pet("PuffBun", { petLevel = 10 })), "level clamps to the cap")
	t.eq(PetMath.powerOf(CTX, pet("PuffBun", { rarity = "Nope" })), 0)
end)

t.test("power: stars multiply it and raise the level cap by 5 each", function()
	for star = 0, 5 do
		local p = pet("PuffBun", { star = star })
		t.eq(PetMath.powerOf(CTX, p), math.floor(100 * PetPower.starMultiplier[star] + 0.5))
		t.eq(PetMath.levelCap(CTX, p), 10 + 5 * star)
	end
	t.eq(PetMath.levelCap(CTX, pet("PuffBun", { star = 99 })), 35, "stars clamp at 5")
end)

------------------------------------------------------------------------ pass 4: boosts
t.test("boosts: a pet boosts its own trait only; power 100 gives the table's first column", function()
	t.near(PetMath.teamBoosts(CTX, { pet("PuffBun") }, 0).Coins, 0.04, 1e-9)
	for trait, scale in PetPower.traitScale do
		local c = nil
		for _, def in Creatures do
			if def.petTrait == trait then
				c = def
				break
			end
		end
		t.ok(c ~= nil, "no creature has the trait " .. trait)
		local p = pet(c.id)
		local b = PetMath.teamBoosts(CTX, { p }, 0)
		t.near(b[trait], scale * (PetMath.powerOf(CTX, p) / 100) ^ PetPower.traitExponent[trait], 1e-9, trait)
		for other in PetPower.traitScale do
			if other ~= trait then
				t.eq(b[other], 0, other .. " gets nothing from a pet with no stars")
			end
		end
	end
	local none = PetMath.teamBoosts(CTX, {}, 0)
	for trait in PetPower.traitScale do
		t.eq(none[trait], 0)
	end
end)

t.test("boosts: fusing boosts every stat (the star share reaches the other four traits)", function()
	local c = firstOf("Common", "Coins")
	local last = PetMath.teamBoosts(CTX, { pet(c.id) }, 0)
	for star = 1, 5 do
		local b = PetMath.teamBoosts(CTX, { pet(c.id, { star = star }) }, 0)
		for trait in PetPower.traitScale do
			t.ok(b[trait] > last[trait], string.format("star %d did not raise %s", star, trait))
		end
		last = b
	end
end)

t.test("boosts: the tree's PetBoost multiplies, the PetPower caps hold, Damage can pass the old +200%", function()
	local c = firstOf("Common", "Coins")
	local base = PetMath.teamBoosts(CTX, { pet(c.id) }, 0).Coins
	t.near(PetMath.teamBoosts(CTX, { pet(c.id) }, 0.45).Coins, base * 1.45, 1e-9)
	local paint = nil
	for _, def in Creatures do
		if def.petTrait == "Paint" then
			paint = def
		end
	end
	local team = {}
	for _ = 1, 7 do
		table.insert(team, pet(paint.id, { finish = "Stormglass", star = 5, petLevel = 55, stageOrder = 80 }))
	end
	local b = PetMath.teamBoosts(CTX, team, 0.45)
	for trait, cap in PetPower.caps do
		t.ok(b[trait] <= cap + 1e-9, trait .. " is over its cap")
	end
	t.ok(b.Paint > Pets.caps.Paint, "the PetPower Damage cap (+800%) replaces the old +200%")
	t.eq(b.Speed, PetPower.caps.Speed); t.eq(b.Reach, PetPower.caps.Reach)
end)

t.test("team power is the sum; Equip Best takes the strongest by power, ties by rarity then uid", function()
	local a = pet("PuffBun", { uid = "a" })
	local b = pet("PuffBun", { uid = "b", stageOrder = 21 })
	local c = pet(firstOf("Rare").id, { uid = "c" })
	local d = pet("PuffBun", { uid = "d" })
	t.eq(PetMath.teamPower(CTX, { a, b, c }), 100 + 250 + 260)
	t.eq(table.concat(PetMath.bestByPower(CTX, { a, b, c, d }, 3), ","), "c,b,a")
	t.eq(table.concat(PetMath.bestByPower(CTX, { d, a }, 9), ","), "a,d", "ties by uid, never by pen order")
	t.eq(#PetMath.bestByPower(CTX, { a, b }, 0), 0)
	t.eq(#PetMath.bestByPower(CTX, { a, a, { uid = "x", creatureId = "Nope", rarity = "Common", finish = "None" } }, 5), 1, "duplicates and unknown species are skipped")
end)

------------------------------------------------------------------------ pass 4: xp and upgrades
t.test("pet xp by island: rank x 1 / 2 / 4 / 8, times the tree's PetXp", function()
	t.eq(PetMath.tameXp(CTX, "Common", "Meadow", 0), 1); t.eq(PetMath.tameXp(CTX, "Common", "Candy", 0), 2)
	t.eq(PetMath.tameXp(CTX, "Rare", "Crystal", 0), 12); t.eq(PetMath.tameXp(CTX, "Secret", "Storm", 0), 56)
	t.eq(PetMath.tameXp(CTX, "Secret", "Storm", 0.5), 84); t.eq(PetMath.tameXp(CTX, "Epic", "Home", 0), 4)
	t.eq(PetMath.tameXp(CTX, "Epic", nil, 0 / 0), 4); t.eq(PetMath.tameXp(CTX, "Epic", "Nowhere", -1), 4)
	t.eq(PetMath.tameXp(CTX, "Nope", "Storm", 0), 0)
	t.ok(PetMath.tameXp(CTX, "Secret", "Storm", 0.5) <= 100, "fits Economy's per-call hand-over cap")
end)

t.test("xp qualifies a level on the old curve, now past level 25", function()
	t.eq(PetMath.xpForPetLevel(CTX, 1), 0); t.eq(PetMath.xpForPetLevel(CTX, 2), 10); t.eq(PetMath.xpForPetLevel(CTX, 25), 1344)
	for level = 1, 25 do
		t.eq(PetMath.xpForPetLevel(CTX, level), PetMath.totalXpForLevel(level, Pets), "same curve at " .. level)
	end
	t.ok(PetMath.xpForPetLevel(CTX, 75) > PetMath.xpForPetLevel(CTX, 74))
	t.eq(PetMath.xpLevel(CTX, 0, 10), 1); t.eq(PetMath.xpLevel(CTX, 10, 10), 2); t.eq(PetMath.xpLevel(CTX, 1e9, 10), 10)
	t.eq(PetMath.xpLevel(CTX, 0 / 0, 10), 1); t.eq(PetMath.xpLevel(CTX, nil, 10), 1)
end)

t.test("upgrade: needs the banked XP and the coins; Puff Bun 1 to 2 costs 40", function()
	local p = pet("PuffBun", { petXp = 10 })
	local plan = PetMath.planUpgrade(CTX, p, 1, 40, 0)
	t.ok(plan.ok); t.eq(plan.cost, 40); t.eq(plan.toLevel, 2); t.eq(plan.levels, 1)
	t.eq(PetMath.planUpgrade(CTX, p, 1, 39, 0).code, "NotEnoughCoins")
	t.eq(PetMath.planUpgrade(CTX, pet("PuffBun", { petXp = 9 }), 1, 1e9, 0).code, "NotEnoughXp")
	t.eq(PetMath.planUpgrade(CTX, pet("PuffBun", { petLevel = 10, petXp = 1e9 }), 1, 1e9, 0).code, "MaxLevel")
	t.ok(PetMath.planUpgrade(CTX, pet("PuffBun", { petLevel = 10, star = 1, petXp = 1e9 }), 1, 1e9, 0).ok, "a star raises the cap")
	for _, bad in { 0, 11, 1.5, -1, 0 / 0, "2" } do
		t.eq(PetMath.planUpgrade(CTX, p, bad, 1e9, 0).code, "Invalid")
	end
	t.eq(PetMath.planUpgrade(CTX, pet("PuffBun", { rarity = "Nope" }), 1, 1e9, 0).code, "Invalid")
end)

t.test("upgrade: several levels stop at the first it cannot buy and charge only what was bought", function()
	local p = pet("PuffBun", { petXp = 1e9 })
	local all = PetMath.planUpgrade(CTX, p, 10, 1e9, 0)
	t.eq(all.levels, 9, "stops at the level cap"); t.eq(all.toLevel, 10)
	local sum = 0
	for l = 1, 9 do
		sum += Design4.petUpgradeCost(PetPower, "Common", l, 1)
	end
	t.eq(all.cost, sum)
	local two = PetMath.planUpgrade(CTX, p, 10, 40 + 49, 0)
	t.eq(two.levels, 2); t.eq(two.cost, 89)
	local byXp = PetMath.planUpgrade(CTX, pet("PuffBun", { petXp = 24 }), 10, 1e9, 0)
	t.eq(byXp.levels, 2, "24 XP qualifies level 3 only")
	local epic = pet(firstOf("Epic").id, { stageOrder = 10, petXp = 1e9 })
	t.eq(PetMath.planUpgrade(CTX, epic, 1, 1e9, 0).cost, Design4.petUpgradeCost(PetPower, "Epic", 1, Stages[10].incomeScale), "priced by the stage it was tamed on")
end)

t.test("upgrade and fuse discounts come off the price and can never make it free", function()
	local p = pet("PuffBun", { petXp = 10 })
	t.eq(PetMath.planUpgrade(CTX, p, 1, 1e9, 0.15).cost, 34)
	t.eq(PetMath.planUpgrade(CTX, p, 1, 1e9, 99).cost, 20, "a bad stat is held at 50%")
	t.eq(PetMath.planUpgrade(CTX, p, 1, 1e9, -5).cost, 40); t.eq(PetMath.planUpgrade(CTX, p, 1, 1e9, 0 / 0).cost, 40)
end)

------------------------------------------------------------------------ pass 4: fusion plans
t.test("fuse Star: copies by rarity and star, coins by tier, five stars at most", function()
	local p = pet("PuffBun")
	local need = { 5, 10, 20, 40, 80 }
	for star = 0, 4 do
		p.star = star
		local plan = PetMath.planFuse(CTX, p, "Star", false, { PuffBun = 9999 }, 1e12, 0)
		t.ok(plan.ok); t.eq(plan.spend.PuffBun, need[star + 1]); t.eq(plan.star, star + 1); t.eq(plan.finish, "None")
		t.eq(plan.cost, 25 * 4 ^ (star + 1))
	end
	p.star = 5
	t.eq(PetMath.planFuse(CTX, p, "Star", false, { PuffBun = 9999 }, 1e12, 0).code, "MaxLevel")
	local short = PetMath.planFuse(CTX, pet("PuffBun"), "Star", false, { PuffBun = 4 }, 1e12, 0)
	t.eq(short.code, "NotEnoughCopies"); t.eq(short.data.need, 5); t.eq(short.data.have, 4)
	t.eq(PetMath.planFuse(CTX, pet("PuffBun"), "Star", false, { PuffBun = 5 }, 99, 0).code, "NotEnoughCoins")
	t.eq(PetMath.planFuse(CTX, pet("PuffBun"), "Star", false, nil, 1e12, 0).code, "NotEnoughCopies")
end)

t.test("fuse Shiny and Gold: only a normal pet goes Shiny, only a 2-star Shiny goes Gold", function()
	local copies = { PuffBun = 9999 }
	local shiny = PetMath.planFuse(CTX, pet("PuffBun"), "Shiny", false, copies, 1e12, 0)
	t.ok(shiny.ok); t.eq(shiny.spend.PuffBun, 20); t.eq(shiny.finish, "WetPaint"); t.eq(shiny.star, 0); t.eq(shiny.cost, 25 * 4 ^ 2)
	for _, finish in { "WetPaint", "Prism", "Aurora", "Stormglass" } do
		t.eq(PetMath.planFuse(CTX, pet("PuffBun", { finish = finish }), "Shiny", false, copies, 1e12, 0).code, "Invalid", finish)
	end
	local gold = PetMath.planFuse(CTX, pet("PuffBun", { finish = "WetPaint", star = 2 }), "Gold", false, copies, 1e12, 0)
	t.ok(gold.ok); t.eq(gold.spend.PuffBun, 60); t.eq(gold.finish, "Prism"); t.eq(gold.star, 2, "stars are kept"); t.eq(gold.cost, 25 * 4 ^ 5)
	t.eq(PetMath.planFuse(CTX, pet("PuffBun", { finish = "WetPaint", star = 1 }), "Gold", false, copies, 1e12, 0).code, "Invalid")
	t.eq(PetMath.planFuse(CTX, pet("PuffBun", { finish = "None", star = 5 }), "Gold", false, copies, 1e12, 0).code, "Invalid")
	t.eq(PetMath.planFuse(CTX, pet("PuffBun", { finish = "Prism", star = 5 }), "Gold", false, copies, 1e12, 0).code, "Invalid")
	for _, bad in { "Diamond", "", 5, nil } do
		t.eq(PetMath.planFuse(CTX, pet("PuffBun"), bad, false, copies, 1e12, 0).code, "Invalid")
	end
	t.eq(PetMath.planFuse(CTX, pet("PuffBun", { creatureId = "Nope" }), "Star", false, copies, 1e12, 0).code, "Invalid")
end)

t.test("fuse substitute: same rarity only, 3 for 1, own species first, most copies first", function()
	local commons = {}
	for _, c in Creatures do
		if c.rarity == "Common" and c.id ~= "PuffBun" then
			table.insert(commons, c.id)
		end
	end
	t.ok(#commons >= 2, "needs two other Common species")
	local rare = firstOf("Rare").id
	local copies = { PuffBun = 2, [commons[1]] = 7, [commons[2]] = 30, [rare] = 9999 }
	t.eq(PetMath.planFuse(CTX, pet("PuffBun"), "Star", false, copies, 1e12, 0).code, "NotEnoughCopies", "off unless asked")
	local plan = PetMath.planFuse(CTX, pet("PuffBun"), "Star", true, copies, 1e12, 0)
	t.ok(plan.ok); t.eq(plan.spend.PuffBun, 2); t.eq(plan.spend[commons[2]], 9, "3 units from the species with most copies")
	t.eq(plan.spend[commons[1]], nil); t.eq(plan.spend[rare], nil, "another rarity never counts")
	local wide = PetMath.planFuse(CTX, pet("PuffBun", { star = 1 }), "Star", true, { PuffBun = 0, [commons[1]] = 7, [commons[2]] = 26 }, 1e12, 0)
	t.ok(wide.ok); t.eq(wide.spend[commons[2]], 24); t.eq(wide.spend[commons[1]], 6); t.eq(wide.spend.PuffBun, nil)
	local short = PetMath.planFuse(CTX, pet("PuffBun", { star = 1 }), "Star", true, { PuffBun = 1, [commons[1]] = 8, [commons[2]] = 2 }, 1e12, 0)
	t.eq(short.code, "NotEnoughCopies"); t.eq(short.data.have, 3); t.eq(short.data.need, 10)
	local junk = PetMath.planFuse(CTX, pet("PuffBun"), "Star", true, { PuffBun = -5, [commons[1]] = 0 / 0, [commons[2]] = "9", Nope = 999, [7] = 999 }, 1e12, 0)
	t.eq(junk.code, "NotEnoughCopies"); t.eq(junk.data.have, 0)
end)

------------------------------------------------------------------------ pass 4: variants and fuse tiers
t.test("variants: WetPaint is Shiny, Prism is Gold; the fuse tier follows the stars", function()
	t.eq(PetMath.variantOf(CTX, "None"), "None"); t.eq(PetMath.variantOf(CTX, "WetPaint"), "Shiny"); t.eq(PetMath.variantOf(CTX, "Prism"), "Gold")
	t.eq(PetMath.variantOf(CTX, "Aurora"), "Aurora"); t.eq(PetMath.variantOf(CTX, nil), "None"); t.eq(PetMath.variantOf(CTX, "Nope"), "None")
	local want = { [0] = 1, 1, 2, 2, 3, 3 }
	for star = 0, 5 do
		t.eq(PetMath.fuseTier(CTX, star).tier, want[star], "star " .. star)
	end
	t.eq(PetMath.fuseTier(CTX, 2).scale, 1.15); t.eq(PetMath.fuseTier(CTX, 5).scale, 1.3); t.eq(PetMath.fuseTier(CTX, nil).tier, 1)
	t.eq(PetMath.fuseTier(CTX, PetPower.goldMinStar).tier, 2, "a pet that can go Gold already wears tier 2")
end)

t.test("look attributes and the pet view carry variant, fuse tier, star, uid and power", function()
	local p = pet("PuffBun", { uid = "c_ab_7", finish = "Prism", star = 4, petLevel = 3 })
	local a = PetMath.lookAttributes(CTX, p)
	t.eq(a.PetVariant, "Gold"); t.eq(a.FuseTier, 3); t.eq(a.FuseScale, 1.3); t.eq(a.Star, 4); t.eq(a.PetUid, "c_ab_7")
	t.eq(a.PetPower, PetMath.powerOf(CTX, p))
	local v = PetMath.petView(CTX, p)
	t.eq(v.variant, "Gold"); t.eq(v.fuseTier, 3); t.eq(v.star, 4); t.eq(v.petLevel, 3); t.eq(v.levelCap, 30); t.eq(v.trait, "Coins")
	t.eq(v.power, a.PetPower); t.eq(v.finish, "Prism"); t.eq(v.xpLevel, 1)
end)

------------------------------------------------------------------------ pass 4: auto-attack numbers
t.test("attack: 25% of the owner's damage, by rarity and stars; 3.1 s, faster with Frenzy up to the limit", function()
	t.near(PetMath.attackDamage(CTX, pet("PuffBun"), 100, 0), 25, 1e-9)
	t.near(PetMath.attackDamage(CTX, pet("PuffBun", { star = 5 }), 100, 0), 25 * 1.5, 1e-9)
	t.near(PetMath.attackDamage(CTX, pet(firstOf("Legendary").id), 100, 0.9), 25 * 1.8 * 1.9, 1e-9)
	t.eq(PetMath.attackDamage(CTX, pet("PuffBun"), -5, 0), 0)
	t.near(PetMath.attackSeconds(CTX, 0), 3.1, 1e-9); t.near(PetMath.attackSeconds(CTX, 0.25), 2.48, 1e-9)
	t.near(PetMath.attackSeconds(CTX, 99), 2.48, 1e-9, "attack speed is capped")
	local Combat = require("../src/Shared/Config/Combat") :: any
	t.ok(PetMath.attackSeconds(CTX, 99) / 7 >= Combat.pets.minIntervalPerOwner, "7 pets at full Frenzy stay inside Combat's limit")
end)

t.test("damage percent for the Pets stat provider: full boost, or only what Economy has not already applied", function()
	t.near(PetMath.damagePercent(0.5, 0), 0.5, 1e-12)
	t.near((1 + 0.5) * (1 + PetMath.damagePercent(3, 0.5)), 1 + 3, 1e-9, "folded part and provider part multiply to the boost")
	t.eq(PetMath.damagePercent(0.5, 0.5), 0); t.eq(PetMath.damagePercent(0.2, 2), 0, "never negative")
	t.eq(PetMath.damagePercent(0 / 0, 0), 0); t.near(PetMath.damagePercent(1, 0 / 0), 1, 1e-12); t.eq(PetMath.damagePercent(-1, -1), 0)
end)

------------------------------------------------------------------------ legacy (Config.Pets)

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
