--!strict
-- Pass 11 W1: the first-ten-minute reward beats on the server. The 6th wild tame is the jackpot (Gold, once per
-- account, a Rainbow luck tier through W3's forceTier), and entering Meadow_02 hatches a free pod floored at Epic (once per account).
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Schema = require("../src/Shared/Config/Schema")
local FS = require("../src/Shared/Config/FirstSession") :: any
local Finishes = require("../src/Shared/Config/Finishes") :: any
local Retention = require("../src/Shared/Config/Retention") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData")
-- the engine with W3's luck tiers wired in, as the live server has it
local LConfig = table.clone(Env.Config)
;(LConfig :: any).LuckTiers = require("../src/Shared/Config/LuckTiers")
local LE = Env.Engine.create({ Config = LConfig, Logic = Env.Logic, PlayerData = PlayerData, QuestFlow = require("../src/Server/Data/QuestFlow"),
	Pass4 = require("../src/Server/Data/Pass4"), LuckTier = require("../src/Server/Data/LuckTier") })
local function ltame(s: any, ctx: any, extra: any): any
	local c = Env.Config.CreatureById.PuffBun
	local input: any = { creatureId = "PuffBun", rarity = c.rarity, finish = "None", islandId = c.island or "Meadow", source = "Tag", oddsOneIn = 2, luck = 1 }
	for k, v in extra do
		input[k] = v
	end
	return LE.grantTame(s, ctx, input)
end

t.test("Config.FirstSession jackpot and firstHatch validate; bad values are refused", function()
	local errs: { string } = {}
	Schema.validateFirstSession(FS, Finishes, Retention.nest.tiers, Eggs.Eggs, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local bad = table.clone(FS)
	bad.jackpot = { enabled = true, tame = 1, tier = "Nope", milestone = "x" }
	bad.firstHatch = { enabled = true, stageId = "Meadow_02", eggId = "NoPod", minRarity = "Huge", milestone = "y" }
	local n = 0
	Schema.validateFirstSession(bad, Finishes, Retention.nest.tiers, Eggs.Eggs, function()
		n += 1
	end)
	t.eq(n, 2, "both refused")
end)

t.test("the jackpot tame lands the Rainbow tier exactly once, on the configured tame", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW)
	ctx.tierRng = function()
		return 0.99 -- every natural tier roll is Normal
	end
	local jp = FS.jackpot
	local results = {}
	for i = 1, jp.tame + 3 do
		results[i] = ltame(s, ctx, { stageOrder = 1, firstEver = i == 1, rollBand = true })
	end
	for i, r in results do
		if i == jp.tame then
			t.eq(r.tier, jp.tier, "the jackpot tame lands the " .. jp.tier .. " tier")
			t.eq(r.tierForced, true, "forced through the luck roll")
			t.eq(r.jackpot, true, "flagged for the client reveal")
		else
			t.eq(r.jackpot, nil, "tame " .. i .. " is not the jackpot")
			t.ok(r.tierForced ~= true, "tame " .. i .. " is not forced")
		end
	end
	t.eq(s.data.milestones[jp.milestone], true, "marked")
	-- a rejoin with the milestone set never repeats it
	s.data.stats.tames = jp.tame - 1
	local again = ltame(s, ctx, { stageOrder = 1, rollBand = true })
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

t.test("session model: jackpot about 60 s in, first hatch at the tutorial's end, no cards, no worse than pass 10", function()
	local SM = require("./lib/session_model") :: any
	local beats = SM.beats(1)
	local jackpotAt, hatchAt, cards = nil, nil, 0
	for _, b in beats do
		if b.kind == "Jackpot" then
			jackpotAt = b.t
		elseif b.kind == "FirstHatch" then
			hatchAt = b.t
		end
		if b.card and b.t < 600 then
			cards += 1
		end
	end
	t.ok(jackpotAt ~= nil and jackpotAt >= 40 and jackpotAt <= 90, "jackpot at " .. tostring(jackpotAt))
	t.ok(hatchAt ~= nil and hatchAt >= 90 and hatchAt <= 300, "first hatch at " .. tostring(hatchAt))
	t.eq(cards, 0, "no cards in the first ten minutes")
	local now, before = SM.predict(), SM.predict({ pass11 = false })
	t.ok(now.median >= before.median and now.p25 >= before.p25 and now.d1 >= before.d1, "no prediction gets worse")
end)

return t.finish()
