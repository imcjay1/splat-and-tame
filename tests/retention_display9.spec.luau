--!strict
-- display9: what a player is shown equals what they get. Each display's own function is compared with the real
-- grant code (Engine, Pass4, QuestFlow through tests/lib/econ_env) at Meadow_05, Candy_15 and Storm_10, where
-- econ/pacing9's late fall (away rate) and session share (gifts, spin, quests) differ.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local S = require("../src/Shared/Logic/Sessions9")
local AwayRules = require("../src/Shared/Logic/AwayRules")
local QuestModel = require("../src/Client/UI/QuestModel")
local Sessions = require("../src/Shared/Config/Sessions")

local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local EconBudget = Logic.EconBudget
local STAGES = { "Meadow_05", "Candy_15", "Storm_10" }

local byOrder: { [number]: any } = {}
local lastOrder = 0
for _, st in Config.Stages do
	byOrder[st.order] = st
	lastOrder = math.max(lastOrder, st.order)
end

local function at(stageId: string): (any, any, number)
	local order = Config.StageById[stageId].order
	local ctx = Env.ctxAt(NOW, 7)
	local s = Env.newSession(NOW)
	E.onLoad(s, ctx)
	Env.openStages(s, order)
	return s, ctx, order
end

local function clientState(s: any): any
	return PlayerData.toClientState(s.data, 0, 0, {}) :: any
end

t.test("the session share really falls between these stages (else the tests below prove little)", function()
	local share = function(id: string): number
		return EconBudget.sessionShare(Config.EconBudget, Config.StageById[id].order)
	end
	t.eq(share("Meadow_05"), 1)
	t.ok(share("Candy_15") < 1 and share("Storm_10") < share("Candy_15"))
end)

t.test("gifts and wheel slices: the panel's preview is the coins Data's grant pays", function()
	for _, id in STAGES do
		local s, ctx, order = at(id)
		local share = EconBudget.sessionShare(Config.EconBudget, order)
		local rewards: { { any } } = {}
		for _, g in Sessions.gifts do
			table.insert(rewards, { g.id, g.reward, "Gift" })
		end
		for _, seg in Sessions.spin.segments do
			table.insert(rewards, { seg.id, seg.reward, "Spin" })
		end
		for _, r in rewards do
			local reward, reason = r[2], r[3]
			local shown = S.preview(reward, byOrder, lastOrder, clientState(s).highestStage, share)
			-- what SessionService pays: the bundle at the pure gate, through Data's grantBundle with the reason
			local gate = S.gateCoins(byOrder, lastOrder, s.data.highestStage)
			local bundle = S.bundle(reward, gate)
			if bundle.coins then
				local before = s.data.coins
				local got = E.grantBundle(s, ctx, { coins = bundle.coins }, reason)
				t.eq(shown.coins, got.coins, id .. " " .. r[1] .. ": shown " .. tostring(shown.coins) .. ", paid " .. tostring(got.coins))
				t.eq(s.data.coins - before, got.coins, id .. " " .. r[1] .. ": the balance moved by what was paid")
			else
				t.eq(shown.coins, nil, id .. " " .. r[1] .. ": no coins shown for a slice that pays none")
			end
			t.eq(shown.luckMinutes, bundle.luckMinutes)
			t.eq(shown.points, bundle.points)
			t.eq(shown.pod, bundle.pod)
		end
	end
end)

t.test("the extra spin shown fits the bank, as addSpins pays it", function()
	local reward = { spins = 1 }
	for extra = 0, Sessions.spin.maxExtra do
		local st = { lastFreeDay = 0, extra = extra, total = 0 }
		local shown = S.preview(reward, byOrder, lastOrder, 5, 1, Sessions.spin.maxExtra - extra)
		local added = S.addSpins(st, 1, Sessions.spin.maxExtra)
		t.eq(shown.spins or 0, added, "banked " .. extra)
	end
end)

t.test("the gate the goals and gifts are priced on is the server's gate", function()
	for _, id in STAGES do
		local _, _, order = at(id)
		local nxt = Config.Stages[math.min(order + 1, lastOrder)]
		local status = E.stageStatus(Env.newSession(NOW), nxt.id)
		local want = if status and status.coinCost > 0 then status.coinCost else 100
		t.eq(S.gateCoins(byOrder, lastOrder, order), want, id)
	end
end)

t.test("away earnings: the card's rate and hours are the rules Data pays with", function()
	local L = { Design4 = Logic.Design4, Daily = Logic.Daily }
	for _, id in STAGES do
		for _, setup in { "plain", "tree", "streak" } do
			local s, ctx = at(id)
			if setup == "tree" then
				s.data.tree.ranks = { CoinSense = 1, NightShift = 3, LongNap = 2 }
			elseif setup == "streak" then
				s.data.daily.streak = 14
				s.data.daily.lastClaimDay = Logic.Daily.dayOf(ctx.now)
			end
			local paid = E.offlineRules(s, ctx.now)
			local shown = AwayRules.rules(L, Config, clientState(s), ctx.now)
			t.near(shown.rate, paid.rate, 1e-9, id .. " " .. setup .. ": rate")
			t.eq(shown.capSeconds, paid.capSeconds, id .. " " .. setup .. ": hours")
		end
	end
	-- the late fall shows: Storm_10's rate is under Meadow_05's
	local a = AwayRules.rules(L, Config, clientState((at("Meadow_05"))), NOW)
	local b = AwayRules.rules(L, Config, clientState((at("Storm_10"))), NOW)
	t.ok(b.rate < a.rate)
end)

t.test("quest chips: the coins on the chip are the coins the claim pays (session share and Treasure Nose)", function()
	for _, id in STAGES do
		for _, nose in { 0, 3 } do
			local s, ctx, order = at(id)
			if nose > 0 then
				s.data.tree.ranks = { CoinSense = 1, NightShift = 1, LongNap = 1, TreasureNose = nose }
			end
			-- a fresh draw at this stage (prices lock at draw, with the session share)
			s.data.quests.active = {}
			s.data.quests.day = 0
			E.onLoad(s, ctx)
			t.ok(#s.data.quests.active > 0, id .. ": quests drawn")
			local gate = Logic.Progress.nextGateCoins(Config.Stages, order, Config.Economy)
			local bonus = Logic.Design4.treeStats(Config.StatTree, s.data.tree.ranks).RewardCoins
			local view = QuestModel.view(clientState(s), Logic.Quests, Config.Quests, gate, ctx.now, bonus)
			for _, row in view.rows do
				local q = Logic.Quests.find(s.data.quests, row.id)
				t.ok(q ~= nil, id .. ": shown quest " .. row.id .. " is live")
				q.progress = q.target
				s.queue.events = {}
				local res = E.claimQuest(s, ctx, q.id)
				t.ok(res.ok, id .. ": claim " .. tostring(res.code))
				t.eq(row.coins, res.data.coins, id .. " nose " .. nose .. ": chip " .. row.coins .. ", paid " .. tostring(res.data.coins))
				-- the coins that went in under the Quest reason (a level-up the claim's XP causes pays on its own)
				local quest = 0
				for _, e in s.queue.events do
					if e.name == "CoinsChanged" and e.payload and e.payload.reason == "Quest" then
						quest += e.payload.delta
					end
				end
				t.eq(quest, res.data.coins, id .. ": Quest coins credited")
			end
		end
	end
end)

return t.finish()
