--!strict
-- Pass 9 blasters (blasters9): the tier rules (Logic/BlasterTiers), prices against the stage and the budget, the
-- stat maths through the combat combiner, the save field, the contracts and the generated voxel art.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Env = require("./lib/econ_env")

local BlasterTiers = require("../src/Shared/Logic/BlasterTiers")
local EconBudget = require("../src/Shared/Logic/EconBudget")
local CombatMath = require("../src/Server/Creatures/CombatMath")
local Schema = require("../src/Shared/Config/Schema")
local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local Analytics = require("../src/Shared/Contracts/Analytics") :: any
local World = require("../src/Shared/Contracts/World") :: any
local Events = require("../src/Shared/Contracts/Events") :: any
local BlasterArt = require("../src/Shared/Art/BlasterArt") :: any

local Blasters = require("../src/Shared/Config/Blasters") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Economy = require("../src/Shared/Config/Economy") :: any
local Combat = require("../src/Shared/Config/Combat") :: any
local BudgetCfg = require("../src/Shared/Config/EconBudget") :: any

local Config = { Blasters = Blasters, Stages = Stages, Economy = Economy, Combat = Combat, EconBudget = BudgetCfg }

local function profile(stage: number, coins: number, owned: { string }?, equipped: string?): any
	local o: { [string]: boolean } = { SplatPistol = true }
	for _, id in owned or {} do
		o[id] = true
	end
	return { highestStage = stage, coins = coins, blasters = { owned = o, equipped = equipped or "SplatPistol", seen = {} } }
end

