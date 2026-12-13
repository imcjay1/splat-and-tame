--!strict
-- World boards (13 Dec): plot signs, portal plates, stage signs and the leaderboard face say something real.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Text = require("../src/Shared/Logic/BoardText")
local Stages = require("../src/Shared/Config/Stages")
local Islands = require("../src/Shared/Config/Islands")
local Upgrades = require("../src/Shared/Config/Upgrades")
local LB = require("../src/Server/Social/LeaderboardLogic")

local function ctx(): any
	return {
		islandName = function(id: string): string?
			for _, i in Islands.list or Islands do
				if type(i) == "table" and i.id == id then
					return i.displayName
				end
			end
			return nil
		end,
		upgradeName = function(id: string): string?
			for _, u in Upgrades.list or Upgrades do
				if type(u) == "table" and u.id == id then
					return u.displayName
				end
			end
			return nil
		end,
	}
end

t.test("plot sign: owner name, or Plot N - Free", function()
	t.eq(Text.plotLabel(3, nil), "Plot 3 - Free")
	t.eq(Text.plotLabel(3, ""), "Plot 3 - Free")
	t.eq(Text.plotLabel(8, "   "), "Plot 8 - Free")
	t.eq(Text.plotLabel(1, "Cam"), "Cam")
	t.eq(Text.plotLabel(1, "  Cam "), "Cam")
end)

