--!strict
-- Team Tame (pass 9, R7): contribution maths, thresholds, decay, anti-AFK rules and a simulated 4-player fight.
local t = require("./lib/t")
local A = require("../src/Server/Creatures/AssistLogic")
local Combat = require("../src/Shared/Config/Combat")
local Schema = require("../src/Shared/Config/Schema")
local NotifyPrep = require("../src/Client/UI/NotifyPrep")
local Copy = require("../src/Client/UI/Copy")
local Analytics = require("../src/Shared/Contracts/Analytics")
local Events = require("../src/Shared/Contracts/Events")

local CFG: A.Cfg = Combat.assist :: any

local function cfg(over: { [string]: any }?): A.Cfg
	local c = table.clone(CFG :: any)
	for k, v in over or {} do
		c[k] = v
	end
	return c :: any
end

-- n active hits of `each` paint, one every `gap` seconds from t0. Returns the time of the last hit.
local function paint(l: A.Ledger, userId: number, n: number, each: number, t0: number, gap: number, active: boolean?, c: A.Cfg?): number
	local now = t0
	for i = 1, n do
		now = t0 + (i - 1) * gap
		A.add(l, userId, each, now, active ~= false, c or CFG)
	end
	return now
end

local function ids(list: { A.Verdict }): string
	local out = {}
	for _, v in list do
		table.insert(out, tostring(v.userId))
	end
	return table.concat(out, ",")
end

local function fullConfig(): any
	local names = { "Rarities", "Finishes", "Creatures", "Islands", "Upgrades", "Eggs", "Economy", "Products", "Stages", "Pets",
		"Badges", "Quests", "Combat", "RarityTables", "PetPower", "Progression", "StatTree", "Retention", "Unlocks", "Onboarding", "Rebalance" }
	local c = {}
	for _, n in names do
		c[n] = require("../src/Shared/Config/" .. n) :: any
	end
	return c
end

local function assistErrors(mutate: ((any) -> ())?): { string }
	local c = fullConfig()
	c.Combat = table.clone(c.Combat)
	c.Combat.assist = table.clone(c.Combat.assist)
	if mutate then
		mutate(c.Combat.assist)
	end
	local out = {}
	for _, e in Schema.validate(c) do
		if string.find(e, "Combat.assist", 1, true) then
			table.insert(out, e)
		end
	end
	return out
end

