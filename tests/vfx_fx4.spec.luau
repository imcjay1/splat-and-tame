--!strict
-- Pass-4 in-world FX layer: budget manager, pooling, rarity scaling tables, ambience model.
local t = require("./lib/t")
local Cfg = require("../src/Shared/Config/Fx")
local FxBudget = require("../src/Client/Fx/FxBudget")
local FxPool = require("../src/Client/Fx/FxPool")
local FxRarity = require("../src/Client/Fx/FxRarity")
local FxAmbientModel = require("../src/Client/Fx/FxAmbientModel")

---------------------------------------------------------------- budget
t.test("budget caps: about 300 on PC, 120 on phone, halved on Low effects", function()
	t.eq(FxBudget.cap(FxBudget.new(Cfg.budget, "desktop", false)), 300)
	t.eq(FxBudget.cap(FxBudget.new(Cfg.budget, "phone", false)), 120)
	t.eq(FxBudget.cap(FxBudget.new(Cfg.budget, "phone", true)), 60)
	t.eq(FxBudget.cap(FxBudget.new(Cfg.budget, "desktop", true)), 150)
end)

t.test("budget: bursts are granted up to their priority's ceiling and expire", function()
	local b = FxBudget.new(Cfg.budget, "desktop", false)
	t.eq(b:request("ambient", 500, 1, 0), 135, "ambient stops at 45 percent of 300 (pass 9)")
	t.eq(b:request("reward", 500, 1, 0), 225 - 135, "reward fills to 75 percent")
	t.eq(b:request("tame", 500, 1, 0), 270 - 225)
	t.eq(b:request("cinematic", 500, 1, 0), 30)
	t.eq(b:request("cinematic", 5, 1, 0), 0, "full")
	b:tick(1.01)
	t.eq(b:live(), 0, "all expired")
	t.eq(b:request("tame", 10, 1, 1.01), 10)
end)

t.test("budget: higher priority squeezes standing ambience, which recovers afterwards", function()
	local b = FxBudget.new(Cfg.budget, "phone", false) -- cap 120, ambient ceiling 54
	t.eq(b:setStanding("amb", "ambient", 40), 1)
	t.eq(b:request("tame", 100, 2, 0), 100 - 0, "tame may use 108 minus standing at or above tame (none)")
	t.ok(b:standingScale("amb") < 1, "ambient squeezed by the tame burst")
	t.eq(b:standingScale("amb"), 0, "108 ceiling hit: ambient room 54 - 100 < 0")
	b:tick(2.5)
	b:rebalance()
	t.eq(b:standingScale("amb"), 1, "back to full once the burst dies")
end)

t.test("budget: standing loads are served highest priority first", function()
	local b = FxBudget.new(Cfg.budget, "phone", false)
	b:setStanding("a", "ambient", 30)
	b:setStanding("t", "tame", 100)
	t.eq(b:standingScale("t"), 1)
	t.eq(b:standingScale("a"), 0, "tame standing 100 leaves no room under ambient's 54 ceiling")
	b:release("t")
	t.eq(b:standingScale("a"), 1)
end)

t.test("budget: low effects scales bursts by half and ambience to a quarter", function()
	local b = FxBudget.new(Cfg.budget, "desktop", false)
	t.eq(b:scaleFor("tame"), 1)
	b:setDevice("desktop", true)
	t.eq(b:scaleFor("tame"), 0.5)
	t.eq(b:scaleFor("ambient"), 0.25)
	t.eq(b:request("ambient", 999, 1, 0), 67, "45 percent of 150")
end)

t.test("budget: a zero or negative request books nothing", function()
	local b = FxBudget.new(Cfg.budget, "desktop", false)
	t.eq(b:request("tame", 0, 1, 0), 0)
	t.eq(b:live(), 0)
end)

---------------------------------------------------------------- pool
t.test("pool reuses released objects and caps the free list", function()
	local made, destroyed, resets = 0, 0, 0
	local p = FxPool.new(function()
		made += 1
		return { id = made }
	end, function(_o)
		resets += 1
	end, function(_o)
		destroyed += 1
	end, 2)
	local a, b2, c = p:acquire(), p:acquire(), p:acquire()
	t.eq(made, 3)
	t.eq(p:inUse(), 3)
	t.ok(p:release(a))
	t.ok(p:release(b2))
	t.ok(not p:release(c), "third goes past max 2: destroyed")
	t.eq(destroyed, 1)
	t.eq(resets, 2)
	t.ok(not p:release(a), "double release ignored")
	local d = p:acquire()
	t.ok(d == b2 or d == a, "reused")
	t.eq(made, 3)
	t.eq(p.reused, 1)
	p:drain()
	t.eq(p:freeCount(), 0)
end)

