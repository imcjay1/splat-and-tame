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

t.test("ClaimQuest Invalid has its own message, never 'Move closer to the stand'", function()
	t.eq((Copy.questCodeToKey :: any).Invalid, "QuestChanged")
	t.eq(Copy.toast("QuestChanged").text, "That quest has changed. Check your new quests.")
	for _, key in Copy.questCodeToKey :: any do
		t.ok(Copy.toast(key) ~= nil, key)
	end
end)

t.test("pen full notice: once per 30 s, plus once when the capacity changes", function()
	local TH = require("../src/Client/UI/NoticeThrottle")
	local s = TH.new()
	t.ok(TH.allow(s, "PenFull", "8", 100, TH.PEN_FULL_SECONDS))
	t.ok(not TH.allow(s, "PenFull", "8", 101, TH.PEN_FULL_SECONDS), "next tame")
	t.ok(not TH.allow(s, "PenFull", "8", 129.9, TH.PEN_FULL_SECONDS))
	t.ok(not TH.allow(s, "PenFull", "8", 279, TH.PEN_FULL_SECONDS), "still quiet just under 3 minutes")
	t.eq(TH.PEN_FULL_SECONDS, 180, "at most once per 3 minutes (QA ui7 round 2, N18)")
	t.ok(TH.allow(s, "PenFull", "10", 130, TH.PEN_FULL_SECONDS) , "a new capacity shows at once")
	t.ok(TH.allow(s, "PenFull", "12", 131, TH.PEN_FULL_SECONDS), "capacity changed")
	t.ok(TH.allow(s, "Other", "8", 131, TH.PEN_FULL_SECONDS), "keys are independent")
end)

t.test("panel open: failures still show, everything else waits", function()
	local TH = require("../src/Client/UI/NoticeThrottle")
	t.ok(TH.isCritical("bad"))
	for _, tone in { "good", "info", "warn" } do
		t.ok(not TH.isCritical(tone), tone)
	end
end)

t.test("reveals: a bare Cinematics.play (the Blaster forward) is dropped once the UI owns reveals", function()
	local RP = require("../src/Client/UI/RevealPolicy")
	t.ok(RP.mayPlay(false, nil), "before the UI starts")
	t.ok(not RP.mayPlay(true, nil), "Blaster forward while the UI decides")
	t.ok(not RP.mayPlay(true, false))
	t.ok(RP.mayPlay(true, true), "after the policy approved it")
	-- an Auto Tag Common with a panel open is only counted, never played
	local s = RP.new()
	t.eq(RP.decide(s, 1, true, 10, true), "count")
	t.eq(RP.decide(s, 1, true, 10, false), "defer")
end)

return t.finish()
