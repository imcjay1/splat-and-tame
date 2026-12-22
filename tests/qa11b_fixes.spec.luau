--!strict
-- Pass 11 QA2 (independent Studio retest of main 620bd5eb): one regression test per item.
--   1 the HUD stayed hidden ~70 s on "boosts:favourite" (a Roblox prompt Present cannot see)
--   2 the Stage Map's island tabs rendered blank (Blocks7.button's two returns broke table.insert)
--   3 no creatures near home after the first tame; the guide sent a new player ~212 studs
--   4 sentences in early play (gate sign, LOCKED, Hold to open, New blaster card, a clipped toast)
--   5 the Skills button appeared with no reveal card; the level banner drew over the Shop reveal
--   6 the reveal card's fly-home had no HUD to land on
--   7 no physical Luck stand
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Mock = require("./lib/rbxmock") :: any

local PresentQueue = require("../src/Client/UI/PresentQueue") :: any
local ToastQueue = require("../src/Client/UI/ToastQueue") :: any
local HomeStart = require("../src/Shared/Logic/HomeStart") :: any
local FeatureGate = require("../src/Shared/Logic/FeatureGate") :: any
local BoardText = require("../src/Shared/Logic/BoardText") :: any
local TutorialText = require("../src/Client/UI/TutorialText") :: any
local Icons7 = require("../src/Shared/Ui/Icons7") :: any
local Zones = require("../src/Server/Creatures/Zones") :: any

local function read(p: string): string
	return fs.readFile(p)
end
local function has(src: string, needle: string): boolean
	return string.find(src, needle, 1, true) ~= nil
end

-- one Roblox-like runtime for the client renders below (Config and Copy come from the same tree)
local env = Mock.new()
local Config = env.require("src/Shared/Config")
local Copy = env.require("src/Client/UI/Copy.luau")

------------------------------------------------------------------------ 1
t.test("1: an item Present cannot see never keeps the HUD hidden", function()
	local base = { busy = true, held = false, drawn = true, external = false, busyFor = 60, shownFor = 60, startCap = 0.5 }
	local function hud(over: { [string]: any }): (boolean, string?)
		local i = table.clone(base)
		for k, v in over do
			i[k] = v
		end
		return PresentQueue.hudHidden(i)
	end
	t.eq(hud({ external = true }), false, "a Roblox system prompt (favourite) never hides the HUD")
	local hidden, why = hud({})
	t.eq(hidden, false, "70 s with no done(): the HUD comes back")
	t.eq(why, "hud_cap", "and the cause is reported (warn)")
	t.eq(hud({ shownFor = 5 }), true, "a real card hides it")
	t.eq(hud({ shownFor = 25, hudSeconds = 40 }), true, "an item may ask for longer")
	t.eq(hud({ held = true, drawn = false }), true, "a reveal hold hides it")
	t.eq(hud({ drawn = false, busyFor = 0.2 }), true, "a starting item: the short start cap")
	t.eq(hud({ drawn = false, busyFor = 3 }), false, "nothing drawn: the HUD stays")
	t.eq(hud({ busy = false }), false)
	-- an item whose drawnProbe never says drawn is skipped after invisibleSkip
	t.ok(PresentQueue.invisible(true, false, false, PresentQueue.config.invisibleSkip + 0.1), "skipped")
	t.ok(not PresentQueue.invisible(true, false, true, 30), "a card that was drawn and is leaving is not skipped")
	t.ok(not PresentQueue.invisible(false, false, false, 30), "no probe: the HUD cap covers it")
	local boosts = read("src/Client/Retention/Boosts.client.luau")
	t.ok(has(boosts, "external = true"), "the favourite prompt is external")
	t.ok(has(boosts, "task.delay(15, release)"), "and frees the queue after 15 s")
	local present = read("src/Client/UI/Present.luau")
	t.ok(has(present, "PresentQueue.hudHidden("), "Present uses the rule")
	t.ok(has(present, "warnOnce(cur.id"), "and warns the cause")
end)

------------------------------------------------------------------------ 2
local function mapApi(tab: number, form: string, st: any)
	local api = {
		config = Config, form = form, tab = tab, contentW = if form == "phone" then 640 else 900, contentH = if form == "phone" then 280 else 460,
		firstRender = true, state = function()
			return st
		end, coins = function()
			return 100
		end,
		audio = { play = function() end }, toasts = { show = function() end }, close = function() end,
		headerRight = env.Instance.new("Frame", env.Instance.new("Frame")), tabsRight = env.Instance.new("Frame", env.Instance.new("Frame")),
	}
	return api
