--!strict
-- premium12 eggs, the hatch screen: the 3D egg only draws HatchModel's plan. It adds no time, starts shut and off the
-- top, opens a step at each crack, never shows an open egg as shut, clears the stage after the burst, and lands each
-- pod's own big beat on the burst. The Masterpiece Pod signs, tears and stands empty on the same plan, as long as a
-- Legendary and no longer.
local t = require("./lib/t")
local HM = require("../src/Client/UI/HatchModel") :: any
local EM = require("../src/Client/UI/HatchEggModel") :: any
local Spec = require("../src/Client/World/Eggs/EggSpec") :: any

local RANK: { [string]: number } = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7 }
local ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
local function plan(rarity: string, opts: any?): any
	return HM.plan({ uid = "u", creatureId = "PuffBun", rarity = rarity }, function(r: string): number
		return RANK[r] or 1
	end, opts)
end

t.test("the clock is still HatchModel's: totals unchanged by the 3D egg", function()
	-- the numbers of the pass 9 / 16 Dec hatch; a slower hatch must be a decision, not a side effect
	local want = { Common = 1.15, Uncommon = 1.24, Rare = 2.1, Epic = 2.61, Legendary = 3.65 }
	for rarity, total in want do
		t.near(plan(rarity).total, total, 0.011, rarity)
	end
	t.eq(HM.STAGGER, 0.14)
end)

t.test("starts above the screen and shut, is home when it has dropped, open a step more at each crack", function()
	for _, rarity in ORDER do
		for _, opts in { {}, { fast = true }, { reduced = true }, { nest = true } } do
			local p = plan(rarity, opts)
			local red = opts.reduced == true
			local s0 = EM.at(p, 0, red)
			t.ok(s0.y < -1.4 and s0.open == 0 and s0.light == 0, rarity .. " starts shut, off the top")
			t.near(EM.at(p, p.drop, red).y, 0.5, 1e-6, "home")
			t.eq(EM.at(p, p.wobbleEnd - 0.001, red).open, 0, rarity .. ": nothing given away in the wobble")
			local last = 0
			for i, c in p.cracks do
				local at = if i < #p.cracks then p.cracks[i + 1] - 0.001 else c + 0.06
				local s = EM.at(p, math.min(at, p.pauseEnd - 0.001), red)
				if p.pauseEnd - c < 0.03 then
					continue -- with no pause the last crack goes straight from its crack to the burst
				end
				t.ok(s.open > last, rarity .. ": crack " .. i .. " opens it further")
				last = s.open
			end
		end
	end
end)

t.test("smooth all the way: no frame jumps, nothing is NaN, any skip lands on a good frame", function()
	for _, rarity in ORDER do
		local p = plan(rarity)
		local prev = EM.at(p, 0, false)
		for n = 1, math.floor((p.burst + 1) * 60) do
			local s = EM.at(p, n / 60, false)
			for _, f in { "y", "w", "h", "tilt", "nod", "open", "light", "dark", "zoom", "size" } do
				t.ok(s[f] == s[f] and math.abs(s[f]) < 10, rarity .. " " .. f)
			end
			t.ok(math.abs(s.y - prev.y) < 0.6 and math.abs(s.open - prev.open) < 0.4 and math.abs(s.tilt - prev.tilt) < 0.45, string.format("%s jumps at %.2f", rarity, n / 60))
			prev = s
		end
	end
end)

t.test("rarer: more light and more shadow before the burst; a Common shows no shadow at all", function()
	local function before(r: string): any
		local p = plan(r)
		return EM.at(p, p.pauseEnd - 0.01, false)
	end
	t.eq(before("Common").dark, 0)
	t.ok(before("Epic").dark > 0.4 and before("Legendary").dark >= before("Epic").dark)
	t.ok(before("Legendary").light > before("Rare").light * 0.9 and before("Rare").light > 0.5, "the crack is lit from Rare up")
end)

