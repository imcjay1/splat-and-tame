--!strict
-- robux12: when the shop animals do their Trick, how small a stage makes them, and Blendle's veil and coat (pure parts).
local fs = require("@lune/fs")
local t = require("./lib/t")
local Trick = require("../src/Client/Fx/TrickLogic")
local Veil = require("../src/Client/Fx/VeilLogic")
local Rows = require("../src/Client/Fx/RevealData/Store12") :: any
local StoreAnimals = require("../src/Shared/Config/StoreAnimals") :: any
local Economy = require("../src/Shared/Config/Economy") :: any

------------------------------------------------------------------------ timing
-- plays `seconds` at 30 steps a second; near(now) says whether somebody is close. Returns the start of every trick.
local function run(s: any, seconds: number, near: (number) -> boolean, r: number): { number }
	local starts: { number } = {}
	local was = "Idle"
	for i = 0, math.floor(seconds * 30) do
		local clip = Trick.step(s, i / 30, near(i / 30), r)
		if clip == "Trick" and was ~= "Trick" then
			table.insert(starts, i / 30)
		end
		was = clip
	end
	return starts
end
local function always(): boolean
	return true
end

t.test("near: a trick every 12 to 20 seconds with an Idle between", function()
	for _, r in { 0, 0.5, 1 } do
		local starts = run(Trick.new(7, 4), 120, always, r)
		t.ok(#starts >= 5, "only " .. #starts)
		t.near(starts[1], Trick.SETTLE, 0.05)
		for i = 2, #starts do
			local gap = starts[i] - starts[i - 1]
			t.ok(gap >= 11.95 and gap <= 20.1, "gap " .. gap)
		end
	end
end)

t.test("nobody near, or no Trick clip: Idle for ever", function()
	t.eq(#run(Trick.new(7, 4), 120, function()
		return false
	end, 0), 0)
	t.eq(#run(Trick.new(7, 0), 120, always, 0), 0)
	local s = Trick.new(0, 0)
	local clip, at = Trick.step(s, 5, true, 0)
	t.eq(clip, "Idle")
	t.eq(at, 0, "a model with no clips stands")
end)

t.test("walking in and out does not bring tricks closer together", function()
	local starts = run(Trick.new(7, 4), 120, function(now: number)
		return now % 6 < 5
	end, 0)
	for i = 2, #starts do
		t.ok(starts[i] - starts[i - 1] >= 11.95, "gap " .. (starts[i] - starts[i - 1]))
	end
end)

t.test("asked for: plays once, is not restarted by a second tap, carries on after a redraw", function()
	local s = Trick.new(7, 4)
	t.eq(Trick.play(s, 10), true)
	t.eq(Trick.step(s, 9.9, false, 0), "Idle", "not before its time")
	local clip, at = Trick.step(s, 11, false, 0)
	t.eq(clip, "Trick")
	t.near(at, 1, 1e-6)
	t.eq(Trick.play(s, 11), false)
	t.eq(select(2, Trick.step(s, 12, false, 0)), 2)
	local again = Trick.new(7, 4) -- the page was drawn again at 12.5
	Trick.play(again, 10)
	t.eq(select(2, Trick.step(again, 12.5, false, 0)), 2.5)
	t.eq(Trick.step(again, 14, false, 0), "Idle")
	t.eq(Trick.step(again, 40, false, 0), "Idle", "once")
	Trick.play(s, 50)
	Trick.stop(s)
	t.eq(Trick.step(s, 51, false, 0), "Idle", "stopped")
end)

t.test("an animal is made smaller for its stage, never bigger", function()
	t.eq(Trick.fit(5.1, 7, 0.65), 1)
	t.eq(Trick.fit(0, 4, 0.65), 1)
	t.near(Trick.fit(5.8, 4, 0.65), 4 / 5.8, 1e-6)
	t.eq(Trick.fit(20, 4, 0.65), 0.65)
end)

------------------------------------------------------------------------ the veil
local row = Rows.Blendle.veil
t.test("the veil: whole at both ends of the Trick, gone in the middle, never past 0 to 1", function()
	for i = 1, #row.order do
		t.eq(Veil.at(row, "Trick", 0, i), 0)
		t.eq(Veil.at(row, "Trick", row.Trick.newCoat, i), 1, row.order[i] .. " is gone when the coat changes")
		t.eq(Veil.at(row, "Trick", 4.2, i), 0, row.order[i] .. " is whole at the end")
		for k = 0, 84 do
			local v = Veil.at(row, "Trick", k * 0.05, i)
			t.ok(v >= 0 and v <= 1)
		end
	end
	local n = #row.order
	t.ok(Veil.at(row, "Trick", 0.95, n) > Veil.at(row, "Trick", 0.95, 1), "leaves front to back")
	t.ok(Veil.at(row, "Trick", 2.85, n) > Veil.at(row, "Trick", 2.85, 1), "returns back to front")
end)

t.test("the Reveal starts with nothing there; every other clip leaves him whole", function()
	for i = 1, #row.order do
		t.eq(Veil.at(row, "Reveal", 0, i), 1)
		t.eq(Veil.at(row, "Reveal", 4, i), 0)
		for _, clip in { "Idle", "Walk", "Celebrate", "order" } do
			t.eq(Veil.at(row, clip, 1.6, i), 0, clip)
		end
		t.eq(Veil.at(row, nil, 1.6, i), 0)
		t.ok(not string.find(row.order[i], "Eye") and not string.find(row.order[i], "Lid") and row.order[i] ~= "Grin", "his eyes and grin stay")
	end
end)

t.test("the coat: one for each paint colour, and the nearest for any other", function()
	t.eq(#Veil.COATS, #Economy.paintColours)
	for i, c in Economy.paintColours do
		t.eq(Veil.nearest(c, Economy.paintColours), i)
	end
	t.eq(Veil.COATS[Veil.nearest(0xFFC93C, Economy.paintColours)], "Gold", "VIP's gold paint")
	t.eq(Veil.nearest(0x123456, {}), 1)
end)

------------------------------------------------------------------------ the build data
t.test("the Studio build gives each store animal the rarity it is sold as", function()
	local meta = fs.readFile("tools/studio/world/Store12/meta.json")
	for _, a in StoreAnimals do
		t.eq(string.match(meta, '"' .. a.id .. '"%s*:%s*{%s*"rarity"%s*:%s*"(%a+)"'), a.rarity, a.id)
	end
end)

return t.finish()
