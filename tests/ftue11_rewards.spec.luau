--!strict
-- Pass 11 W1: the first-ten-minute reward beats on the server. The 6th wild tame is the jackpot (Gold, once per
-- account), and entering Meadow_02 hatches a free pod floored at Epic (once per account).
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Schema = require("../src/Shared/Config/Schema")
local FS = require("../src/Shared/Config/FirstSession") :: any
local Finishes = require("../src/Shared/Config/Finishes") :: any
local Retention = require("../src/Shared/Config/Retention") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any
local Onboarding = require("../src/Shared/Config/Onboarding") :: any

t.test("Config.FirstSession jackpot and firstHatch validate; bad values are refused", function()
	local errs: { string } = {}
	Schema.validateFirstSession(FS, Finishes, Retention.nest.tiers, Eggs.Eggs, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local bad = table.clone(FS)
	bad.jackpot = { enabled = true, tame = 1, finish = "Nope", milestone = "x" }
	bad.firstHatch = { enabled = true, stageId = "Meadow_02", eggId = "NoPod", minRarity = "Huge", milestone = "y" }
	local n = 0
	Schema.validateFirstSession(bad, Finishes, Retention.nest.tiers, Eggs.Eggs, function()
		n += 1
	end)
	t.eq(n, 2, "both refused")
end)

t.test("the jackpot tame lands Gold exactly once, on the configured tame", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	local jp = FS.jackpot
	local results = {}
	for i = 1, jp.tame + 3 do
		results[i] = Env.tame(s, ctx, "PuffBun", "None", { stageOrder = 1, firstEver = i == 1, rollBand = true })
	end
	for i, r in results do
		if i == jp.tame then
			t.eq(r.finish, jp.finish, "the jackpot tame is " .. jp.finish)
			t.eq(r.jackpot, true, "flagged for the client reveal")
		else
			t.eq(r.jackpot, nil, "tame " .. i .. " is not the jackpot")
		end
	end
	t.eq(s.data.milestones[jp.milestone], true, "marked")
	-- a rejoin with the milestone set never repeats it
	s.data.stats.tames = jp.tame - 1
	local again = Env.tame(s, ctx, "PuffBun", "None", { stageOrder = 1, rollBand = true })
	t.eq(again.jackpot, nil, "never twice")
end)

t.test("the jackpot lands about a minute in (inside the TameFive step)", function()
	local five
	for _, st in Onboarding.steps do
		if st.id == "TameFive" then
			five = st
		end
	end
	t.ok(five ~= nil and five.done == "Tames:" .. FS.jackpot.tame, "TameFive completes on the jackpot tame")
end)

t.test("entering Meadow_02 hatches the first egg at Epic or better, once", function()
	local fh = FS.firstHatch
	for seed = 1, 12 do
		local s = Env.newSession()
		local ctx = Env.ctxAt(Env.NOW, seed)
		Env.openStages(s, 2)
		local res = Env.E.markStageVisited(s, ctx, fh.stageId)
		t.eq(res.firstVisit, true)
		local tame = res.reward.tame
		t.ok(tame ~= nil and tame.firstHatch == true, "the first hatch tame is flagged")
		if tame then
			t.ok(Env.Config.RarityById[tame.rarity].rank >= Env.Config.RarityById[fh.minRarity].rank, "seed " .. seed .. " rolled " .. tostring(tame.rarity))
		end
		t.eq(s.data.milestones[fh.milestone], true)
		t.ok((res.reward.coins or 0) > 0, "the stage's own coins still pay")
	end
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	Env.openStages(s, 2)
	s.data.milestones[fh.milestone] = true
	local res = Env.E.markStageVisited(s, ctx, fh.stageId)
	t.eq(res.reward.tame, nil, "an account that had it never gets it again")
end)

return t.finish()
