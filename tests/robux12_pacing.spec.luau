--!strict
-- robux12: money may speed the game up, never finish it. The buyer here owns everything the store sells, all the time.
-- The goal in docs/robux12.md F4 is 12 hours of play to Storm_20. With the pen share cap at 0.75 the model gives 11.6
-- (16 seeds, 10.1 to 13.4), so this pins 11: it catches a store item that breaks pacing (three gate tickets a day gave
-- 5 hours). Lower Store.exclusives.penShareCap to 0.6 and this can be raised to 12.
-- The free player's own numbers are pinned by tests/econ9_pacing.spec.luau and are not touched by any of this.
local t = require("./lib/t")
local Pacing = require("./lib/pacing") :: any
local Stages = require("../src/Shared/Config/Stages") :: { any }

local SEEDS = 4

local function hours(profile: any, order: number): number
	local sum = 0
	for seed = 1, SEEDS do
		local st = Pacing.run(Stages, seed, profile)
		t.ok(st.arrive[order] ~= nil, profile.name .. " seed " .. seed .. " is stuck on " .. tostring(st.stuckOn))
		sum += (st.arrive[order] or 0) / 3600
	end
	return sum / SEEDS
end

t.test("a buyer of everything still needs 11 hours or more to reach Storm_20", function()
	local h = hours(Pacing.BUYER, 80)
	t.ok(h >= 11, string.format("%.1f hours", h))
end)

t.test("the free player is still the free player", function()
	t.eq(Pacing.TYPICAL.buyer, nil)
	t.eq(Pacing.ENGAGED.buyer, nil)
	local h = hours(Pacing.TYPICAL, 80)
	t.ok(h > 20 and h < 32, string.format("%.1f hours", h))
end)

return t.finish()
