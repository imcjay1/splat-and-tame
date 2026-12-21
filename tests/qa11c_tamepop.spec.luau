--!strict
-- Pass 11 QA3 (Studio p11d: plain tames felt flat, no popup seen above the animal): every TameResult variant gets
-- a PetPopup beat above its animal, traced through TamePopupRoute (UI.client) and LuckSpin (tiers).
local t = require("./lib/t")
local fs = require("@lune/fs")
local R = require("../src/Client/UI/TamePopupRoute") :: any
local PM = require("../src/Client/UI/PetPopupModel") :: any

local function res(over: { [string]: any }): any
	local r: any = { uid = "u1", creatureId = "Fluffbun", rarity = "Common", finish = "None", isNewToIndex = false, tier = "Normal" }
	for k, v in over do
		r[k] = v
	end
	return r
end

-- the client verdict each variant gets (CollectRule: new -> reveal, repeat -> toast; jackpot and first hatch bypass)
local CASES = {
	{ "new species", res({ isNewToIndex = true }), "reveal", "new", "ui" },
	{ "repeat", res({}), "toast", "caught", "ui" },
	{ "repeat shiny", res({ finish = "Shiny" }), "toast", "caught", "ui" },
	{ "first shiny", res({ finish = "Shiny", isNewFinish = true }), "reveal", "shiny", "ui" },
	{ "Gold tier", res({ tier = "Gold" }), "toast", "luck", "luck" },
	{ "Rainbow tier, new", res({ tier = "Rainbow", isNewToIndex = true }), "reveal", "luck", "luck" },
	{ "jackpot", res({ tier = "Rainbow", tierForced = true, jackpot = true }), "jackpot", "jackpot", "luck" },
	{ "pen resting (pen full)", res({ penFull = true, incomePerSecond = 0 }), "toast", "caught", "ui" },
	{ "first hatch", res({ firstHatch = true, rarity = "Epic", isNewToIndex = true }), "hatch", "hatch", "ui" },
	{ "a reveal of an old species (no flag)", res({}), "reveal", "caught", "ui" },
}

t.test("every TameResult variant produces a popup above the animal", function()
	for _, c in CASES do
		local kind, via = R.kind(c[2], c[3])
		t.eq(kind, c[4], c[1] .. " kind")
		t.eq(via, c[5], c[1] .. " via")
		t.ok(table.find(PM.KINDS, kind) ~= nil, c[1] .. " is a PetPopup kind")
	end
	t.eq((R.kind(res({}), "defer")), nil, "a deferred reveal waits for its reveal")
end)

t.test("the repeat beat is a real beat: sized, sound, sparkles and a punch", function()
	local l = PM.look("caught", nil, 1)
	t.ok(l.size >= 80 and l.hold >= 1 and l.sparkles >= 10, "big enough to see")
	t.ok(l.landSound ~= "", "it plays a sound")
	t.ok(l.punch == true, "it punches")
	t.ok(l.size < PM.look("new", nil, 1).size, "smaller than a new pet")
end)

t.test("UI.client routes every TameResult path through TamePopupRoute; LuckSpin listens for tiers", function()
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(ui, "TamePopupRoute.kind(result, action)", 1, true) ~= nil, "the route decides")
	for _, a in { 'petPopupFor(result, "hatch")', 'petPopupFor(result, "reveal")', 'petPopupFor(result, "toast")' } do
		t.ok(string.find(ui, a, 1, true) ~= nil, a)
	end
	local ls = fs.readFile("src/Client/UI/LuckSpin.luau")
	t.ok(string.find(ls, 'net.onEvent("TameResult", LuckSpin.noteResult)', 1, true) ~= nil, "tiers spin from their own listener")
end)

return t.finish()
