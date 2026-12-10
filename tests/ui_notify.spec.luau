--!strict
local t = require("./lib/t")
local NP = require("../src/Client/UI/NotifyPrep")
local Copy = require("../src/Client/UI/Copy")
local Islands = require("../src/Shared/Config/Islands")

local names: any = {}
for _, i in Islands do names[i.id] = i.displayName end
local ctx: any = {
	islandName = function(id: string) return names[id] end,
	copy = Copy,
	hasToast = function(key: string) return Copy.toast(key) ~= nil end,
}

t.test("server notify keys the Economy role sends all resolve", function()
	local pen = NP.prepare("PenFull", { capacity = 8 }, ctx)
	t.eq(pen.kind, "toast"); t.eq(pen.key, "PenFull")
	local unlocked = NP.prepare("IslandUnlocked", { islandId = "Candy" }, ctx)
	t.eq(unlocked.kind, "toast")
	t.eq(Copy.render(Copy.toast("IslandUnlocked").text, unlocked.params), "Sugar Shelf unlocked")
	t.eq(NP.prepare("DailyGiftReady", nil, ctx).kind, "toast")
end)

t.test("island unlock offer opens the confirm panel with the cost", function()
	local a = NP.prepare("IslandUnlockOffer", { islandId = "Crystal", coins = 1500 }, ctx)
	t.eq(a.kind, "panel"); t.eq(a.panel, "unlock")
	t.eq((a.args :: any).islandId, "Crystal"); t.eq((a.args :: any).coins, 1500)
end)

t.test("island locked lists what is missing", function()
	local both = NP.prepare("IslandLocked", { islandId = "Crystal", tames = 3, blasterRangeLevel = 4 }, ctx)
	t.eq(Copy.render(Copy.toast("IslandLocked").text, both.params), "Glassreach needs 3 tames and Range level 4")
	local range = NP.prepare("IslandLocked", { islandId = "Storm", blasterRangeLevel = 8 }, ctx)
	t.eq(Copy.render(Copy.toast("IslandLocked").text, range.params), "Thunderhead needs Range level 8")
	t.eq(NP.prepare("IslandLocked", { islandId = "Storm" }, ctx).key, "Locked")
end)

t.test("offline earnings opens the popup instead of a toast; unknown keys are dropped", function()
	local a = NP.prepare("OfflineEarnings", { coins = 5, seconds = 600 }, ctx)
	t.eq(a.kind, "panel"); t.eq(a.panel, "offline")
	t.eq(NP.prepare("SomethingNew", nil, ctx).kind, "none")
end)

t.test("every toast key NotifyPrep can return exists in Copy", function()
	for _, key in NP.toastKeys do
		t.ok(Copy.toast(key) ~= nil, key)
	end
	t.ok(Copy.hud.ladderBanner ~= nil and Copy.hud.penFullNudge ~= nil)
end)

return t.finish()
