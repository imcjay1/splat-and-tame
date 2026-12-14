--!strict
local t = require("./lib/t")
local Theme = require("../src/Client/UI/Theme")
local Assets = require("../src/Client/UI/Assets")
local IconShapes = require("../src/Client/UI/IconShapes")

t.test("fitSize shrinks long text to one line and never leaves the range", function()
	t.eq(Theme.fitSize("Hi", 400, 10, 16), 16)
	local long = Theme.fitSize("Golden Flock in 12:34", 200, 10, 16, "heavy")
	t.ok(long >= 10 and long <= 16, "in range")
	t.ok(long * 0.62 * 21 <= 200, "fits the width")
	t.eq(Theme.fitSize("Golden Flock in 12:34", 20, 10, 16), 10)
	t.eq(Theme.fitSize("", 0, 10, 16), 10)
end)

t.test("every atlas glyph has an intentional shape fallback", function()
	for _, name in Assets.glyphNames do
		t.ok(IconShapes.get(name) ~= nil, "no shape for " .. name)
	end
	for _, key in { "coin", "coin_stack", "chest_daily", "chest_daily_open", "clover", "chest" } do
		t.ok(IconShapes.get(key) ~= nil, "no shape for " .. key)
	end
end)

t.test("shape parts stay inside the unit square", function()
	for name, parts in IconShapes.shapes do
		t.ok(#parts >= 1, name .. " is empty")
		for _, p in parts do
			t.ok(p.x - p.w / 2 >= -0.1 and p.x + p.w / 2 <= 1.1 and p.y - p.h / 2 >= -0.1 and p.y + p.h / 2 <= 1.1, name .. " part leaves the box")
		end
	end
end)

t.test("full-colour art is flagged so it is never tinted", function()
	for _, k in { "coin", "coin_stack", "chest_daily", "chest_daily_open", "shop_VIP", "shop_DoubleCoins" } do
		t.eq((Assets.images[k] :: any).colour, true)
	end
	t.eq((Assets.get("index") :: any).colour, nil)
end)

t.test("shop key uses the uploaded product art", function()
	t.eq(Assets.shopKey("VIP"), "shop_VIP")
	t.eq(Assets.shopFallbackIcon.VIP, "crown")
end)

local PM = require("../src/Client/UI/PanelModels")
local Copy = require("../src/Client/UI/Copy")
local labels: any = {
	island = "Island", caught = "Caught", first = "First caught", income = "Earns", anyIsland = "Any island",
	hintIsland = Copy.panels.indexHintIsland, hintAny = Copy.panels.indexHintAny, unknown = "???",
}
local function entry(found: boolean, firstAt: number): any
	return { id = "PuffBun", name = "Puff Bun", rarity = "Common", rank = 1, colour = 0, found = found, count = 3, finishes = 0, firstAt = firstAt, income = 2.5, island = "Meadow" }
end

t.test("index detail for a found creature lists island, caught, first date, income", function()
	local d = PM.indexDetail(entry(true, 1765324800), "Puffmeadow", labels, function(n: number) return tostring(n) .. "/s" end, Copy.render)
	t.eq(d.found, true)
	t.eq(d.title, "Puff Bun")
	t.eq(#d.rows, 4)
	t.eq(d.rows[1].value, "Puffmeadow")
	t.eq(d.rows[2].value, "x3")
	t.eq(d.rows[3].label, "First caught")
	t.eq(d.rows[3].value, "10 Dec 2025")
	t.eq(d.rows[4].value, "2.5/s")
end)

t.test("index detail hides the date when unknown and shows a hint when undiscovered", function()
	local d = PM.indexDetail(entry(true, 0), nil, labels, function(n: number) return "x" end, Copy.render)
	t.eq(#d.rows, 3)
	t.eq(d.rows[1].value, "Any island")
	local u = PM.indexDetail(entry(false, 0), "Puffmeadow", labels, function(n: number) return "x" end, Copy.render)
	t.eq(u.found, false); t.eq(u.title, "???"); t.eq(#u.rows, 0)
	t.ok(string.find(u.hint :: string, "Puffmeadow", 1, true) ~= nil)
	t.eq(PM.indexDetail(entry(false, 0), nil, labels, function(n: number) return "x" end, Copy.render).hint, Copy.panels.indexHintAny)
end)

local HM = require("../src/Client/UI/HudModel")

t.test("gain tiers by share of the balance", function()
	t.eq(HM.gainTier(5, 1000), "small")
	t.eq(HM.gainTier(100, 1000), "big")
	t.eq(HM.gainTier(500, 1000), "huge")
	t.eq(HM.gainTier(5, 0), "huge")
end)

t.test("income float gathers ticks and fires at most once per interval", function()
	local f = HM.newIncomeFloat()
	t.eq(HM.stepIncomeFloat(f, 0.4, 1, 3), nil)
	t.eq(HM.stepIncomeFloat(f, 0.4, 1, 3), nil)
	t.eq(HM.stepIncomeFloat(f, 0.4, 1, 3), 1) -- 1.2 coins after 3 s
	t.eq(HM.stepIncomeFloat(f, 5, 1, 3), nil) -- interval restarted
	local g = HM.newIncomeFloat()
	t.eq(HM.stepIncomeFloat(g, 0.1, 5, 3), nil) -- less than a whole coin: wait
	t.eq(HM.stepIncomeFloat(g, 1, 0.1, 3), 1)
end)

t.test("attention goes to Daily, then Index, never Rebirth", function()
	t.eq(HM.attention({ daily = true, index = 2 }), "daily")
	t.eq(HM.attention({ daily = false, index = 1 }), "index")
	t.eq(HM.attention({ rebirth = true }), nil)
end)

-- Every icon key written as a literal in the UI must be a real Assets key, or a missing glyph silently draws a disc.
local fs = require("@lune/fs")
local Icons7 = require("../src/Shared/Ui/Icons7") :: any
t.test("every literal icon key in src/Client/UI is an Assets key", function()
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.match(name, "%.luau$") then
				local src = fs.readFile(path)
				for key in string.gmatch(src, 'icon = "([%w_]+)"') do
					-- pass 7: a ui7 voxel icon key (Assets.ui7, ids from Shared/Ui/Icons7) is a real key too
					t.ok(Assets.images[key] ~= nil or Assets.ui7[key] ~= nil or Icons7.ids[key] ~= nil, path .. ": unknown icon key " .. key)
				end
				for key in string.gmatch(src, 'Ui%.icon%("([%w_]+)"') do
					t.ok(Assets.images[key] ~= nil or Assets.ui7[key] ~= nil or Icons7.ids[key] ~= nil, path .. ": unknown icon key " .. key)
				end
			end
		end
	end
	walk("src/Client/UI")
	for _, k in { "note", "clock", "sparkle", "lightning", "arrowRight" } do
		t.ok(Assets.images[k] ~= nil, k)
	end
end)

return t.finish()
