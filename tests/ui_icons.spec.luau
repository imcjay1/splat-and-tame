--!strict
local t = require("./lib/t")
local CI = require("../src/Client/UI/CreatureIcon")
local Icons = require("../src/Shared/Config/Icons")
local Creatures = require("../src/Shared/Config/Creatures")
local Copy = require("../src/Client/UI/Copy")
local AM = require("../src/Client/UI/AnnounceModel")

t.test("found creature gets its image in normal colour", function()
	local i = CI.iconFor({ PuffBun = "rbxassetid://123" }, "PuffBun", true) :: any
	t.eq(i.image, "rbxassetid://123"); t.eq(i.colour, 0xFFFFFF); t.eq(i.found, true)
end)

t.test("unfound creature gets the same image as a black silhouette", function()
	local i = CI.iconFor({ PuffBun = "rbxassetid://123" }, "PuffBun", false) :: any
	t.eq(i.image, "rbxassetid://123"); t.eq(i.colour, 0x000000); t.eq(i.found, false)
end)

t.test("missing or malformed entries give nil, never an error", function()
	t.eq(CI.iconFor({}, "Nope", true), nil)
	t.eq(CI.iconFor({ A = "" }, "A", true), nil)
	t.eq(CI.iconFor({ A = "rbxassetid://" }, "A", true), nil)
	t.eq(CI.iconFor({ A = "http://x/y.png" }, "A", true), nil)
	t.eq(CI.iconFor({ A = 5 :: any }, "A", true), nil)
	t.eq(CI.iconFor(nil, "A", true), nil)
	t.eq(CI.iconFor({ A = "rbxassetid://1" }, nil, true), nil)
end)

t.test("tile name is ??? until found", function()
	t.eq(CI.tileName(false, "Puff Bun", Copy.panels.indexUnknown), "???")
	t.eq(CI.tileName(true, "Puff Bun", "???"), "Puff Bun")
end)

t.test("every launch creature has a valid icon in Config.Icons", function()
	for _, c in Creatures do
		t.ok(CI.iconFor(Icons, c.id, true) ~= nil, "no icon for " .. c.id)
	end
end)

t.test("rare tame announcement carries the creature id for the banner icon", function()
	local ctx: any = {
		selfUserId = 1, copy = Copy, format = { odds = function() return "1 in 125" end },
		creatureName = function() return "Glimmerhorn" end, rarityName = function() return "Legendary" end,
		rarityColour = function() return 0xFFB31A end, finishName = function() return nil end, nameFor = function() return nil end,
	}
	local b = AM.build("RareTame", { userId = 2, displayName = "Alex", creatureId = "Glimmerhorn", rarity = "Legendary", finish = "None", oddsOneIn = 125 }, ctx) :: any
	t.eq(b.creatureId, "Glimmerhorn")
end)

return t.finish()
