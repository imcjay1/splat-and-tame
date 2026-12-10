--!strict
local t = require("./lib/t")
local CE = require("../src/Client/UI/ClientEvents")
local A = require("../src/Shared/Contracts/Analytics")

local function parses(name: string, raw: string, field1: string?)
	local v, f = A.parseClientValue(name, raw)
	t.ok(v ~= nil and f ~= nil, name .. " rejected: " .. raw)
	if field1 then t.eq((f :: any)[1], field1) end
end

t.test("every ClientEvent string parses with the server parser", function()
	parses("CinematicShown", CE.cinematic(7, "Mythic"), "Mythic")
	parses("CinematicSkipped", CE.cinematic(1.26, "Secret"), "Secret")
	parses("OfferShown", CE.offerShown(9.7, "LuckyLure", "PenFull"), "LuckyLure")
	parses("OfferClicked", CE.offerClicked(12, "VIP"), "VIP")
	parses("ShopOpened", CE.shopOpened(3, "button"), "button")
	parses("IndexOpened", CE.indexOpened(4))
	t.eq(CE.cinematic(7, "Mythic"), "7.0|Mythic")
end)

t.test("unsafe characters are stripped", function()
	parses("OfferShown", CE.offerShown(1, "a b|c", "x y"))
end)

return t.finish()
