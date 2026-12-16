--!strict
local t = require("./lib/t")
local BoardText = require("../src/Shared/Logic/BoardText")
t.test("board abbrev rounds like the buy card", function()
	t.eq(BoardText.abbrev(950), "950")
	t.eq(BoardText.abbrev(1050), "1.1K")
	t.eq(BoardText.abbrev(1000), "1K")
	t.eq(BoardText.abbrev(12345), "12.3K")
	t.eq(BoardText.abbrev(999950), "1M")
	t.eq(BoardText.abbrev(123456), "123K")
	t.eq(BoardText.abbrev(2500000000), "2.5B")
end)

return t.finish()
