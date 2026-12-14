--!strict
-- Icons7.luau must mirror assets/ui7/icons/manifest.json (regenerate with python3 tools/ui7/gen_icons7.py).
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Icons7 = require("../src/Shared/Ui/Icons7")

t.test("Icons7 mirrors the ui7 icon manifest", function()
	local m = serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json")) :: any
	for k, v in m.icons do
		t.eq(Icons7.ids[k], v.assetId or "", "icon " .. k)
	end
	for _, sec in { "hud", "stat", "branch", "node", "product" } do
		for k, v in m[sec] do
			t.eq((Icons7 :: any)[sec][k], v, sec .. " " .. k)
			t.ok(string.find(Icons7.get(sec, k), "^rbxassetid://%d+") ~= nil, sec .. " " .. k .. " has an id")
		end
	end
	for k, v in m.store do
		t.eq(Icons7.store[k], v.assetId, "store " .. k)
	end
end)

return t.finish()
