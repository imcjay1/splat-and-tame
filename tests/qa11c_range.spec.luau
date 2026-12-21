--!strict
-- Pass 11 QA3: WalkUp keeps a stand, altar or pod-shop panel open out to R + CLOSE_EXTRA studs, so the server's
-- range checks for BuyUpgrade, the altar buys and the pod shop accept up to that close radius + 2 (one constant).
local t = require("./lib/t")
local fs = require("@lune/fs")
local WalkUp = require("../src/Client/UI/WalkUp") :: any
local World = require("../src/Shared/Contracts/World") :: any

t.test("the server slack is the WalkUp close radius + 2", function()
	t.eq(World.WalkUpServerSlack, WalkUp.CLOSE_EXTRA + 2)
end)

t.test("every walk-up buy check uses it", function()
	local h = fs.readFile("src/Server/Data/Handlers.luau")
	t.ok(string.find(h, "local STAND_RANGE = World.StandBuyRadius + World.WalkUpServerSlack", 1, true) ~= nil, "BuyUpgrade")
	local _, altars = string.gsub(h, "altarRadius %+ World%.WalkUpServerSlack", "")
	t.eq(altars, 2, "both altar buys")
	t.ok(string.find(h, "EggStandBuyRadius + World.WalkUpServerSlack", 1, true) ~= nil, "pod shop (BuyEgg, BuyEggs, NestPod)")
	-- a player standing where the panel still shows (R + CLOSE_EXTRA) is inside the server range
	t.ok(World.StandBuyRadius + WalkUp.CLOSE_EXTRA <= World.StandBuyRadius + World.WalkUpServerSlack)
end)

return t.finish()