------------------------------------------------------------------------ config
t.test("the shipped tiers pass both checks; six tiers that open in order and paint faster each time", function()
	local errs = BlasterTiers.check(Blasters, #Stages, Combat.blaster.targetCaps)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local schemaErrs: { string } = {}
	Schema.validateBlasters(Blasters, #Stages, Combat, function(fmt: string, ...: any)
		table.insert(schemaErrs, string.format(fmt, ...))
	end)
	t.eq(#schemaErrs, 0, table.concat(schemaErrs, "; "))
	t.ok(#Blasters.tiers >= 6, "at least six tiers")
	t.eq(Blasters.starter, PlayerData.STARTER_BLASTER, "PlayerData's starter mirrors Config")
	local list = BlasterTiers.list(Blasters)
	for i = 2, #list do
		t.ok(list[i].unlockStage > list[i - 1].unlockStage, list[i].id .. " opens later")
		t.ok(BlasterTiers.paintSpeed(list[i]) > BlasterTiers.paintSpeed(list[i - 1]), list[i].id .. " paints faster")
		t.ok(list[i].splash >= list[i - 1].splash, list[i].id .. " splashes no less")
	end
end)

t.test("broken tiers are refused (repeated id, falling stage, slower tier, splash over the cap, priced starter)", function()
	local function errsOf(mut: (any) -> ()): number
		local b = table.clone(Blasters)
		b.tiers = {}
		for i, tier in Blasters.tiers do
			b.tiers[i] = table.clone(tier)
		end
		mut(b)
		local n = 0
		Schema.validateBlasters(b, #Stages, Combat, function()
			n += 1
		end)
		t.eq(n > 0, #BlasterTiers.check(b, #Stages, Combat.blaster.targetCaps) > 0, "Schema and Logic agree")
		return n
	end
	t.ok(errsOf(function(b)
		b.tiers[3].id = b.tiers[2].id
	end) > 0)
	t.ok(errsOf(function(b)
		b.tiers[4].unlockStage = 2
	end) > 0)
	t.ok(errsOf(function(b)
		b.tiers[5].damage = 0
		b.tiers[5].fireRate = 0
	end) > 0)
	t.ok(errsOf(function(b)
		b.tiers[6].splash = 0.9
	end) > 0)
	t.ok(errsOf(function(b)
		b.tiers[1].priceGateShare = 0.2
	end) > 0)
	t.ok(errsOf(function(b)
		b.tiers[2].kitId = "N_Bush_M"
	end) > 0)
end)

------------------------------------------------------------------------ prices
t.test("the gate lookup is EconBudget's, at every stage", function()
	for order = 1, #Stages do
		t.eq(BlasterTiers.nextGate(Stages, Economy, order), EconBudget.nextGate(Stages, Economy, order), "order " .. order)
	end
end)

t.test("prices follow the stage: the starter is free, the rest are a share of their gate, two significant figures", function()
	local prev = 0
	for _, tier in BlasterTiers.list(Blasters) do
		local price = BlasterTiers.price(Config, tier)
		if tier.id == Blasters.starter then
			t.eq(price, 0)
		else
			local gate = EconBudget.nextGate(Stages, Economy, tier.unlockStage)
			t.ok(price > prev, tier.id .. " costs more than the tier before")
			t.ok(math.abs(price - tier.priceGateShare * gate) <= tier.priceGateShare * gate * 0.05 + 1, tier.id .. " is its share of the gate")
			t.eq(BlasterTiers.roundSig(price, 2), price, tier.id .. " is a round price")
			-- a sink, never a wall: at most the gate it opens beside, and at least a minute of the player's climb
			t.ok(price <= gate, tier.id .. " costs no more than the next gate")
			local minute = EconBudget.progressRate(BudgetCfg, Stages, Economy, tier.unlockStage) * 60
			t.ok(price >= minute, tier.id .. " costs at least a minute of progress")
			prev = price
		end
	end
	t.eq(BlasterTiers.roundSig(1237, 2), 1200)
	t.eq(BlasterTiers.roundSig(45_400, 2), 45_000)
	t.eq(BlasterTiers.roundSig(0, 2), 0)
end)

t.test("blasters are a sink: the reward budget still holds and has no blaster source", function()
	t.eq(#EconBudget.check(BudgetCfg), 0)
	t.eq(EconBudget.source(BudgetCfg, "Blaster"), nil)
	t.ok(EconBudget.totalShare(BudgetCfg) <= BudgetCfg.extraShareCap + 1e-9)
end)

------------------------------------------------------------------------ unlock, buy, equip
t.test("a tier opens at its stage, is bought once, and only owned tiers equip", function()
	local spr = BlasterTiers.tier(Blasters, "Sprinkler")
	local price = BlasterTiers.price(Config, spr)
	t.eq(select(2, BlasterTiers.canBuy(Config, profile(4, 1e12), "Sprinkler")), "Locked", "stage 4: not open")
	t.eq(select(2, BlasterTiers.canBuy(Config, profile(5, price - 1), "Sprinkler")), "NotEnoughCoins")
	local ok, code, p = BlasterTiers.canBuy(Config, profile(5, price), "Sprinkler")
	t.ok(ok and code == "Ok" and p == price, "exactly enough coins")
	t.eq(select(2, BlasterTiers.canBuy(Config, profile(9, 1e12, { "Sprinkler" }), "Sprinkler")), "Owned")
	t.eq(select(2, BlasterTiers.canBuy(Config, profile(80, 1e12), "Laser")), "Invalid")
	t.eq(select(2, BlasterTiers.canBuy(Config, profile(80, 1e12), "SplatPistol")), "Owned", "the starter is always owned")

	t.eq(select(2, BlasterTiers.canEquip(Config, profile(80, 0), "PrismLauncher")), "Locked", "open is not owned")
	t.ok((BlasterTiers.canEquip(Config, profile(80, 0, { "PrismLauncher" }), "PrismLauncher")))
	t.ok((BlasterTiers.canEquip(Config, profile(1, 0), "SplatPistol")))
	t.eq(select(2, BlasterTiers.canEquip(Config, profile(1, 0), 42)), "Invalid")

	t.eq(BlasterTiers.status(Config, profile(1, 0), "SplatPistol"), "Equipped")
	t.eq(BlasterTiers.status(Config, profile(1, 0), "Sprinkler"), "Locked")
	t.eq(BlasterTiers.status(Config, profile(5, price), "Sprinkler"), "Buy")
	t.eq(BlasterTiers.status(Config, profile(5, price - 1), "Sprinkler"), "Short")
	t.eq(BlasterTiers.status(Config, profile(5, 0, { "Sprinkler" }), "Sprinkler"), "Owned")
	t.eq(BlasterTiers.status(Config, profile(5, 0, { "Sprinkler" }, "Sprinkler"), "SplatPistol"), "Owned")
end)

t.test("the new-tier moment: newly open tiers in order, never the starter, never twice", function()
	t.eq(#BlasterTiers.newlyOpen(Blasters, 4, {}), 0)
	local five = BlasterTiers.newlyOpen(Blasters, 5, {})
	t.eq(#five, 1)
	t.eq(five[1], "Sprinkler")
	t.eq(#BlasterTiers.newlyOpen(Blasters, 5, { Sprinkler = true }), 0)
	local all = BlasterTiers.newlyOpen(Blasters, #Stages, nil)
	t.eq(#all, #Blasters.tiers - 1)
	t.eq(all[#all], "PrismLauncher", "newest last")
	t.eq(BlasterTiers.nextLocked(Blasters, 5).id, "BubbleBlaster")
	t.eq(BlasterTiers.nextLocked(Blasters, #Stages), nil)
end)

t.test("the buy takes the coins through Engine.trySpend with the Blaster sink reason", function()
	t.eq(Events.CoinReason.Blaster, "Blaster")
	local s = Env.newSession()
	s.data.coins = 10_000
	t.ok(Env.E.trySpend(s, 4_000, "Blaster"))
	t.eq(s.data.coins, 6_000)
	t.ok(not Env.E.trySpend(s, 7_000, "Blaster"), "not enough: nothing taken")
	t.eq(s.data.coins, 6_000)
end)

------------------------------------------------------------------------ stats
t.test("stat maths: the equipped tier adds to the stands, tree and pets through the one combiner", function()
	local base = { damage = 10, fireRate = 4, range = 60, critChance = 0.08, critMultiplier = 2 }
	local tree = { damage = { percent = 0.2 }, fireRate = { percent = 0.1 }, splash = { flat = 0.1 } }
	local starter = BlasterTiers.combatMods(Blasters, "SplatPistol")
	local s0 = CombatMath.combineStats(base, { tree, starter }, Combat.blaster.caps)
	t.near(s0.damage, 12, 1e-9, "starter adds nothing")
	local storm = BlasterTiers.tier(Blasters, "StormCannon")
	local mods = BlasterTiers.combatMods(Blasters, "StormCannon")
	local s1 = CombatMath.combineStats(base, { tree, mods }, Combat.blaster.caps)
	t.near(s1.damage, 10 * (1 + 0.2 + storm.damage), 1e-9, "percents add with the tree's")
	t.near(s1.fireRate, math.min(Combat.blaster.caps.fireRate, 4 * (1 + 0.1 + storm.fireRate)), 1e-9)
	t.near(s1.range, 60, 1e-9, "range untouched")
	local target = CombatMath.combineTargetStats({ tree, mods }, Combat.blaster.targetCaps)
	t.near(target.splash, math.min(Combat.blaster.targetCaps.splash, 0.1 + storm.splash), 1e-9)
	-- the top tier stacked on a maxed tree never passes the caps
	local huge = { damage = { percent = 5 }, fireRate = { percent = 5 }, splash = { flat = 1 } }
	local top = BlasterTiers.combatMods(Blasters, "PrismLauncher")
	local s2 = CombatMath.combineStats(base, { huge, top }, Combat.blaster.caps)
	t.ok(s2.fireRate <= Combat.blaster.caps.fireRate + 1e-9)
	t.ok(CombatMath.combineTargetStats({ huge, top }, Combat.blaster.targetCaps).splash <= Combat.blaster.targetCaps.splash + 1e-9)
	-- an unknown id counts as the starter, never an error
	t.near(BlasterTiers.combatMods(Blasters, "Nope").damage.percent :: number, 0, 1e-9)
end)

------------------------------------------------------------------------ save field
t.test("save: new players start with the Splat Pistol; an old save gains it without a version bump", function()
	local d = PlayerData.default(1000)
	t.eq(d.blasters.equipped, "SplatPistol")
	t.ok(d.blasters.owned.SplatPistol and d.blasters.seen.SplatPistol)
	local old = PlayerData.default(1000)
	old.blasters = nil
	local versionBefore = old.version
	local m = PlayerData.migrate(old, 2000)
	t.eq(m.version, versionBefore, "no version bump")
	t.eq(m.blasters.equipped, "SplatPistol")
	t.ok(m.blasters.owned.SplatPistol)
	local kept = PlayerData.default(1000)
	kept.blasters = { owned = { SplatPistol = true, Sprinkler = true }, equipped = "Sprinkler", seen = { Sprinkler = true } }
	local k = PlayerData.migrate(kept, 2000)
	t.eq(k.blasters.equipped, "Sprinkler")
	t.ok(k.blasters.owned.Sprinkler)
	local partial = PlayerData.default(1000)
	partial.blasters = { equipped = "SplatPistol" }
	t.ok(PlayerData.migrate(partial, 2000).blasters.owned.SplatPistol, "a half table is filled")
end)

t.test("save: the client copy and the normaliser never pass a bad state on; rebirth keeps every tier", function()
	local d = PlayerData.default(1000)
	d.blasters = { owned = { Sprinkler = true, [3] = true, Bad = "yes" }, equipped = "PrismLauncher", seen = "x" }
	local c = PlayerData.blastersForClient(d.blasters)
	t.eq(c.equipped, "SplatPistol", "equipped must be owned")
	t.ok(c.owned.Sprinkler and c.owned.SplatPistol)
	t.eq(c.owned.Bad, nil)
	local n = BlasterTiers.normalise(Blasters, { owned = { Sprinkler = true, Laser = true }, equipped = "Sprinkler", seen = { Laser = true } })
	t.eq(n.equipped, "Sprinkler")
	t.eq(n.owned.Laser, nil, "unknown tiers dropped")
	t.eq(n.seen.Laser, nil)
	t.ok(n.owned.SplatPistol)
	t.eq(BlasterTiers.normalise(Blasters, 7).equipped, "SplatPistol")
	local cs = PlayerData.toClientState(PlayerData.default(1000), 0, 8, {}, nil)
	t.eq(cs.blasters.equipped, "SplatPistol")
	local r = PlayerData.default(1000)
	r.blasters = { owned = { SplatPistol = true, StormCannon = true }, equipped = "StormCannon", seen = {} }
	local paths = PlayerData.resetForRebirth(r, 0)
	t.eq(table.find(paths, "blasters"), nil)
	t.eq(r.blasters.equipped, "StormCannon", "rebirth keeps the tiers")
end)

------------------------------------------------------------------------ contracts
t.test("contracts: the remote, the player attribute and the analytics events", function()
	local r = Remotes.BlasterAction
	t.ok(r ~= nil and r.kind == "Function" and r.dir == "C2S")
	t.eq(#r.args, 2)
	t.eq(World.PlayerAttributes.BlasterTier, "BlasterTier")
	for name, client in { BlasterBought = false, BlasterEquipped = false, BlastersOpened = true, BlasterRevealShown = true } do
		local spec = Analytics.Custom[name]
		t.ok(spec ~= nil, name)
		t.eq(spec.clientReported, client, name .. " reporter")
	end
end)

------------------------------------------------------------------------ art
t.test("art: every tier has a voxel model with a glowing tank, a grip and a muzzle in front, under 2,500 triangles", function()
	local prevLen = 0
	for _, tier in BlasterTiers.list(Blasters) do
		local p = BlasterArt[tier.kitId]
		t.ok(p ~= nil, tier.kitId .. " has art")
		if p then
			t.eq(#p.boxes % 7, 0)
			t.ok(#p.boxes / 7 <= 160, tier.kitId .. ": at most 160 parts in the fallback")
			t.ok(p.glow >= 1 and p.glow <= #p.colours, tier.kitId .. ": a glow colour")
			local glowBoxes = 0
			for i = 1, #p.boxes, 7 do
				for k = 0, 2 do
					t.ok(p.boxes[i + k] >= 0 and p.boxes[i + 3 + k] <= p.size[k + 1] and p.boxes[i + k] < p.boxes[i + 3 + k], tier.kitId .. ": box inside the grid")
				end
				if p.boxes[i + 6] == p.glow then
					glowBoxes += 1
				end
			end
			t.ok(glowBoxes > 0, tier.kitId .. ": the tank glows")
			t.ok(p.tris <= 2500, tier.kitId .. ": " .. p.tris .. " triangles")
			local lenZ = p.size[3] * p.voxel
			t.ok(p.sockets.muzzle[3] <= -lenZ / 2 + 0.01, tier.kitId .. ": the muzzle is at the front (-Z)")
			t.ok(p.sockets.grip[3] > p.sockets.muzzle[3] + 1, tier.kitId .. ": the grip is behind the nozzle")
			t.ok(lenZ > prevLen, tier.kitId .. ": bigger than the tier before")
			prevLen = lenZ
			local entry = serde.decode("json", fs.readFile("assets/kit/entries/" .. tier.kitId .. ".json"))
			t.eq(entry.texture, "shared", tier.kitId .. ": on the shared atlas")
			t.eq(entry.palettes[1], "hub", tier.kitId .. ": the hub atlas")
			t.eq(entry.tris, p.tris, tier.kitId .. ": BlasterArt is fresh (rerun _export.py)")
		end
	end
end)
return t.finish()
