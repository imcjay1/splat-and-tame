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
	for _, sec in Icons7.SECTIONS do
		t.ok(type(m[sec]) == "table", "manifest has section " .. sec)
		for k, v in m[sec] do
			t.eq((Icons7 :: any)[sec][k], v, sec .. " " .. k)
			t.ok(string.find(Icons7.get(sec, k), "^rbxassetid://%d+") ~= nil, sec .. " " .. k .. " has an id")
		end
	end
	for k, v in m.store do
		t.eq(Icons7.store[k], v.assetId, "store " .. k)
	end
end)

t.test("Icons7 pass 2 lookups resolve to real ui7 art", function()
	t.eq(Icons7.key("quest", "JoinFlock"), "flock", "Golden Flock quest uses the flock icon")
	t.eq(Icons7.key("toast", "info"), "info", "info toast")
	t.eq(Icons7.key("toast", "warn"), "warning", "warn toast")
	t.eq(Icons7.key("quest", "NoSuchKind", "quests"), "quests", "fallback")
	for _, k in { "tame", "flock", "alpha", "rare", "info", "warning", "robux", "arrow_right", "shiny", "golden", "plus", "crown" } do
		t.ok(string.find(Icons7.get(k), "^rbxassetid://%d+$") ~= nil, k .. " uploaded")
	end
	-- every icon key in the manifest is a file in the folder at the shared 512 px canvas
	local m = serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json")) :: any
	for k, v in m.icons do
		t.ok(fs.isFile("assets/ui7/icons/" .. v.file), "file for " .. k)
	end
end)

return t.finish()
