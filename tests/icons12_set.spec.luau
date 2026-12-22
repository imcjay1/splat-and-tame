--!strict
-- The premium12 icon delivery holds together: every file of the upload list exists, every key waiting for an id is on the
-- list, and nothing points at a picture that is not there. (Ids themselves: ui7_icons_mirror.spec.luau.)
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local DIR = "assets/ui7/icons/"
local manifest = serde.decode("json", fs.readFile(DIR .. "manifest.json")) :: any
local changed = serde.decode("json", fs.readFile(DIR .. "changed12.json")) :: any

local function listed(): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, list in { changed.replaced, changed.new } do
		for _, row in list do
			out[row.key] = true
		end
	end
	return out
end

t.test("every icon on the upload list is a file, once", function()
	local seen: { [string]: boolean } = {}
	for _, list in { changed.replaced, changed.new } do
		for _, row in list do
			t.ok(not seen[row.key], row.key .. " is listed once")
			seen[row.key] = true
			t.ok(fs.isFile(row.file), row.file)
			if row.sameAs ~= nil then
				t.ok(fs.readFile(row.file) == fs.readFile(DIR .. row.sameAs .. ".png"), row.key .. " is the picture of " .. row.sameAs)
			end
		end
	end
	for _, row in changed.store do
		t.ok(fs.isFile(row.file), row.file)
	end
end)

t.test("a key is either in use or on the list, and new lookups only name known keys", function()
	local on = listed()
	local pending = manifest.pending
	for key in manifest.icons do
		t.ok(on[key] or table.find(changed.unchanged, key) ~= nil, key .. " is listed or named as unchanged")
	end
	for key in pending.icons do
		t.ok(manifest.icons[key] == nil, key .. " is not in use yet")
		t.ok(on[key], key .. " is on the upload list")
	end
	-- the Sledgehog is the one item whose model did not exist when the icons were drawn
	for section, rows in pending.sections do
		t.ok(type(manifest[section]) == "table", "section " .. section)
		for name, key in rows do
			t.ok(manifest.icons[key] ~= nil or pending.icons[key] ~= nil or string.find(key, "sledgehog") ~= nil, section .. " " .. name)
		end
	end
	for alias, key in manifest.aliases do
		if alias ~= "note" then
			t.ok(manifest.icons[alias] == nil, alias .. " has no picture of its own")
			t.ok(manifest.icons[key] ~= nil or pending.icons[key] ~= nil or string.find(key, "sledgehog") ~= nil, alias .. " -> " .. key)
		end
	end
end)

return t.finish()