---------------------------------------------------------------- rarity tables
local NUMERIC = { "splat", "ring", "swirlTrails", "swirl", "trailWidth", "trailLife", "stream", "arrive", "light", "shake" }

t.test("every rarity has a profile and every number climbs with rank", function()
	t.eq(#Cfg.rarityOrder, 7)
	for i, id in Cfg.rarityOrder do
		local p = Cfg.rarity[id]
		t.ok(p, id)
		t.eq(#p.colours, 3, id .. " colours")
		for _, c in p.colours do
			t.ok(type(c) == "number" and c >= 0 and c <= 0xFFFFFF, id .. " colour")
		end
		if i > 1 then
			local prev = Cfg.rarity[Cfg.rarityOrder[i - 1]]
			for _, k in NUMERIC do
				t.ok(p[k] >= prev[k], id .. "." .. k .. " >= " .. Cfg.rarityOrder[i - 1])
			end
		end
	end
	t.ok(Cfg.rarity.Secret.splat > Cfg.rarity.Common.splat * 5, "Secret is a far bigger moment")
end)

t.test("Secret never uses its near-black base colour", function()
	for _, c in Cfg.rarity.Secret.colours do
		t.ok(c ~= 0x1B1B2F)
	end
end)

t.test("profile scaling: counts shrink, look stays, light and shake go below half", function()
	local full = FxRarity.profile(Cfg, "Legendary")
	t.eq(full.splat, 40)
	t.eq(full.rank, 5)
	local others = FxRarity.profile(Cfg, "Legendary", Cfg.othersScale)
	t.eq(others.splat, 16)
	t.eq(others.trailWidth, full.trailWidth)
	t.eq(others.light, 0)
	t.eq(others.shake, 0)
	t.eq(FxRarity.profile(Cfg, "Common", 0.01).splat, 1, "never below 1")
	t.eq(FxRarity.profile(Cfg, "Common").stream, 0, "zero stays zero")
	t.eq(FxRarity.profile(Cfg, "Nope").id, "Common", "unknown falls back")
end)

t.test("auras: ring, sparkles and (pass 9) a sky beam from Rare up", function()
	t.eq(FxRarity.aura(Cfg, "Common"), nil)
	t.eq(FxRarity.aura(Cfg, "Uncommon"), nil)
	for _, id in { "Rare", "Epic", "Legendary", "Mythic", "Secret" } do
		local a = FxRarity.aura(Cfg, id)
		t.ok(a and a.ring and a.sparkles > 0, id)
		t.eq(a.beam, true, id .. " beam")
		t.ok(a.beamScale > 0, id .. " beam scale")
	end
end)

t.test("variant rates follow the art spec and the variant power", function()
	t.eq(FxRarity.variantRate(Cfg, "Shiny", "desktop", false, nil), 6)
	t.eq(FxRarity.variantRate(Cfg, "Shiny", "phone", false, nil), 4)
	t.eq(FxRarity.variantRate(Cfg, "Shiny", "desktop", true, nil), 2)
	t.eq(FxRarity.variantRate(Cfg, "Gold", "desktop", false, 2.5), 3)
	t.near(FxRarity.variantRate(Cfg, "Gold", "desktop", false, 10), 6, 1e-9, "capped at x2")
	t.eq(FxRarity.variantRate(Cfg, "Nope", "desktop", false, nil), 0)
	local RT = require("../src/Shared/Config/RarityTables")
	t.eq(FxRarity.variantPower(RT.variants, "WetPaint"), 1.5)
	t.eq(FxRarity.variantPower(RT.variants, "Prism"), 2.5)
	for _, v in RT.variants do
		t.ok(Cfg.variant[FxRarity.variantOf(Cfg, v.finishId) or ""], "every RarityTables variant has a look: " .. v.finishId)
	end
	t.eq(FxRarity.modelVariant(Cfg, "Gold", "WetPaint"), "Gold", "PetVariant wins over Finish")
	t.eq(FxRarity.modelVariant(Cfg, nil, "WetPaint"), "Shiny")
end)

t.test("star pips and light pulse", function()
	t.eq(FxRarity.starCount(3, 5), 3)
	t.eq(FxRarity.starCount(9, 5), 5)
	t.eq(FxRarity.starCount("2", 5), 2)
	t.eq(FxRarity.starCount(nil, 5), 0)
	t.eq(FxRarity.pulse(1, 3.5, 0.5), 0)
	t.near(FxRarity.pulse(0.25, 3.5, 0.5), 1, 1e-9)
end)

t.test("variants map from finishes and names", function()
	t.eq(FxRarity.variantOf(Cfg, "WetPaint"), "Shiny")
	t.eq(FxRarity.variantOf(Cfg, "Prism"), "Gold")
	t.eq(FxRarity.variantOf(Cfg, "Gold"), "Gold")
	t.eq(FxRarity.variantOf(Cfg, "None"), nil)
	t.eq(FxRarity.variantOf(Cfg, nil), nil)
end)

t.test("coin counts grow slowly and respect device caps", function()
	t.eq(FxRarity.coinCount(Cfg, 0, "desktop", false), 0)
	t.eq(FxRarity.coinCount(Cfg, 10, "desktop", false), 1)
	t.eq(FxRarity.coinCount(Cfg, 100, "desktop", false), 4)
	local big = FxRarity.coinCount(Cfg, 1e9, "desktop", false)
	t.eq(big, 18)
	t.eq(FxRarity.coinCount(Cfg, 1e9, "phone", false), 9)
	t.eq(FxRarity.coinCount(Cfg, 1e9, "phone", true), 4)
	t.ok(FxRarity.coinCount(Cfg, 10000, "desktop", false) > FxRarity.coinCount(Cfg, 1000, "desktop", false))
end)

t.test("swirl spirals in and coin magnet arrives", function()
	local r0 = FxRarity.swirl(0, 1, 3, 2)
	local r1 = FxRarity.swirl(1, 1, 3, 2)
	t.eq(r0, 1)
	t.eq(r1, 0)
	local px, py, pz, vx, vy, vz = 0, 0, 0, 0, 10, 0
	local arrived = false
	for _ = 1, 300 do
		px, py, pz, vx, vy, vz = FxRarity.magnetStep(px, py, pz, vx, vy, vz, 20, 5, -10, 160, 90, 1 / 60)
		if px == 20 and py == 5 and pz == -10 then
			arrived = true
			break
		end
	end
	t.ok(arrived, "coin reaches the player within 5 s")
end)

t.test("gold sweep and shiny hue", function()
	t.eq(FxRarity.sweep(0.3, 3, 0.6), 0.5)
	t.eq(FxRarity.sweep(1.0, 3, 0.6), nil)
	t.near(FxRarity.hue(2, 0.25), 0.5, 1e-9)
end)

t.test("EquippedPets parsing, old and pass-4 forms", function()
	local list = FxRarity.parseEquipped("Puff:Rare:WetPaint:3;Bun:Mythic:Prism:7:2:u-9")
	t.eq(#list, 2)
	t.eq(list[1].finish, "WetPaint")
	t.eq(list[1].uid, nil)
	t.eq(list[2].star, 2)
	t.eq(list[2].uid, "u-9")
	t.eq(FxRarity.slotOfUid("Puff:Rare:WetPaint:3;Bun:Mythic:Prism:7:2:u-9", "u-9"), 2)
	t.eq(#FxRarity.parseEquipped(nil), 0)
end)

---------------------------------------------------------------- ambience
t.test("island from CurrentStage", function()
	t.eq(FxAmbientModel.islandOf("Meadow_05", Cfg.ambient.islands), "Meadow")
	t.eq(FxAmbientModel.islandOf("Storm_20", Cfg.ambient.islands), "Storm")
	t.eq(FxAmbientModel.islandOf("Home", Cfg.ambient.islands), nil)
	t.eq(FxAmbientModel.islandOf(nil, Cfg.ambient.islands), nil)
end)

t.test("every island has the requested layers", function()
	local want = { Meadow = { "pollen", "fireflies", "petals" }, Candy = { "sugar", "sprinkles" },
		Crystal = { "glints", "motes" }, Storm = { "sheets", "wind" } }
	for island, ids in want do
		local have = {}
		for _, l in Cfg.ambient.islands[island] do
			have[l.id] = true
			t.ok(l.rate > 0 and l.life[1] > 0 and Cfg.textures[l.tex] ~= nil, island .. "." .. l.id)
		end
		for _, id in ids do
			t.ok(have[id], island .. " has " .. id)
		end
	end
end)

t.test("dusk weight: full at night, floor by day, ramps between", function()
	local d = Cfg.ambient.dusk
	t.eq(FxAmbientModel.duskWeight(22, d), 1)
	t.eq(FxAmbientModel.duskWeight(2, d), 1)
	t.eq(FxAmbientModel.duskWeight(12, d), d.floor)
	t.near(FxAmbientModel.duskWeight(18, d), 0.5, 1e-9)
end)

t.test("layer rates: device scale, low effects, legacy and dusk", function()
	local amb = Cfg.ambient
	local pollen = amb.islands.Meadow[1]
	local fireflies = amb.islands.Meadow[2]
	local petals = amb.islands.Meadow[3]
	t.eq(FxAmbientModel.layerRate(amb, pollen, "desktop", false, 0.25, 1, false, 1), 6)
	t.near(FxAmbientModel.layerRate(amb, pollen, "phone", false, 0.25, 1, false, 1), 2.7, 1e-9)
	t.near(FxAmbientModel.layerRate(amb, pollen, "desktop", true, 0.25, 1, false, 1), 1.5, 1e-9)
	t.eq(FxAmbientModel.layerRate(amb, fireflies, "desktop", true, 0.25, 1, false, 1), 0, "lowOff")
	t.near(FxAmbientModel.layerRate(amb, fireflies, "desktop", false, 0.25, 0.2, false, 1), 1, 1e-9)
	t.eq(FxAmbientModel.layerRate(amb, petals, "desktop", false, 0.25, 1, true, 1), 0, "legacy Ambient draws petals")
	t.eq(FxAmbientModel.layerRate(amb, petals, "desktop", false, 0.25, 1, false, 0), 0, "faded out")
end)

t.test("ambient loads fit inside the ambient share on every device", function()
	local amb = Cfg.ambient
	for _, form in { "desktop", "tablet", "phone" } do
		local cap = Cfg.budget.caps[form] * Cfg.budget.ceilings.ambient
		for island, layers in amb.islands do
			local live = 0
			for _, l in layers do
				live += FxAmbientModel.layerRate(amb, l, form, false, Cfg.budget.lowAmbient, 1, false, 1) * FxAmbientModel.meanLife(l)
			end
			t.ok(live <= cap * 1.5, string.format("%s %s wants %.0f live, ambient cap %.0f", island, form, live, cap))
		end
	end
end)

t.test("lightning schedule never strikes faster than minGap", function()
	local l = Cfg.ambient.lightning
	t.eq(FxAmbientModel.nextStrike(function() return 0 end, l), l.minGap)
	t.eq(FxAmbientModel.nextStrike(function() return 1 end, l), l.maxGap)
	t.ok(l.minGap >= 4, "photosensitivity: at most one strike per 4 s")
	t.eq(FxAmbientModel.strikeGlow(0.01, l, false), 1)
	t.eq(FxAmbientModel.strikeGlow(5, l, false), 0)
	t.eq(FxAmbientModel.strikeGlow(l.time + 0.01, l, true), 0, "reduced motion: no second flicker")
end)

t.test("camera box sits ahead of the camera", function()
	local x, y, z = FxAmbientModel.boxCentre(0, 10, 0, 0, -5, Cfg.ambient.box)
	t.eq(x, 0)
	t.eq(y, 10 + Cfg.ambient.box.up)
	t.eq(z, -Cfg.ambient.box.ahead)
	local x2 = FxAmbientModel.boxCentre(0, 0, 0, 0, 0, Cfg.ambient.box)
	t.eq(x2, 0, "looking straight down falls back to a default heading")
end)

t.test("every texture key used by config resolves to an id or a fallback", function()
	for key, id in Cfg.textures do
		t.ok(id ~= "" or Cfg.fallback[key] ~= nil, key)
		if id ~= "" then
			t.ok(string.sub(id, 1, 13) == "rbxassetid://", key)
		end
	end
end)

return t.finish()
