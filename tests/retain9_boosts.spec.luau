--!strict
-- Pass 9 retention boosts (docs/retention9.md R2, R4, R6, R8): Logic/Boosts rules, the shipped Config, the save
-- fields and the Engine hooks (bonus sources, the Comeback boost).
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local B = require("../src/Shared/Logic/Boosts")
local Schema = require("../src/Shared/Config/Schema")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Remotes = require("../src/Shared/Contracts/Remotes")
local Analytics = require("../src/Shared/Contracts/Analytics")
local World = require("../src/Shared/Contracts/World")
local BoostsCfg = require("../src/Shared/Config/Boosts") :: any
local Codes = require("../src/Shared/Config/Codes") :: any
local EggsCfg = require("../src/Shared/Config/Eggs") :: any

local DAY = 86400
local NOW = Env.NOW

local function eggIds(): { [string]: boolean }
	local m = {}
	for _, e in EggsCfg.Eggs do
		m[e.id] = true
	end
	return m
end

local function schemaErrors(b: any, codes: any): { string }
	local errs = {}
	Schema.validateBoosts(b, codes, eggIds(), function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	return errs
end

------------------------------------------------------------------------ R2 friends
t.test("friends: 0, 1, 3, 5 friends give x1.0, x1.1, x1.3, x1.3 coins", function()
	local f = BoostsCfg.friends
	for _, case in { { 0, 0, 0 }, { 1, 0.10, 0.05 }, { 3, 0.30, 0.15 }, { 5, 0.30, 0.15 } } do
		local coins, luck, n = B.friendsBonus(case[1], f)
		t.near(1 + coins, 1 + case[2], 1e-9, "coins for " .. case[1])
		t.near(luck, case[3], 1e-9, "luck for " .. case[1])
		t.eq(n, math.min(case[1], 3))
	end
	local c, l, n = B.friendsBonus(0 / 0, f)
	t.eq(c + l + n, 0, "NaN counts as no friends")
end)

t.test("friends: counts per player from the cached pairs", function()
	local friendsOf = { [B.pairKey(1, 2)] = true, [B.pairKey(3, 1)] = true }
	local counts = B.friendCounts({ 1, 2, 3, 4 }, function(a, b)
		return friendsOf[B.pairKey(a, b)] == true
	end)
	t.eq(counts[1], 2)
	t.eq(counts[2], 1)
	t.eq(counts[3], 1)
	t.eq(counts[4], 0)
	t.eq(B.pairKey(9, 2), B.pairKey(2, 9), "pair key is symmetric")
end)

------------------------------------------------------------------------ R4 group and favourite
t.test("group perk is off while groupId is 0 (shipped until Cameron sets it)", function()
	t.eq(BoostsCfg.group.groupId, 0)
	t.eq(B.groupEnabled(BoostsCfg.group), false)
	t.eq(B.groupLuck(true, BoostsCfg.group), 0)
	t.eq(B.groupPodDue(true, false, BoostsCfg.group), false)
	local on = table.clone(BoostsCfg.group)
	on.groupId = 12345
	t.eq(B.groupLuck(true, on), 0.05)
	t.eq(B.groupLuck(false, on), 0)
	t.eq(B.groupPodDue(true, false, on), true)
	t.eq(B.groupPodDue(true, true, on), false, "the pod is once per account")
end)

t.test("favourite prompt: once, and only after the first gate", function()
	local f = BoostsCfg.favourite
	t.eq(B.favouriteDue(false, 1, f), false)
	t.eq(B.favouriteDue(false, 2, f), true)
	t.eq(B.favouriteDue(true, 9, f), false)
end)

------------------------------------------------------------------------ R6 comeback
t.test("comeback: 2+ days away, at most once per 7 days, never for a new player", function()
	local c = BoostsCfg.comeback
	t.eq((B.comebackDue(0, 0, NOW, c)), false, "new player (lastOnlineAt 0)")
	t.eq((B.comebackDue(NOW - DAY, 0, NOW, c)), false, "1 day away")
	local due, days = B.comebackDue(NOW - 3 * DAY, 0, NOW, c)
	t.ok(due, "3 days away")
	t.near(days, 3, 1e-9)
	t.eq((B.comebackDue(NOW - 3 * DAY, NOW - 5 * DAY, NOW, c)), false, "second lapse within 7 days")
	t.eq((B.comebackDue(NOW - 3 * DAY, NOW - 8 * DAY, NOW, c)), true, "after the cooldown")
end)

------------------------------------------------------------------------ R8 codes
t.test("codes: normalised (case, spaces) and bad text rejected", function()
	t.eq(B.normaliseCode(" splat launch ", 20), "SPLATLAUNCH")
	t.eq(B.normaliseCode("tame-time", 20), "TAMETIME")
	t.eq(B.normaliseCode("", 20), nil)
	t.eq(B.normaliseCode("bad!code", 20), nil)
	t.eq(B.normaliseCode(string.rep("A", 21), 20), nil)
	t.eq(B.normaliseCode(42, 20), nil)
end)

t.test("codes: a valid code pays once; expired, reused and unknown codes return keyed errors", function()
	local codes = {
		{ code = "OPEN", reward = { kind = "Coins", gateFraction = 0.25 } },
		{ code = "OLD", reward = { kind = "LuckBoost", minutes = 10 }, expiresAt = NOW - 1 },
		{ code = "LATER", reward = { kind = "Egg", pod = "CurrentIsland" }, minStage = 10 },
	}
	local ok, code = B.checkCode(codes, "OPEN", {}, NOW, 1)
	t.ok(ok)
	t.eq(code, "Ok")
	t.eq(select(2, B.checkCode(codes, "OPEN", { OPEN = NOW }, NOW, 1)), "AlreadyRedeemed")
	t.eq(select(2, B.checkCode(codes, "OLD", {}, NOW, 1)), "Expired")
	t.eq(select(2, B.checkCode(codes, "NOPE", {}, NOW, 1)), "Invalid")
	t.eq(select(2, B.checkCode(codes, nil, {}, NOW, 1)), "Invalid")
	t.eq(select(2, B.checkCode(codes, "LATER", {}, NOW, 3)), "TooEarly")
	t.ok((B.checkCode(codes, "LATER", {}, NOW, 10)))
end)

t.test("codes: rewards become grant bundles", function()
	t.eq(B.codeBundle({ kind = "Coins", gateFraction = 0.25 }, 1000).coins, 250)
	t.eq(B.codeBundle({ kind = "LuckBoost", minutes = 15 }, 0).luckMinutes, 15)
	t.eq(B.codeBundle({ kind = "Egg", pod = "PrismPod" }, 0).pod, "PrismPod")
end)

t.test("codes: wrong codes lock the box, then it opens again", function()
	local cfg = BoostsCfg.codes
	local a = B.newAttempts()
	for i = 1, cfg.maxFailures - 1 do
		t.eq(B.recordFail(a, NOW + i, cfg), false)
	end
	t.ok(B.recordFail(a, NOW + cfg.maxFailures, cfg), "locks on the last allowed failure")
	local can, left = B.canTry(a, NOW + cfg.maxFailures + 1)
	t.eq(can, false)
	t.ok(left > 0)
	t.ok((B.canTry(a, NOW + cfg.maxFailures + cfg.lockSeconds + 1)), "unlocks after lockSeconds")
	-- failures outside the window do not add up
	local b = B.newAttempts()
	for i = 1, cfg.maxFailures + 2 do
		t.eq(B.recordFail(b, NOW + i * (cfg.failWindowSeconds + 1), cfg), false)
	end
end)

------------------------------------------------------------------------ config and contracts
t.test("shipped Boosts and Codes pass the schema; two launch codes", function()
	local errs = schemaErrors(BoostsCfg, Codes)
	if #errs > 0 then
		error(table.concat(errs, "; "))
	end
	t.eq(#Codes, 2)
	for _, c in Codes do
		t.eq(B.normaliseCode(c.code, BoostsCfg.codes.maxLength), c.code, "a code survives its own normalising")
	end
end)

t.test("schema rejects bad boosts and codes", function()
	local bad = table.clone(BoostsCfg)
	bad.comeback = table.clone(BoostsCfg.comeback)
	bad.comeback.pod = "NoSuchPod"
	t.ok(#schemaErrors(bad, Codes) > 0)
	t.ok(#schemaErrors(BoostsCfg, { { code = "lower", reward = { kind = "Coins", gateFraction = 0.1 } } }) > 0)
	t.ok(#schemaErrors(BoostsCfg, { { code = "A", reward = { kind = "Robux" } } }) > 0)
	t.ok(#schemaErrors(BoostsCfg, { { code = "A", reward = { kind = "Coins", gateFraction = 0.1 } }, { code = "A", reward = { kind = "Coins", gateFraction = 0.1 } } }) > 0)
end)

t.test("contracts: remotes, analytics and attributes exist", function()
	local r = Remotes :: any
	t.eq(r.RedeemCode.dir, "C2S")
	t.eq(r.RedeemCode.kind, "Function")
	t.ok(r.RedeemCode.limit.perSecond <= 1 / 3 + 1e-9, "at most one try per 3 s")
	t.eq(r.CheckGroup.kind, "Function")
	t.eq(r.BoostSeen.kind, "Event")
	t.eq(r.BoostSeen.dir, "C2S")
	for _, name in { "FriendsBonusActive", "GroupJoined", "FavouritePrompted", "ComebackGranted", "CodeRedeemed" } do
		t.ok((Analytics :: any).Custom[name] ~= nil, name)
		t.ok(#(Analytics :: any).Custom[name].fields <= 3, name .. " has at most 3 fields")
	end
	t.eq((World :: any).PlayerAttributes.FriendsHere, "FriendsHere")
	t.eq((World :: any).PlayerAttributes.GroupMember, "GroupMember")
end)

------------------------------------------------------------------------ save fields
t.test("an old save gains the pass 9 fields with no version bump", function()
	local old = PlayerData.default(NOW) :: any
	old.boosts = { luckUntil = 5, doubleCoinsUntil = 0, inviteUntil = 7 }
	old.bonuses = nil
	old.codesRedeemed = nil
	local m = PlayerData.migrate(old, NOW) :: any
	t.eq(m.version, PlayerData.VERSION)
	t.eq(m.boosts.comebackUntil, 0)
	t.eq(m.boosts.inviteUntil, 7, "existing boosts kept")
	t.eq(m.bonuses.groupPodClaimed, false)
	t.eq(m.bonuses.favouriteAsked, false)
	t.eq(m.bonuses.friendsTipSeen, false)
	t.eq(m.bonuses.comebackAt, 0)
	t.eq(next(m.codesRedeemed), nil)
	local cs = PlayerData.toClientState(m, 0, 8, {}) :: any
	t.eq(cs.boosts.comebackUntil, 0)
	t.eq(cs.bonuses.favouriteAsked, false)
	t.eq(cs.codesRedeemed, nil, "codes stay on the server")
end)

t.test("a corrupt pass 9 save is repaired, kept values survive", function()
	local d = PlayerData.default(NOW) :: any
	d.bonuses = { groupPodClaimed = "yes", favouriteAsked = true, comebackAt = 0 / 0 }
	d.codesRedeemed = { SPLATLAUNCH = NOW, [3] = NOW, BAD = "x" }
	d.boosts.comebackUntil = "soon"
	local m = PlayerData.migrate(d, NOW) :: any
	t.eq(m.bonuses.groupPodClaimed, false)
	t.eq(m.bonuses.favouriteAsked, true)
	t.eq(m.bonuses.comebackAt, 0)
	t.eq(m.codesRedeemed.SPLATLAUNCH, NOW)
	t.eq(m.codesRedeemed.BAD, nil)
	t.eq(m.boosts.comebackUntil, 0)
end)

------------------------------------------------------------------------ engine hooks
local function commonId(): string
	for _, c in Env.Config.Creatures do
		if c.rarity == "Common" then
			return c.id
		end
	end
	error("no Common")
end

t.test("engine: the Friends source adds to income and multiplies luck; 0, 0 removes it", function()
	local E = Env.E
	local s = Env.newSession(NOW)
	local ctx = Env.ctxAt(NOW)
	Env.tame(s, ctx, commonId())
	local base = E.incomePerSecond(s, NOW)
	local luck0 = E.luck(s, ctx)
	t.ok(base > 0)
	local coins, luck = B.friendsBonus(2, BoostsCfg.friends)
	E.setBonusSource(s, "Friends", coins, luck)
	t.near(E.incomePerSecond(s, NOW) / base, 1.2, 1e-6, "2 friends: x1.2 coins (one bracket)")
	t.near(E.luck(s, ctx) / luck0, 1.1, 1e-6, "2 friends: x1.1 luck")
	E.setBonusSource(s, "Group", 0, 0.05)
	t.near(E.luck(s, ctx) / luck0, 1.15, 1e-6, "friends and group luck add in one factor")
	E.setBonusSource(s, "Friends", 0, 0)
	E.setBonusSource(s, "Group", 0, 0)
	t.near(E.incomePerSecond(s, NOW), base, 1e-9)
	t.eq(s.bonusSources.Friends, nil)
	E.setBonusSource(s, "Friends", 0 / 0, math.huge)
	t.near(E.incomePerSecond(s, NOW), base, 1e-9, "bad numbers read as 0")
end)

t.test("engine: the Comeback boost doubles income, ends on time and never stacks with Invite", function()
	local E = Env.E
	local s = Env.newSession(NOW)
	local ctx = Env.ctxAt(NOW)
	Env.tame(s, ctx, commonId())
	local base = E.incomePerSecond(s, NOW)
	E.addBoost(s, ctx, "Comeback", BoostsCfg.comeback.doubleMinutes * 60)
	t.near(E.incomePerSecond(s, NOW + 60) / base, 2, 1e-6)
	E.addBoost(s, ctx, "Invite", 600)
	t.near(E.incomePerSecond(s, NOW + 60) / base, 2, 1e-6, "Invite and Comeback together are still x2")
	t.near(E.incomePerSecond(s, NOW + BoostsCfg.comeback.doubleMinutes * 60 + 1) / base, 1, 1e-6, "over after 20 min")
end)

return t.finish()
