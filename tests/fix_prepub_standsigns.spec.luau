--!strict
-- Upgrade stand world signs (pre-publish 1): the client's plot and owner resolution on the REAL Hub plot structure
-- (assets/kit/Layouts/Hub.luau: Plots.PlotN > Stands > <upgradeId>Stand, six stands per plot, plot 1..8).
local t = require("./lib/t")
local BoardText = require("../src/Shared/Logic/BoardText")
local Hub = require("../assets/kit/Layouts/Hub")
local Upgrades = require("../src/Shared/Config/Upgrades")

local PLOT_ATTR, PLOTS, PREFIX = "PlotIndex", "Plots", "Upg_"

type Fake = { Name: string, Parent: any, attrs: { [string]: any }, GetAttribute: (Fake, string) -> any }
local function node(name: string, parent: any, attrs: { [string]: any }?): Fake
	return { Name = name, Parent = parent, attrs = attrs or {}, GetAttribute = function(self: Fake, a: string): any
		return self.attrs[a]
	end }
end

-- build Workspace.Plots.PlotN.Stands.<id>Stand the way BuildStages.buildPlot does; withAttr=false drops PlotIndex
local function buildHub(withAttr: boolean): { [number]: { Fake } }
	local plots = node(PLOTS, node("Workspace", nil))
	local out: { [number]: { Fake } } = {}
	for pid in Hub.plots do
		local n = tonumber(string.match(pid, "%d+")) :: number
		local plot = node(pid, plots, if withAttr then { [PLOT_ATTR] = n } else {})
		local stands = node("Stands", plot)
		out[n] = {}
		local sorted = table.clone(Upgrades.list or Upgrades)
		for _, u in sorted do
			if type(u) == "table" and u.id then
				table.insert(out[n], node(u.id .. "Stand", stands, { UpgradeId = u.id }))
			end
		end
	end
	return out
end

local function player(plot: number?, levels: { [string]: number }?): Fake
	local a: { [string]: any } = { [PLOT_ATTR] = plot }
	for id, lv in levels or {} do
		a[PREFIX .. id] = lv
	end
	return node("P", nil, a)
end

t.test("Hub has 8 plots with six stands each (stands 5 and 6 included)", function()
	local n = 0
	for _, pl in Hub.plots do
		n += 1
		local stands = 0
		for _, pc in pl.pieces do
			if pc.role and string.match(pc.role, "^stand%d") then
				stands += 1
			end
		end
		t.eq(stands, 6)
	end
	t.eq(n, 8)
end)

for _, withAttr in { true, false } do
	t.test("every stand on every Hub plot resolves its plot index (PlotIndex attribute: " .. tostring(withAttr) .. ")", function()
		local plots = buildHub(withAttr)
		local seen = 0
		for n, stands in plots do
			t.eq(#stands, 6, "six stands on plot " .. n)
			for _, m in stands do
				t.eq(BoardText.plotIndexOfChain(m, PLOTS, PLOT_ATTR), n, m.Name)
				seen += 1
			end
		end
		t.eq(seen, 48)
	end)
end

t.test("a stand with no plot ancestry resolves nothing", function()
	t.eq(BoardText.plotIndexOfChain(node("LooseStand", node("Workspace", nil)), PLOTS, PLOT_ATTR), nil)
end)

t.test("owner lookup and level: my stands use my level, a neighbour's use their Upg_ attribute", function()
	local plots = buildHub(true)
	local me = player(3, { PaintPower = 1 })
	local other = player(5, { PaintPower = 12 })
	local players: { any } = { me, other }
	local id = "PaintPower"
	local function levelOn(plot: number, myLevel: number): number
		local stand = plots[plot][1]
		local idx = BoardText.plotIndexOfChain(stand, PLOTS, PLOT_ATTR)
		local owner = BoardText.ownerOfPlot(players, idx, PLOT_ATTR)
		return BoardText.standLevel(idx, me:GetAttribute(PLOT_ATTR), myLevel, owner ~= nil,
			if owner then owner:GetAttribute(PREFIX .. id) else nil)
	end
	t.eq(levelOn(3, 40), 40) -- my plot: ClientState level wins over a stale attribute
	t.eq(levelOn(5, 40), 12) -- another player's plot: their published level
	t.eq(levelOn(6, 40), 1) -- a free plot reads Level 1
end)

t.test("a player whose PlotIndex has not landed yet still reads their own plot from Upg_", function()
	local plots = buildHub(true)
	local me = player(nil, { PaintPower = 7 })
	local idx = BoardText.plotIndexOfChain(plots[2][1], PLOTS, PLOT_ATTR)
	t.eq(BoardText.ownerOfPlot({ me }, idx, PLOT_ATTR), nil)
	me.attrs[PLOT_ATTR] = 2
	local owner = BoardText.ownerOfPlot({ me }, idx, PLOT_ATTR)
	t.ok(owner == me)
	t.eq(BoardText.standLevel(idx, 2, 9, true, owner:GetAttribute(PREFIX .. "PaintPower")), 9)
end)

return t.finish()
