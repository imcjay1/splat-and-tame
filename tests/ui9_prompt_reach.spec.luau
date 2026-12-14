--!strict
-- Owner, v140: standing on the Puff Bridge, the prompt card said "Open nest / Paint Nest" for a nest on a plot far away.
-- A prompt shows only within its OWN reach and on screen, and only the local player's nest has a prompt at all.
local fs = require("@lune/fs")
local t = require("./lib/t")
local PM = require("../src/Client/UI/PromptModel")
local NestModel = require("../src/Client/UI/NestModel")

t.test("nearest within its own activation range: a far nest never wins, however light the rest", function()
	-- the bridge: a gate 6 studs away (reach 12), another plot's nest 70 studs away (reach 12 + 2)
	local cands: { PM.Candidate } = {
		{ id = "nest", dist = 70, max = 14, kind = "Other", onScreen = true },
		{ id = "gate", dist = 6, max = 14, kind = "Gate", onScreen = true },
	}
	t.eq(PM.select(cands, nil), "gate")
	t.eq(PM.select(cands, "nest"), "gate", "the card showing does not keep a prompt that left its reach")
	t.eq(PM.select({ cands[1] }, "nest"), nil, "alone and out of reach: no card")
	-- each prompt's own reach, not the largest one in the list
	t.eq(PM.select({ { id = "big", dist = 20, max = 30 }, { id = "small", dist = 20, max = 14 } }, nil), "big")
	t.eq(PM.inReach({ id = "x", dist = 14.5, max = 14 }), false)
	t.eq(PM.inReach({ id = "x", dist = 0 / 0, max = 14 }), false, "a bad distance never shows")
end)

t.test("on screen: a prompt behind the camera does not show unless the player stands on it", function()
	local behind: PM.Candidate = { id = "nest", dist = 9, max = 14, onScreen = false }
	local ahead: PM.Candidate = { id = "stand", dist = 11, max = 14, onScreen = true }
	t.eq(PM.select({ behind, ahead }, nil), "stand")
	t.eq(PM.select({ behind }, nil), nil)
	t.eq(PM.select({ { id = "nest", dist = 2, max = 14, onScreen = false } }, nil), "nest", "right on top of it")
	t.eq(PM.select({ { id = "unknown", dist = 9, max = 14 } }, nil), "unknown", "no camera: counts")
end)

t.test("only the local player's nest pedestal gets a prompt", function()
	-- every plot's NestSpot carries PlotIndex (hub.json markers): the pedestal's own index decides
	t.eq(NestModel.spotIsMine(3, true, false, 3), true)
	t.eq(NestModel.spotIsMine(2, true, false, 3), false, "another plot's nest")
	t.eq(NestModel.spotIsMine(2, false, false, 2), true, "by its index even outside the Plots folder")
	t.eq(NestModel.spotIsMine(5, false, false, nil), false, "no plot yet: no prompt")
	t.eq(NestModel.spotIsMine(nil, true, true, 4), true, "no index: inside my plot")
	t.eq(NestModel.spotIsMine(nil, true, false, 4), false, "no index: inside another plot")
	t.eq(NestModel.spotIsMine(nil, false, false, 4), true, "a shared hub pedestal")
	-- the layout gives every nest spot its plot
	local hub = fs.readFile("assets/world/layouts/Hub/hub.json")
	local n = 0
	for block in string.gmatch(hub, '"name": "NestSpot".-}%s*}') do
		n += 1
		t.ok(string.find(block, '"PlotIndex"', 1, true) ~= nil, "NestSpot has PlotIndex")
	end
	t.eq(n, 8, "8 plots, 8 nests")
	local spot = fs.readFile("src/Client/UI/NestSpot.luau")
	t.ok(string.find(spot, "NestModel.spotIsMine(", 1, true) ~= nil, "NestSpot uses the rule")
	t.ok(string.find(spot, "MaxActivationDistance = 12", 1, true) ~= nil, "a short reach")
	-- PromptUi measures each prompt's own reach and the camera, and the loop survives an error
	local ui = fs.readFile("src/Client/UI/PromptUi.luau")
	t.ok(string.find(ui, "max = p.MaxActivationDistance + 2", 1, true) ~= nil, "own reach")
	t.ok(string.find(ui, "WorldToViewportPoint", 1, true) ~= nil, "on screen")
	t.ok(string.find(ui, "pcall(choose)", 1, true) ~= nil, "the 10 Hz loop never stops on one error")
end)

return t.finish()
