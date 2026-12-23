--!strict
-- Pet reach and power (17 Dec): radius and damage by rarity, stars and finish, the upgrade and perk stacking,
-- and the tame-time target (an equipped starter team of 4 cuts the time to tame by 30 to 40 percent).
local t = require("./lib/t")
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Combat = require("../src/Shared/Config/Combat") :: any
local StatTree = require("../src/Shared/Config/StatTree") :: any
local Upgrades = require("../src/Shared/Config/Upgrades") :: any
local UpgradeById: { [string]: any } = {}
for _, u in Upgrades do UpgradeById[u.id] = u end
local Config = { PetPower = PetPower, Combat = Combat, StatTree = StatTree, UpgradeById = UpgradeById, Upgrades = Upgrades }
local Design4 = require("../src/Shared/Logic/Design4") :: any
local Costs = require("../src/Shared/Logic/Costs") :: any
local A = Config.PetPower.attack
local CAP = Config.Combat.pets.rangeMax

t.test("base reach is 110 studs (23 Dec; 70 before)", function()
	t.near(A.range, 110, 1e-9)
	t.near(Design4.petReach(A, "Common", 0, "None", 0, CAP), 110, 1e-9)
end)

t.test("reach grows with rarity, stars and finish, never past the cap", function()
	local prev = 0
	for _, r in { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" } do
		local v = Design4.petReach(A, r, 0, "None", 0, CAP)
		t.ok(v > prev, r .. " reaches further")
		prev = v
	end
	t.ok(Design4.petReach(A, "Rare", 3, "None", 0, CAP) > Design4.petReach(A, "Rare", 0, "None", 0, CAP))
	t.ok(Design4.petReach(A, "Rare", 0, "WetPaint", 0, CAP) > Design4.petReach(A, "Rare", 0, "None", 0, CAP))
	t.ok(Design4.petReach(A, "Rare", 0, "Prism", 0, CAP) > Design4.petReach(A, "Rare", 0, "WetPaint", 0, CAP))
	t.eq(Design4.petReach(A, "Secret", 5, "Stormglass", 5, CAP), CAP)
end)

t.test("damage grows with rarity, stars and finish", function()
	local base = Design4.petHitDamage(A, 10, "Common", 0, 0, "None")
	t.near(base, 10 * A.hitShare, 1e-9)
	t.ok(Design4.petHitDamage(A, 10, "Epic", 0, 0, "None") > base)
	t.ok(Design4.petHitDamage(A, 10, "Common", 4, 0, "None") > base)
	t.near(Design4.petHitDamage(A, 10, "Common", 0, 0, "Prism"), base * A.finishAttack.Prism, 1e-9)
	t.eq(Design4.petHitDamage(A, 10, "Common", 0, 0), base, "no finish = None")
end)

t.test("the tree and the stands stack by adding fractions", function()
	local node = {}
	for _, n in Config.StatTree.nodes do node[n.id] = n end
	t.eq(node.Whistle.stat, "PetRange"); t.eq(node.PackHunter.stat, "PetDamage"); t.eq(node.Fetch.stat, "PetDamage")
	local rangeStand = Costs.upgradeValue(Config.UpgradeById.PetRange, Config.UpgradeById.PetRange.maxLevel) / 100
	local tree = node.Whistle.perRank * 5
	local both = Design4.petReach(A, "Common", 0, "None", tree + rangeStand, 1e9)
	t.near(both, 110 * (1 + tree + rangeStand), 1e-9)
	t.ok(both > Design4.petReach(A, "Common", 0, "None", tree, 1e9))
	local powerStand = Costs.upgradeValue(Config.UpgradeById.PetPower, 10) / 100
	t.near(Design4.petHitDamage(A, 10, "Common", 0, 0.5 + powerStand, "None"), 10 * A.hitShare * (1.5 + powerStand), 1e-9)
	t.eq(Costs.upgradeValue(Config.UpgradeById.PetRange, 1), 0, "level 1 adds nothing")
	t.ok(Costs.upgradeCost(Config.UpgradeById.PetPower, 10) > Costs.upgradeCost(Config.UpgradeById.PetPower, 9))
end)

t.test("a starter team of 4 cuts the time to tame by about half", function()
	local accuracy, fireRate = 0.7, Config.Upgrades[2].base
	local crit = 1 + Config.Combat.blaster.baseCritChance * (Config.Combat.blaster.critMultiplier - 1)
	local d = 1
	local blaster = d * fireRate * accuracy * crit
	local pets = 4 * Design4.petHitDamage(A, d, "Common", 0, 0, "None") / A.attackSeconds
	local cut = 1 - blaster / (blaster + pets)
	t.ok(cut >= 0.45 and cut <= 0.55, "cut " .. tostring(cut))
end)

return t.finish()
