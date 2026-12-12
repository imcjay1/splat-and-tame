--!strict
local t = require("./lib/t")
local LB = require("../src/Server/Social/LeaderboardLogic")
local IL = require("../src/Server/Social/InviteLogic")
local IM = require("../src/Client/UI/InviteModel")

---------------------------------------------------------------- leaderboard
t.test("leaderboard: score packs stage then rebirths and decodes back", function()
	t.eq(LB.encode(12, 3), 12003)
	local s, r = LB.decode(12003)
	t.eq(s, 12)
	t.eq(r, 3)
	t.ok(LB.encode(13, 0) > LB.encode(12, 999), "a higher stage always outranks rebirths")
	t.ok(LB.encode(12, 4) > LB.encode(12, 3), "rebirths break ties")
end)

t.test("leaderboard: encode clamps junk and decode survives it", function()
	t.eq(LB.encode(500, 5000), 80999)
	t.eq(LB.encode(-3, -1), 0)
	t.eq(LB.encode(0 / 0, math.huge), 0)
	t.eq(LB.encode("x", nil), 0)
	local s, r = LB.decode(nil)
	t.eq(s, 0)
	t.eq(r, 0)
	local s2, r2 = LB.decode(-5)
	t.eq(s2, 0)
	t.eq(r2, 0)
end)

t.test("leaderboard: stored score only goes up", function()
	t.eq(LB.merge(nil, 5001), 5001)
	t.eq(LB.merge(9001, 5001), 9001)
	t.eq(LB.merge(5001, 9001), 9001)
	t.eq(LB.merge("bad", 7), 7)
end)

t.test("leaderboard: writes throttle, only on a rise, and leaving forces one", function()
	t.ok(LB.shouldWrite(nil, 1001, nil, 100, false), "first write")
	t.ok(not LB.shouldWrite(1001, 1001, 0, 1000, false), "no change")
	t.ok(not LB.shouldWrite(1001, 900, 0, 1000, true), "never lower, even forced")
	t.ok(not LB.shouldWrite(1001, 2001, 100, 130, false), "inside the gap")
	t.ok(LB.shouldWrite(1001, 2001, 100, 161, false), "after the gap")
	t.ok(LB.shouldWrite(1001, 2001, 100, 101, true), "forced on leave")
	t.ok(not LB.shouldWrite(nil, 0, nil, 0, true), "nothing to write")
end)

t.test("leaderboard: refresh backs off on failure and recovers", function()
	t.eq(LB.nextDelay(0), 180)
	t.eq(LB.nextDelay(1), 360)
	t.eq(LB.nextDelay(2), 720)
	t.eq(LB.nextDelay(3), 900)
	t.eq(LB.nextDelay(20), 900)
end)

