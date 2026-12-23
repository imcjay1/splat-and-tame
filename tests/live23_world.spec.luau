--!strict
-- 23 Dec, Cameron's list: the windmill, the chests that would not open and the giant sheep.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Life = require("../src/Client/World/WorldLifeLogic")
local BonusChests = require("../src/Shared/Logic/BonusChests")
local Placement = require("../src/Server/Creatures/Placement")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Rarities = require("../src/Shared/Config/Rarities") :: any

t.test("everything that turns right round turns about its own middle", function()
	-- the pivot of a kit piece is on the ground under it: a full turn about that throws the piece across the map
	for _, kind in { "tree", "reed", "bush", "jelly", "twist", "flag", "float", "drift", "spin", "sails" } do
		local most = 0
		for i = 0, 200 do
			local _, rx, ry, rz = Life.pose(kind, i * 0.1, 0.7)
			most = math.max(most, math.abs(rx), math.abs(ry), math.abs(rz))
		end
		if most > 1 then
			t.ok(Life.HUB[kind] ~= nil, kind .. " turns " .. most .. " rad and needs a HUB")
		end
	end
	t.eq(Life.HUB.sails, "all")
end)

t.test("bonus chests: every kit chest counts, numbered the same way each time", function()
	t.ok(BonusChests.isChest("O_PaintChest_A") and BonusChests.isChest("O_PaintChest_B"))
	t.ok(not BonusChests.isChest("P_GiftChest_A") and not BonusChests.isChest("O_Barrel_A") and not BonusChests.isChest(nil))
	local a, b, c = { x = 5, z = 1, ref = "a" }, { x = -5, z = 9, ref = "b" }, { x = 5.2, z = -3, ref = "c" }
	for _, list in { { a, b, c }, { c, b, a }, { b, c, a } } do
		local o = BonusChests.order(list)
		t.eq(o[1].ref .. o[2].ref .. o[3].ref, "bca")
	end
	t.eq(BonusChests.key("Meadow_09", 2), "Meadow_09:2")
end)

t.test("a bonus chest pays a share once, only on an open stage, and is not a stage chest", function()
	local E = Env.E
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	t.eq(E.claimBonusChest(s, ctx, "Meadow_09", "Meadow_09:1").code, "Locked")
	t.eq(E.claimBonusChest(s, ctx, "Meadow_01", "Meadow_09:1").code, "Invalid", "the key must be this stage's")
	t.eq(E.claimBonusChest(s, ctx, "Zz", "Zz:1").code, "Invalid")
	local before = s.data.coins
	local r = E.claimBonusChest(s, ctx, "Meadow_01", "Meadow_01:1")
	t.ok(r.ok and r.data.coins >= 1); t.eq(s.data.coins, before + r.data.coins)
	t.eq(E.claimBonusChest(s, ctx, "Meadow_01", "Meadow_01:1").code, "AlreadyClaimed")
	local whole = E.claimChest(s, ctx, "Meadow_01")
	t.ok(whole.ok, "the stage's own chest is still there"); t.ok(whole.data.coins > r.data.coins)
end)

t.test("bonusChests survive a save, old saves get an empty list, junk is dropped", function()
	local d = PlayerData.default(1) :: any
	t.ok(type(d.bonusChests) == "table")
	d.bonusChests = nil
	local m = PlayerData.migrate(d, 1) :: any
	t.ok(type(m.bonusChests) == "table")
	m.bonusChests = { ["Meadow_09:1"] = true, x = 5, [3] = true }
	local n = PlayerData.migrate(m, 1) :: any
	t.eq(n.bonusChests["Meadow_09:1"], true); t.eq(n.bonusChests.x, nil); t.eq(n.bonusChests[3], nil)
end)

t.test("no ordinary animal is the size of a boss, and bodies made to size are left alone", function()
	-- as measured in the place on 23 Dec: height and width with Rarities.scale on
	local puffram = Placement.fit("Epic", 85.4, 76)
	t.ok(85.4 * puffram <= 7 and 85.4 * puffram >= 4, "Puffram is now " .. 85.4 * puffram)
	for _, b in { { "Legendary", 110.6, 95.1 }, { "Legendary", 82.4, 51.1 }, { "Legendary", 74.3, 54.2 }, { "Legendary", 42.4, 41.5 }, { "Legendary", 29, 21.7 } } do
		local f = Placement.fit(b[1] :: string, b[2] :: number, b[3] :: number)
		t.ok((b[2] :: number) * f <= 11.01 and (b[3] :: number) * f <= 20.01)
	end
	t.eq(Placement.fit("Epic", 6, 9), 1); t.eq(Placement.fit("Rare", 10.3, 6.3), 1, "the giraffe"); t.eq(Placement.fit("Secret", 37, 38), 1); t.eq(Placement.fit("Mythic", 15, 12), 1)
	for _, r in Rarities do
		local b = Placement.BODY[r.id]
		t.ok(b ~= nil and b.usual <= b.max, r.id .. " has a body limit")
	end
	-- an Alpha (x1.6) of an ordinary body still clears an ordinary one of the same rarity
	t.ok(fs.readFile("src/Server/Creatures/CreatureModels.luau"):find("Placement.fit(", 1, true) ~= nil)
end)

t.test("a stand's price card is put away behind any open panel and any hatching egg", function()
	local src = require("@lune/fs").readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(src, "not Panels.isOpen() and not Hatch.isPlaying()", 1, true) ~= nil)
end)

t.test("two docked cards never cover each other: the prompt stands on the stand's card", function()
	local P = require("../src/Client/UI/PromptModel") :: any
	t.eq(P.lift(228, 72, 228), 82, "same dock: its whole height and a gap")
	t.eq(P.lift(100, 50, 400), 0, "no other card in the way")
	t.eq(P.lift(60, 300, 100), 52, "a tall card stops short of the top of the screen")
end)

t.test("the unlock card waits for the screen the player opened", function()
	local fs2 = require("@lune/fs")
	t.ok(string.find(fs2.readFile("src/Client/UI/UnlockSummary.luau"), "if screenProbe() then", 1, true) ~= nil)
	t.ok(string.find(fs2.readFile("src/Client/UI/UI.client.luau"), "UnlockSummary.setScreenProbe", 1, true) ~= nil)
end)

t.test("the Skills button works while a stand's card is up", function()
	local fs3 = require("@lune/fs")
	t.ok(string.find(fs3.readFile("src/Client/StatTree/StatTree.client.luau"), "TreeController.open(nil, true)", 1, true) ~= nil)
end)

return t.finish()
