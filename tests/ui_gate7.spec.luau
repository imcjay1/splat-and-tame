--!strict
local t = require("./lib/t")
local G = require("../src/Client/UI/GateMoment")
local Theme7 = require("../src/Client/UI/Theme7")
local PQ = require("../src/Client/UI/PresentQueue")

local cfg = Theme7.flow.gateMoment
local function u(id: string): any
	return { featureId = id, title = id }
end

t.test("gate beats: stage first, at most two unlock beats, then a summary of the rest", function()
	local b = G.beats(cfg, {})
	t.eq(#b, 1)
	t.eq(b[1].kind, "stage")
	b = G.beats(cfg, { u("Quests"), u("OfflineEarnings") })
	t.eq(#b, 3)
	t.eq(b[2].unlock.featureId, "Quests")
	t.eq(b[3].kind, "unlock")
	b = G.beats(cfg, { u("A"), u("B"), u("C"), u("D") })
	t.eq(#b, 4)
	t.eq(b[4].kind, "summary")
	t.eq(#b[4].rest, 2)
	t.eq(b[4].rest[1].featureId, "C")
end)

t.test("gate beats: auto-advance times and the tap guard", function()
	t.eq(G.autoSeconds(cfg, { kind = "stage" }), cfg.stageSeconds)
	t.eq(G.autoSeconds(cfg, { kind = "unlock" }), cfg.unlockAutoSeconds)
	t.eq(G.canTap(cfg, 10, 10.3), false)
	t.eq(G.canTap(cfg, 10, 10 + cfg.tapGuard), true)
end)

t.test("gate moment: worst case with no taps is 20.6 s and inside the queue's limit", function()
	t.near(G.worstCase(cfg, 5), 2.6 + 6 + 6 + 6, 1e-9)
	t.ok(G.worstCase(cfg, 20) < PQ.config.maxSeconds, "inside the queue's limit")
	t.near(G.worstCase(cfg, 0), cfg.stageSeconds, 1e-9)
	t.ok(cfg.stageSeconds >= PQ.config.minRead, "the stage beat is on screen at least the read time")
end)

t.test("gate tiles: coins first, one per unlock, the last becomes +N more", function()
	local tl = G.tiles(191, { u("Quests"), u("OfflineEarnings") }, 3)
	t.eq(#tl, 3)
	t.eq(tl[1].kind, "coins")
	t.eq(tl[3].unlock.featureId, "OfflineEarnings")
	tl = G.tiles(191, { u("A"), u("B"), u("C") }, 3)
	t.eq(#tl, 3)
	t.eq(tl[3].kind, "more")
	t.eq(tl[3].more, 2)
	tl = G.tiles(0, { u("A") }, 3)
	t.eq(tl[1].kind, "unlock")
end)

t.test("gate: next title under the card", function()
	local b = G.beats(cfg, { u("Quests"), u("Pets"), u("Map") })
	t.eq(G.nextTitle(b, 1, "Also unlocked"), "Quests")
	t.eq(G.nextTitle(b, 3, "Also unlocked"), "Also unlocked")
	t.eq(G.nextTitle(b, 4, "Also unlocked"), nil)
end)

return t.finish()
