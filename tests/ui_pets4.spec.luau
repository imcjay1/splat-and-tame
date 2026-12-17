--!strict
-- Pets panel v2 (pets4-ui): the card view-model, sort and filter, team boosts, upgrade plan, the Fuse tab model,
-- hold-to-repeat timing and the collect toast copies line, against the real Config and Shared/Logic/Design4.
local t = require("./lib/t")
local D4 = require("../src/Shared/Logic/Design4")
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Tables = require("../src/Shared/Config/RarityTables") :: any
local Creatures = require("../src/Shared/Config/Creatures") :: any
local Rarities = require("../src/Shared/Config/Rarities") :: any
local Stages = require("../src/Shared/Config/Stages") :: any
local PetsCfg = require("../src/Shared/Config/Pets") :: any
local StatTree = require("../src/Shared/Config/StatTree") :: any
local PetsModel = require("../src/Client/UI/PetsUi/PetsModel")
local FuseModel = require("../src/Client/UI/PetsUi/FuseModel")
local HoldRepeat = require("../src/Client/UI/PetsUi/HoldRepeat")
local CollectCopies = require("../src/Client/UI/PetsUi/CollectCopies")
local PetsCopy = require("../src/Client/UI/PetsUi/PetsCopy")

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do
		m[v.id] = v
	end
	return m
end

local stageByOrder = {}
for _, s in Stages do
	stageByOrder[s.order] = s
end
local creatureById = byId(Creatures)

local function deps(tree: { [string]: number }?): PetsModel.Deps
	return {
		D4 = D4, power = PetPower, variants = Tables.variants, shinyFinishId = Tables.shinyFinishId, goldFinishId = Tables.goldFinishId,
		creatureById = creatureById, rarityById = byId(Rarities), stageByOrder = stageByOrder,
		xpBase = PetsCfg.xpBase, xpStep = PetsCfg.xpStep, tree = tree,
	}
end

local function speciesOf(rarity: string, skip: string?): string
	for _, c in Creatures do
		if c.rarity == rarity and c.id ~= skip then
			return c.id
		end
	end
	error("no species of rarity " .. rarity)
end

local EPIC = speciesOf("Epic")
local COMMON = "PuffBun"
local COMMON2 = speciesOf("Common", "PuffBun")

local function entry(uid: string, creatureId: string, rarity: string, o: any?): any
	local e = { uid = uid, creatureId = creatureId, rarity = rarity, finish = "None", tamedAt = 0, islandId = "Meadow", stageOrder = 1,
		petXp = 0, petLevel = 1, star = 0 }
	for k, v in o or {} do
		e[k] = v
	end
	return e
end

t.test("card power matches the design examples", function()
	local d = deps()
	local s = { pen = {}, copies = {}, pets = { equipped = {} } }
	local c = PetsModel.card(entry("u1", COMMON, "Common"), s, d) :: any
	t.eq(c.power, 100, "first Puff Bun")
	t.eq((PetsModel.card(entry("u2", COMMON, "Common", { finish = "WetPaint" }), s, d) :: any).power, 150, "Shiny")
	t.eq((PetsModel.card(entry("u3", COMMON, "Common", { finish = "Prism" }), s, d) :: any).power, 250, "Gold")
	local epic = PetsModel.card(entry("u4", EPIC, "Epic", { stageOrder = 10, petLevel = 10 }), s, d) :: any
	t.eq(epic.power, 773, "Epic level 10 from Meadow_10")
	t.eq(epic.levelCap, 25)
	t.near(epic.ownBoost, D4.petBoosts(PetPower, epic.trait, 773, 0)[epic.trait], 1e-12)
	t.eq(c.look, nil); t.eq((PetsModel.card(entry("u5", COMMON, "Common", { finish = "WetPaint" }), s, d) :: any).look, "Shiny")
	t.eq((PetsModel.card(entry("u6", COMMON, "Common", { finish = "Aurora" }), s, d) :: any).look, "Gold", "roll-only variants wear the Gold look")
	t.eq((PetsModel.card(entry("u6", COMMON, "Common", { finish = "Aurora" }), s, d) :: any).variant, "Aurora")
end)

