--!strict
local t = require("./lib/t")
local Goals = require("../src/Client/UI/Goals")
local HM = require("../src/Client/UI/HudModel")
local SI = require("../src/Client/UI/StandInfo")
local TQ = require("../src/Client/UI/ToastQueue")
local AM = require("../src/Client/UI/AnnounceModel")
local Copy = require("../src/Client/UI/Copy")
local Format = require("../src/Client/UI/Format")
local StageModel = require("../src/Client/UI/StageModel")
local StageList = require("../src/Shared/Config/Stages")
local Upgrades = require("../src/Shared/Config/Upgrades")
local Rarities = require("../src/Shared/Config/Rarities")
local Finishes = require("../src/Shared/Config/Finishes")
local Creatures = require("../src/Shared/Config/Creatures")

local rarityById: any = {}
for _, r in Rarities :: any do
	rarityById[r.id] = r
end
local ctx: any = { model = StageModel, stages = StageModel.index(StageList :: any), creatures = Creatures, rarityById = rarityById, upgrades = Upgrades, goalTames = 3 }

local function state(over: any): any
	local s: any = {
		coins = 0,
		stats = { tames = 0 },
		upgrades = { BlasterRange = 1, FireRate = 1, PaintStrength = 1, PenSpace = 1 },
		stages = { Meadow_01 = true },
		stageVisited = { Meadow_01 = true },
		pets = { equipped = {}, slots = 0 },
		pen = {},
		penCapacity = 8,
	}
	for k, v in over do
		s[k] = v
	end
	return s
end

---------------------------------------------------------------- goals
t.test("goals: first three minutes script in order", function()
	t.eq(Goals.current(state({}), ctx).id, "FirstTame")
	t.eq(Goals.current(state({ stats = { tames = 1 } }), ctx).id, "Tame3")
	local g = Goals.current(state({ stats = { tames = 2 } }), ctx)
	t.near(g.progress :: number, 2 / 3, 1e-9)
	local buy = Goals.current(state({ stats = { tames = 3 }, coins = 100 }), ctx)
	t.eq(buy.id, "BuyUpgrade")
	t.eq(buy.standUpgradeId, "FireRate") -- standOrder 1 is nearest spawn
	local bought = state({ stats = { tames = 3 }, upgrades = { BlasterRange = 1, FireRate = 2, PaintStrength = 1, PenSpace = 1 } })
	local next = Goals.current(bought, ctx)
	t.eq(next.id, "SaveFor")
	t.eq(next.stageId, "Meadow_02")
	t.eq((next.params :: any).stage, "Clover Steps")
end)

t.test("goals: Equip your first pet shows as soon as a slot is free and a pet is unequipped, before the upgrade nag", function()
	local base = { stats = { tames = 5 }, coins = 0, pets = { equipped = {}, slots = 1 }, pen = { { uid = "a" } } }
	t.eq(Goals.current(state(base), ctx).id, "EquipPet", "Fire Rate not bought yet")
	local full = { stats = { tames = 5 }, pets = { equipped = { "a" }, slots = 1 }, pen = { { uid = "a" } } }
	t.ok(Goals.current(state(full), ctx).id ~= "EquipPet", "no free slot")
	local allWorn = { stats = { tames = 5 }, pets = { equipped = { "a" }, slots = 2 }, pen = { { uid = "a" } } }
	t.ok(Goals.current(state(allWorn), ctx).id ~= "EquipPet", "nothing left to equip")
	local second = { stats = { tames = 5 }, pets = { equipped = { "a" }, slots = 2 }, pen = { { uid = "a" }, { uid = "b" } } }
	t.eq(Goals.current(state(second), ctx).id, "EquipPet", "a second slot and a second pet")
	t.ok(Goals.current(state({ stats = { tames = 5 }, pets = { equipped = {}, slots = 0 }, pen = { { uid = "a" } } }), ctx).id ~= "EquipPet", "no slot yet")
end)

t.test("goals: Buy Fire Rate only when affordable and a stand is near, else the next gate goal", function()
	local function at(coins: number, stage: string?): any
		local c = table.clone(ctx)
		c.currentStage = stage
		return Goals.current(state({ stats = { tames = 3 }, coins = coins }), c)
	end
	t.eq(at(100, "Home").id, "BuyUpgrade", "hub plot, affordable")
	t.eq(at(100, nil).id, "BuyUpgrade", "attribute not set yet counts as the hub")
	t.ok(at(0, "Home").id ~= "BuyUpgrade", "cannot afford it")
	t.ok(at(100, "Meadow_02").id ~= "BuyUpgrade", "no stand within a stage of Meadow_02")
	t.eq(at(100, "Meadow_05").id, "BuyUpgrade", "outpost stand on this stage")
	t.eq(at(100, "Meadow_04").id, "BuyUpgrade", "outpost stand on the next stage")
	t.eq(at(100, "Meadow_06").id, "BuyUpgrade", "outpost stand on the previous stage")
	t.ok(at(100, "Meadow_07").id ~= "BuyUpgrade", "two stages away")
	t.eq(at(0, "Meadow_02").id, "SaveFor", "the next gate goal takes over")
	t.eq(at(100, "Candy_02").id, "BuyUpgrade", "other islands have a stand at stage 1")
	t.eq(Goals.hasStand({ index = 1, island = "Meadow" }), false)
end)

