-- Pass 4 data rules (Server/Data/Pass4): the Engine half of the DataService additions in section 10 of
-- docs/pass4_design.md. The runtime wrappers only add the loaded-profile check and the remotes.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Design4 = require("../src/Shared/Logic/Design4")

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt
local P = Config.Progression

local function eventsNamed(s: any, name: string): { any }
	local out = {}
	for _, e in s.queue.events do
		if e.name == name then table.insert(out, e.payload) end
	end
	return out
end

t.test("addPlayerXp: banks XP, levels up, queues XpGained and LevelUp, emits events", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local first = Design4.xpToNext(P, 1) -- 30 since pass 9
	local r = E.addPlayerXp(s, ctx, first - 1, "Tame")
	t.eq(r.amount, first - 1); t.eq(r.level, 1); t.eq(r.levelsGained, 0)
	t.eq(s.data.xp, first - 1); t.eq(#s.queue.levelUps, 0)
	r = E.addPlayerXp(s, ctx, 1, "Tame")
	t.eq(r.level, 2); t.eq(r.levelsGained, 1); t.eq(s.data.level, 2); t.eq(s.data.xp, 0)
	t.eq(#s.queue.levelUps, 1); t.eq(s.queue.levelUps[1].level, 2); t.eq(s.queue.levelUps[1].points, 1)
	t.eq(#s.queue.xp, 2); t.eq(s.queue.xp[2].reason, "Tame")
	t.eq(#eventsNamed(s, "PlayerXpGained"), 2); t.eq(#eventsNamed(s, "PlayerLevelUp"), 1)
	t.ok(s.queue.dirty.level and s.queue.dirty.xp)
	local level, xp, toNext = E.level(s)
	t.eq(level, 2); t.eq(xp, 0); t.eq(toNext, Design4.xpToNext(P, 2))
end)

t.test("addPlayerXp: several levels in one gain, one LevelUp each in order; bad amounts do nothing", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local need = Design4.xpToNext(P, 1) + Design4.xpToNext(P, 2) + Design4.xpToNext(P, 3)
	local r = E.addPlayerXp(s, ctx, need + 7, "Stage")
	t.eq(r.level, 4); t.eq(r.levelsGained, 3); t.eq(s.data.xp, 7)
	t.eq(#s.queue.levelUps, 3)
	for i, up in s.queue.levelUps do t.eq(up.level, i + 1); t.eq(up.points, i) end
	for _, bad in { 0, -5, 0 / 0, math.huge, "10" :: any } do
		t.eq(E.addPlayerXp(s, ctx, bad, "Tame").amount, 0)
	end
	t.eq(s.data.level, 4); t.eq(s.data.xp, 7)
end)

t.test("addPlayerXp: the tree's PlayerXp bonus applies once; the level cap holds", function()
	local s, ctx = newSession(), ctxAt(NOW)
	-- tree stats are derived from the saved ranks (Design4.treeStats), never from a hand-over
	local xpNode
	for _, n in Config.StatTree.nodes do
		if n.stat == "PlayerXp" then xpNode = n break end
	end
	s.data.tree.ranks = { [xpNode.id] = 5 }
	E.setTreeStats(s, { PlayerXp = 99 })
	t.near(E.treeStat(s, "PlayerXp"), xpNode.perRank * 5, 1e-9); t.eq(E.treeStat(s, "Nope"), 0)
	t.eq(E.addPlayerXp(s, ctx, 100, "Quest").amount, math.floor(100 * (1 + xpNode.perRank * 5) + 0.5))
	s.data.level, s.data.xp = P.levelCap, 0
	t.eq(E.addPlayerXp(s, ctx, 1e9, "Quest").amount, 0)
	t.eq(s.data.level, P.levelCap)
end)

t.test("level rewards: every 5th level a free pod (a real tame), every 10th a luck boost too", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level, s.data.xp = 4, 0
	E.addPlayerXp(s, ctx, Design4.xpToNext(P, 4), "Tame")
	t.eq(s.data.level, 5)
	local up = s.queue.levelUps[1]
	t.eq(#up.rewards, 1); t.eq(up.rewards[1].kind, "Egg"); t.eq(up.rewards[1].eggId, "MeadowPod")
	t.eq(#s.queue.tames, 1); t.eq(s.queue.tames[1].source, "Egg"); t.eq(#s.data.pen, 1)
	s.data.level, s.data.xp = 9, 0
	E.addPlayerXp(s, ctx, Design4.xpToNext(P, 9), "Tame")
	local up10 = s.queue.levelUps[2]
	t.eq(up10.level, 10); t.eq(#up10.rewards, 2); t.eq(up10.rewards[2].kind, "LuckBoost")
	t.eq(s.data.boosts.luckUntil, NOW + P.levelRewards.every10.minutes * 60)
	-- the pod follows the island the player has reached
	Env.openStages(s, 21)
	s.data.islands.Candy = true
	s.data.level, s.data.xp = 14, 0
	E.addPlayerXp(s, ctx, Design4.xpToNext(P, 14), "Tame")
	t.eq(s.queue.levelUps[3].rewards[1].eggId, "CandyPod")
end)

t.test("points: levels, rebirths and bonus points; spendPoints follows Design4.canBuyNode", function()
	local s = newSession()
	local total, spent, left = E.points(s)
	t.eq(total, 0); t.eq(spent, 0); t.eq(left, 0)
	t.eq(E.spendPoints(s, "HeavyPaint").code, "NotEnoughPoints")
	s.data.level = 4
	s.data.rebirths = 1
	E.addBonusPoints(s, 2)
	total, spent, left = E.points(s)
	t.eq(total, 3 * P.pointsPerLevel + P.pointsPerRebirth + 2)
	local first = Config.StatTree.nodes[1]
	local r = E.spendPoints(s, first.id)
	t.ok(r.ok); t.eq(r.data.rank, 1); t.eq(r.data.pointsLeft, left - first.cost)
	t.eq(s.data.tree.ranks[first.id], 1); t.ok(s.queue.dirty.tree)
	t.eq(E.spendPoints(s, "NoSuchNode").code, "Invalid")
	t.eq(E.spendPoints(s, 5 :: any).code, "Invalid")
	-- a level-locked node answers Locked with the reason
	local locked
	for _, n in Config.StatTree.nodes do
		if n.level > 4 and #n.requires == 0 then locked = n break end
	end
	if locked then
		local lr = E.spendPoints(s, locked.id)
		t.eq(lr.code, "Locked"); t.eq(lr.data.reason, "Level")
	end
end)

t.test("setTreeRanks: validates nodes, ranks and the point budget; a respec clears and stamps", function()
	local s = newSession()
	local first = Config.StatTree.nodes[1]
	s.data.level = 3 -- 2 points
	t.eq(E.setTreeRanks(s, { [first.id] = 2 }), true)
	t.eq(s.data.tree.ranks[first.id], 2)
	t.eq(E.setTreeRanks(s, { [first.id] = 3 }), false) -- 3 points, only 2 held
	t.eq(E.setTreeRanks(s, { Nope = 1 }), false)
	t.eq(E.setTreeRanks(s, { [first.id] = first.maxRank + 1 }), false)
	t.eq(E.setTreeRanks(s, { [first.id] = 1.5 }), false)
	t.eq(E.setTreeRanks(s, "x" :: any), false)
	t.eq(s.data.tree.ranks[first.id], 2) -- refused writes change nothing
	t.eq(E.setTreeRanks(s, {}, { respecs = 1, lastRespecAt = NOW }), true)
	t.eq(next(s.data.tree.ranks), nil); t.eq(s.data.tree.respecs, 1); t.eq(s.data.tree.lastRespecAt, NOW)
	-- zero ranks are dropped, never stored
	t.eq(E.setTreeRanks(s, { [first.id] = 0 }), true)
	t.eq(s.data.tree.ranks[first.id], nil)
end)

t.test("copies: add (capped, unknown ids refused), spend all-or-nothing, CopiesChanged", function()
	local s = newSession()
	t.eq(E.addCopies(s, "PuffBun", 3), 3)
	t.eq(E.addCopies(s, "PuffBun", 2.9), 5)
	t.eq(E.addCopies(s, "Nope", 3), 0)
	t.eq(E.addCopies(s, "PuffBun", 0), 5); t.eq(E.addCopies(s, "PuffBun", -4), 5); t.eq(E.addCopies(s, "PuffBun", 0 / 0), 5)
	t.eq(E.addCopies(s, "Mudlet", 1e9), Config.PetPower.copiesCap)
	t.eq(E.copiesOf(s, "PuffBun"), 5)
	t.eq(E.spendCopies(s, { PuffBun = 6 }), false)
	t.eq(E.spendCopies(s, { PuffBun = 2, Emberbrush = 1 }), false) -- the second is short: nothing is taken
	t.eq(E.copiesOf(s, "PuffBun"), 5)
	t.eq(E.spendCopies(s, { PuffBun = 1.5 }), false); t.eq(E.spendCopies(s, { PuffBun = -1 }), false)
	t.eq(E.spendCopies(s, nil :: any), false)
	t.eq(E.spendCopies(s, { PuffBun = 5, Mudlet = 9 }), true)
	t.eq(s.data.copies.PuffBun, nil) -- zero is not stored
	t.eq(E.copiesOf(s, "Mudlet"), Config.PetPower.copiesCap - 9)
	local changes = eventsNamed(s, "CopiesChanged")
	t.ok(#changes >= 5); t.eq(changes[#changes].delta < 0, true)
end)

t.test("setPetProgress: level, star and finish, never down, capped by the pet's stars", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local uid = Env.tame(s, ctx, "PuffBun").uid
	local owned = s.data.pen[1]
	t.eq(owned.petLevel, 1); t.eq(owned.star, 0)
	t.eq(E.setPetProgress(s, uid, { petLevel = 10 }), true)
	t.eq(E.setPetProgress(s, uid, { petLevel = 11 }), false) -- Common cap 10 at 0 stars
	t.eq(E.setPetProgress(s, uid, { star = 1, petLevel = 15 }), true)
	t.eq(owned.petLevel, 15); t.eq(owned.star, 1)
	t.eq(E.setPetProgress(s, uid, { star = 0 }), false)
	t.eq(E.setPetProgress(s, uid, { petLevel = 3 }), false)
	t.eq(E.setPetProgress(s, uid, { star = 6 }), false)
	t.eq(E.setPetProgress(s, uid, { finish = "Rainbow" }), false)
	t.eq(E.setPetProgress(s, "nope", { star = 1 }), false)
	t.eq(E.setPetProgress(s, uid, nil :: any), false)
	t.eq(owned.petLevel, 15); t.eq(owned.star, 1); t.eq(owned.finish, "None")
	t.eq(E.setPetProgress(s, uid, { finish = "WetPaint" }), true)
	t.eq(owned.finish, "WetPaint")
	t.eq(s.data.index.PuffBun.finishes.WetPaint, true) -- a fused Shiny counts as found
end)

t.test("trySpend: takes coins only when held", function()
	local s, ctx = newSession(), ctxAt(NOW)
	E.addCoins(s, ctx, 100, "Purchase")
	t.eq(E.trySpend(s, 101, "Fuse"), false); t.eq(s.data.coins, 100)
	t.eq(E.trySpend(s, 40, "Fuse"), true); t.eq(s.data.coins, 60)
	t.eq(E.trySpend(s, 0, "Fuse"), true)
	t.eq(E.trySpend(s, -1, "Fuse"), false); t.eq(E.trySpend(s, 0 / 0, "Fuse"), false); t.eq(E.trySpend(s, 10, nil :: any), false)
	t.eq(s.data.coins, 60)
	local last = eventsNamed(s, "CoinsChanged")
	t.eq(last[#last].reason, "Fuse"); t.eq(last[#last].delta, -40)
end)

t.test("grantBundle: coins, xp, luck, points and pods", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local got = E.grantBundle(s, ctx, { coins = 250.9, xp = 60, luckMinutes = 5, points = 2, pod = "Shiny" }, "Milestone")
	t.eq(got.coins, 250); t.eq(s.data.coins, 250)
	t.eq(got.xp, 60); t.eq(got.level, 2); t.eq(got.levelsGained, 1)
	t.eq(got.luckMinutes, 5); t.eq(s.data.boosts.luckUntil, NOW + 300)
	t.eq(got.points, 2); t.eq(s.data.bonusPoints, 2)
	t.eq(got.pod, "Shiny"); t.eq(s.data.pods.shiny, 1)
	-- the level-up it caused already counts the bonus points
	t.eq(s.queue.levelUps[1].points, 3)
	t.eq(E.grantBundle(s, ctx, { pod = "GoldChance" }, "Milestone").pod, "GoldChance")
	t.eq(s.data.pods.goldChance, 1)
	local free = E.grantBundle(s, ctx, { pod = "CurrentIsland" }, "Milestone")
	t.eq(free.pod, "MeadowPod"); t.ok(free.tame ~= nil); t.eq(free.tame.source, "Egg")
	t.eq(next(E.grantBundle(s, ctx, nil :: any, "Milestone")), nil)
	t.eq(next(E.grantBundle(s, ctx, { coins = -5, xp = 0 / 0, pod = "NoSuchPod" }, "Milestone")), nil)
end)

t.test("markMilestone: true once per id", function()
	local s = newSession()
	t.eq(E.markMilestone(s, "tames:100"), true)
	t.eq(E.markMilestone(s, "tames:100"), false)
	t.eq(E.markMilestone(s, ""), false); t.eq(E.markMilestone(s, 5 :: any), false)
	t.eq(E.markMilestone(s, string.rep("x", 41)), false)
	t.eq(s.data.milestones["tames:100"], true); t.ok(s.queue.dirty.milestones)
end)

t.test("profileView: a deep copy with derived numbers; changing it never touches the save", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.tame(s, ctx, "PuffBun")
	s.data.level = 3
	local view = E.profileView(s, ctx)
	t.eq(view.level, 3); t.eq(view.derived.points.total, 2); t.eq(view.derived.points.left, 2)
	t.eq(view.derived.penCapacity, E.penCapacity(s)); t.ok(view.derived.incomePerSecond > 0)
	t.eq(view.derived.xpToNext, Design4.xpToNext(P, 3))
	view.coins = 1e9
	view.pen[1].star = 5
	view.tree.ranks.X = 1
	t.ok(s.data.coins < 1e9); t.eq(s.data.pen[1].star, 0); t.eq(s.data.tree.ranks.X, nil)
end)

t.test("a v3 save written by these rules loads clean through PlayerData.migrate", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local uid = Env.tame(s, ctx, "PuffBun").uid
	E.addCopies(s, "PuffBun", 7)
	E.setPetProgress(s, uid, { petLevel = 4, star = 1 })
	E.addPlayerXp(s, ctx, 500, "Tame")
	E.markMilestone(s, "tames:10")
	local level, xp = s.data.level, s.data.xp
	local again = PlayerData.migrate(s.data, NOW + 10) :: any
	t.eq(again.version, PlayerData.VERSION)
	t.eq(again.level, level); t.eq(again.xp, xp); t.eq(again.copies.PuffBun >= 7, true)
	t.eq(again.pen[1].petLevel, 4); t.eq(again.pen[1].star, 1); t.eq(again.milestones["tames:10"], true)
end)
return t.finish()