t.test("level, XP and upgrade price", function()
	local d = deps()
	t.eq(PetsModel.totalXp(1, 6, 4), 0); t.eq(PetsModel.totalXp(2, 6, 4), 10); t.eq(PetsModel.totalXp(3, 6, 4), 24)
	local s = { copies = {}, pets = { equipped = {} } }
	local c = PetsModel.card(entry("u1", COMMON, "Common", { petXp = 9 }), s, d) :: any
	t.ok(not c.xpReady); t.eq(c.xpShort, 1); t.near(c.xpRatio, 0.9, 1e-9)
	t.eq(c.upgradeCost, 40, "Puff Bun 1 to 2 = 40 coins")
	local ready = PetsModel.card(entry("u1", COMMON, "Common", { petXp = 10 }), s, d) :: any
	t.ok(ready.xpReady)
	local epic = PetsModel.card(entry("u4", EPIC, "Epic", { stageOrder = 10 }), s, d) :: any
	t.eq(epic.upgradeCost, D4.petUpgradeCost(PetPower, "Epic", 1, stageByOrder[10].incomeScale))
	local cheap = PetsModel.card(entry("u4", EPIC, "Epic", { stageOrder = 10 }), s, deps({ PetUpgradeDiscount = 0.15 })) :: any
	t.eq(cheap.upgradeCost, math.floor(epic.upgradeCost * 0.85 + 0.5), "Thrifty discount")
	local capped = PetsModel.card(entry("u9", COMMON, "Common", { petLevel = 99 }), s, d) :: any
	t.eq(capped.level, 10); t.ok(capped.atCap); t.eq(capped.upgradeCost, 0)
	local starred = PetsModel.card(entry("u9", COMMON, "Common", { petLevel = 99, star = 2 }), s, d) :: any
	t.eq(starred.levelCap, 20, "+5 cap a star")
end)

t.test("upgrade plan stops at XP, coins or the cap", function()
	local d = deps()
	local s = { copies = {}, pets = { equipped = {} } }
	local c = PetsModel.card(entry("u1", COMMON, "Common"), s, d) :: any
	local n, spent, why = PetsModel.upgradePlan(c, PetsModel.totalXp(4, 6, 4), 1e9, 10, d)
	t.eq(n, 3); t.eq(why, "Xp")
	t.eq(spent, 40 + D4.petUpgradeCost(PetPower, "Common", 2, 1) + D4.petUpgradeCost(PetPower, "Common", 3, 1))
	n, spent, why = PetsModel.upgradePlan(c, 1e9, 60, 10, d)
	t.eq(n, 1); t.eq(why, "Coins"); t.eq(spent, 40)
	n, _, why = PetsModel.upgradePlan(c, 1e9, 1e12, 50, d)
	t.eq(n, 9); t.eq(why, "Max")
	n, _, why = PetsModel.upgradePlan(c, 1e9, 1e12, 2, d)
	t.eq(n, 2); t.eq(why, nil)
end)