t.test("plot sign clips long names", function()
	local s = Text.plotLabel(2, "AVeryLongDisplayNameIndeed12345")
	t.ok(#s <= Text.MAX_NAME, s)
	t.eq(string.sub(s, -3), "...")
end)

t.test("commas", function()
	t.eq(Text.commas(0), "0")
	t.eq(Text.commas(999), "999")
	t.eq(Text.commas(1250), "1,250")
	t.eq(Text.commas(1234567), "1,234,567")
end)

t.test("every stage gets a heading, a name, and requirement lines iff gated", function()
	local c = ctx()
	local gated, open = 0, 0
	for _, st in Stages.list or Stages do
		if type(st) == "table" and st.id then
			local s = Text.stageSign(st, c)
			t.eq(s.heading, "Stage " .. st.index)
			t.ok(s.name ~= "", st.id)
			t.eq(s.gated, #st.gate > 0, st.id)
			t.eq(#s.reqs, #st.gate, st.id)
			for _, line in s.reqs do
				t.ok(line ~= "", st.id)
			end
			if s.gated then
				gated += 1
			else
				open += 1
			end
		end
	end
	t.ok(gated >= 70 and open >= 1, "gated " .. gated .. " open " .. open)
end)

t.test("requirement lines", function()
	local c = ctx()
	t.eq(Text.reqLine({ kind = "Coins", amount = 1250 }, c), "1,250 coins")
	t.eq(Text.reqLine({ kind = "Tames", count = 30 }, c), "30 tames")
	t.eq(Text.reqLine({ kind = "Rebirths", count = 1 }, c), "1 rebirth")
	t.eq(Text.reqLine({ kind = "Rebirths", count = 2 }, c), "2 rebirths")
	t.eq(Text.reqLine({ kind = "IndexSpecies", islandId = "Candy", count = 12 }, c), "12 Sugar Shelf species")
	t.eq(Text.reqLine({ kind = "Upgrade", upgradeId = "FireRate", level = 5 }, c), "Fire Rate level 5")
	t.eq(Text.needsLine({}), "Open")
	t.eq(Text.needsLine({ "250 coins", "10 tames" }), "Needs 250 coins, 10 tames")
end)

t.test("portal and kit classification", function()
	t.eq(Text.portalIsland("H_Portal_Storm"), "Storm")
	t.eq(Text.portalIsland("H_Leaderboard_A"), nil)
	t.eq(Text.kindOf("H_Portal_Meadow"), "portal")
	t.eq(Text.kindOf("G_Sign_Stage_B"), "stage")
	t.eq(Text.kindOf("P_PenFence_A_Lite"), "plot")
	t.eq(Text.kindOf("P_PenFence_A"), "plot")
	t.eq(Text.kindOf("G_GateArch_Meadow"), nil)
	t.eq(Text.kindOf(nil), nil)
end)

t.test("every island has a portal name and a palette that reads (light text on dark panel)", function()
	local function lum(hex: number): number
		local r, g, b = (hex // 65536) % 256, (hex // 256) % 256, hex % 256
		return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
	end
	for _, id in { "Meadow", "Candy", "Crystal", "Storm" } do
		t.ok(ctx().islandName(id) ~= nil, id)
		local p = Text.palette(id)
		t.ok(lum(p.text) - lum(p.panel) > 0.55, id .. " contrast")
		t.ok(lum(p.accent) - lum(p.panel) > 0.3, id .. " accent contrast")
	end
	t.eq(Text.palette("Nowhere"), Text.PALETTES.Hub)
end)

t.test("sockets have a positive size and the plate faces -Z", function()
	for k, s in Text.SOCKETS do
		t.ok(s.size[1] > 0 and s.size[2] > 0, k)
		t.ok(s.centre[3] < 0, k)
	end
end)

t.test("leaderboard: live rows fill an empty board, higher score wins, ranks renumber", function()
	local empty = LB.mergeRows({}, {}, 10)
	t.eq(#empty, 0)
	local live = LB.mergeRows(nil, { { userId = 2, stage = 5, rebirths = 0 }, { userId = 1, stage = 9, rebirths = 1 } }, 10)
	t.eq(#live, 2)
	t.eq(live[1].userId, 1)
	t.eq(live[1].rank, 1)
	t.eq(live[2].rank, 2)
	local stored: { LB.Row } = { { rank = 1, userId = 7, stage = 20, rebirths = 0 }, { rank = 2, userId = 2, stage = 3, rebirths = 0 } }
	local m = LB.mergeRows(stored, { { userId = 2, stage = 5, rebirths = 0 } }, 10)
	t.eq(m[1].userId, 7)
	t.eq(m[2].stage, 5)
	t.eq(#m, 2)
	local capped = LB.mergeRows(stored, { { userId = 9, stage = 1, rebirths = 0 } }, 2)
	t.eq(#capped, 2)
	t.ok(string.find(LB.EMPTY_NOTE, "No scores") ~= nil)
end)

t.test("board source: no emoji, no bot wording, tagged and instance-added", function()
	for _, f in { "src/Shared/Logic/BoardText.luau", "src/Shared/Boards/BoardPainter.luau", "src/Server/World/BoardService.luau", "src/Server/Social/LeaderboardService.luau" } do
		local s = fs.readFile(f)
		t.ok(string.find(string.lower(s), "%f[%a]bots?%f[%A]") == nil, f .. " bot wording")
		for _, cp in utf8.codes(s) do
			t.ok(cp < 0x2190 or (cp >= 0x2200 and cp < 0x2600) or cp == 0x2014, f .. " non-ascii codepoint " .. cp)
		end
	end
	local svc = fs.readFile("src/Server/World/BoardService.luau")
	t.ok(string.find(svc, "GetInstanceAddedSignal(World.Tags.KitPiece)", 1, true) ~= nil)
	t.ok(string.find(svc, "GetInstanceAddedSignal(World.Tags.StageGate)", 1, true) ~= nil)
	local world = fs.readFile("src/Server/World/WorldService.luau")
	t.ok(string.find(world, "BoardService.start", 1, true) ~= nil)
	local gs = fs.readFile("src/Client/UI/GateSigns.luau")
	t.ok(string.find(gs, "Enabled = true", 1, true) ~= nil)
	local lbs = fs.readFile("src/Server/Social/LeaderboardService.luau")
	t.ok(string.find(lbs, "BackgroundColor3 = INK", 1, true) ~= nil, "leaderboard has its own backing panel")
end)

return t.finish()