t.test("goals: Cross the Puff Bridge sits between the first tame and Tame 3, and ends on first entry", function()
	local fresh = state({ stats = { tames = 1 }, stageVisited = {} })
	local g = Goals.current(fresh, ctx)
	t.eq(g.id, "CrossBridge")
	t.eq(g.stageId, "Meadow_01")
	t.eq(Goals.current(state({ stats = { tames = 0 }, stageVisited = {} }), ctx).id, "FirstTame")
	local across = Goals.current(state({ stats = { tames = 1 } }), ctx)
	t.eq(across.id, "Tame3")
	t.eq((across.params :: any).stage, "Mushroom Hollow")
	t.eq((across.params :: any).n, 3)
	-- an old save that already opened stage 2 is never sent back to the bridge
	local old = state({ stats = { tames = 1 }, stageVisited = {}, stages = { Meadow_01 = true, Meadow_02 = true } })
	t.ok(Goals.current(old, ctx).id ~= "CrossBridge")
end)

t.test("goals: Equip your first pet appears when slot 1 arrives with a pet to equip", function()
	local base = { stats = { tames = 3 }, upgrades = { BlasterRange = 1, FireRate = 2, PaintStrength = 1, PenSpace = 1 },
		pen = { { uid = "a" } }, pets = { equipped = {}, slots = 1 } }
	local g = Goals.current(state(base), ctx)
	t.eq(g.id, "EquipPet")
	t.eq(g.panelId, "pets")
	base.pets = { equipped = { "a" }, slots = 1 }
	t.ok(Goals.current(state(base), ctx).id ~= "EquipPet")
	base.pets = { equipped = {}, slots = 0 }
	t.ok(Goals.current(state(base), ctx).id ~= "EquipPet", "no slot, no goal")
	base.pets = { equipped = {}, slots = 1 }
	base.pen = {}
	t.ok(Goals.current(state(base), ctx).id ~= "EquipPet", "nothing to equip yet")
end)

t.test("goals: Buy Fire Rate is not completed by buying a different upgrade", function()
	local other = state({ stats = { tames = 3 }, coins = 100, upgrades = { BlasterRange = 2, FireRate = 1, PaintStrength = 1, PenSpace = 1 } })
	local g = Goals.current(other, ctx)
	t.eq(g.id, "BuyUpgrade")
	t.eq(g.standUpgradeId, "FireRate")
end)

t.test("goals: the next gate asks for tames, then coins, then the unlock", function()
	local base = { stats = { tames = 1 }, stages = { Meadow_01 = true, Meadow_02 = true },
		upgrades = { BlasterRange = 2, FireRate = 3, PaintStrength = 1, PenSpace = 1 } }
	local g = Goals.current(state(base), ctx)
	t.eq(g.id, "Tame3") -- below the opening tame count the first script still runs
	base.stats.tames = 3
	g = Goals.current(state(base), ctx)
	t.eq(g.id, "SaveFor")
	t.eq(g.stageId, "Meadow_03")
	t.near(g.progress :: number, 0, 1e-9)
	local rich = state(base)
	rich.coins = 2500 -- Meadow_03's gate is 1,900 since pass 4
	g = Goals.current(rich, ctx)
	t.eq(g.id, "UnlockReady")
	t.eq(g.stageId, "Meadow_03")
	local short = state(base)
	short.stats.tames = 3
	short.coins = 950 -- half of Meadow_03's 1,900-coin gate (pass 4)
	t.near(Goals.current(short, ctx).progress :: number, 0.5, 1e-9)
end)

