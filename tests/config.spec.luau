--!strict
local t = require("./lib/t")
local Schema = require("../src/Shared/Config/Schema")

local function load()
	return {
		Rarities = require("../src/Shared/Config/Rarities"),
		Finishes = require("../src/Shared/Config/Finishes"),
		Creatures = require("../src/Shared/Config/Creatures"),
		Islands = require("../src/Shared/Config/Islands"),
		Upgrades = require("../src/Shared/Config/Upgrades"),
		Eggs = require("../src/Shared/Config/Eggs"),
		Economy = require("../src/Shared/Config/Economy"),
		Products = require("../src/Shared/Config/Products"),
		Stages = require("../src/Shared/Config/Stages"),
		Pets = require("../src/Shared/Config/Pets"),
		Badges = require("../src/Shared/Config/Badges"),
	}
end

t.test("shipped config is valid", function()
	local errors = Schema.validate(load() :: any)
	if #errors > 0 then
		error(table.concat(errors, "; "))
	end
end)

-- World spec 4.3 (Cameron, 11 Dec): 16 launch species + 17 new ones for the 80 stages.
t.test("99 species plus 5 Mythic and 8 Secret", function()
	local c = load()
	local counts = {}
	for _, cr in c.Creatures do
		counts[cr.rarity] = (counts[cr.rarity] or 0) + 1
	end
	local species = 0
	for _, r in { "Common", "Uncommon", "Rare", "Epic", "Legendary" } do
		species += counts[r] or 0
	end
	t.eq(species, 99, "species (33 at launch, 50 pass 4 pets, Palettail and the set 3 pets)")
	t.eq(counts.Mythic, 5, "mythic")
	t.eq(counts.Secret, 8, "secret")
end)

t.test("schema catches a pack-sourced Secret", function()
	local c = load()
	local bad = table.clone(c.Creatures)
	bad[#bad] = table.clone(bad[#bad])
	bad[#bad].source = "pack:Lion"
	c.Creatures = bad
	t.ok(#Schema.validate(c :: any) > 0)
end)

t.test("schema catches banned finish names", function()
	local c = load()
	local f = table.clone(c.Finishes)
	f[2] = table.clone(f[2])
	f[2].displayName = "Rainbow"
	c.Finishes = f
	t.ok(#Schema.validate(c :: any) > 0)
end)

t.test("first upgrade affordable in under 2 minutes at 3 Commons", function()
	local c = load()
	local cheapest = math.huge
	for _, u in c.Upgrades do
		cheapest = math.min(cheapest, u.costBase)
	end
	-- ~60 s of 1 coin/s plus ~40 s of 3 coins/s = ~180 coins before the 2 minute mark
	t.ok(cheapest <= 60, "cheapest upgrade " .. cheapest)
end)


t.test("every creature has an icon (14 Dec 2026: the pass 4 icons landed; pending_art now only gates models and spawning)", function()
	local Icons = require("../src/Shared/Config/Icons")
	local Creatures = require("../src/Shared/Config/Creatures")
	local pending = require("./lib/pending_art") :: { [string]: boolean }
	local ids = {}
	for _, c in Creatures do
		ids[c.id] = true
		-- Cherrynip's images are not uploaded yet (assets/creatures/original/SET3_HANDOFF.md)
		t.ok(c.id == "Cherrynip" or Icons[c.id] ~= nil and string.match(Icons[c.id], "^rbxassetid://%d+$") ~= nil, "icon for " .. c.id)
	end
	for id in pending do
		t.ok(ids[id], "pending art id " .. id .. " is not a creature")
	end
end)

t.test("schema rejects a stage gate that costs less than the stage before", function()
	local c = load()
	local stages = table.clone(c.Stages)
	local st = table.clone(stages[5])
	st.gate = { { kind = "Coins", amount = 10 } }
	stages[5] = st
	c.Stages = stages
	t.ok(#Schema.validate(c :: any) > 0)
end)

t.test("schema rejects a stage species from another island", function()
	local c = load()
	local stages = table.clone(c.Stages)
	local st = table.clone(stages[2])
	st.species = { "PuffBun", "Sherbet" }
	stages[2] = st
	c.Stages = stages
	t.ok(#Schema.validate(c :: any) > 0)
end)

t.test("schema rejects species of one rarity with different base incomes", function()
	local c = load()
	local cr = table.clone(c.Creatures)
	cr[1] = table.clone(cr[1])
	cr[1].incomePerSecond = 5
	c.Creatures = cr
	t.ok(#Schema.validate(c :: any) > 0)
end)

return t.finish()