t.test("config: shipped Combat.assist is sane and passes the Schema", function()
	t.eq(CFG.enabled, true)
	t.eq(CFG.share, 0.25)
	t.ok(CFG.minHits >= 2, "one stray shot never qualifies")
	t.ok(CFG.minPaint > 0)
	t.ok(CFG.maxPlayersRare >= CFG.maxPlayers)
	t.eq(#assistErrors(nil), 0, "shipped config")
	local errs = assistErrors(function(a)
		a.share = 0.02
		a.minHits = 0
		a.maxPlayersRare = 1
	end)
	t.eq(#errs, 3, "bad share, minHits and maxPlayersRare: " .. table.concat(errs, "; "))
end)

t.test("keep: holds through the grace, then halves every half-life", function()
	local c = cfg({ graceSeconds = 3, halfLifeSeconds = 4 })
	t.eq(A.keep(0, c), 1)
	t.eq(A.keep(3, c), 1)
	t.near(A.keep(7, c), 0.5, 1e-9)
	t.near(A.keep(11, c), 0.25, 1e-9)
end)

t.test("add: sums paint, counts only active hits, painting again stops the fade", function()
	local c = cfg({ graceSeconds = 3, halfLifeSeconds = 4 })
	local l = A.new()
	A.add(l, 1, 0.1, 0, true, c)
	A.add(l, 1, 0.1, 1, false, c) -- a pet hit: paint, not a hit
	t.near(l[1].paint, 0.2, 1e-9)
	t.eq(l[1].hits, 1)
	t.eq(l[1].lastActiveAt, 0)
	-- 7 s later the 0.2 has halved; the new hit adds to what is left
	A.add(l, 1, 0.1, 8, true, c)
	t.near(l[1].paint, 0.2, 1e-9, "0.1 left after one half-life, plus 0.1")
	t.eq(l[1].hits, 2)
	t.eq(l[1].lastActiveAt, 8)
end)

t.test("shares: sum to 1 and follow each player's own fade", function()
	local c = cfg({ graceSeconds = 3, halfLifeSeconds = 4 })
	local l = A.new()
	A.add(l, 1, 0.3, 0, true, c)
	A.add(l, 2, 0.3, 0, true, c)
	local s = A.shares(l, 1, c)
	t.near(s[1], 0.5, 1e-9)
	t.near(s[2], 0.5, 1e-9)
	A.add(l, 2, 0.3, 7, true, c) -- player 2 keeps painting, player 1 stopped at 0
	local s2, eff = A.shares(l, 7, c)
	t.near(eff[1], 0.15, 1e-9, "player 1 halved after grace + one half-life")
	t.near(s2[1] + s2[2], 1, 1e-9)
	t.ok(s2[1] < s2[2], "the one who stopped has the smaller share")
end)

t.test("scale: the whole bar fading keeps shares, and zero clears the ledger", function()
	local l = A.new()
	A.add(l, 1, 0.4, 0, true, CFG)
	A.add(l, 2, 0.2, 0, true, CFG)
	A.scale(l, 0.5)
	t.near(l[1].paint, 0.2, 1e-9)
	t.near(l[2].paint, 0.1, 1e-9)
	local s = A.shares(l, 0, CFG)
	t.near(s[1], 2 / 3, 1e-9)
	A.scale(l, 0)
	t.eq(next(l), nil)
end)

t.test("qualify: share threshold, finisher excluded, ordered by share", function()
	local l = A.new()
	paint(l, 1, 5, 0.1, 0, 0.5) -- 0.5
	paint(l, 2, 3, 0.1, 0, 0.5) -- 0.3
	paint(l, 3, 2, 0.1, 0, 0.5) -- 0.2: under 25%
	local yes, no = A.qualify(l, 3, 2, CFG, 3, nil)
	t.eq(ids(yes), "1,2", "finisher 3 is never a helper")
	t.eq(#no, 0)
	local yes2, no2 = A.qualify(l, 1, 2, CFG, 3, nil)
	t.eq(ids(yes2), "2", "player 3 at 20% does not qualify and is not listed as denied")
	t.eq(#no2, 0)
end)

t.test("qualify: exactly 25% qualifies", function()
	local l = A.new()
	paint(l, 1, 3, 0.25, 0, 0.5) -- 0.75
	paint(l, 2, 3, 0.25 / 3, 0, 0.5) -- 0.25
	local yes = A.qualify(l, 1, 1, CFG, 3, nil)
	t.eq(ids(yes), "2")
end)

t.test("anti-AFK: one stray shot never qualifies, even with a big share", function()
	local l = A.new()
	A.add(l, 2, 0.4, 0, true, CFG) -- one huge crit, then nothing
	paint(l, 1, 6, 0.1, 0, 0.5)
	local yes, no = A.qualify(l, 1, 2.5, CFG, 3, nil)
	t.eq(#yes, 0)
	t.eq(no[1].userId, 2)
	t.eq(no[1].reason, "Hits")
end)

t.test("anti-AFK: inactive hits (idle Auto Tag, pets) add paint but never qualify", function()
	local l = A.new()
	paint(l, 2, 10, 0.05, 0, 0.5, false) -- 0.5 of paint from an idle player
	paint(l, 1, 5, 0.1, 0, 0.5)
	local yes, no = A.qualify(l, 1, 4.5, CFG, 3, nil)
	t.eq(#yes, 0)
	t.eq(no[1].reason, "Hits")
end)

t.test("anti-AFK: too little paint, or no recent active hit", function()
	local c = cfg({ minPaint = 0.1, recentSeconds = 8, graceSeconds = 100 })
	local l = A.new()
	paint(l, 2, 3, 0.02, 0, 0.5, true, c) -- 3 hits but 0.06 of the bar
	A.add(l, 1, 0.12, 1, true, c)
	local _, no = A.qualify(l, 1, 1.5, c, 3, nil)
	t.eq(no[1].reason, "Paint")
	local l2 = A.new()
	paint(l2, 2, 4, 0.1, 0, 0.5, true, c) -- active until 1.5 s
	paint(l2, 2, 4, 0.05, 2, 0.5, false, c) -- then only pet hits
	A.add(l2, 1, 0.2, 12, true, c)
	local _, no2 = A.qualify(l2, 1, 12, c, 3, nil)
	t.eq(no2[1].reason, "Idle", "last active hit 10.5 s before the tame")
end)

t.test("decay: walking away loses the share to the players still painting", function()
	local l = A.new()
	paint(l, 2, 4, 0.1, 0, 0.5) -- 0.4 by 1.5 s, then leaves
	paint(l, 1, 4, 0.1, 0, 0.5)
	t.eq(ids((A.qualify(l, 1, 2, CFG, 3, nil))), "2", "at 2 s player 2 is a fair helper")
	-- player 1 keeps painting to 20 s: player 2's 0.4 fades to almost nothing
	paint(l, 1, 6, 0.05, 2, 3)
	local s = A.shares(l, 20, CFG)
	t.ok(s[2] < 0.1, "share after leaving: " .. s[2])
	local yes = A.qualify(l, 1, 20, CFG, 3, nil)
	t.eq(#yes, 0)
end)

t.test("eligible hook and cap: away players are refused, extras over the cap are denied with Cap", function()
	local l = A.new()
	paint(l, 1, 3, 0.1, 0, 0.5)
	paint(l, 2, 3, 0.1, 0, 0.5)
	paint(l, 3, 3, 0.1, 0, 0.5)
	local yes, no = A.qualify(l, 9, 1.5, CFG, 1, function(u)
		return u ~= 3
	end)
	t.eq(ids(yes), "1")
	local reasons: { [number]: string } = {}
	for _, v in no do
		reasons[v.userId] = v.reason :: string
	end
	t.eq(reasons[2], "Cap")
	t.eq(reasons[3], "Away")
end)

t.test("cap: Rare and above and flock members take everyone who qualifies", function()
	t.eq(A.cap(CFG, 1, false), CFG.maxPlayers)
	t.eq(A.cap(CFG, 2, true), CFG.maxPlayersRare)
	t.eq(A.cap(CFG, CFG.rareMinRank, false), CFG.maxPlayersRare)
end)

t.test("disabled: nobody gets an assist", function()
	local l = A.new()
	paint(l, 2, 5, 0.1, 0, 0.5)
	local yes, no = A.qualify(l, 1, 2, cfg({ enabled = false }), 3, nil)
	t.eq(#yes + #no, 0)
end)

t.test("isActive: hand shots, recent movement, and idle Auto Tag", function()
	t.ok(A.isActive(10, 9.5, nil, 0.6, CFG), "hand shot still in flight")
	t.ok(not A.isActive(10, 5, nil, 0.6, CFG), "old hand shot: an Auto Tag shot now")
	t.ok(A.isActive(10, nil, 10 - CFG.activeSeconds + 1, 0.6, CFG), "Auto Tag shortly after moving")
	t.ok(not A.isActive(10 + CFG.activeSeconds + 1, nil, 10, 0.6, CFG), "Auto Tag while idle")
end)

-- Simulated 4-player fight on a Legendary (45 hp at damage 1): A shoots throughout, B joins late, C fires two stray
-- shots and has a pet nibbling, D paints hard for 4 s then walks away. The old rule gave it to the last hitter alone.
t.test("simulated 4-player fight: the right players share the tame", function()
	local maxHp = 45
	local l = A.new()
	local bar = 0
	local A_, B, C, D = 101, 102, 103, 104
	local now = 0
	local finisher = 0
	local function hit(userId: number, dmg: number, active: boolean?): boolean
		local add = math.min(1 - bar, dmg / maxHp)
		bar += add
		A.add(l, userId, add, now, active ~= false, CFG)
		if bar >= 1 - 1e-9 then
			finisher = userId
			return true
		end
		return false
	end
	local done = false
	for step = 0, 200 do
		now = step * 0.25
		if step % 2 == 0 and hit(A_, 1) then -- A: 2 hits a second all fight
			done = true
		end
		if not done and now <= 4 and step % 2 == 1 and hit(D, 1) then -- D: hard for 4 s, then gone
			done = true
		end
		if not done and (now == 1 or now == 6) and hit(C, 1) then -- C: two stray shots
			done = true
		end
		if not done and now >= 6 and step % 2 == 1 and hit(B, 1) then -- B: joins at 6 s
			done = true
		end
		-- a pet of C's keeps nibbling (inactive)
		if not done and step % 4 == 3 and hit(C, 0.3, false) then
			done = true
		end
		if done then
			break
		end
	end
	t.ok(done, "the creature was tamed")
	t.ok(finisher == A_ or finisher == B, "A or B finished it")
	t.ok(now > 10, "a long fight: " .. now)
	local shares = A.shares(l, now, CFG)
	local yes, no = A.qualify(l, finisher, now, CFG, A.cap(CFG, 5, false), nil)
	local got: { [number]: boolean } = { [finisher] = true }
	for _, v in yes do
		got[v.userId] = true
	end
	t.ok(got[A_], "A painted all fight and gets it (share " .. string.format("%.2f", shares[A_]) .. ")")
	t.ok(not got[C], "C's two stray shots and a pet do not qualify")
	t.ok(not got[D], "D walked away 4 s in")
	t.ok(got[B] or finisher == B, "B, who joined late and painted to the end, gets it too")
	t.ok((shares[D] or 0) < 0.25, "D walked away 4 s in, so their share faded below 25%: " .. string.format("%.2f", shares[D] or 0))
	for _, v in no do
		t.ok(v.userId ~= A_, "A is never denied")
	end
	local total = 0
	for _, s in shares do
		total += s
	end
	t.near(total, 1, 1e-6)
end)

t.test("simulated flock fight: four steady painters all get the creature", function()
	local l = A.new()
	for i = 0, 15 do
		for u = 1, 4 do
			A.add(l, u, 1 / 64, i * 0.4, true, CFG)
		end
	end
	local yes = A.qualify(l, 4, 6, CFG, A.cap(CFG, 1, true), nil)
	t.eq(ids(yes), "1,2,3", "everyone but the finisher, who has it already")
end)

t.test("client: TeamTame toast joins names with UI words and picks the assist line", function()
	t.eq(NotifyPrep.joinNames({ "Sam" }, Copy.teamTame), "Sam")
	t.eq(NotifyPrep.joinNames({ "Sam", "Alex" }, Copy.teamTame), "Sam and Alex")
	t.eq(NotifyPrep.joinNames({ "Sam", "Alex", "Jo" }, Copy.teamTame), "Sam, Alex and Jo")
	local ctx = {
		islandName = function(_: string): string? return nil end,
		copy = Copy,
		hasToast = function(k: string): boolean return (Copy.toasts :: any)[k] ~= nil end,
		creatureName = function(_: string): string? return "Puff Bun" end,
	}
	local a = NotifyPrep.prepare("TeamTame", { creatureId = "PuffBun", names = { "Sam", "Alex" }, assist = false }, ctx :: any)
	t.eq(a.kind, "toast")
	t.eq(a.key, "TeamTame")
	t.eq(Copy.render(Copy.toasts.TeamTame.text, a.params), "Team tame! Puff Bun with Sam and Alex")
	local b = NotifyPrep.prepare("TeamTame", { creatureId = "PuffBun", names = { "Sam" }, assist = true }, ctx :: any)
	t.eq(b.key, "TeamTameAssist")
	t.eq(Copy.render(Copy.toasts.TeamTameAssist.text, b.params), "Team tame! Puff Bun is yours too, with Sam")
	t.eq(NotifyPrep.prepare("TeamTame", { names = {} }, ctx :: any).kind, "none", "no names, no toast")
	for _, k in { "TeamTame", "TeamTameAssist" } do
		t.ok(not string.find(Copy.toasts[k].text, "[^%w%s%p]"), k .. " is plain ASCII")
	end
end)

t.test("contracts: analytics events and the bus name exist and fit AnalyticsService", function()
	for _, name in { "TeamTame", "AssistTame", "AssistDenied" } do
		local spec = Analytics.Custom[name]
		t.ok(spec ~= nil, name)
		t.ok(#spec.fields <= 3, name .. " fits Custom01..03")
		t.eq(spec.clientReported, false)
	end
	t.eq(Events.Names.TeamTame, "TeamTame")
end)

return t.finish()
