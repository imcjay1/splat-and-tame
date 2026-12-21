--!strict
-- spawn11 (final11 live test, 21 Dec): a new player spawned on another plot's pad; locked features showed prompts; the
-- Gifts panel opened mid-tutorial; the Index button drew half off the left edge.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Mock = require("./lib/rbxmock") :: any
local SpawnHold = require("../src/Shared/Logic/SpawnHold")
local FadeModel = require("../src/Client/Intro/FadeModel")
local FG = require("../src/Shared/Logic/FeatureGate")
local PanelNav = require("../src/Client/UI/PanelNav") :: any
local Layout = require("../src/Client/UI/Layout") :: any
local HudFit = require("../src/Client/UI/HudFit") :: any

local RESPAWN = 3
local function st(over: { [string]: any }): any
	local s: any = {
		padReady = false, hasCharacter = false, dead = false, spawnedBefore = false, waited = 0, loadingFor = nil, placed = false,
		padDistance = nil,
	}
	for k, v in over do
		s[k] = v
	end
	return s
end
local function act(over: { [string]: any }): string
	return SpawnHold.decide(st(over), RESPAWN)
end
local function data(stage: number, level: number, tames: number, done: boolean?): any
	return { highestStage = stage, level = level, stats = { tames = tames }, onboarding = { step = 1, done = done == true } }
end
local function files(dir: string, out: { string }): { string }
	for _, n in fs.readDir(dir) do
		local p = dir .. "/" .. n
		if fs.isDir(p) then
			files(p, out)
		elseif string.sub(n, -5) == ".luau" then
			table.insert(out, p)
		end
	end
	return out
end

------------------------------------------------------------------------ 1. the spawn
t.test("spawn: the first character waits for the player's own pad, then loads at once", function()
	t.eq(act({ waited = 0 }), "wait")
	t.eq(act({ waited = 3 }), "wait", "a slow start-up holds it")
	t.eq(act({ waited = 0, padReady = true }), "load")
end)

t.test("spawn: nobody is left without a character", function()
	t.eq(act({ waited = SpawnHold.MAX_HOLD }), "load", "no pad after MAX_HOLD: load anyway")
	t.ok(SpawnHold.MAX_HOLD < FadeModel.MAX_WAIT, "before the join cover gives up")
	t.eq(act({ padReady = true, loadingFor = 1 }), "wait", "one request at a time")
	t.eq(act({ padReady = true, loadingFor = SpawnHold.LOAD_TIMEOUT }), "load", "asked again if it never answered")
end)

t.test("spawn: a character made before the pad was known is moved to it, once", function()
	t.eq(act({ hasCharacter = true, spawnedBefore = true, padDistance = nil }), "wait")
	t.eq(act({ hasCharacter = true, spawnedBefore = true, padReady = true, padDistance = 265 }), "move")
	t.eq(act({ hasCharacter = true, spawnedBefore = true, padReady = true, padDistance = 1 }), "placed")
	t.eq(act({ hasCharacter = true, spawnedBefore = true, padReady = true, padDistance = 265, placed = true }), "wait", "never drags a player home later")
end)

t.test("spawn: death and a removed character respawn after RespawnTime", function()
	t.eq(act({ hasCharacter = true, dead = true, spawnedBefore = true, padReady = true, placed = true, waited = 1 }), "wait")
	t.eq(act({ hasCharacter = true, dead = true, spawnedBefore = true, padReady = true, placed = true, waited = RESPAWN }), "load")
	t.eq(act({ spawnedBefore = true, padReady = true, waited = RESPAWN }), "load", "fell out of the world, no Died")
end)

