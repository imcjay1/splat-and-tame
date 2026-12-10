--!strict
-- Regression for QA 10 Dec issue 1: a shine layer parented into a layout container became a layout row and
-- inflated the tier card. The placement rule is pure; the source checks keep layouts off shined faces.
local t = require("./lib/t")
local fs = require("@lune/fs")
local SP = require("../src/Client/UI/ShinePlacement")

t.test("a face without a layout takes the layer inside", function()
	t.eq(SP.decide(false, false), "inside")
	t.eq(SP.decide(false, true), "inside")
end)

t.test("a face with a layout never takes the layer inside", function()
	t.eq(SP.decide(true, false), "sibling")
	t.eq(SP.decide(true, true), "none")
end)

t.test("layout classes are recognised", function()
	t.ok(SP.hasLayout({ "UICorner", "UIListLayout" }))
	t.ok(SP.hasLayout({ "UIGridLayout" }))
	t.ok(not SP.hasLayout({ "UICorner", "UIStroke", "Frame" }))
end)

t.test("UiKit.shineLayer routes through ShinePlacement", function()
	local src = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(src, "ShinePlacement.decide", 1, true) ~= nil)
end)

t.test("the tier card face has no layout of its own (the list lives on Content)", function()
	local src = fs.readFile("src/Client/UI/Cinematics.luau")
	t.ok(string.find(src, '"UIListLayout", {[^\n]-}, card%)') == nil, "UIListLayout parented to the card")
	t.ok(string.find(src, '"UIListLayout", {[^\n]-}, content%)') ~= nil, "UIListLayout on Content")
end)

return t.finish()
