--!strict
-- Dumps PetsUi/PageLayout at phone (844 x 390) and PC (1280 x 720) for tools/ui7/pets_one_mock.py.
-- Usage (repo root): lune run tools/ui7/pets_one_layout.luau OUT.json
local T = require("../../src/Client/UI/Theme7")
local K = require("../../src/Client/UI/Kit7")
local L = require("../../src/Client/UI/Layout")
local PL = require("../../src/Client/UI/PetsUi/PageLayout")
local serde = require("@lune/serde")
local fs = require("@lune/fs")
local process = require("@lune/process")
K.use(T)
local out = {}
for name, v in { pc = { 1280, 720, false }, phone = { 844, 390, true } } do
	local info = L.compute(v[1], v[2], v[3], { top = 58, left = 0, bottom = 0, right = 0 })
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true) -- Pets: the large window
	local b = K.bands(s, false, false, 0)
	local p = PL.page(b.contentW, b.contentH, info.form, info.minTouch, 12, 4, T.edge.button, T.edge.card)
	local cells = {}
	for i = 1, 12 do
		cells[i] = PL.cell(p.grid, i)
	end
	out[name] = {
		screen = { w = v[1], h = v[2] }, form = info.form, shell = s, bands = b, page = p, cells = cells,
		tile = PL.tile(p.grid.cellW, p.grid.cellH, T.edge.card), upgradeY = PL.upgradeY(p, T.edge.card),
		violations = PL.violations(PL.tree(p, T.edge.button, T.edge.card, 11), PL.GAP),
	}
end
fs.writeFile(process.args[1] or "pets_one_layout.json", serde.encode("json", out, true))