t.test("spawn: auto loading is off before anything can yield, and back on if the rules cannot load", function()
	local src = fs.readFile("src/Server/World/SpawnHold.server.luau")
	local off = string.find(src, "Players.CharacterAutoLoads = false", 1, true) :: number
	t.ok(off ~= nil)
	for _, slow in { "require(", ":WaitForChild(", "task.wait(" } do
		t.ok(off < (string.find(src, slow, 1, true) :: number), "before " .. slow)
	end
	t.ok(string.find(src, "Players.CharacterAutoLoads = true", 1, true) ~= nil)
	-- the pad is known from the plot alone, before the save loads
	local ds = fs.readFile("src/Server/Data/DataService.luau")
	local add = string.match(ds, "local function onPlayerAdded%(player: Player%)(.-)\nend") :: string
	t.ok((string.find(add, "setRespawn(player)", 1, true) :: number) < (string.find(add, "loadProfile", 1, true) :: number))
	-- nobody else makes characters
	for _, p in files("src", {}) do
		if p ~= "src/Server/World/SpawnHold.server.luau" then
			t.ok(string.find(fs.readFile(p), ":LoadCharacter", 1, true) == nil, p)
		end
	end
end)

------------------------------------------------------------------------ 2. prompts
t.test("prompts: every one names its gate, and every gate is a known feature", function()
	for id, f in FG.prompts do
		t.ok(f == "always" or f == "tutorial" or FG.get(f) ~= nil, id .. " -> " .. f)
	end
	local styled = 0
	for _, p in files("src/Client", {}) do
		for args in string.gmatch(string.gsub(fs.readFile(p), "%-%-[^\n]*", ""), "[Pp][%w]*%.style(%b())") do
			local g = string.match(args, '^%([%w_]+, "([%w_]+)"%)$')
			if string.find(args, "props.gate", 1, true) then
				continue
			elseif string.find(p, "PromptUi.luau", 1, true) then
				continue
			end
			styled += 1
			t.ok(g ~= nil and FG.prompts[g] ~= nil, p .. " styles with a listed gate: " .. args)
		end
	end
	t.ok(styled >= 8, "found them (" .. styled .. ")")
	local n = 0
	for g in string.gmatch(fs.readFile("src/Client/UI/Interact.luau"), 'makePrompt%(anchor, { gate = "([%w_]+)"') do
		n += 1
		t.ok(FG.prompts[g] ~= nil, g)
	end
	t.eq(n, 5)
end)

t.test("prompts: a new player sees only the gate's and the chests'", function()
	for _, d in { data(1, 1, 0), data(1, 1, 1), data(1, 3, 8) } do
		for id in FG.prompts do
			t.eq(FG.promptVisible(d, id), id == "StageGate" or id == "StageChest", id)
		end
	end
	t.ok(not FG.promptVisible(data(80, 50, 500, true), nil) and not FG.promptVisible(data(80, 50, 500, true), "Typo"), "no id: never")
	t.ok(FG.promptVisible(data(4, 5, 20), "DailyGiftChest") and not FG.promptVisible(data(3, 5, 20), "DailyGiftChest"))
	t.ok(FG.promptVisible(data(8, 5, 20), "FusionForge") and not FG.promptVisible(data(7, 5, 20), "FusionForge"))
	t.ok(FG.promptVisible(data(2, 3, 20), "SkillShrine") and not FG.promptVisible(data(2, 2, 20), "SkillShrine"))
end)

t.test("the server refuses what the client hides", function()
	local h = fs.readFile("src/Server/Data/Handlers.luau")
	for name, f in { BuyStageEgg = "EggShop", BuyStageEggs = "EggShop", BuyEgg = "EggShop", BuyEggs = "EggShop", NestPod = "EggShop",
		ClaimDailyGift = "DailyGift", ClaimIndexReward = "Index", Rebirth = "Rebirth", ClaimQuest = "Quests" } :: { [string]: string } do
		local body = string.match(h, 'Net%.onInvoke%("' .. name .. '", function%([^\n]*\n([^\n]*)')
		t.ok(body ~= nil and string.find(body :: string, 'gate(player, "' .. f .. '")', 1, true) ~= nil, name)
	end
	t.ok(string.find(fs.readFile("src/Server/Retention/SessionService.luau"), 'isUnlocked(view, "DailyGift")', 1, true) ~= nil, "SpinWheel")
	t.ok(string.find(fs.readFile("src/Server/Data/LuckService.luau"), "if standOpen(player) then", 1, true) ~= nil, "Luck stand")
end)