t.test("sort keeps equipped first and is stable; filters", function()
	local d = deps()
	local s = {
		copies = { [COMMON] = 3, [EPIC] = 9 },
		pets = { equipped = { "c" } },
		pen = {
			entry("a", COMMON, "Common", { petLevel = 5, tamedAt = 5 }),
			entry("b", EPIC, "Epic", { tamedAt = 1 }),
			entry("c", COMMON, "Common", { tamedAt = 9 }),
			entry("d", COMMON, "Common", { finish = "WetPaint", tamedAt = 3 }),
		},
	}
	local cards = PetsModel.cards(s, d)
	t.eq(#cards, 4)
	local function ids(list: { PetsModel.Card }): string
		local out = {}
		for _, c in list do
			table.insert(out, c.uid)
		end
		return table.concat(out, ",")
	end
	t.eq(ids(PetsModel.sort(cards, "Power")), "c,b,d,a")
	t.eq(ids(PetsModel.sort(cards, "Level")), "c,a,b,d")
	t.eq(ids(PetsModel.sort(cards, "Newest")), "c,a,d,b")
	t.eq(ids(PetsModel.sort(cards, "Copies")), "c,b,d,a")
	t.eq(ids(PetsModel.filter(cards, "Equipped")), "c")
	t.eq(ids(PetsModel.filter(cards, "Variant")), "d")
	t.eq(#PetsModel.filter(cards, "All"), 4)
	t.eq(ids(PetsModel.filter(cards, "Ready", function(c)
		return c.uid == "a"
	end)), "a")
	t.eq(PetsModel.cycle(PetsModel.SORTS, "Power"), "Rarity"); t.eq(PetsModel.cycle(PetsModel.SORTS, "Newest"), "Ready"); t.eq(PetsModel.cycle(PetsModel.SORTS, "Ready"), "Power")
	t.eq(PetsModel.cycle(PetsModel.SORTS, "??"), "Power")
end)

t.test("Equip Best preview ranks by power; team boosts sum and cap", function()
	local d = deps()
	local s = { copies = {}, pets = { equipped = { "a" } }, pen = {
		entry("a", COMMON, "Common"), entry("b", EPIC, "Epic"), entry("c", COMMON, "Common", { finish = "Prism" }),
	} }
	local cards = PetsModel.cards(s, d)
	t.eq(table.concat(PetsModel.best(cards, 2), ","), "b,c")
	t.ok(PetsModel.bestDiffers(cards, 2))
	t.ok(PetsModel.bestDiffers(cards, 1), "a is not the best")
	local s2 = table.clone(s)
	s2.pets = { equipped = { "b", "c" } }
	t.ok(not PetsModel.bestDiffers(PetsModel.cards(s2, d), 2))
	local team = PetsModel.team(PetsModel.cards(s2, d), d)
	t.eq(team.count, 2)
	t.eq(team.power, (PetsModel.card(s.pen[2], s, d) :: any).power + 250)
	-- a huge pet hits the caps
	local big = { copies = {}, pets = { equipped = { "z" } }, pen = { entry("z", speciesOf("Legendary"), "Legendary", { islandId = "Storm", stageOrder = 80, star = 5, petLevel = 55, finish = "Stormglass" }) } }
	local t2 = PetsModel.team(PetsModel.cards(big, d), d)
	for tr, v in t2.boosts do
		t.ok(v <= PetPower.caps[tr] + 1e-9, "cap " .. tr)
	end
end)

t.test("number text", function()
	t.eq(PetsModel.short(950), "950"); t.eq(PetsModel.short(1000), "1K"); t.eq(PetsModel.short(12400), "12.4K")
	t.eq(PetsModel.short(100000), "100K"); t.eq(PetsModel.short(3.1e6), "3.1M"); t.eq(PetsModel.short(2.25e9), "2.25B")
	t.eq(PetsModel.short(0 / 0), "0")
	t.eq(PetsModel.percent(0.05), "5%"); t.eq(PetsModel.percent(0.126), "13%"); t.eq(PetsModel.percent(0.045), "4.5%"); t.eq(PetsModel.percent(0.03), "3%")
end)

t.test("fuse actions: stars, Shiny, Gold, reasons and substitutes", function()
	local d = deps()
	local s = { copies = { [COMMON] = 7, [COMMON2] = 9 }, pets = { equipped = {} }, pen = {} }
	local c = PetsModel.card(entry("u1", COMMON, "Common", { stageOrder = 8 }), s, d) :: any
	local star = FuseModel.action(c, s, d, "Star", false, 1e9)
	t.ok(star.possible); t.eq(star.need, 5); t.eq(star.haveOwn, 7); t.ok(star.ready)
	t.eq(star.coins, D4.fuseCost(PetPower, "Star", "Common", 0, stageByOrder[8].incomeScale))
	t.eq(star.result.star, 1); t.eq(star.result.power, math.floor(100 * 1.3 * 1.02 ^ 7 + 0.5))
	local shiny = FuseModel.action(c, s, d, "Shiny", false, 1e9)
	t.eq(shiny.need, 20); t.ok(not shiny.enoughCopies); t.ok(not shiny.ready)
	local shinySub = FuseModel.action(c, s, d, "Shiny", true, 1e9)
	t.eq(shinySub.haveSub, 3, "9 other Common copies at 3 for 1"); t.eq(shinySub.have, 10)
	local gold = FuseModel.action(c, s, d, "Gold", false, 1e9)
	t.ok(not gold.possible); t.eq(gold.reason, "NeedShiny"); t.eq(gold.need, 60)
	local poor = FuseModel.action(c, s, d, "Star", false, 10)
	t.ok(not poor.enoughCoins); t.ok(not poor.ready)
	local disc = FuseModel.action(c, s, deps({ FuseDiscount = 0.25 }), "Star", false, 1e9)
	t.eq(disc.coins, math.floor(star.coins * 0.75 + 0.5))

	local sh = PetsModel.card(entry("u2", COMMON, "Common", { finish = "WetPaint", star = 1 }), s, d) :: any
	t.eq(FuseModel.action(sh, s, d, "Shiny", false, 1e9).reason, "AlreadyShiny")
	t.eq(FuseModel.action(sh, s, d, "Gold", false, 1e9).reason, "NeedStars")
	local sh2 = PetsModel.card(entry("u3", COMMON, "Common", { finish = "WetPaint", star = 2 }), s, d) :: any
	local g = FuseModel.action(sh2, s, d, "Gold", false, 1e9)
	t.ok(g.possible); t.eq(g.result.look, "Gold")
	local gd = PetsModel.card(entry("u4", COMMON, "Common", { finish = "Prism", star = 5 }), s, d) :: any
	t.eq(FuseModel.action(gd, s, d, "Star", false, 1e9).reason, "MaxStars")
	t.eq(FuseModel.action(gd, s, d, "Shiny", false, 1e9).reason, "AlreadyGold")
	t.eq(FuseModel.action(gd, s, d, "Gold", false, 1e9).reason, "AlreadyGold")
	t.eq(FuseModel.primary(gd, s, d), nil, "a 5-star Gold pet is finished")
	local au = PetsModel.card(entry("u5", COMMON, "Common", { finish = "Aurora" }), s, d) :: any
	t.ok(FuseModel.action(au, s, d, "Star", false, 1e9).possible, "stars on any variant, as the server")
	t.eq(FuseModel.action(au, s, d, "Shiny", false, 1e9).reason, "AlreadyGold")
	t.eq(#FuseModel.actions(c, s, d, false, 0), 3)
	t.eq(FuseModel.FEATURE.Shiny, "MakeShiny"); t.eq(FuseModel.FEATURE.Gold, "MakeGold"); t.eq(FuseModel.FEATURE.Star, "Fusion")
end)

t.test("Gold from fusion on a Puff Bun is 95 copies (design example)", function()
	local total = 0
	for s = 0, 1 do
		total += D4.fuseCopies(PetPower, "Star", "Common", s) :: number
	end
	total += PetPower.shinyCopies.Common + PetPower.goldCopies.Common
	t.eq(total, 95)
end)

t.test("species need for the toast", function()
	local d = deps()
	local s = { copies = { [COMMON] = 4 }, pets = { equipped = {} }, pen = { entry("u1", COMMON, "Common", { star = 1 }) } }
	local have, need = FuseModel.speciesNeed(PetsModel.cards(s, d), s, d, COMMON, "Common")
	t.eq(have, 4); t.eq(need, 10, "the owned pet's next star")
	local h2, n2 = FuseModel.speciesNeed({}, s, d, EPIC, "Epic")
	t.eq(h2, 0); t.eq(n2, 2, "first star of an Epic")
end)

t.test("collect toast copies line", function()
	local tpl, ready = PetsCopy.toast.collectCopies, PetsCopy.toast.collectReady
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", true, 4, 5), "Puff Bun collected. Copies 4/5")
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", false, 4, 5), "Puff Bun collected", "hidden until Fusion")
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", false, 6, 5), "Puff Bun collected", "hidden until Fusion (QA B9)")
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", true, 6, 5), "Puff Bun collected. Ready to fuse", "never 6/5")
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", true, 5, 5), "Puff Bun collected. Ready to fuse")
	t.eq(CollectCopies.text(tpl, ready, "Puff Bun collected", true, 4, nil), "Puff Bun collected")
	t.eq(CollectCopies.text(tpl, ready, "100% collected", true, 1, 2), "100% collected. Copies 1/2", "no pattern escapes")
	t.eq(CollectCopies.have({ copies = 7 }, 3), 7, "server count wins")
	t.eq(CollectCopies.have({ creatureId = "X" }, 3), 3)
	t.eq(CollectCopies.have({ copies = 0 / 0 }, nil), nil)
end)

t.test("hold to repeat stays under the remote limit and grows the batch", function()
	local h = HoldRepeat.new()
	t.eq(HoldRepeat.press(h), 1)
	local fires, levels = 1, 1
	local times = { 0 }
	local clock = 0
	for _ = 1, 300 do -- 5 s at 60 fps
		clock += 1 / 60
		local n = HoldRepeat.step(h, 1 / 60)
		if n then
			fires += 1
			levels += n
			table.insert(times, clock)
			t.ok(n >= 1 and n <= 10)
		end
	end
	t.ok(times[2] >= HoldRepeat.config.delay - 1e-9, "first repeat after the delay")
	for i = 3, #times do
		t.ok(times[i] - times[i - 1] >= 0.25 - 1e-6, "never faster than 4 a second")
	end
	t.ok(fires >= 14 and fires <= 17, "about 15 calls in 5 s: " .. fires)
	t.ok(levels > 80, "batches grow to 10 levels a call")
	HoldRepeat.release(h)
	t.eq(HoldRepeat.step(h, 1), nil)
	local h2 = HoldRepeat.new()
	HoldRepeat.press(h2)
	t.ok(HoldRepeat.step(h2, 5) ~= nil); t.eq(HoldRepeat.step(h2, 0), nil, "a long frame fires once")
end)

t.test("copy table: UK English, no emojis, every code mapped", function()
	for _, code in { "Locked", "Invalid", "MaxLevel", "NotEnoughXp", "NotEnoughCoins", "NotEnoughCopies", "NoSlot", "RateLimited", "Busy" } do
		t.ok((PetsCopy.codes :: any)[code] ~= nil, code)
	end
	local function walk(v: any)
		if type(v) == "string" then
			t.ok(not string.find(v, "[\240-\244]"), "no emoji: " .. v)
			t.ok(not string.find(string.lower(v), "color"), "UK spelling: " .. v)
			t.ok(not string.find(string.lower(v), "bot"), "no bot wording: " .. v)
		elseif type(v) == "table" then
			for _, x in v do
				walk(x)
			end
		end
	end
	walk(PetsCopy)
	t.eq(PetsCopy.render("{a} and {b}", { a = 1 }), "1 and {b}")
	for _, s in PetsModel.SORTS do
		t.ok((PetsCopy.sort :: any)[s] ~= nil, s)
	end
	for _, f in PetsModel.FILTERS do
		t.ok((PetsCopy.filter :: any)[f] ~= nil, f)
	end
	t.ok(StatTree.nodes ~= nil)
end)

t.test("parity with the server's Logic/PetMath (power, upgrade plan, fuse plan)", function()
	local PetMath = require("../src/Shared/Logic/PetMath") :: any
	local Progression = require("../src/Shared/Config/Progression") :: any
	local cfg = { PetPower = PetPower, RarityTables = Tables, Pets = PetsCfg, Stages = Stages, CreatureById = creatureById,
		RarityById = byId(Rarities), Progression = Progression }
	local ctx = PetMath.context(D4, cfg)
	local d = deps({ PetUpgradeDiscount = 0.15, FuseDiscount = 0.25 })
	local copies = { [COMMON] = 12, [COMMON2] = 10, [speciesOf("Common", COMMON2)] = 2, [EPIC] = 3 }
	local cases = {
		entry("a", COMMON, "Common", { petXp = 200, stageOrder = 8 }),
		entry("b", COMMON, "Common", { petXp = 50, petLevel = 3, star = 2, finish = "WetPaint", stageOrder = 14 }),
		entry("c", EPIC, "Epic", { petXp = 3000, petLevel = 9, star = 4, stageOrder = 30, islandId = "Meadow" }),
		entry("e", EPIC, "Epic", { petXp = 0, finish = "Prism", star = 5, stageOrder = 61 }),
	}
	for _, e in cases do
		local s = { copies = copies, pets = { equipped = {} } }
		local c = PetsModel.card(e, s, d) :: any
		t.eq(c.power, PetMath.powerOf(ctx, e), "power " .. e.uid)
		t.eq(c.levelCap, PetMath.levelCap(ctx, e), "cap " .. e.uid)
		for _, coins in { 0, 100, 5000, 1e7, 1e12 } do
			for _, levels in { 1, 3, 10 } do
				local plan = PetMath.planUpgrade(ctx, e, levels, coins, 0.15)
				local n, spent = PetsModel.upgradePlan(c, e.petXp, coins, levels, d)
				t.eq(n, plan.levels, "levels " .. e.uid .. " " .. coins .. " " .. levels)
				t.eq(spent, plan.cost, "cost " .. e.uid)
			end
			for _, action in { "Star", "Shiny", "Gold" } do
				for _, sub in { false, true } do
					local plan = PetMath.planFuse(ctx, e, action, sub, copies, coins, 0.25)
					local a = FuseModel.action(c, s, d, action, sub, coins)
					t.eq(a.ready, plan.ok, string.format("fuse %s %s sub=%s coins=%s (%s)", e.uid, action, tostring(sub), tostring(coins), plan.code))
					if plan.ok then
						t.eq(a.coins, plan.cost); t.eq(a.result.star, plan.star)
					end
				end
			end
		end
	end
end)

t.test("QA pass 4 fixes: slot copy, icon stand-in, pass offer, padlock placement", function()
	local fs = require("@lune/fs")
	local NP = require("../src/Client/UI/NotifyPrep") :: any
	local Copy = require("../src/Client/UI/Copy") :: any
	local ctx = { islandName = function(_: string): string? return nil end, copy = Copy, hasToast = function(k: string): boolean
		return Copy.toast(k) ~= nil
	end }
	local one = NP.prepare("PetSlotGained", { slots = 1 }, ctx)
	t.eq(one.key, "PetSlotGainedOne"); t.eq(Copy.render(Copy.toast(one.key).text, one.params), "New pet slot unlocked")
	local two = NP.prepare("PetSlotGained", { slots = 2 }, ctx)
	t.eq(Copy.render(Copy.toast(two.key).text, two.params), "2 new pet slots")
	local Text = require("../src/Client/UI/PetsUi/PetIconText")
	t.eq(Text.initials("Clovertoe"), "Cl"); t.eq(Text.initials("Puff Bun"), "PB"); t.eq(Text.initials(""), "?"); t.eq(Text.initials(nil), "?")
	-- every Pets surface draws through PetIcon, which never draws nothing (B11)
	for _, f in { "PetsUi/PetCard", "PetsUi/DetailCard", "PetsUi/UpgradeSection", "PetsUi/FuseCeremony", "Panels/Pets" } do
		local src = fs.readFile("src/Client/UI/" .. f .. ".luau")
		t.ok(string.find(src, "Ui.creatureIcon(", 1, true) == nil, f .. " uses PetIcon")
	end
	local pets = fs.readFile("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(pets, "onboardingActive()", 1, true) ~= nil, "pass offer hidden in onboarding (B1)")
	t.ok(string.find(pets, "equipped < open", 1, true) ~= nil, "pass offer only with full slots (B1)")
	t.ok(string.find(pets, "AnchorPoint = Vector2.new(1, 0.5)", 1, true) ~= nil, "padlock at the tab edge (B10)")
	local hook = fs.readFile("src/Client/UI/PetsUi/CollectHook.luau")
	t.ok(string.find(hook, "PetsDeps.locked(\"Fusion\")", 1, true) ~= nil, "toast reads the Unlock attribute (B9)")
end)

return t.finish()
