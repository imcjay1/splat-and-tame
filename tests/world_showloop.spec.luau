--!strict
-- premium12: which animated props run (pure rules).
local t = require("./lib/t")
local Show = require("../src/Client/World/ShowLogic")

local function many(n: number, gap: number): { Show.Candidate }
	local out: { Show.Candidate } = {}
	for i = 1, n do
		out[i] = { id = i, distance = i * gap, radius = 200, cost = 1 }
	end
	return out
end
local function count(s: { [number]: boolean }): number
	local n = 0
	for _ in s do
		n += 1
	end
	return n
end

t.test("shows are capped per device, nearest first, and none under Reduce motion", function()
	local list = many(100, 0.5)
	t.eq(count(Show.choose(list, "desktop", false)), Show.LIMITS.desktop.cap)
	local phone = Show.choose(list, "phone", false)
	t.eq(count(phone), Show.LIMITS.phone.cap)
	t.ok(phone[1] and not phone[100])
	t.ok(count(Show.choose(list, "low", false)) < count(phone))
	t.eq(count(Show.choose(list, "desktop", true)), 0)
end)

t.test("far shows step less often; out of reach is asleep", function()
	t.ok(Show.interval(10, 200, "phone") < Show.interval(180, 200, "phone"))
	t.eq(count(Show.choose({ { id = 1, distance = 500, radius = 200, cost = 1 } }, "desktop", false)), 0)
end)

return t.finish()
