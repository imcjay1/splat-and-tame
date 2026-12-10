--!strict
local t = require("./lib/t")
local RateLimit = require("../src/Shared/Contracts/RateLimit")
local Validate = require("../src/Shared/Contracts/Validate")
local Remotes = require("../src/Shared/Contracts/Remotes")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Events = require("../src/Shared/Contracts/Events")
local Analytics = require("../src/Shared/Contracts/Analytics")

t.test("rate limit: burst then refill", function()
	local rl = RateLimit.new(2, 3)
	t.ok(rl:take("p", 0)); t.ok(rl:take("p", 0)); t.ok(rl:take("p", 0))
	t.ok(not rl:take("p", 0), "4th in same instant blocked")
	t.ok(rl:take("p", 0.5), "refilled 1 token after 0.5 s at 2/s")
	t.ok(not rl:take("p", 0.5))
	t.ok(rl:take("other", 0.5), "buckets are per key")
end)

t.test("validate: types, optional, NaN, extra args, long strings", function()
	local specs = { { name = "a", type = "number" }, { name = "b", type = "string?" } }
	t.ok((Validate.args(specs, { 1 }, 1)))
	t.ok((Validate.args(specs, { 1, "x" }, 2)))
	t.ok(not (Validate.args(specs, { 0 / 0 }, 1)), "NaN rejected")
	t.ok(not (Validate.args(specs, { math.huge }, 1)), "inf rejected")
	t.ok(not (Validate.args(specs, { "1" }, 1)), "string for number rejected")
	t.ok(not (Validate.args(specs, { 1, "x", 3 }, 3)), "extra args rejected")
	t.ok(not (Validate.args(specs, { 1, string.rep("x", 65) }, 2)), "long string rejected")
	t.ok(Validate._checkOne(3, "integer") and not Validate._checkOne(3.5, "integer"))
	t.ok(Validate._checkOne(1765400000.25, "number"), "server clock values pass")
end)

t.test("every remote spec is well formed", function()
	for name, s in Remotes do
		t.ok(s.kind == "Event" or s.kind == "Unreliable" or s.kind == "Function", name .. " kind")
		t.ok(s.dir == "C2S" or s.dir == "S2C", name .. " dir")
		if s.dir == "C2S" then
			t.ok(s.limit ~= nil, name .. " C2S needs a rate limit")
		end
		if s.kind == "Function" then
			t.eq(s.dir, "C2S", name .. " Functions are client to server only")
		end
		for _, a in s.args do
			t.ok(Validate._checkOne(nil, a.type) ~= nil, name .. "." .. a.name)
		end
	end
end)

t.test("player data: new, migrate fills missing fields, rejects newer", function()
	local d = PlayerData.default(1000)
	t.eq(d.version, PlayerData.VERSION)
	t.eq(d.upgrades.FireRate, 1)
	t.ok(d.islands.Meadow and d.islands.Home)
	local partial = { version = 1, coins = 50, upgrades = { FireRate = 4 } }
	local m = PlayerData.migrate(partial, 2000)
	t.eq(m.coins, 50)
	t.eq(m.upgrades.FireRate, 4, "kept existing level")
	t.eq(m.upgrades.PenSpace, 1, "filled missing level")
	t.ok(m.settings.music == true)
	t.eq(m.stats.firstJoinAt, 2000)
	t.ok(not pcall(PlayerData.migrate, { version = PlayerData.VERSION + 1 }, 0), "newer version errors")
	t.eq(PlayerData.migrate(nil, 5).version, PlayerData.VERSION)
end)

t.test("client state hides receipts and raw stats", function()
	local d = PlayerData.default(0)
	d.receipts["abc"] = 1
	local cs = PlayerData.toClientState(d, 3, 8, {}) :: any
	t.eq(cs.receipts, nil)
	t.eq(cs.incomePerSecond, 3)
	t.eq(cs.stats.shots, nil)
end)

t.test("event bus: order, isolation of errors, disconnect, unknown names", function()
	local bus = Events.Bus.new()
	local log = {}
	local off = bus:on(Events.Names.CoinsChanged, function(p) table.insert(log, "a" .. p) end)
	bus:on(Events.Names.CoinsChanged, function() error("boom") end)
	bus:on(Events.Names.CoinsChanged, function(p) table.insert(log, "c" .. p) end)
	bus:emit(Events.Names.CoinsChanged, 1)
	off()
	bus:emit(Events.Names.CoinsChanged, 2)
	t.eq(table.concat(log, ","), "a1,c1,c2")
	t.ok(not pcall(function() bus:emit("NotAnEvent", nil) end))
end)

t.test("analytics funnel is ordered and custom events fit 3 fields", function()
	for i, s in Analytics.Funnel do
		t.eq(s.step, i)
	end
	for name, e in Analytics.Custom do
		t.ok(#e.fields <= 3, name .. " has more than 3 custom fields")
	end
end)

t.test("analytics client value parsing", function()
	local v, f = Analytics.parseClientValue("CinematicShown", "7.0|Mythic")
	t.eq(v, 7); t.eq(f and f[1], "Mythic")
	t.eq((Analytics.parseClientValue("CinematicShown", "x|Mythic")), nil, "bad number")
	t.eq((Analytics.parseClientValue("CinematicShown", "7")), nil, "missing field")
	t.eq((Analytics.parseClientValue("Tame", "1|a|b|c")), nil, "server-only event")
	t.eq((Analytics.parseClientValue("OfferShown", "9|Double Coins|x")), nil, "space rejected")
end)

return t.finish()