end

t.test("2: every island tab of the Stage Map renders its nodes and card (real config, pins open)", function()
	local Map = env.require("src/Client/UI/Panels/Map.luau")
	local players = env.game:GetService("Players")
	local st = { highestStage = 8, level = 5, stages = {}, stageVisited = {} }
	for i = 1, 8 do
		local id = string.format("Meadow_%02d", i)
		st.stages[id] = true
		st.stageVisited[id] = i < 7
	end
	t.ok(FeatureGate.isUnlocked(st, "map_pins"), "the pins (and their header buttons) are open in this state")
	local tabs = 0
	for _, isl in Config.Islands do
		if isl.id ~= "Home" then
			tabs += 1
		end
	end
	for _, form in { "phone", "tablet", "desktop" } do
		for _, cur in { "Meadow_02", "Hub" } do
			players.LocalPlayer:SetAttribute("CurrentStage", cur)
			for tab = 1, tabs do
				local root = env.Instance.new("ScrollingFrame")
				local ok, err = pcall(Map.render, root, mapApi(tab, form, st), nil)
				local tag = string.format("%s %s tab %d", form, cur, tab)
				t.ok(ok, tag .. ": " .. tostring(err))
				t.ok(#env.findAll(root, "Node1") == 1 and #env.findAll(root, "Node20") == 1, tag .. ": 20 nodes")
				t.ok(env.find(root, "Detail") ~= nil and env.find(root, "Name") ~= nil, tag .. ": the detail card")
			end
		end
	end
	-- a fresh player too (no pins)
	local fresh = { highestStage = 1, level = 1, stages = { Meadow_01 = true }, stageVisited = {} }
	local root = env.Instance.new("ScrollingFrame")
	local ok, err = pcall(Map.render, root, mapApi(1, "phone", fresh), nil)
	t.ok(ok, tostring(err))
	t.ok(env.find(root, "Node1") ~= nil, "fresh player nodes")
end)

------------------------------------------------------------------------ 3
local hub = serde.decode("json", read("assets/world/layouts/Hub/hub.json")) :: any
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local FS = require("../src/Shared/Config/FirstSession") :: any
local home = FS.home

local function flat(a: { number }, b: { number }): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2)
end

t.test("3: two animals come to the pad, the rest live on the islands", function()
	t.ok(home and home.enabled, "Config.FirstSession.home")
	t.eq(HomeStart.active(home, 1, 0), false, "the reserved first creature covers tame 0")
	t.eq(HomeStart.active(home, 1, 1), true)
	t.eq(HomeStart.active(home, 1, home.untilTames), false, "enough at the pad: over the bridge now")
	t.ok(home.creatures + 1 <= 2 and home.untilTames <= 2, "Cameron, 22 Dec: 1 or 2 at the plot, no more")
	t.eq(HomeStart.active(home, 2, 9), false, "Clover Steps open: the island's spawners take over")
	t.eq(HomeStart.toSpawn(home, 1, 1, 0, 10), home.creatures)
	t.eq(HomeStart.toSpawn(home, 1, 1, home.creatures, 10), 0)
	t.eq(HomeStart.toSpawn(home, 1, 1, 0, home.nearStuds + 1), 0, "walked away: none")
	t.eq(HomeStart.toSpawn(home, 1, 3, 0, 10), 0, "never again after the second")
	for k = 1, 6 do
		for _, roll in { 0, 0.5, 1 } do
			local d = HomeStart.ringStuds(home, k, roll)
			t.ok(d >= home.minStuds and d <= home.maxStuds, "ring " .. d)
		end
	end
	local cs = read("src/Server/Creatures/CreatureService.luau")
	t.ok(has(cs, 'Big1.homeStarters(p, data)'), "maintainPlayers keeps them topped up")
	t.ok(has(cs, 'if source == "Starter" then'), "spawned in the plot start zone")
	t.ok(has(cs, 'live.source == "Starter" then "Tag"'), "a starter tame is an ordinary Tag tame")
end)

