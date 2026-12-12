--!strict
local t = require("./lib/t")
local RM = require("../src/Client/UI/RewardModel")
local GM = require("../src/Client/UI/GuideModel")
local FL = require("../src/Client/UI/FeedbackLogic")
local BM = require("../src/Client/UI/BuffModel")
local PN = require("../src/Client/UI/PadNavModel")
local SM = require("../src/Client/UI/StageModel")
local Copy = require("../src/Client/UI/Copy")
local Format = require("../src/Client/UI/Format")
local StageList = require("../src/Shared/Config/Stages")

local idx = SM.index(StageList :: any)
local function render(tpl: string, p: any): string
	return Copy.render(tpl, p)
end

---------------------------------------------------------------- reward model
t.test("rewards: first-entry data becomes view rewards, coins as a number", function()
	local s2 = idx.byId.Meadow_02
	local r = RM.forStage(s2, { incomePerSecond = 10 })
	t.eq(#r, 1)
	t.eq(r[1].kind, "Coins")
	t.eq(r[1].coins, 600) -- 60 s of 10/s
	t.eq(RM.forStage(s2, { incomePerSecond = 0 })[1].coins, 50, "never below the minimum")
	local s3 = idx.byId.Meadow_03
	t.eq(RM.forStage(s3, {})[1].kind, "PetSlot")
	local egg = RM.forStage(idx.byId.Meadow_05, {})
	t.eq(egg[1].kind, "Egg")
	local luck = RM.forStage(idx.byId.Meadow_07, {})
	t.eq(luck[1].kind, "LuckBoost")
	t.eq(luck[1].minutes, 10)
	local multi = RM.forStage(idx.byId.Meadow_10, {})
	t.ok(#multi >= 2)
end)

t.test("rewards: text lines use the stage copy and the Gives lead", function()
	local lines = RM.lines(idx.byId.Meadow_03, {}, Copy.stage, render, Format.coins)
	t.eq(lines[1], Copy.stage.rewardPetSlot)
	local coins = RM.lines(idx.byId.Meadow_02, { incomePerSecond = 1000 }, Copy.stage, render, Format.coins)
	t.eq(coins[1], "60K coins")
	t.eq(RM.givesLine(lines, Copy.stage.gives), "Gives: " .. Copy.stage.rewardPetSlot)
	t.eq(RM.givesLine({}, Copy.stage.gives), nil)
end)

t.test("rewards: the adapter hook adds future rewards and a broken hook is ignored", function()
	local src: any = { extraRewards = function(_stage: any, _s: any) return { { kind = "Coins", coins = 777 } } end }
	local r = RM.forStage(idx.byId.Meadow_03, {}, src)
	t.eq(#r, 2)
	t.eq(r[2].coins, 777)
	local bad: any = { extraRewards = function() error("boom") end }
	t.eq(#RM.forStage(idx.byId.Meadow_03, {}, bad), 1)
end)

t.test("rewards: next pet slot countdown", function()
	local s: any = { pets = { slots = 0 } }
	local next2 = idx.byId.Meadow_02
	-- Meadow_03 is the first PetSlot stage: from Meadow_02 it is 2 gates away
	t.eq(RM.stagesToNextSlot(s, StageList :: any, next2, 5), 2)
	t.eq(RM.stagesToNextSlot(s, StageList :: any, idx.byId.Meadow_03, 5), 1)
	t.eq(RM.slotCountdownText(2, Copy.stage, render), "Next pet slot in 2 stages")
	t.eq(RM.slotCountdownText(1, Copy.stage, render), nil, "the gives line already says it")
	t.eq(RM.slotCountdownText(nil, Copy.stage, render), nil)
	-- from stage 4 the next slot stage is Meadow_08
	t.eq(RM.stagesToNextSlot(s, StageList :: any, idx.byId.Meadow_04, 5), 5)
	t.eq(RM.stagesToNextSlot({ pets = { slots = 5 } }, StageList :: any, next2, 5), nil, "all stage slots owned")
	t.eq(RM.stagesToNextSlot(s, StageList :: any, nil, 5), nil)
end)

t.test("rewards: chest counters per island from state.chests, economy hook wins", function()
	local s: any = { chests = { Meadow_01 = true, Meadow_04 = true, Candy_02 = true } }
	local c = RM.chestCounts(s, StageList :: any)
	t.eq(c.Meadow.opened, 2)
	t.eq(c.Meadow.total, 20)
	t.eq(c.Candy.opened, 1)
	t.eq(c.Storm.opened, 0)
	local hook: any = { chestCounts = function() return { Meadow = { opened = 9, total = 20 } } end }
	t.eq(RM.chestCounts(s, StageList :: any, hook).Meadow.opened, 9)
end)

t.test("rewards: milestones are nil until the economy ships them", function()
	t.eq(RM.milestones({}, nil), nil)
	t.eq(RM.milestones({}, {}), nil)
	local hook: any = { indexMilestones = function() return { { id = "m1", need = 5, have = 2, done = false } } end }
	t.eq(#(RM.milestones({}, hook) :: any), 1)
	local empty: any = { indexMilestones = function() return {} end }
	t.eq(RM.milestones({}, empty), nil)
end)

---------------------------------------------------------------- guide beams
t.test("guide: the bridge beam leads to Meadow_01 and the gate beam is dimmer until ready", function()
	local b = GM.beams("CrossBridge", "Meadow_01", "Meadow_02", false)
	t.eq(#b, 1)
	t.eq(b[1].key, "bridge")
	t.eq(b[1].stageId, "Meadow_01")
	t.eq(b[1].part, "Waypoint")
	for _, id in { "FirstTame", "Tame3", "BuyUpgrade", "EquipPet", "PenSpace" } do
		t.eq(#GM.beams(id, nil, "Meadow_02", false), 0, id)
	end
	local dim = GM.beams("SaveFor", "Meadow_03", "Meadow_03", false)
	t.eq(dim[1].key, "gate")
	t.eq(dim[1].style, "dim")
	t.eq(GM.beams("UnlockReady", "Meadow_03", "Meadow_03", true)[1].style, "bright")
	t.eq(#GM.beams("AllStages", nil, nil, false), 0)
	t.ok(GM.styles.dim.beam > GM.styles.bright.beam, "dim is more transparent")
end)

t.test("guide: nearest unopened chest within 40 studs", function()
	local chests = {
		{ stageId = "Meadow_01", x = 10, y = 0, z = 0 },
		{ stageId = "Meadow_02", x = 30, y = 0, z = 0 },
		{ stageId = "Meadow_03", x = 100, y = 0, z = 0 },
	}
	local unlocked = { Meadow_01 = true, Meadow_02 = true, Meadow_03 = true }
	local c, d = GM.nearestChest(chests, {}, unlocked, { x = 0, y = 0, z = 0 })
	t.eq((c :: any).stageId, "Meadow_01")
	t.near(d :: number, 10, 1e-9)
	local c2 = GM.nearestChest(chests, { Meadow_01 = true }, unlocked, { x = 0, y = 0, z = 0 })
	t.eq((c2 :: any).stageId, "Meadow_02")
	local c3 = GM.nearestChest(chests, {}, unlocked, { x = 70, y = 0, z = 0 })
	t.eq((c3 :: any).stageId, "Meadow_03", "30 studs from Meadow_03, 40 from Meadow_02: the nearer one")
	t.eq(GM.nearestChest(chests, {}, unlocked, { x = 0, y = 0, z = 500 }), nil)
end)

t.test("guide: chest in a locked stage is not hinted, far chest is not hinted", function()
	local chests = { { stageId = "Meadow_05", x = 5, y = 0, z = 0 } }
	t.eq(GM.nearestChest(chests, {}, { Meadow_01 = true }, { x = 0, y = 0, z = 0 }), nil)
	t.eq(GM.nearestChest(chests, {}, { Meadow_05 = true }, { x = 0, y = 0, z = 41 }), nil)
	t.ok(GM.nearestChest(chests, {}, { Meadow_05 = true }, { x = 0, y = 0, z = 39 }) ~= nil)
	t.ok(GM.chestHintActive({}, 3))
	t.ok(GM.chestHintActive({ a = true, b = true }, 3))
	t.ok(not GM.chestHintActive({ a = true, b = true, c = true }, 3))
end)

---------------------------------------------------------------- feedback logic
t.test("feedback: pad contact uses the pad's local space", function()
	-- a 10 x 2 x 10 pad: top face at ly = 1
	t.ok(FL.onPadLocal(0, 2.5, 0, 10, 2, 10))
	t.ok(FL.onPadLocal(5.5, 2.5, -5.5, 10, 2, 10), "margin at the edge")
	t.ok(not FL.onPadLocal(7, 2.5, 0, 10, 2, 10), "beside")
	t.ok(not FL.onPadLocal(0, 9, 0, 10, 2, 10), "well above")
	t.ok(not FL.onPadLocal(0, -3, 0, 10, 2, 10), "under")
end)

t.test("feedback: cooldown per key", function()
	local c = FL.newCooldown(0.6)
	t.ok(FL.try(c, "a", 10))
	t.ok(not FL.try(c, "a", 10.3))
	t.ok(FL.try(c, "b", 10.3))
	t.ok(FL.try(c, "a", 10.7))
end)

t.test("feedback: a new GlideStart is a new glide", function()
	t.ok(FL.isNewGlide(nil, 12.5))
	t.ok(not FL.isNewGlide(12.5, 12.5))
	t.ok(FL.isNewGlide(12.5, 30))
	t.ok(not FL.isNewGlide(nil, 0))
	t.ok(not FL.isNewGlide(nil, nil))
end)

t.test("feedback: chest VFX picks the nearest chest of that stage and scales sparks", function()
	local chests = {
		{ stageId = "Meadow_01", x = 100, y = 0, z = 0 },
		{ stageId = "Meadow_02", x = 5, y = 0, z = 0 },
		{ stageId = "Meadow_02", x = 2, y = 0, z = 0 },
	}
	t.eq(FL.pickChest(chests, "Meadow_02", { x = 0, y = 0, z = 0 }), 3)
	t.eq(FL.pickChest(chests, "Meadow_09", { x = 0, y = 0, z = 0 }), nil)
	t.eq(FL.chestSparks(0, 100), 14)
	t.eq(FL.chestSparks(1000, 1), 40)
	t.ok(FL.chestSparks(50, 100) > 14)
end)

---------------------------------------------------------------- buff chip
t.test("buffs: whole percent, zero traits hidden, order fixed", function()
	local e = BM.entries({ Paint = 0.485, Coins = 0.12, Luck = 0, Speed = 0.004 })
	t.eq(#e, 2)
	t.eq(e[1].trait, "Coins")
	t.eq(e[1].percent, 12)
	t.eq(e[2].trait, "Paint")
	t.eq(e[2].percent, 49)
	t.eq(BM.percent(2.0), 200, "paint can pass 100")
	t.eq(#BM.entries(nil), 0)
end)

t.test("buffs: chip text truncates with a +N more tail and is nil with no buffs", function()
	local names = { Coins = "Coins", Luck = "Luck", Paint = "Paint", Speed = "Speed", Reach = "Reach" }
	local all = { Coins = 0.1, Luck = 0.2, Paint = 0.3, Speed = 0.04, Reach = 0.05 }
	t.eq(BM.text(all, names, 5, "+{n} more"), "Coins +10%  Luck +20%  Paint +30%  Speed +4%  Reach +5%")
	t.eq(BM.text(all, names, 2, "+{n} more"), "Coins +10%  Luck +20%  +3 more")
	t.eq(BM.text({ Coins = 0, Luck = 0 }, names, 2, "+{n} more"), nil)
	t.eq(BM.text(nil, names, 2, "+{n} more"), nil)
end)

t.test("buffs: the chip never overlaps another HUD block on any layout", function()
	local L = require("../src/Client/UI/Layout")
	local function overlaps(a: any, b: any): boolean
		return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
	end
	local sizes = { { 844, 390 }, { 667, 375 }, { 390, 844 }, { 430, 932 }, { 820, 1180 }, { 1920, 1080 }, { 1366, 768 } }
	for _, sz in sizes do
		local info = L.compute(sz[1], sz[2], sz[1] < 1000, nil)
		local r = L.hud(info, 6)
		local c = BM.place(info.landscape, info.viewW, info.margin.right, 8, r :: any)
		if c then
			for _, name in { "coins", "goal", "flock", "pen", "strip", "side", "fireZone" } do
				t.ok(not overlaps(c, (r :: any)[name]), string.format("%dx%d chip overlaps %s", sz[1], sz[2], name))
			end
			t.ok(c.x >= 0 and c.x + c.w <= info.viewW, "inside the view")
			t.ok(c.w >= BM.MIN_W)
		end
	end
end)

t.test("buffs: fitCount scales with width", function()
	t.eq(BM.fitCount(90), 1)
	t.eq(BM.fitCount(190), 2)
	t.eq(BM.fitCount(400), 3)
end)

---------------------------------------------------------------- gamepad navigation
t.test("padnav: focus the first usable button in reading order", function()
	local items = {
		{ id = 1, x = 200, y = 100, w = 80, h = 40, visible = true, selectable = true },
		{ id = 2, x = 20, y = 104, w = 80, h = 40, visible = true, selectable = true }, -- same row, further left
		{ id = 3, x = 20, y = 10, w = 80, h = 40, visible = false, selectable = true }, -- hidden
		{ id = 4, x = 20, y = 10, w = 80, h = 40, visible = true, selectable = false }, -- not selectable
		{ id = 5, x = 20, y = 300, w = 80, h = 40, visible = true, selectable = true },
		{ id = 6, x = 0, y = 0, w = 2, h = 2, visible = true, selectable = true }, -- a speck
	}
	t.eq(PN.first(items), 2)
	t.eq(PN.first({}), nil)
	t.eq(PN.first({ { id = 9, x = 0, y = 0, w = 50, h = 50, visible = false, selectable = true } }), nil)
end)

t.test("padnav: focus on open only when on a gamepad, release on close", function()
	t.eq(PN.step(true, false, true), "focus")
	t.eq(PN.step(false, false, true), "none")
	t.eq(PN.step(true, true, true), "none")
	t.eq(PN.step(true, true, false), "release")
	t.eq(PN.step(false, true, false), "release")
	t.ok(PN.isGamepad("Gamepad1"))
	t.ok(not PN.isGamepad("Touch"))
	t.ok(not PN.isGamepad("Keyboard"))
	t.ok(PN.coversWindow({ id = 1, x = 0, y = 0, w = 600, h = 400, visible = true, selectable = true }, 600, 400))
	t.ok(not PN.coversWindow({ id = 1, x = 0, y = 0, w = 100, h = 60, visible = true, selectable = true }, 600, 400))
end)

return t.finish()