t.test("leaderboard: rows skip junk keys, empty scores and cap at ten", function()
	local entries = {
		{ key = "123", value = 20005 },
		{ key = "bad", value = 30000 },
		{ key = "456", value = 0 },
		{ key = "789", value = 20001 },
		{ key = "-5", value = 40000 },
	}
	for i = 1, 20 do
		table.insert(entries, { key = tostring(1000 + i), value = 1000 + i })
	end
	local rows = LB.rows(entries, 10)
	t.eq(#rows, 10)
	t.eq(rows[1].userId, 123)
	t.eq(rows[1].stage, 20)
	t.eq(rows[1].rebirths, 5)
	t.eq(rows[2].userId, 789)
	t.eq(rows[2].rank, 2)
	t.eq(rows[10].rank, 10)
	t.eq(#LB.rows({}, 10), 0)
	local a, b = LB.rowText(rows[1], "Cam", "Stage")
	t.eq(a, "1  Cam")
	t.eq(b, "Stage 20")
	t.eq((LB.rowText(rows[2], nil, "Stage")), "2  Player")
end)

t.test("leaderboard: leaderstats read saved data safely", function()
	local s, r = LB.stats({ highestStage = 14, rebirths = 2 })
	t.eq(s, 14)
	t.eq(r, 2)
	local s2, r2 = LB.stats(nil)
	t.eq(s2, 1)
	t.eq(r2, 0)
	local s3 = LB.stats({ highestStage = 9999 })
	t.eq(s3, 80)
end)

---------------------------------------------------------------- invites
local function facts(over: any?): any
	local f: any = { inviterId = 10, joinerId = 20, source = "referred", inviterInServer = true, areFriends = true, joinerAgeDays = 400, joinerSessions = 1 }
	for k, v in over or {} do
		f[k] = v
	end
	return f
end

t.test("invite: claimed inviter from join data", function()
	local id, src = IL.claimedInviter({ ReferredByPlayerId = 55 })
	t.eq(id, 55)
	t.eq(src, "referred")
	local id2, src2 = IL.claimedInviter({ LaunchData = IL.launchData(77) })
	t.eq(id2, 77)
	t.eq(src2, "launch")
	t.eq((IL.claimedInviter({ LaunchData = "hello" })), nil)
	t.eq((IL.claimedInviter({ LaunchData = "inv:abc" })), nil)
	t.eq((IL.claimedInviter({ LaunchData = "inv:-4" })), nil)
	t.eq((IL.claimedInviter({ ReferredByPlayerId = 0 })), nil)
	t.eq((IL.claimedInviter(nil)), nil)
	t.eq((IL.claimedInviter({ LaunchData = "inv:" .. string.rep("9", 60) })), nil, "oversized launch data")
	-- Roblox's own referral wins over a launch tag
	t.eq((IL.claimedInviter({ ReferredByPlayerId = 5, LaunchData = IL.launchData(6) })), 5)
end)

t.test("invite: a clean friend join passes, every farming shortcut fails", function()
	t.ok((IL.check(facts())))
	local cases: { { string, any } } = {
		{ "Self", { joinerId = 10 } },
		{ "InviterAway", { inviterInServer = false } },
		{ "NotFriends", { areFriends = false } },
		{ "AccountTooNew", { joinerAgeDays = 3 } },
		{ "NotNew", { joinerSessions = 2 } },
	}
	for _, c in cases do
		local ok, why = IL.check(facts(c[2]))
		t.ok(not ok, c[1])
		t.eq(why, c[1])
	end
	t.ok((IL.check(facts({ joinerAgeDays = IL.MIN_ACCOUNT_AGE_DAYS }))), "exactly old enough")
	t.ok(not (IL.check(facts({ joinerAgeDays = IL.MIN_ACCOUNT_AGE_DAYS - 0.1 }))))
end)

t.test("invite: the same friend can never be claimed twice by the same inviter", function()
	local rec, ok = IL.claim(nil, 20, 100)
	t.ok(ok)
	local rec2, ok2, why = IL.claim(rec, 20, 101)
	t.ok(not ok2)
	t.eq(why, "PairUsed")
	t.eq(rec2.total, 1)
end)

t.test("invite: daily and lifetime caps", function()
	local rec: any = nil
	for i = 1, IL.DAILY_CAP do
		local ok: boolean
		rec, ok = IL.claim(rec, 100 + i, 50)
		t.ok(ok, "claim " .. i)
	end
	local _, ok, why = IL.claim(rec, 200, 50)
	t.ok(not ok)
	t.eq(why, "DailyCap")
	local rec2, ok2 = IL.claim(rec, 200, 51)
	t.ok(ok2, "a new day resets the daily count")
	t.eq(rec2.today, 1)
	t.eq(rec2.total, IL.DAILY_CAP + 1)
	-- lifetime
	local life: any = { total = IL.LIFETIME_CAP, day = 0, today = 0, pairs = {} }
	local _, ok3, why3 = IL.claim(life, 300, 999)
	t.ok(not ok3)
	t.eq(why3, "LifetimeCap")
end)

t.test("invite: damaged records are repaired, not trusted", function()
	local rec, ok = IL.claim({ total = "x", day = {}, today = -1, pairs = { ["5"] = "yes", ["6"] = true } }, 20, 10)
	t.ok(ok)
	t.eq(rec.total, 1)
	t.ok(rec.pairs["6"])
	t.ok(rec.pairs["5"] == nil, "only literal true counts")
	local _, ok2 = IL.claim("garbage", 21, 10)
	t.ok(ok2)
end)

t.test("invite: the boost never stacks past two hours", function()
	local base = 30 * 60
	t.eq(IL.grantSeconds(base, 0), base)
	t.eq(IL.grantSeconds(base, 90 * 60), base)
	t.eq(IL.grantSeconds(base, 100 * 60), 20 * 60)
	t.eq(IL.grantSeconds(base, 3 * 3600), 0)
	t.eq(IL.grantSeconds(base, -50), base)
end)

t.test("invite: the client's LaunchData matches what the server accepts", function()
	t.eq(IM.launchData(4242), IL.launchData(4242))
	local id, src = IL.claimedInviter({ LaunchData = IM.launchData(4242) })
	t.eq(id, 4242)
	t.eq(src, "launch")
	t.eq(IM.minutes(1800), 30)
	t.eq(IM.minutes(10), 1)
end)

return t.finish()
