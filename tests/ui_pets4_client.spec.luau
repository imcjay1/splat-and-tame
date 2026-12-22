--!strict
-- Follower pets on the client (pets4-ui): the pass 4 EquippedPets reader, the attack lunge curve, and VariantSpec
-- against assets/creatures/pass4_variants.json (the JSON is the source; this fails if the Luau mirror drifts).
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local PetAttr = require("../src/Client/Pets/PetAttr")
local PetLunge = require("../src/Client/Pets/PetLunge")
local VariantSpec = require("../src/Client/Pets/VariantSpec")

local function hex(s: string): number
	return tonumber(s, 16) :: number
end

t.test("EquippedPets: the client reads the pass 4 star and uid fields (shared PetAttr)", function()
	local a = PetAttr.parse("PuffBun:Common:None:3;Glintpip:Rare:WetPaint:7")
	t.eq(#a, 2); t.eq(a[1].star, 0); t.eq(a[2].finish, "WetPaint"); t.eq(a[2].level, 7)
	local new = PetAttr.parse("PuffBun:Common:Prism:12:3:c_ab12-cd_42;Glintpip:Rare:None:2:5:")
	t.eq(#new, 2); t.eq(new[1].star, 3); t.eq(new[1].uid, "c_ab12-cd_42"); t.eq(new[2].star, 5); t.eq(new[2].uid, "", "empty uid keeps the entry")
	t.ok(PetAttr.sameLook(new[1], { creatureId = "PuffBun", rarity = "Common", finish = "Prism", level = 1, star = 0 }), "stars re-dress, never rebuild")
	t.ok(not PetAttr.sameLook(new[1], { creatureId = "PuffBun", rarity = "Common", finish = "None", level = 1, star = 3 }), "a new variant rebuilds")
	t.ok(fs.readFile("src/Client/Pets/PetAttr.luau") == fs.readFile("src/Server/Pets/PetAttr.luau"), "client copy byte-identical")
	t.ok(string.find(fs.readFile("src/Client/Pets/PetController.luau"), "require(script.Parent.PetAttr)", 1, true) ~= nil)
end)

t.test("lunge: winds up, strikes, comes home", function()
	local total = PetLunge.duration()
	t.ok(total > 0.3 and total < 0.8, "short: " .. total)
	local f0 = PetLunge.sample(0, 10)
	t.eq(f0, 0)
	local back = PetLunge.sample(PetLunge.config.windup * 0.99, 10)
	t.ok(back < 0, "leans back first")
	local peak = PetLunge.sample(PetLunge.config.windup + PetLunge.config.strike - 1e-4, 10)
	t.near(peak, PetLunge.config.reach, 0.02)
	local near = PetLunge.sample(PetLunge.config.windup + PetLunge.config.strike - 1e-4, 2)
	t.ok(near <= 1 + 1e-6, "never past half the distance")
	local f, lift, tilt, done = PetLunge.sample(total + 0.01, 10)
	t.eq(f, 0); t.eq(lift, 0); t.eq(tilt, 0); t.ok(done)
	local _, _, _, mid = PetLunge.sample(total * 0.5, 10)
	t.ok(not mid)
	t.ok(PetLunge.config.cooldown >= 0.35, "one lunge per pet hit window")
end)

t.test("VariantSpec mirrors pass4_variants.json", function()
	local j = serde.decode("json", fs.readFile("assets/creatures/pass4_variants.json")) :: any
	t.eq(VariantSpec.version, j.version)
	local sh, go = j.variants.Shiny, j.variants.Gold
	for island, h in sh.shinyTint do
		t.eq((VariantSpec.shiny.shinyTint :: any)[island], hex(h), "tint " .. island)
	end
	local sp = sh.sparkle.ParticleEmitter
	local ms = VariantSpec.shiny.sparkle
	t.eq(ms.rate, sp.Rate); t.eq(ms.phoneRate, sp.phoneRate); t.eq(ms.lowEffectsRate, sp.lowEffectsRate)
	t.eq(ms.texture, sp.Texture); t.eq(ms.lightEmission, sp.LightEmission)
	t.eq(ms.colours[1], hex(sp.Color[1])); t.eq(ms.colours[2], hex(sp.Color[2]))
	t.eq(ms.lifetime[1], sp.Lifetime[1]); t.eq(ms.lifetime[2], sp.Lifetime[2])
	t.eq(ms.speed[1], sp.Speed[1]); t.eq(ms.speed[2], sp.Speed[2])
	for i, k in sp.Size do
		t.eq(ms.size[i][1], k[1]); t.eq(ms.size[i][2], k[2])
	end
	local pl = sh.glow.PointLight
	t.eq(VariantSpec.shiny.light.colour, hex(pl.Color)); t.eq(VariantSpec.shiny.light.brightness, pl.Brightness); t.eq(VariantSpec.shiny.light.range, pl.Range)
	t.ok(string.find(sh.texture.fallbackNoUpload, "FillTransparency " .. tostring(VariantSpec.shiny.highlight.fillTransparency), 1, true) ~= nil)
	t.ok(string.find(sh.texture.fallbackNoUpload, "OutlineTransparency " .. tostring(VariantSpec.shiny.highlight.outlineTransparency), 1, true) ~= nil)
	t.ok(string.find(sh.neonParts, tostring(VariantSpec.shiny.neonHueShift), 1, true) ~= nil)

	local gs = go.shine.ParticleEmitter
	local mg = VariantSpec.gold.shine
	t.eq(mg.rate, gs.Rate); t.eq(mg.phoneRate, gs.phoneRate); t.eq(mg.lowEffectsRate, gs.lowEffectsRate)
	t.eq(mg.colours[1], hex(gs.Color[1])); t.eq(mg.colours[2], hex(gs.Color[2])); t.eq(mg.lightEmission, gs.LightEmission)
	t.eq(VariantSpec.gold.light.colour, hex(go.glow.PointLight.Color)); t.eq(VariantSpec.gold.light.brightness, go.glow.PointLight.Brightness)
	t.eq(VariantSpec.gold.light.range, go.glow.PointLight.Range)
	t.ok(string.find(go.texture.fallbackNoUpload, string.format("%06X", VariantSpec.gold.metal), 1, true) ~= nil, "fallback metal colour")
	t.ok(string.find(go.texture.fallbackNoUpload, "Metal", 1, true) ~= nil)
	t.ok(string.find(go.neonParts, string.format("%06X", VariantSpec.gold.neon), 1, true) ~= nil, "gold neon")
	t.ok(string.find(go.texture.materialWithTexture, "Reflectance " .. tostring(VariantSpec.gold.reflectance), 1, true) ~= nil)
end)

t.test("tiers and lookups", function()
	t.eq(VariantSpec.variantOf("WetPaint"), "Shiny"); t.eq(VariantSpec.variantOf("Prism"), "Gold"); t.eq(VariantSpec.variantOf("Aurora"), "Gold")
	t.eq(VariantSpec.variantOf("None"), "None"); t.eq(VariantSpec.variantOf(nil), "None")
	t.eq(VariantSpec.fuseTier(0), 1); t.eq(VariantSpec.fuseTier(1), 1); t.eq(VariantSpec.fuseTier(2), 2); t.eq(VariantSpec.fuseTier(3), 2)
	t.eq(VariantSpec.fuseTier(4), 3); t.eq(VariantSpec.fuseTier(5), 3); t.eq(VariantSpec.fuseTier(0 / 0), 1)
	local md = fs.readFile("assets/creatures/PASS4_VARIANTS.md")
	t.ok(string.find(md, "| 2 | x" .. tostring(VariantSpec.tiers[2].scale), 1, true) ~= nil, "tier 2 scale")
	t.ok(string.find(md, "| 3 | x" .. tostring(VariantSpec.tiers[3].scale), 1, true) ~= nil, "tier 3 scale")
	for id in VariantSpec.tierLooks do
		t.ok(string.find(md, "| " .. id .. " |", 1, true) ~= nil, "tier look for a listed pet: " .. id)
	end
	t.eq(VariantSpec.atlas("NoSuchPet", "Shiny"), nil, "missing species: fallback")
	VariantSpec.atlasIds.ZzTest = { Shiny = "rbxassetid://123", Gold = "not an id" }
	t.eq(VariantSpec.atlas("ZzTest", "Shiny"), "rbxassetid://123"); t.eq(VariantSpec.atlas("ZzTest", "Gold"), nil)
	VariantSpec.atlasIds.ZzTest = nil
	t.eq(VariantSpec.rate(VariantSpec.shiny.sparkle, false, false), 6); t.eq(VariantSpec.rate(VariantSpec.shiny.sparkle, true, false), 4)
	t.eq(VariantSpec.rate(VariantSpec.shiny.sparkle, true, true), 2)
	t.near(VariantSpec.shiftHue(0.8, 0.42), 0.22, 1e-9)
end)

t.test("atlas ids mirror pass4_assets.json", function()
	local j = serde.decode("json", fs.readFile("assets/creatures/pass4_assets.json")) :: any
	local n = 0
	for _, grp in { "live", "original", "pass4", "set3", "store12" } do
		for id, row in j[grp] do
			for _, v in { "Shiny", "Gold" } do
				if row[v] then
					n += 1
					t.eq(VariantSpec.atlas(id, v), row[v], id .. " " .. v)
				end
			end
		end
	end
	local mine = 0
	for _, row in VariantSpec.atlasIds do
		mine += (if row.Shiny then 1 else 0) + (if row.Gold then 1 else 0)
	end
	t.eq(mine, n, "no extra ids")
	t.ok(n > 100)
end)

return t.finish()
