--!strict
-- The living card backgrounds (CardFxSpec) and the collectible card of a big reveal (UnlockCardSpec).
local t = require("./lib/t")
local Card = require("../src/Client/UI/UnlockCardSpec")
local Fx = require("../src/Client/UI/CardFxSpec")
local Rarities = require("../src/Shared/Config/Rarities")

t.test("every rarity has a look, and each is at least as alive as the one below", function()
	local prev = -1
	for _, r in Rarities do
		local l = Fx.look(r.id)
		t.eq(l.rank, r.rank, r.id)
		local alive = l.motes + l.twinkles + l.blobs * 2 + #l.rays * 3 + (if l.rim then 4 else 0) + (if l.sky then 8 else 0) + (if l.sheen > 0 then 1 else 0)
		t.ok(alive > prev, r.id)
		prev = alive
	end
	t.eq(Fx.look("Common").sheen, 0, "a Common is still")
	t.eq(Fx.look("nonsense").rank, 1)
end)

t.test("the cap moves the rarest first", function()
	local go = Fx.pick({ { id = 1, rank = 3 }, { id = 2, rank = 7 }, { id = 3, rank = 5 }, { id = 4, rank = 5 } }, 2)
	t.eq(go[2], true)
	t.eq(go[3], true)
	t.eq(go[1], nil)
	t.eq(go[4], nil)
	t.ok(Fx.cap("phone") < Fx.cap("desktop"))
end)

t.test("sparks stay on the card; the sheen crosses once a period", function()
	for i = 1, 12 do
		for s = 0, 60 do
			local x, y, a = Fx.mote(s * 0.37, 5, i)
			t.ok(x > 0 and x < 1 and y > -0.05 and y < 1.05 and a >= 0 and a <= 1)
			local k = Fx.twinkle(s * 0.37, i)
			t.ok(k >= 0 and k <= 1)
		end
	end
	local on = 0
	for s = 0, 399 do
		if Fx.sheenAt(s / 100, 4, 0.3) then
			on += 1
		end
	end
	t.near(on / 100, Fx.SHEEN_TIME, 0.03)
	t.eq(Fx.sheenAt(1, 0, 0), nil)
end)

t.test("the card never jumps, faces front when it lands and ends small", function()
	for rank = 5, 7 do
		for _, reduced in { false, true } do
			local p = Card.plan(rank, reduced)
			local prev = Card.sample(p, 0, reduced)
			local dt = 1 / 240
			for i = 1, math.floor(p.total / dt) do
				local c = Card.sample(p, i * dt, reduced)
				t.ok(math.abs(c.scale - prev.scale) < 0.06 and math.abs(c.x - prev.x) < 0.06 and math.abs(c.y - prev.y) < 0.06, "rank " .. rank .. " at " .. i * dt)
				t.ok(math.abs(c.tilt - prev.tilt) < 1.5)
				prev = c
			end
			t.near(math.cos(Card.sample(p, p.enter, reduced).turn), 1, 1e-9)
			t.ok(p.hold >= 1, "time to read it")
			t.ok(Card.sample(p, p.total, reduced).done)
		end
	end
	t.ok(Card.plan(7, false).total > Card.plan(5, false).total)
end)

t.test("the card fits every screen with its plates", function()
	for _, s in { { 390, 844 }, { 844, 390 }, { 820, 1180 }, { 1280, 720 } } do
		local w, h = Card.size(s[1], s[2])
		t.ok(w <= s[1] * 0.8 and h * 0.5 + 45 <= s[2] * 0.5, s[1] .. "x" .. s[2])
	end
end)

return t.finish()
