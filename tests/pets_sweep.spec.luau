--!strict
-- Level all and Fuse all (23 Dec): one press does the whole pen, in the right order, and never more than the single buttons could.
local fs = require("@lune/fs")
local t = require("./lib/t")
local PetSweep = require("../src/Server/Pets/PetSweep")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local L = require("../src/Client/UI/Layout")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local ReadyModel = require("../src/Client/UI/PetsUi/ReadyModel")
local PetsCopy = require("../src/Client/UI/PetsUi/PetsCopy")
K.use(T)

t.test("the team goes first, then the strongest", function()
	local o = PetSweep.order({ { uid = "a", power = 5, equipped = false }, { uid = "b", power = 1, equipped = true }, { uid = "c", power = 9, equipped = false }, { uid = "d", power = 3, equipped = true } })
	t.eq(table.concat(o, ","), "d,b,c,a")
end)

t.test("one run takes every pet as far as it goes", function()
	local left = { a = 3, b = 0, c = 7 }
	local coins = 1000
	local out = PetSweep.run({ "a", "b", "c" }, { function(uid)
		if left[uid] == 0 then
			return { ok = false, code = "NotEnoughXp", cost = 0 }
		end
		left[uid] -= 1
		coins -= 10
		return { ok = true, code = "Ok", cost = 10 }
	end })
	t.eq(out.steps, 10); t.eq(out.pets, 2); t.eq(out.spent, 100); t.eq(coins, 900); t.eq(out.short, false)
	t.eq(left.a + left.c, 0)
end)

t.test("short of coins for one pet does not stop a cheaper one, and is reported", function()
	local coins = 30
	local cost = { big = 100, small = 10 }
	local out = PetSweep.run({ "big", "small" }, { function(uid)
		if coins < cost[uid] then
			return { ok = false, code = "NotEnoughCoins", cost = 0 }
		end
		coins -= cost[uid]
		return { ok = true, code = "Ok", cost = cost[uid] }
	end })
	t.eq(out.steps, 3); t.eq(out.short, true); t.eq(coins, 0)
end)

t.test("a fusion that opens another one is followed up in the same press", function()
	local star, gold = 0, false
	local out = PetSweep.run({ "p" }, {
		function() if star < 2 then star += 1 return { ok = true, code = "Ok", cost = 1 } end return { ok = false, code = "MaxLevel", cost = 0 } end,
		function() if star >= 2 and not gold then gold = true return { ok = true, code = "Ok", cost = 5 } end return { ok = false, code = "Invalid", cost = 0 } end,
	})
	t.eq(out.steps, 3); t.ok(gold); t.eq(out.pets, 1)
end)

t.test("a rule that never says no cannot hang the server", function()
	local out = PetSweep.run({ "x" }, { function() return { ok = true, code = "Ok", cost = 0 } end })
	t.ok(out.steps <= PetSweep.MAX_STEPS)
end)

t.test("the two buttons: always in the page, big enough to touch, clear of everything, words fit", function()
	for _, v in { { 667, 375, true }, { 844, 390, true }, { 390, 844, true }, { 1366, 1024, true }, { 1920, 1080, false }, { 1280, 720, false } } do
		local info = L.compute(v[1] :: number, v[2] :: number, v[3] :: boolean, { top = 58, left = 0, bottom = 0, right = 0 })
		local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
		local b = K.bands(s, false, false, 0)
		local p = PL.page(b.contentW, b.contentH, info.form, info.minTouch, 20, 4, T.edge.button, T.edge.card, false, true)
		local name = v[1] .. "x" .. v[2]
		local sw = p.sweep :: any
		t.ok(sw ~= nil, name)
		t.ok(sw.level.h * info.scale >= 40 and sw.level.w * info.scale >= 90, name .. ": touchable")
		t.ok(p.grid.well.h >= 90, name .. ": the grid keeps a row, " .. p.grid.well.h)
		t.ok(ReadyModel.fits("Level all (88)", sw.level.w - 16 - 28, 9), name .. ": words fit")
		local bad = PL.violations(PL.tree(p, T.edge.button, T.edge.card, 16), PL.GAP)
		t.eq(#bad, 0, name .. ": " .. table.concat(bad, "; "))
	end
end)

t.test("no confirm card and no per-pet calls on the way", function()
	local src = fs.readFile("src/Client/UI/Panels/Pets.luau")
	local a = string.find(src, "local function renderSweep", 1, true) :: number
	local b = string.find(src, "local function favouriteList", 1, true) :: number
	local body = string.sub(src, a, b)
	t.ok(string.find(body, "confirmCard", 1, true) == nil)
	t.ok(string.find(body, "PetsNet.batch(api, op, {}", 1, true) ~= nil)
	for _, k in { "count", "levelled", "fused", "short", "levelNone", "fuseNone" } do
		t.ok(string.find((PetsCopy.sweep :: any)[k], "[\128-\255]") == nil)
	end
end)

return t.finish()
