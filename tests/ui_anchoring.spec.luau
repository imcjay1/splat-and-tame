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

return t.finish()