t.test("goals: pen full points at Pen Space, endgame falls through", function()
	local pen = {}
	for i = 1, 8 do pen[i] = { uid = tostring(i) } end
	local s = state({ stats = { tames = 9 }, pen = pen, upgrades = { BlasterRange = 1, FireRate = 2, PaintStrength = 1, PenSpace = 1 } })
	t.eq(Goals.current(s, ctx).id, "PenSpace")
	local every: any = {}
	for _, st in StageList :: any do
		every[st.id] = true
	end
	local all = state({ stats = { tames = 50 }, stages = every,
		upgrades = { BlasterRange = 12, FireRate = 12, PaintStrength = 15, PenSpace = 12 }, coins = 5 })
	t.eq(Goals.current(all, ctx).id, "AllStages")
	ctx.rebirthCost = 1000000
	all.coins = 2000000
	t.eq(Goals.current(all, ctx).id, "Rebirth")
	ctx.rebirthCost = nil
end)

t.test("goals: every goal id has copy", function()
	for _, id in { "FirstTame", "CrossBridge", "Tame3", "EquipPet", "BuyUpgrade", "PenSpace", "TamesFor", "UpgradeFor", "IndexFor", "RebirthFor", "SaveFor", "UnlockReady", "Rebirth", "AllStages", "Explore" } do
		t.ok((Copy.goals :: any)[id], id)
	end
end)

---------------------------------------------------------------- hud model
t.test("coin display ticks up smoothly and lands exactly", function()
	local d = HM.newCoinDisplay()
	local shown = 0
	for _ = 1, 20 do
		shown = HM.stepCoins(d, 1000, 1 / 60)
	end
	t.ok(shown > 0 and shown < 1000, "mid-way after 20 frames")
	for _ = 1, 600 do
		shown = HM.stepCoins(d, 1000, 1 / 60)
	end
	t.eq(shown, 1000)
end)

t.test("coin display drops faster than it rises and punches on big gains", function()
	local up, down = HM.newCoinDisplay(), HM.newCoinDisplay()
	up.shown, down.shown = 500, 500
	HM.stepCoins(up, 1000, 0.1)
	HM.stepCoins(down, 0, 0.1)
	t.ok(1000 - up.shown > 0 and (up.shown - 500) < (500 - down.shown))
	t.eq(up.punch, 1)
	local steady = HM.newCoinDisplay()
	steady.shown = 100000
	HM.stepCoins(steady, 100001, 1 / 60)
	t.eq(steady.punch, 0)
end)

t.test("flock view per phase", function()
	t.eq(HM.flock(nil, 0, 0, 100).mode, "Unknown")
	local idle = HM.flock("Idle", 0, 700, 100)
	t.eq(idle.mode, "Idle"); t.eq(idle.seconds, 600)
	local warn = HM.flock("Warning", 110, 700, 105.2)
	t.eq(warn.mode, "Warning"); t.eq(warn.seconds, 5); t.ok(warn.urgent)
	local active = HM.flock("Active", 130, 700, 105)
	t.eq(active.mode, "Active"); t.eq(active.seconds, 25); t.ok(not active.urgent)
	t.ok(HM.flock("Active", 130, 700, 125).urgent)
	t.eq(HM.flock("Idle", 0, 90, 100).mode, "Unknown", "next flock time already passed")
end)

t.test("pen chip", function()
	local p = HM.pen(8, 8)
	t.ok(p.full); t.eq(p.ratio, 1)
	t.ok(not HM.pen(3, 8).full)
	t.ok(not HM.pen(0, 0).full)
end)

t.test("paint meter: shows on aim, lingers, then hides", function()
	local m = HM.newMeter()
	HM.stepMeter(m, 0.4, 1 / 60)
	t.ok(m.visible); t.near(m.fill, 0.4, 1e-9)
	HM.stepMeter(m, 0.8, 1 / 60)
	t.ok(m.fill > 0.4 and m.fill < 0.8)
	for _ = 1, 120 do HM.stepMeter(m, 0.8, 1 / 60) end
	t.near(m.fill, 0.8, 0.003)
	HM.stepMeter(m, nil, 0.3)
	t.ok(m.visible, "still lingering")
	HM.stepMeter(m, nil, 0.4)
	t.ok(not m.visible); t.eq(m.fill, 0)
end)

---------------------------------------------------------------- stand info
t.test("stand info with the fallback formulas", function()
	local u: any = Upgrades[2] -- FireRate
	t.eq(u.id, "FireRate")
	local v = SI.compute(u, 1, 10, SI.fallbackCosts)
	t.eq(v.cost, 40) -- costBase 40 * 3.0^0 (pass 4 stand prices)
	t.near(v.valueNow, 2.5, 1e-9)
	t.near(v.valueNext :: number, 2.9, 1e-9)
	t.ok(not v.canAfford); t.eq(v.missing, 30)
	local v2 = SI.compute(u, 2, 200, SI.fallbackCosts)
	t.eq(v2.cost, 120) -- 40 * 3.0
	t.ok(v2.canAfford)
	local max = SI.compute(u, 12, 1e9, SI.fallbackCosts)
	t.ok(max.isMax); t.eq(max.cost, nil); t.eq(max.missing, 0)
end)

