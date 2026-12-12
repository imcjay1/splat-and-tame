--!strict
local t = require("./lib/t")
local A = require("../src/Client/UI/Anchoring")

t.test("anchorReady rejects the empty box a not-yet-streamed model reports", function()
	t.eq(A.anchorReady({ X = 0, Y = 0, Z = 0 }), false)
	t.eq(A.anchorReady(nil), false)
	t.eq(A.anchorReady({ X = 0 / 0, Y = 4, Z = 4 }), false)
	t.eq(A.anchorReady({ X = 0.01, Y = 0.01, Z = 0.01 }), false)
end)

t.test("anchorReady accepts real bounds, including thin ones", function()
	t.eq(A.anchorReady({ X = 6, Y = 4, Z = 6 }), true)
	t.eq(A.anchorReady({ X = 6, Y = 0.2, Z = 0.2 }), true) -- a flat sign is still real
end)

t.test("hasParts waits for every known part name", function()
	t.eq(A.hasParts({}, { "Base", "Sign" }), false)
	t.eq(A.hasParts({ Base = true }, { "Base", "Sign" }), false)
	t.eq(A.hasParts({ Base = true, Sign = true }, { "Base", "Sign" }), true)
	t.eq(A.hasParts({}, {}), true)
	t.eq(A.hasParts({ Pad = true }, { "Pad" }), true)
end)

t.test("our own anchors are excluded from bounds", function()
	t.eq(A.isAnchorName("StandAnchor"), true)
	t.eq(A.isAnchorName("InteractAnchor"), true)
	t.eq(A.isAnchorName("Base"), false)
end)

t.test("prompt spec: chest-height anchor over the centre, reach = server radius + the smaller half-extent", function()
	-- a 12 tall stand whose box centre is at y 5.75 stood on y -0.25
	local at, reach = A.promptSpec({ X = 10, Y = 5.75, Z = -4 }, { X = 8, Y = 12, Z = 6 }, 9)
	t.eq(at.x, 10); t.eq(at.z, -4)
	t.near(at.y, 5.75 - 6 + 3, 1e-9) -- ground + 3, not the box centre
	t.eq(reach, 12)
	-- a player on the edge of the server's 9 stud rule is inside the prompt's reach
	local _, wide = A.promptSpec({ X = 0, Y = 6, Z = 0 }, { X = 5, Y = 12, Z = 20 }, 9)
	t.eq(wide, 11.5)
	t.eq(A.isAnchorName("PromptAnchor"), true)
end)

return t.finish()