t.test("3: apart from the bridge, no tutorial step sends a new player more than ~40 studs from the pad (all 8 plots)", function()
	local endIdx = 0
	for i, s in Onboarding.steps do
		if s.id == Onboarding.tutorialEnd then
			endIdx = i
		end
	end
	t.ok(endIdx > 0)
	local MAX = 42
	local worst = 0
	for id, pl in hub.functional.plots do
		local sp = pl.spawn.p
		local z = pl.startSpawnZone
		local zone = Zones.make(z.p[1], z.p[2], z.p[3], z.size[1], z.size[2], z.size[3], math.rad(z.yaw or 0))
		for i = 1, endIdx do
			local s = Onboarding.steps[i]
			local g = s.guide
			local far = 0
			if g == "FirstCreature" or g == "Creatures" then
				for _, dist in { 10, home.maxStuds } do
					for _, side in { 5, -5 } do
						local x, w = Zones.firstTamePoint(zone, sp[1], sp[3], dist, side)
						far = math.max(far, flat({ x, 0, w }, sp))
					end
				end
			elseif string.match(g, "^Stand:") then
				local up = string.match(g, "^Stand:(%w+)$")
				for _, st in pl.stands do
					if st.upgradeId == up then
						far = flat(st.p, sp)
					end
				end
			elseif g == "Bridge" then
				t.eq(s.done, "StageEntered:Meadow_01", "the one walk of the tutorial: over the bridge to the animals")
			elseif string.match(g, "^Hud:") or g == "None" then
				far = 0
			else
				t.ok(false, "tutorial step " .. s.id .. " guides into the world: " .. g)
			end
			worst = math.max(worst, far)
			t.ok(far <= MAX, string.format("%s %s: %.1f studs", id, s.id, far))
		end
	end
	print(string.format("  [home] worst tutorial guide distance %.1f studs", worst))
	local og = Onboarding.steps[endIdx]
	t.eq(og.guide, "Hud:Goal", "the first gate opens from the HUD goal card")
	t.ok(HomeStart.gateFromHome(home, 2, false, 30), "Clover Steps opens from beside the pad")
	t.ok(not HomeStart.gateFromHome(home, 2, false, home.gateStuds + 1), "not from across the hub")
	t.ok(not HomeStart.gateFromHome(home, 3, false, 5), "only the tutorial gate")
	t.ok(not HomeStart.gateFromHome(home, 2, true, 5), "only during the tutorial")
	t.ok(has(read("src/Server/Data/Handlers.luau"), "HomeStart.gateFromHome("), "the UnlockStage handler allows it")
	t.ok(has(read("src/Client/Retention/Retention.client.luau"), "StageActions.unlock(gate.id)"), "a goal-card tap opens it")
	t.ok(has(read("src/Client/Onboarding/Director.luau"), "not FirstGate.ready()"), "the arrow waits until the tap can pay")
	t.ok(has(read("src/Client/StatTree/TreeController.luau"), "panelAllowed(\"skills\")"), "the points badge never shows while the panel is shut")
end)