t.test("after the burst the shell leaves and is gone in time for the animal", function()
	local p = plan("Common")
	t.eq(EM.at(p, p.burst + EM.GONE + 0.01, false).size, 0)
	t.ok(EM.GONE < 0.7)
	local s = EM.at(p, p.burst + 0.2, false)
	local up, low = EM.shell("Up", s, { 0, 2.5, 0 }, 1, false), EM.shell("Low", s, { 0, 0, 0 }, 1, false)
	t.ok(up.y > 1 and low.y < 0, "the lid goes up, the bowl goes down")
	local side = EM.shell("Cart", s, { 3, 1, 0 }, 4, false)
	t.ok(side.x > 0.5, "a part on the right leaves to the right")
	local calm = EM.shell("Up", s, { 0, 2.5, 0 }, 1, true)
	t.ok(calm.y < up.y and calm.rx < 0.2, "Reduce motion: no somersaults")
	t.eq(EM.shell("Hat", EM.at(p, p.drop, false), { 1, 4, 0 }, 2, false).x, 0, "nothing is thrown before the burst")
end)

t.test("each pod's big beat is the burst itself", function()
	for id, pod in Spec.PODS do
		local p = plan("Rare")
		t.near(EM.storyTime(pod, p, p.burst), pod.beat.at, 1e-9, id)
	end
end)

t.test("paint comes out of the crack, not before it, and every fleck lives and dies inside its time", function()
	local p = plan("Legendary")
	for i = 1, EM.DROPS do
		local _, _, _, early = EM.drop(i, EM.DROPS, p, p.cracks[1] - 0.01, 2.5, 2)
		t.eq(early, 0)
	end
	local out = 0
	for i = 1, EM.DROPS do
		local _, _, z, size = EM.drop(i, EM.DROPS, p, p.cracks[3] + 0.15, 2.5, 2)
		if size > 0 then
			out += 1
			t.ok(z < 0.5, "at the front, where it is seen")
		end
	end
	t.ok(out > 0)
	for _, kind in { "petals", "sprinkles", "shards", "lightning", "stars", "paint" } do
		local long = EM.FLECK_TIME[kind]
		t.ok(long ~= nil and long <= 1.6, kind)
		local seen = false
		for i = 1, 20 do
			t.eq(EM.fleck(kind, i, 20, -0.01).alpha, 0)
			t.eq(EM.fleck(kind, i, 20, long).alpha, 0)
			for n = 0, 60 do
				local f = EM.fleck(kind, i, 20, long * n / 61)
				t.ok(f.x == f.x and math.abs(f.x) < 2.6 and math.abs(f.y) < 2.8 and f.size >= 0 and f.alpha <= 1, kind .. " stays on the stage")
				seen = seen or f.alpha > 0.5
			end
		end
		t.ok(seen, kind .. " is seen")
	end
	t.eq(EM.fleckCount(5, true, false), 0, "Reduce motion: none")
	t.ok(EM.fleckCount(5, false, true) < EM.fleckCount(5, false, false))
	for id, pod in Spec.PODS do
		t.ok(EM.FLECK_TIME[pod.burst] ~= nil, id .. " bursts into something")
	end
end)

t.test("the Masterpiece Pod: shut, ready, sign, tear, empty, on a Legendary's plan", function()
	local p = plan("Legendary")
	local seen: { string } = {}
	for n = 0, math.floor(p.total * 60) do
		local s = EM.stateOf(p, n / 60)
		if seen[#seen] ~= s then
			table.insert(seen, s)
		end
	end
	t.eq(table.concat(seen, " "), "shut ready sign tear empty")
	t.eq(EM.signed(p, p.drop), 0)
	t.near(EM.signed(p, p.wobbleEnd), 1, 1e-6, "signed before it tears")
	t.ok(EM.tear(p, p.wobbleEnd - 0.01, false).left < 0.01, "shut while it is signed")
	local a, b, c = EM.tear(p, p.cracks[1] + 0.1, false).left, EM.tear(p, p.pauseEnd - 0.02, false).left, EM.tear(p, p.burst + 0.6, false).left
	t.ok(a > 0.05 and b > a and c > 1.5, "a little, more, wide open")
	for i = 0, 40 do
		local x, y = EM.signature(i / 40)
		t.ok(math.abs(x) < 1.6 and math.abs(y) < 1.8, "the signature stays on the canvas")
	end
	local gold = HM.plan({ uid = "u", creatureId = "x", rarity = "Legendary", finish = "Gold" }, function()
		return 5
	end)
	t.near(gold.total, p.total, 1e-9, "a Gold one takes no longer")
end)

return t.finish()
