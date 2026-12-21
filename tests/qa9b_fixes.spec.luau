--!strict
-- Pass 9 QA leftovers (qa/pass9_report.md): the tame reveal's last line clear of the card edge and the coin fly-in
-- (m3), no idle Arrow_Stand BillboardGuis (m8), and a pod Buy away from the shop that says why (m9).
local fs = require("@lune/fs")
local t = require("./lib/t")
local CardLayout = require("../src/Client/UI/CardLayout")
local Copy = require("../src/Client/UI/Copy") :: any

t.test("m8: a stand builds its guide arrow only while it shows", function()
	local s = fs.readFile("src/Client/UI/Stands.luau")
	local n = 0
	for _ in string.gmatch(s, "WorldArrow%.new%(") do
		n += 1
	end
	t.eq(n, 1, "one place makes the arrow")
	local hl = string.match(s, "local function updateHighlight.-\nend")
	t.ok(hl ~= nil and string.find(hl, "WorldArrow.new(\"Stand\")", 1, true) ~= nil, "inside updateHighlight, on show")
	t.ok(hl ~= nil and string.find(hl, "worldArrow.destroy()", 1, true) ~= nil, "and destroyed on hide")
end)

t.test("m9: a pod Buy away from the shop says why, at once", function()
	t.ok(type(Copy.panels.eggsTooFar) == "string" and #Copy.panels.eggsTooFar <= 40)
	local s = fs.readFile("src/Client/UI/PodBuy.luau")
	local fn = string.match(s, "local function refused.-\nend")
	t.ok(fn ~= nil and string.find(fn, '"bad"', 1, true) ~= nil, "a bad-tone toast (info toasts wait for the panel to close)")
	t.ok(fn ~= nil and string.find(fn, "denied", 1, true) ~= nil, "with the denied sound")
	local n = 0
	for _ in string.gmatch(s, "refused%(api, res%.code%)") do
		n += 1
	end
	t.eq(n, 3, "Buy, Open 3 / all and Nest it all use it")
	t.ok(not string.find(s, "api.toasts.showCode(res.code", 1, true), "no silent path left")
end)

return t.finish()