------------------------------------------------------------------------ 4
t.test("4: early-play signs and cards are icons and numbers (tutorial text check extended)", function()
	local m2 = Config.StageById.Meadow_02
	local icons = BoardText.stageIcons(m2)
	t.eq(#icons, 1)
	t.eq(icons[1].icon, "coin")
	t.eq(icons[1].text, "640")
	for _, s in Config.Stages do
		for _, it in BoardText.stageIcons(s) do
			t.ok(Icons7.ids[it.icon] ~= nil, s.id .. " icon " .. it.icon)
			t.ok(TutorialText.wordless(it.text), s.id .. " sign text '" .. it.text .. "'")
		end
	end
	local bp = read("src/Shared/Boards/BoardPainter.luau")
	t.ok(has(bp, 'signIcon(panel, "lock"'), "a gated sign shows the padlock")
	t.ok(not has(bp, "BoardText.needsLine(info.reqs)"), "no 'Needs 640 coins' sentence")
	t.ok(not has(read("src/Client/World/Gates.luau"), '"LOCKED"'), "the barrier shows the padlock picture, not LOCKED")
	t.eq(Copy.promptUi.holdToOpen, "", "Hold to open is the press-and-hold ring")
	t.ok(has(read("src/Client/UI/PromptUi.luau"), "holdRing(btn,"), "the ring is drawn on the open button")
	t.ok(TutorialText.wordless((string.gsub(Copy.blasters.revealBody, "{mult}", "1.5"))), "the New blaster card body")
	-- the clipped toast: one line that cannot fit at the smallest size wraps instead of cutting its end
	t.ok(ToastQueue.wrapNeeded(400, 22, 150), "a long line in a narrow pill wraps")
	t.ok(not ToastQueue.wrapNeeded(200, 22, 150), "a line that fits once shrunk stays one line")
	t.ok(has(read("src/Client/UI/Toasts.luau"), "v.label.TextWrapped = ToastQueue.wrapNeeded("), "Toasts uses it")
end)

------------------------------------------------------------------------ 5
t.test("5: every FeatureGate feature that opens gets exactly one reveal path", function()
	-- a long session in snapshots: tames, levels and stages climbing
	local snaps = {}
	for i = 0, 40 do
		table.insert(snaps, { stats = { tames = i * 3 }, level = 1 + math.floor(i / 2), highestStage = 1 + i, onboarding = { done = i >= 1 } })
	end
	local before: { [string]: boolean } = {}
	local revealed: { [string]: number } = {}
	for _, s in snaps do
		local now: { [string]: boolean } = {}
		for _, f in FeatureGate.list() do
			if FeatureGate.isUnlocked(s, f.id) then
				now[f.id] = true
			end
		end
		for _, id in FeatureGate.newlyOpen(before, now) do
			revealed[id] = (revealed[id] or 0) + 1
		end
		before = now
	end
	for _, f in FeatureGate.list() do
		if string.sub(f.id, 1, 2) == "x_" then
			continue -- featuregate11 registers a stage-99 test feature on the shared module
		end
		if f.aliasOf == nil then
			t.eq(revealed[f.id], 1, f.id .. " revealed once")
			local rv = FeatureGate.reveal(f.id)
			t.ok(rv ~= nil and Icons7.ids[rv.icon] ~= nil, f.id .. " reveal icon")
			t.ok(rv ~= nil and FeatureGate.wordCount(rv.words) <= 4, f.id .. " at most four words")
		else
			t.eq(revealed[f.id], nil, f.id .. " rides on " .. f.aliasOf)
		end
	end
	t.eq(revealed.StatTree, 1, "the Skills button's feature")
	local fsrc = read("src/Client/UI/FirstSession.luau")
	t.ok(has(fsrc, "FG.newlyOpen(before, now)"), "the client reveals every newly open feature")
	t.ok(not has(fsrc, "not SERVER_FEATURES[f.id]"), "server (Config.Unlocks) features are no longer skipped")
	local ret = read("src/Client/Retention/Retention.client.luau")
	t.ok(has(ret, 'id = "levelUp:banner"'), "the level banner is a Present item: it never draws over a card")
end)

local function absRect(inst: any): (number, number, number, number)
	local d = env.data(inst)
	local p = d.Parent
	local px, py, pw, ph = 0, 0, env.viewport.X, env.viewport.Y
	if p and env.data(p).ClassName ~= "ScreenGui" then
		px, py, pw, ph = absRect(p)
	end
	local s = d.Size
	local w = s.X.Offset + s.X.Scale * pw
	local h = s.Y.Offset + s.Y.Scale * ph
	if d.SizeConstraint and tostring(d.SizeConstraint) == "Enum.SizeConstraint.RelativeYY" then
		w = s.X.Scale * ph + s.X.Offset
	end
	local pos = d.Position or { X = { Offset = 0, Scale = 0 }, Y = { Offset = 0, Scale = 0 } }
	local a = d.AnchorPoint or { X = 0, Y = 0 }
	local x = px + pos.X.Offset + pos.X.Scale * pw - a.X * w
	local y = py + pos.Y.Offset + pos.Y.Scale * ph - a.Y * h
	return x, y, w, h
end

t.test("5: the reveal card fits and its words never overlap its icon (844x390, 1482x593, 1920x1080)", function()
	local roblox = require("@lune/roblox") :: any
	local RevealCard = env.require("src/Client/UI/RevealCard.luau")
	for _, vp in { { 844, 390 }, { 1482, 593 }, { 1920, 1080 } } do
		env.viewport = roblox.Vector2.new(vp[1], vp[2])
		for _, id in { "StatTree", "Shop", "luck_odds" } do
			local rv = FeatureGate.reveal(id)
			local ok, err = pcall(RevealCard._draw, id, rv, function() end)
			local tag = string.format("%dx%d %s", vp[1], vp[2], id)
			t.ok(ok, tag .. ": " .. tostring(err))
			local gui = env.find(env.game:GetService("Players").LocalPlayer.PlayerGui, "Reveal_" .. id)
			t.ok(gui ~= nil, tag .. " drawn")
			if gui then
				local card = env.find(gui, "Card")
				local icon = env.find(gui, "BigIcon")
				local words = env.find(gui, "Words")
				local cx, cy, cw, ch = absRect(card)
				t.ok(cx >= 0 and cy >= 0 and cx + cw <= vp[1] and cy + ch <= vp[2], tag .. string.format(" card on screen (%.0f,%.0f %.0fx%.0f)", cx, cy, cw, ch))
				local ix, iy, iw, ih = absRect(icon)
				local wx, wy, ww, wh = absRect(words)
				local _ = ix + iw + wx + ww
				t.ok(iy + ih <= wy + 0.5, tag .. string.format(" icon bottom %.0f above words top %.0f", iy + ih, wy))
				t.ok(wy + wh <= cy + ch, tag .. " words inside the card")
				env.data(gui).Parent = nil
				gui.Parent = nil
			end
		end
	end
	env.viewport = nil
end)

------------------------------------------------------------------------ 6
t.test("6: the reveal card brings the HUD back and flies its icon home", function()
	local rc = read("src/Client/UI/RevealCard.luau")
	t.ok(has(rc, "drawnProbe = function(): boolean"), "drawn only until it starts to leave: the HUD returns for the fly")
	t.ok(has(rc, "task.delay(RevealCard.FLY_WAIT"), "the fly waits for the HUD")
	t.ok(has(rc, "defaultTarget(featureId)"), "a destination even with no registered lookup")
	-- every feature shown by a HUD button has a slot to fly to
	for _, f in FeatureGate.list() do
		for _, surf in f.surfaces do
			local slot = string.match(surf, "^hud:(%w+)$")
			if slot then
				t.eq(FeatureGate.canonical(FeatureGate.hud[slot] or ""), FeatureGate.canonical(f.id), f.id .. " -> hud " .. slot)
			end
		end
	end
	-- the hide rule: while leaving (drawn false) and long busy, the HUD shows
	t.eq(PresentQueue.hudHidden({ busy = true, held = false, drawn = false, external = false, busyFor = 4, shownFor = 4, startCap = 0.5 }), false)
end)

------------------------------------------------------------------------ 7
t.test("7: a Luck stand stands on every plot, near the pad, absent until luck_odds", function()
	local n = 0
	for id, pl in hub.functional.plots do
		t.ok(pl.luckStand ~= nil, id .. " luckStand")
		if pl.luckStand then
			local d = flat(pl.luckStand.p, pl.spawn.p)
			t.ok(d <= 25, string.format("%s: %.1f studs from the pad", id, d))
			n += 1
		end
	end
	t.eq(n, 8)
	local pieces = 0
	for _, pc in hub.pieces do
		if pc.role == "luckStand" then
			pieces += 1
			t.eq(pc.kit, "P_PlotTrophy_A")
		end
	end
	t.eq(pieces, 8, "the art for each")
	for _, sl in hub.collisionSlabs do
		t.ok(not string.find(sl.note or "", "luckStand", 1, true), "no invisible wall while it is hidden")
	end
	local bs = read("tools/studio/BuildStages.luau")
	t.ok(has(bs, 'tag(part, "LuckStand"'), "BuildStages tags the prompt part LuckStand (LuckService adds the prompt)")
	t.ok(has(bs, 'newModel("LuckStandArt", part)'), "the art sits under the tagged part, so StandGate hides it all")
	t.ok(has(read("src/Client/UI/StandGate.luau"), 'return "luck_odds"'), "StandGate gates it on luck_odds")
	t.ok(has(read("src/Server/Data/LuckService.luau"), 'local STAND_TAG = "LuckStand"'))
	t.ok(has(read("assets/kit/Layouts/Hub.luau"), "luckStand={p="), "the Studio layout module carries it")
end)

return t.finish()