------------------------------------------------------------------------ 3. panels
t.test("panels: every one is listed, and none but Settings and More opens in the tutorial", function()
	for _, p in PanelNav.registry do
		t.ok(FG.panels[p.id] ~= nil, "panel " .. p.id .. " is listed")
	end
	for id, f in FG.panels do
		t.ok(f == "always" or f == "tutorial" or FG.get(f) ~= nil, id .. " -> " .. f)
		for _, d in { data(1, 1, 0), data(1, 5, 30) } do
			t.eq(FG.panelAllowed(d, id), id == "settings" or id == "more", id)
		end
		t.ok(FG.panelAllowed(data(80, 50, 500), id), id .. " opens later")
	end
	t.ok(not FG.panelAllowed(data(80, 50, 500), "typo"))
	local src = fs.readFile("src/Client/UI/Panels/init.luau")
	local body = string.match(src, "function Panels%.open%(name: string, args: any%?%)(.-)takeover") :: string
	t.ok(string.find(body, "if not FeatureGateClient.panelAllowed(name) then", 1, true) ~= nil, "checked before anything opens")
end)

------------------------------------------------------------------------ 4. HUD buttons
t.test("hud: a gated slot stays hidden when its face is shown (Index after the first tame)", function()
	local env = Mock.new()
	local HudSlots = env.require("src/Client/UI/HudSlots.luau")
	local slot = HudSlots.register({ id = "index", icon = "index", label = "Index" })
	local holder = slot.button.Parent
	t.eq(holder.Visible, false, "absent before the unlock")
	slot.button.Visible = false
	slot.button.Visible = true -- what Locks does when the server's rule opens
	t.eq(holder.Visible, false, "still absent: the gate decides")
	t.eq(#HudSlots.list(), 0)
end)

t.test("hud: every button cell is inside the safe area at the four sizes", function()
	for _, v in { { 844, 390, true }, { 1194, 834, true }, { 1482, 655, false }, { 1920, 1080, false } } do
		local info = Layout.compute(v[1], v[2], v[3], nil)
		for main = 1, 6 do
			local r = Layout.hud(info, math.max(5, main), { quest = true, utility = 5, players = true })
			for i = 1, main do
				local col, row = Layout.gridCell(i, r.sideCols)
				local x, y = r.side.x + col * (r.sideSize + r.sideGap), r.side.y + row * (r.sideSize + r.sideGapV)
				t.ok(x >= 0 and y >= 0 and x + r.sideSize <= info.viewW and y + r.sideSize <= info.viewH, string.format("%dx%d rail %d of %d", v[1] :: number, v[2] :: number, i, main))
			end
		end
	end
end)
------------------------------------------------------------------------ 5. the goal card
t.test("goal card: a long goal fits the compact phone pill (844x390) in two lines, one line would run off it", function()
	local info = Layout.compute(844 - 94, 390 - 58, true, nil)
	local r = Layout.hud(info, 6, { quest = true, utility = 5, players = true })
	t.eq(r.compact, true)
	local textW, textH = r.goal.w - (r.goal.h + 10), r.goal.h - 12
	local base = math.floor(15 / info.scale)
	local line = "Buy Paint Power at the stand"
	t.ok(HudFit.estimate(line, HudFit.compactOneLineMin(base)) > textW, "one readable line does not fit")
	local size = math.max(9, math.floor(base * 0.6))
	t.ok(math.ceil(HudFit.estimate(line, size) / textW) * size * 1.2 <= textH, "two lines do")
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	t.ok(string.find(hud, "HudFit.compactOneLineMin(base)", 1, true) ~= nil and string.find(hud, "HudFit.goalRewardCardW(", 1, true) ~= nil)
end)

t.test("goal card: the reward tail has its room, inside the card's slot", function()
	t.eq(HudFit.goalRewardCardW(0), 0)
	for _, tail in { "Pet slot: 2 stages", "Gives 191 coins" } do
		local tailW = HudFit.estimate(tail, 12)
		local w = HudFit.goalRewardCardW(tailW)
		t.ok(w * 0.5 - HudFit.REWARD_LEAD >= tailW, tail)
	end
end)

return t.finish()