t.test("stand info keeps a pass bonus on both values", function()
	local pen: any = Upgrades[4]
	t.eq(pen.id, "PenSpace")
	local v = SI.compute(pen, 1, 0, SI.fallbackCosts, 10)
	t.eq(v.valueNow, 18)
	t.eq(v.valueNext, 20)
end)

---------------------------------------------------------------- toasts
t.test("toast queue merges repeats and caps rows", function()
	local q = TQ.new(2)
	local a, newA = TQ.push(q, "NotEnoughCoins", "Not enough coins yet", "bad", 0)
	t.ok(newA)
	local a2, newA2 = TQ.push(q, "NotEnoughCoins", "Not enough coins yet", "bad", 1)
	t.ok(not newA2); t.eq(a2.count, 2); t.eq(a2.id, a.id)
	TQ.push(q, "Locked", "Not unlocked yet", "bad", 1.1)
	TQ.push(q, "Busy", "Busy", "info", 1.2)
	t.eq(#q.items, 2)
	t.eq(q.items[1].key, "Locked")
end)

t.test("toast queue expires by time, restarted by a repeat", function()
	local q = TQ.new(3, 2)
	TQ.push(q, "A", "a", "info", 0)
	TQ.push(q, "B", "b", "info", 1)
	TQ.push(q, "A", "a", "info", 1.5) -- A restarts: expires at 3.5
	local gone = TQ.update(q, 2.5)
	t.eq(#gone, 0)
	gone = TQ.update(q, 3.1)
	t.eq(#gone, 1); t.eq(gone[1].key, "B")
	gone = TQ.update(q, 4)
	t.eq(#gone, 1); t.eq(#q.items, 0)
	TQ.push(q, "X", "x", "info", 5); TQ.push(q, "Y", "y", "info", 5); TQ.push(q, "Z", "z", "info", 5)
	TQ.setMax(q, 1)
	t.eq(#q.items, 1)
end)

---------------------------------------------------------------- announcements
local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, x in list do m[x.id] = x end
	return m
end
local rar, fin, cre = byId(Rarities), byId(Finishes), byId(Creatures :: any)
local amCtx: any = {
	selfUserId = 1, copy = Copy, format = Format,
	creatureName = function(id: string) return cre[id] and cre[id].displayName end,
	rarityName = function(id: string) return rar[id] and rar[id].displayName end,
	rarityColour = function(id: string) return rar[id] and rar[id].colour end,
	finishName = function(id: string) return fin[id] and fin[id].displayName end,
	nameFor = function(id: number) return if id == 7 then "Sam" else nil end,
}

t.test("announcement: rare tame by someone else", function()
	local b = AM.build("RareTame", { userId = 2, displayName = "Alex", creatureId = "Glimmerhorn", rarity = "Legendary", finish = "Prism", oddsOneIn = 125 }, amCtx)
	t.ok(b ~= nil)
	local banner = b :: any
	t.eq(banner.text, "Alex tamed a Gold Glimmerhorn (Legendary). 1 in 125")
	t.eq(banner.colour, rar.Legendary.colour)
	t.eq(AM.build("RareTame", { userId = 1, displayName = "Me", creatureId = "Glimmerhorn", rarity = "Legendary", finish = "None", oddsOneIn = 125 }, amCtx), nil)
	local plain = AM.build("RareTame", { userId = 2, displayName = "Alex", creatureId = "Glimmerhorn", rarity = "Legendary", finish = "None", oddsOneIn = 125 }, amCtx) :: any
	t.eq(plain.text, "Alex tamed a Glimmerhorn (Legendary). 1 in 125")
end)

t.test("announcement: sky takeover carries the palette", function()
	local b = AM.build("SkyTakeover", { userId = 7, creatureId = "Glimmerhorn", palette = { 0x112233, 0x445566 }, duration = 10 }, amCtx) :: any
	t.ok(string.find(b.text, "Sam", 1, true))
	t.eq(b.sky.palette[2], 0x445566)
	t.eq(b.priority, 3)
	t.eq(AM.build("FlockStarted", { endsAt = 1 }, amCtx), nil)
	t.eq(AM.build("RareTame", nil, amCtx), nil)
end)

t.test("side buttons run Index, Daily, Shop, Pets, Settings, Rebirth with Rebirth last", function()
	local want = { "index", "daily", "shop", "pets", "settings", "rebirth" }
	t.eq(#HM.sideOrder, #want)
	for i, id in want do
		t.eq(HM.sideOrder[i], id)
	end
end)

---------------------------------------------------------------- overhaul models
t.test("coin change: passive ticks roll nothing, jumps roll up, spends roll down", function()
	t.eq(HM.classifyCoinChange(1000, 1000, 0.016, 10), "none")
	t.eq(HM.classifyCoinChange(1000, 1000.16, 0.016, 10), "tick")
	t.eq(HM.classifyCoinChange(1000, 1060, 0.016, 10), "gain")
	t.eq(HM.classifyCoinChange(1000, 1009, 0.016, 10), "tick", "under 1 percent")
	t.eq(HM.classifyCoinChange(0, 25, 0.016, 0), "gain")
	t.eq(HM.classifyCoinChange(1000, 880, 0.016, 10), "spend")
	t.eq(HM.classifyCoinChange(1000, 999.9, 0.016, 10), "none", "sub-coin dip is noise")
	t.eq(HM.classifyCoinChange(100, 150, 0.1, 1000), "tick", "a big income frame is not a jump")
end)

t.test("goal styles cover every goal id with an icon and accent", function()
	for _, id in { "FirstTame", "CrossBridge", "Tame3", "EquipPet", "BuyUpgrade", "PenSpace", "TamesFor", "UpgradeFor", "IndexFor", "RebirthFor", "SaveFor", "UnlockReady", "Rebirth", "AllStages", "Explore" } do
		local st = HM.goalStyle(id)
		t.ok(st.icon ~= "" and st.accent ~= "", id)
	end
	t.eq(HM.goalStyle("Rebirth").accent, "gold")
	t.eq(HM.goalStyle("Tame3").accent, "good")
	t.eq(HM.goalStyle("nope").icon, HM.goalStyle("Explore").icon)
end)

t.test("paint meter segments follow hitsToTame and fill whole steps", function()
	for _, r in Rarities do
		if type(r) == "table" and r.id then
			t.eq(HM.segments(r.hitsToTame), r.hitsToTame, r.id)
		end
	end
	t.eq(HM.segments(20), 8)
	t.eq(HM.segments(0), 1)
	t.eq(HM.filledSegments(0, 6), 0)
	t.eq(HM.filledSegments(0.5, 6), 3)
	t.eq(HM.filledSegments(1 / 6, 6), 1, "exact boundary counts")
	t.eq(HM.filledSegments(1, 6), 6)
	t.eq(HM.filledSegments(2, 6), 6)
end)

t.test("flock chip helpers", function()
	t.eq(HM.warningPhase(0), 0)
	t.eq(HM.warningPhase(0.26), 1)
	t.eq(HM.warningPhase(0.51), 0)
	t.near(HM.flockRatio(30, 60), 0.5, 1e-9)
	t.eq(HM.flockRatio(5, 0), 0)
	t.eq(HM.flockRatio(90, 60), 1)
end)


t.test("announcement: style and rarity drive the banner look", function()
	local rare = AM.build("RareTame", { userId = 2, displayName = "Alex", creatureId = "Glimmerhorn", rarity = "Legendary", finish = "None", oddsOneIn = 125 }, amCtx) :: any
	t.eq(rare.style, "rarity")
	t.eq(rare.rarity, "Legendary")
	local secret = AM.build("RareTame", { userId = 2, displayName = "Alex", creatureId = "Glimmerhorn", rarity = "Secret", finish = "None", oddsOneIn = 5000 }, amCtx) :: any
	t.eq(secret.style, "secret")
	local sky = AM.build("SkyTakeover", { userId = 7, creatureId = "Glimmerhorn", palette = { 1 }, duration = 10 }, amCtx) :: any
	t.eq(sky.style, "secret")
end)

t.test("toast queue: tones, slots and held toasts", function()
	for _, k in { "good", "bad", "info", "warn" } do
		t.ok((TQ.TONES :: any)[k] ~= nil)
	end
	t.eq(TQ.slotY(1), 0)
	t.eq(TQ.slotY(3), 2 * (TQ.ROW_H + TQ.ROW_GAP))
	local held: { any } = {}
	TQ.hold(held, { key = "a", text = "x", tone = "info", count = 1 }, 2)
	TQ.hold(held, { key = "a", text = "x", tone = "info", count = 1 }, 2)
	t.eq(#held, 1)
	t.eq(held[1].count, 2)
	TQ.hold(held, { key = "b", text = "y", tone = "info", count = 1 }, 2)
	TQ.hold(held, { key = "c", text = "z", tone = "info", count = 1 }, 2)
	t.eq(#held, 2)
	t.eq(held[1].key, "b")
end)

return t.finish()
