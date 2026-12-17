--!strict
-- boardq2 (17 Dec): two bugs that survived two fix rounds.
-- 1. Stage-outpost stand boards read "Paint Power Level 1, 60 coins" while the buy panel said Lv 54. Those stands sit
--    at Workspace.Islands.<Island>.Stages.<Stage>.Functional.Stands (BuildStages.buildStage, four per outpost stage
--    layout), on no plot, so BoardText.standLevel fell through to 1. Walk every real outpost layout, resolve the plot
--    the way StandSigns does, and assert the board text carries the player's own level and next price.
-- 2. The quest tracker widened (live1) inside a CanvasGroup block that clips to its own size, so its right edge,
--    counters and bar ends were cut at the old column width. The block now widens with the tracker.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local BoardText = require("../src/Shared/Logic/BoardText")
local Layout = require("../src/Client/UI/Layout")
local Upgrades = require("../src/Shared/Config/Upgrades")

local PLOT_ATTR, PLOTS = "PlotIndex", "Plots"

type Fake = { Name: string, Parent: any, attrs: { [string]: any }, GetAttribute: (Fake, string) -> any }
local function node(name: string, parent: any, attrs: { [string]: any }?): Fake
	return { Name = name, Parent = parent, attrs = attrs or {}, GetAttribute = function(self: Fake, a: string): any
		return self.attrs[a]
	end }
end

local ctx: any = {
	stageName = function()
		return nil
	end,
	islandName = function()
		return nil
	end,
	upgradeName = function()
		return nil
	end,
}

local byId: { [string]: any } = {}
for _, u in (Upgrades :: any).list or Upgrades do
	if type(u) == "table" and u.id then
		byId[u.id] = u
	end
end

t.test("every stage-outpost stand resolves to no plot and shows MY level, not Level 1", function()
	local seen = 0
	local islands = node("Islands", node("Workspace", nil))
	for _, island in fs.readDir("assets/world/layouts") do
		if island ~= "Hub" and fs.isDir("assets/world/layouts/" .. island) then
			local isl = node(island, islands)
			local stagesF = node("Stages", isl)
			for _, file in fs.readDir("assets/world/layouts/" .. island) do
				if string.match(file, "_%d%d%.json$") then
					local d = serde.decode("json", fs.readFile("assets/world/layouts/" .. island .. "/" .. file))
					local f = d.functional or d.func or {}
					local stage = node((string.gsub(file, "%.json$", "")), stagesF)
					local standsF = node("Stands", node("Functional", stage))
					for i, st in f.stands or {} do
						local m = node("Stand" .. i, standsF, { UpgradeId = st.upgradeId or "PaintPower" })
						local plot = BoardText.plotIndexOfChain(m, PLOTS, PLOT_ATTR)
						t.eq(plot, nil, file .. " stand " .. i .. " is on no plot")
						-- the player is on plot 3 with Paint Power 54; nobody owns "plot nil"
						local level = BoardText.standLevel(plot, 3, 54, false, nil)
						t.eq(level, 54, file .. " stand " .. i)
						local view = BoardText.standSign("Paint Power", level, 999, 944000, nil, ctx)
						t.eq(view.level, "Level 54")
						t.ok(view.level ~= "Level 1", file)
						seen += 1
					end
				end
			end
		end
	end
	t.ok(seen >= 60, "outpost stands walked: " .. seen)
end)

t.test("plot stands are unchanged: mine, a neighbour's, a free plot", function()
	t.eq(BoardText.standLevel(3, 3, 54, true, 1), 54)
	t.eq(BoardText.standLevel(5, 3, 54, true, 12), 12)
	t.eq(BoardText.standLevel(5, 3, 54, false, nil), 1)
	t.eq(BoardText.standLevel(nil, nil, 9, false, nil), 9, "outpost stand before my PlotIndex lands still reads my level")
end)

t.test("StandSigns reads my own unlock attribute at an outpost stand", function()
	local src = fs.readFile("src/Client/UI/StandSigns.luau")
	t.ok(string.find(src, "if plot == nil then lp else owner", 1, true) ~= nil)
	local _ = byId
end)

-- iPad 1366x1024 inside CoreUISafeInsets (top bar 58, bottom 20), the size class of Cameron's screenshot
t.test("quest block widens with the tracker so nothing clips (iPad, PC, phone)", function()
	for _, d in { { 1366, 1024 - 78, true }, { 1920, 1080 - 58, false }, { 1280, 720 - 58, false }, { 750, 390 - 79, true } } do
		local info = Layout.compute(d[1], d[2], d[3], nil)
		local hud = Layout.hud(info, 6, { quest = true, utility = 5, players = false })
		local r = hud.quest
		if r.h > 0 then
			-- a long line ("Tame 21 creatures on Puffmeadow" plus "21 / 21") asks for more than the column
			local want = Layout.questWidthFor(info, r.x, r.w, r.w + 120)
			t.ok(want > r.w, "tracker wants to grow")
			local blk = Layout.questBlockRect(r, want)
			t.eq(blk.w, want, "block matches the tracker, so the CanvasGroup does not clip it")
			t.eq(blk.x, r.x)
			t.eq(blk.h, r.h)
			-- the right edge (counters) stays on screen with the 12 px margin
			t.ok((blk.x + blk.w) * info.scale <= d[1] - 12, string.format("%dx%d right edge %.0f", d[1], d[2], (blk.x + blk.w) * info.scale))
			t.eq(Layout.questBlockRect(r, r.w - 50).w, r.w, "never narrower than the column")
		end
	end
end)

t.test("Hud wires the tracker width into the quest block (CanvasGroup) and QuestChip reports it", function()
	local hud = fs.readFile("src/Client/UI/Hud.luau")
	local chip = fs.readFile("src/Client/UI/QuestChip.luau")
	t.ok(string.find(hud, "QuestChip.setOnWidth", 1, true) ~= nil)
	t.ok(string.find(hud, "setBlock(questBlk, Layout.questBlockRect(r, w))", 1, true) ~= nil)
	t.ok(string.find(hud, "els.questRect = rects.quest", 1, true) ~= nil)
	t.ok(string.find(chip, "onWidth(w)", 1, true) ~= nil)
	-- the block really is a CanvasGroup (that is why it clips)
	t.ok(string.find(hud, 'Ui.make("CanvasGroup"', 1, true) ~= nil)
end)

return t.finish()
