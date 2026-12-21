--!strict
-- Pass 11 summary11 (Cameron, 21 Dec 18:18: "hundreds of pop-ups one after the other ... one pop-up showing everything
-- you unlocked all at the same time ... low opacity, well structured, easy to close"). The rules (UnlockSummaryModel)
-- and the runtime (UnlockSummary through Present, rendered headless by tests/lib/rbxmock).
local t = require("./lib/t")
local fs = require("@lune/fs")
local Model = require("../src/Client/UI/UnlockSummaryModel") :: any
local Layout = require("../src/Client/UI/Layout") :: any
local BuyPanelModel = require("../src/Client/UI/BuyPanelModel") :: any
local PromptModel = require("../src/Client/UI/PromptModel") :: any
local Mock = require("./lib/rbxmock") :: any

local function tile(i: number, kind: string?): any
	return { key = "k" .. i, kind = kind or "feature", icon = "skills", label = "TILE " .. i, value = i }
end

------------------------------------------------------------------------ model
t.test("N items at once open exactly one panel, and later ones join it", function()
	local s = Model.new()
	for i = 1, 12 do
		t.eq(Model.add(s, tile(i), 10), "pending")
	end
	t.ok(not Model.due(s, 10.5), "still inside the window")
	t.ok(Model.due(s, 10 + Model.WINDOW), "due after the window")
	t.ok(Model.flush(s, 11.6))
	t.eq(s.panels, 1)
	t.eq(#Model.tiles(s), 12)
	t.eq(Model.add(s, tile(13), 12), "append", "a tile while open joins the panel")
	t.eq(Model.add(s, tile(14), 13), "append")
	t.ok(not Model.flush(s, 14), "no second panel while one is open")
	t.eq(s.panels, 1)
	t.eq(#Model.tiles(s), 14)
end)

t.test("merge window: a trickle inside the window is one batch, MAX_HOLD caps it", function()
	local s = Model.new()
	for i = 0, 5 do
		Model.add(s, tile(i), i * 0.8) -- 0, 0.8 ... 4.0: never quiet for WINDOW
	end
	t.ok(Model.due(s, 4.0), "MAX_HOLD opened it even though the trickle went on")
	Model.flush(s, 4.0)
	t.eq(#s.shown, 6)
	-- after it closes, a new arrival starts the next batch
	local was = Model.close(s)
	t.eq(#was, 6)
	t.eq(Model.add(s, tile(1), 20), "pending", "the same key is news again after the panel closed")
	t.ok(not Model.due(s, 20.5))
	t.ok(Model.due(s, 21.6))
	t.near(Model.waitLeft(s, 20.5) :: number, 1.0, 0.01)
end)

t.test("tiles are grouped by kind, highest value first; counts stack", function()
	local s = Model.new()
	Model.add(s, { key = "coins", kind = "coins", icon = "coin", count = 50 }, 0)
	Model.add(s, { key = "skillpoint", kind = "skillpoint", icon = "skillpoint", count = 1 }, 0)
	Model.add(s, { key = "level", kind = "level", icon = "level_up", count = 4, countPrefix = "Lv", value = 4 }, 0)
	Model.add(s, { key = "feature:Pets", kind = "feature", icon = "pets", featureId = "Pets" }, 0)
	Model.add(s, { key = "stage:Meadow_02", kind = "stage", icon = "island_meadow", count = 2, value = 2 }, 0)
	t.eq(Model.add(s, { key = "skillpoint", kind = "skillpoint", icon = "skillpoint", count = 1 }, 0.2), "stack")
	t.eq(Model.add(s, { key = "level", kind = "level", icon = "level_up", count = 5, countPrefix = "Lv", value = 5 }, 0.3), "stack")
	t.eq(Model.add(s, { key = "coins", kind = "coins", icon = "coin", count = 25 }, 0.3), "stack")
	t.eq(Model.add(s, { key = "feature:Shop", kind = "feature", icon = "shop", featureId = "Shop", value = 3 }, 0.4), "pending")
	Model.flush(s, 2)
	local order = {}
	for _, x in Model.tiles(s) do
		table.insert(order, x.key)
	end
	t.eq(table.concat(order, ","), "stage:Meadow_02,feature:Shop,feature:Pets,level,skillpoint,coins")
	local byKey = s.byKey
	t.eq(Model.countText(byKey.skillpoint), "+2")
	t.eq(Model.countText(byKey.level), "Lv 5", "the level tile keeps the highest level")
	t.eq(Model.countText(byKey.coins), "+75")
	t.eq(Model.countText(byKey["stage:Meadow_02"]), "2")
	t.eq(#Model.flyers(s.shown), 2, "each new feature flies home")
end)

t.test("wordless-friendly: a number or at most two words", function()
	t.eq(Model.label("SHOOT FASTER"), "SHOOT FASTER")
	t.eq(Model.label("BOOSTS AND MORE"), "BOOSTS")
	t.eq(Model.label(""), nil)
	t.eq(Model.label(nil), nil)
end)

t.test("close paths: X, outside after the guard, auto, gamepad B", function()
	t.eq(Model.closeFor("x", true, 0), "close")
	t.eq(Model.closeFor("pad_b", true, 0), "close")
	t.eq(Model.closeFor("auto", true, 0), "close")
	t.eq(Model.closeFor("outside", true, 0.1), "ignore", "a firing thumb cannot skip it")
	t.eq(Model.closeFor("outside", true, Model.TAP_GUARD), "close")
	t.eq(Model.closeFor("x", false, 5), "ignore")
	t.ok(Model.CLOSE_KEYS.ButtonB == true)
	local s = Model.new()
	Model.add(s, tile(1), 0)
	Model.flush(s, 2)
	t.ok(not Model.idle(s, 2 + Model.AUTO_CLOSE - 0.1))
	Model.add(s, tile(2), 7) -- a new tile restarts the clock
	t.ok(not Model.idle(s, 2 + Model.AUTO_CLOSE + 0.1))
	t.ok(Model.idle(s, 7 + Model.AUTO_CLOSE))
	t.ok(Model.AUTO_CLOSE >= 5 and Model.AUTO_CLOSE <= 7, "about 6 s")
end)

-- the four sizes Cameron plays at: phone, iPad, the Studio window, desktop
local SIZES = { { 844, 390, true }, { 1366, 1024, true }, { 1482, 593, false }, { 1920, 1080, false } }

local function buyRect(info: any): any
	local hud = Layout.hud(info, 6, { quest = true, utility = 4, players = true })
	local z = Layout.phoneZones(info)
	local ctx = {
		viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = hud.xp.y,
		stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
	}
	return BuyPanelModel.layout(ctx, PromptModel.dock).card
end

t.test("layout at 844x390, iPad, 1482x593 and 1920x1080: on screen, tiles tidy, never over the BuyPanel", function()
	for _, sz in SIZES do
		local info = Layout.compute(sz[1], sz[2], sz[3], nil)
		local vw, vh = info.viewW, info.viewH
		for _, n in { 1, 4, 9, 16, 40 } do
			for _, withBuy in { false, true } do
				local avoid = if withBuy then buyRect(info) else nil
				local lay = Model.layout(vw, vh, n, 40, avoid, info.compact, info.scale)
				local tag = string.format("%dx%d n=%d buy=%s", sz[1], sz[2], n, tostring(withBuy))
				t.ok(lay ~= nil, tag .. " fits")
				if lay then
					local p = lay.panel
					t.ok(p.x >= 0 and p.y >= 40 and p.x + p.w <= vw and p.y + p.h <= vh, tag .. string.format(" on screen (%d,%d %dx%d in %dx%d)", p.x, p.y, p.w, p.h, vw, vh))
					if avoid then
						t.ok(not Model.overlaps(p, avoid), tag .. " clear of the BuyPanel (" .. lay.where .. ")")
					end
					t.ok(lay.tile * info.scale >= 44, tag .. " tiles are touch targets")
					t.ok(lay.closeSize * info.scale >= 43.99, tag .. " the X is a touch target")
					t.ok(lay.close.x + lay.close.w <= p.w and lay.close.y >= 0, tag .. " the X inside the panel")
					t.eq(#lay.cells, n)
					for i, c in lay.cells do
						t.ok(c.x >= 0 and c.x + c.w <= lay.grid.w, tag .. " cell " .. i .. " inside the grid")
						for j = i + 1, #lay.cells do
							t.ok(not Model.overlaps(c, lay.cells[j]), tag .. " cells " .. i .. "/" .. j .. " apart")
						end
					end
					t.ok(lay.grid.y >= lay.close.y + lay.close.h - 6, tag .. " the grid is under the header")
					if n <= 9 then
						t.ok(not lay.scrolls, tag .. " a normal batch shows every tile without scrolling")
					end
				end
			end
		end
	end
end)

t.test("no room clear of the panel: nil (the summary waits)", function()
	t.eq(Model.layout(844, 390, 6, 40, { x = 0, y = 0, w = 844, h = 390 }, true), nil)
end)

------------------------------------------------------------------------ runtime (headless)
local env = Mock.new()
local roblox = require("@lune/roblox") :: any
local Present = env.require("src/Client/UI/Present.luau")
local US = env.require("src/Client/UI/UnlockSummary.luau")
local RM = env.require("src/Client/UI/UnlockSummaryModel.luau")
local RevealCard = env.require("src/Client/UI/RevealCard.luau")
local PlayerGui = env.game:GetService("Players").LocalPlayer.PlayerGui
env.require("src/Client/UI/PresentQueue.luau").config.gap = 0
RM.WINDOW, RM.MAX_HOLD = 0, 0 -- the runtime test opens as soon as it asks (the window is tested above)

local hud: { boolean } = {}
Present.onBusyChanged(function(busy: boolean)
	table.insert(hud, busy)
end)

local function panels(): { any }
	return env.findAll(PlayerGui, "Panel")
end
local function openPanel(): any
	for _, p in panels() do
		if p.Parent and p.Visible ~= false then
			return p
		end
	end
	return nil
end
local function tilesIn(panel: any): number
	local n = 0
	for _, d in panel:GetDescendants() do
		if d:GetAttribute("TileKey") then
			n += 1
		end
	end
	return n
end
local function closeAll()
	env.runDelays = true
	US.close("x")
	env.runDelays = false
	Present._step()
end

local closed = 0
local function enqueueMany(n: number)
	for i = 1, n do
		Present.enqueue({
			id = "item" .. i, show = function(done: () -> ())
				done()
			end,
			summary = { { key = "rt" .. i, kind = if i % 2 == 0 then "level" else "feature", icon = "skills", count = i } },
			summaryClosed = function()
				closed += 1
			end,
		})
	end
end

t.test("runtime: N producers at once -> one panel with N tiles, no cards of their own", function()
	enqueueMany(3)
	t.ok(RevealCard.show("Shop"), "a real reveal card routes to the summary")
	t.ok(RevealCard.show("StatTree"))
	t.eq(Present.current(), nil, "nothing took the centre on its own")
	t.ok(US.tick(), "the batch opens")
	Present._step()
	t.eq(#panels(), 1, "exactly one panel")
	local p = openPanel()
	t.ok(p ~= nil, "drawn")
	t.eq(tilesIn(p), 5)
	t.eq(#env.findAll(PlayerGui, "Reveal_Shop"), 0, "no reveal card of its own")
	t.ok(string.find(tostring(Present.current()), "summary:", 1, true) ~= nil, "the summary owns the centre")
	-- a tile that lands while it is open joins it
	enqueueMany(0)
	Present.enqueue({ id = "late", show = function(done: () -> ())
		done()
	end, summary = { { key = "late", kind = "stamp", icon = "medal", count = 1 } } })
	t.eq(tilesIn(p), 5, "joined live (onb1: four tiles and the +2)")
	t.eq(#panels(), 1)
	t.eq(hud[#hud], true, "the HUD is hidden while it is drawn")
end)

t.test("runtime: close with the X restores the HUD and runs every closer", function()
	local before = closed
	closeAll()
	t.eq(closed - before, 3, "each item's close hook ran")
	t.eq(hud[#hud], false, "the HUD is back")
	t.eq(Present.current(), nil)
	t.eq(openPanel(), nil)
end)

local function openFresh(n: number): any
	enqueueMany(n)
	US.tick()
	Present._step()
	return openPanel()
end

t.test("runtime: a tap outside closes it after the guard; inside does not", function()
	local p = openFresh(2)
	t.ok(p ~= nil)
	local dim = env.find(PlayerGui, "Dim")
	env.fire(dim, "Activated")
	t.ok(US.isOpen(), "an instant tap is ignored (guard)")
	env.fire(env.find(p, "Sink"), "Activated")
	t.ok(US.isOpen(), "a tap on the card is not a close")
	US._view().shownAt -= 1
	env.runDelays = true
	env.fire(dim, "Activated")
	env.runDelays = false
	Present._step()
	t.ok(not US.isOpen(), "closed by the outside tap")
	t.eq(hud[#hud], false)
end)

t.test("runtime: it closes itself after ~6 s idle", function()
	openFresh(2)
	t.ok(US.isOpen())
	t.ok(US.poll(), "still open when fresh")
	US.state().touchedAt -= RM.AUTO_CLOSE + 0.1
	env.runDelays = true
	t.ok(not US.poll(), "idle: closed")
	env.runDelays = false
	Present._step()
	t.ok(not US.isOpen())
	t.eq(hud[#hud], false)
end)

t.test("runtime: gamepad B closes it", function()
	openFresh(2)
	local act = env.actions and env.actions.SplatSummaryClose
	t.ok(act ~= nil, "B is bound while it is open")
	env.runDelays = true
	act("SplatSummaryClose", roblox.Enum.UserInputState.Begin, { KeyCode = roblox.Enum.KeyCode.ButtonB })
	env.runDelays = false
	Present._step()
	t.ok(not US.isOpen())
	t.eq(env.actions.SplatSummaryClose, nil, "unbound on close")
	t.eq(hud[#hud], false)
end)

t.test("runtime: held by the tutorial, released -> one panel", function()
	local held = {}
	Present.setBudget(function(item: any): boolean
		table.insert(held, item)
		return true
	end)
	enqueueMany(5)
	RevealCard.show("Pets")
	t.eq(#held, 6, "everything waited")
	t.eq(US.tick(), false, "nothing to open during the tutorial")
	t.eq(openPanel(), nil)
	Present.setBudget(nil)
	for _, it in held do
		Present.enqueueHeld(it)
	end
	US.tick()
	Present._step()
	t.eq(#panels(), 1, "one panel")
	t.eq(tilesIn(openPanel()), 5)
	closeAll()
	local fsrc = fs.readFile("src/Client/UI/FirstSession.luau")
	t.ok(string.find(fsrc, "releaseHeld()", 1, true) ~= nil, "FirstSession releases every held item the moment the tutorial ends")
	t.ok(string.find(fsrc, 'if item.summary ~= nil then "exempt"', 1, true) ~= nil, "summary items are never downgraded to toasts")
end)

local function absRect(g: any, scale: number): (number, number, number, number)
	return g.Position.X.Offset * scale, g.Position.Y.Offset * scale, g.Size.X.Offset * scale, g.Size.Y.Offset * scale
end

t.test("runtime: at every size the panel is on screen and never over an open BuyPanel", function()
	for _, sz in SIZES do
		env.viewport = roblox.Vector2.new(sz[1], sz[2])
		local info = Layout.compute(sz[1], sz[2], false, nil)
		-- a BuyPanel docked bottom centre, in screen pixels
		local bw, bh = math.min(420 * info.scale, sz[1] - 40), 110 * info.scale
		local buy = { x = (sz[1] - bw) / 2, y = sz[2] - bh - 60 * info.scale, w = bw, h = bh }
		US.setAvoidProbe(function()
			return buy
		end)
		local p = openFresh(5)
		local tag = string.format("%dx%d", sz[1], sz[2])
		t.ok(p ~= nil, tag .. " drawn")
		if p then
			local x, y, w, h = absRect(p, info.scale)
			t.ok(x >= 0 and y >= 0 and x + w <= sz[1] + 0.5 and y + h <= sz[2] + 0.5, tag .. string.format(" on screen (%.0f,%.0f %.0fx%.0f)", x, y, w, h))
			t.ok(not Model.overlaps({ x = x, y = y, w = w, h = h }, buy), tag .. " clear of the BuyPanel")
			t.eq(tilesIn(p), 5)
		end
		closeAll()
	end
	-- a BuyPanel that leaves no room: nothing opens until it goes
	US.setAvoidProbe(function()
		return { x = 0, y = 0, w = 1920, h = 1080 }
	end)
	enqueueMany(2)
	t.eq(US.tick(), false, "waits while the BuyPanel fills the screen")
	t.eq(openPanel(), nil)
	US.setAvoidProbe(function()
		return nil
	end)
	t.ok(US.tick(), "opens once it has gone")
	Present._step()
	t.ok(openPanel() ~= nil)
	closeAll()
	US.setAvoidProbe(nil)
	env.viewport = nil
end)

t.test("runtime: BuyPanel opening under an open summary moves it clear", function()
	env.viewport = roblox.Vector2.new(1920, 1080)
	US.setAvoidProbe(function()
		return nil
	end)
	local p = openFresh(4)
	local info = Layout.compute(1920, 1080, false, nil)
	local buy = { x = 700, y = 300, w = 520, h = 500 } -- big, over the middle
	US.setAvoidProbe(function()
		return buy
	end)
	US.poll()
	local x, y, w, h = absRect(p, info.scale)
	t.ok(not Model.overlaps({ x = x, y = y, w = w, h = h }, buy), string.format("moved clear (%.0f,%.0f %.0fx%.0f)", x, y, w, h))
	closeAll()
	US.setAvoidProbe(nil)
	env.viewport = nil
end)

------------------------------------------------------------------------ pass 11 QA3 (p11d_05)
local FG = require("../src/Shared/Logic/FeatureGate") :: any
t.test("QA3: readable tiles and whole words at phone, iPad and two PC sizes", function()
	for _, sz in { { 844, 390, true }, { 1180, 820, true }, { 1280, 720, false }, { 1199, 655, false } } do
		local info = Layout.compute(sz[1], sz[2], sz[3], nil)
		local tag = string.format("%dx%d", sz[1], sz[2])
		for _, n in { 3, 6, 9 } do
			local lay = Model.layout(info.viewW, info.viewH, n, 40, nil, info.compact, info.scale)
			t.ok(lay ~= nil, tag .. " lays out " .. n)
			if lay then
				t.ok(lay.tile * info.scale >= Model.TILE_MIN_PX - 0.5, string.format("%s n=%d tile %.0f screen px", tag, n, lay.tile * info.scale))
				t.ok(lay.closeSize * info.scale >= 44 - 0.5, tag .. " X at least 44 px")
				for _, f in FG.list() do
					local w = Model.tileWord({ key = f.id, kind = "feature", icon = f.reveal.icon, label = f.reveal.words, featureId = f.id }, lay.tile)
					if w then
						t.ok(Model.wordFits(w, lay.tile), tag .. " " .. w .. " fits")
						t.ok(not string.find(w, "...", 1, true), tag .. " never cut")
					end
				end
			end
		end
	end
	t.eq(Model.tileWord({ key = "a", kind = "feature", icon = "skills", label = "SHOOT FASTER" }, 72), nil, "live11: a phrase is never cut to its first word")
	t.eq(Model.tileWord({ key = "b", kind = "level", icon = "level_up", count = 2, countPrefix = "Lv", label = "LEVEL" }, 72), "Lv 2", "numbers first")
end)

t.test("QA3 runtime: the X is drawn (two bars, no image) and late tiles are full size", function()
	local p = openFresh(4)
	t.ok(p ~= nil)
	if p then
		local close = env.find(p, "Close")
		t.ok(close ~= nil, "a close button")
		local bars = 0
		for _, d in close:GetDescendants() do
			if d.Name == "X" then
				bars += 1
			end
			t.ok(not (d.Name == "Icon" and d.ClassName == "ImageLabel"), "no image X")
		end
		t.eq(bars, 2, "two drawn bars")
		Present.enqueue({ id = "lateQA3", show = function(done: () -> ())
			done()
		end, summary = { { key = "lateQA3", kind = "stamp", icon = "medal", count = 1 } } })
		env.runDelays = true
		Present.enqueue({ id = "lateQA3b", show = function(done: () -> ())
			done()
		end, summary = { { key = "lateQA3b", kind = "quest", icon = "quests", count = 1 } } })
		env.runDelays = false
		for _, d in p:GetDescendants() do
			if d:GetAttribute("TileKey") == "lateQA3b" then
				local sc = d:FindFirstChildOfClass("UIScale")
				t.ok(sc == nil or sc.Scale == 1, "a late tile lands at full size")
			end
			if d.Name == "Word" then
				t.ok(d.TextTruncate == nil or tostring(d.TextTruncate) ~= "Enum.TextTruncate.AtEnd", "no truncation")
			end
		end
	end
	closeAll()
end)

t.test("runtime: no warnings from the headless runs", function()
	local bad = {}
	for _, w in env.warnings do
		if string.find(w, "UnlockSummary", 1, true) or string.find(w, "summary", 1, true) then
			table.insert(bad, w)
		end
	end
	t.eq(#bad, 0, table.concat(bad, " | "))
end)

return t.finish()
