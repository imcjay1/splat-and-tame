--!strict
-- live1: passive pen income never makes a coin sound; player-triggered gains do.
local t = require("./lib/t")
local HudModel = require("../src/Client/UI/HudModel")

t.test("passive and sink reasons map to no coin sound", function()
	for _, r in { "PenIncome", "Upgrade", "Egg", "Rebirth", "Blaster", "Combo", "Flock", "Rush", "Purchase" } do
		t.eq(HudModel.coinSoundFor(r), nil, r)
	end
	t.eq(HudModel.coinSoundFor(nil), nil)
end)

t.test("player-triggered gains map to a coin sound", function()
	for _, r in { "Chest", "Offline", "DailyGift", "IndexReward", "Quest", "Gift", "Code" } do
		t.ok(HudModel.coinSoundFor(r) ~= nil, r)
	end
end)

t.test("Hud never plays the passive income tick", function()
	local fs = require("@lune/fs")
	local src = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(not string.find(src, 'Audio.play("penIncomeTick"', 1, true))
end)

return t.finish()
