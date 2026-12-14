--!strict
-- No flat glyph sources in player-facing code: every icon key written in src/Client is a ui7 Runway icon
-- (assets/ui7/icons/manifest.json), there is no font glyph used as an icon, and no built-in rbxasset texture other
-- than particle sprites. Owner ruling (14 Dec 2026): every icon is generated art in the ui7 style.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local manifest = serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json")) :: any

-- Non-icon images that are fine to name by key: soft glows, frames and tiles (not glyphs).
local NOT_ICONS = {
	glow_soft = true, glow_ring = true, rays_12 = true, vignette = true, stripes_tile = true, shadow_soft_9s = true,
	ui7_burst = true, ui7_teeth = true, ui7_dots = true, sparkle_4pt = true,
}

local function luauFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			luauFiles(p, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, p)
		end
	end
end

local files: { string } = {}
luauFiles("src/Client", files)
table.sort(files)

-- The fallback machinery itself names the old glyphs; it is never a source of a key.
local SKIP = { ["src/Client/UI/Assets.luau"] = true, ["src/Client/UI/IconShapes.luau"] = true }

local PATTERNS = {
	'Ui%.icon%(%s*"([%w_]+)"',
	'Blocks7%.icon%(%s*"([%w_]+)"',
	'Paint%.icon%([^,]+,%s*"([%w_]+)"',
	'[%s{,]icon%s*=%s*"([%w_]+)"',
	'[%s{,]icon%s*=%s*if [^"]-then "([%w_]+)"',
	'icon%s*=%s*if [^"]-then "[%w_]+" else "([%w_]+)"',
	'Assets%.get%("([%w_]+)"%)',
	'Assets%.has%("([%w_]+)"%)',
	'flyTo%(.-"([%w_]+)"',
	'flyTo%(.-else "([%w_]+)"',
	'flyFrom%(.-"([%w_]+)"',
	'flyFrom%(.-else "([%w_]+)"',
}

t.test("every icon key in src/Client is a ui7 icon", function()
	local bad: { string } = {}
	for _, f in files do
		if not SKIP[f] then
			local n = 0
			for line in string.gmatch(fs.readFile(f) .. "\n", "([^\n]*)\n") do
				n += 1
				if not string.match(line, "^%s*%-%-") then
					for _, pat in PATTERNS do
						for key in string.gmatch(line, pat) do
							local compared = string.find(line, '== "' .. key .. '"', 1, true) ~= nil -- a value test, not a key
							if manifest.icons[key] == nil and not NOT_ICONS[key] and not compared then
								table.insert(bad, f .. ":" .. n .. " " .. key)
							end
						end
					end
				end
			end
		end
	end
	t.eq(#bad, 0, "flat glyph keys: " .. table.concat(bad, ", "))
end)

t.test("no font glyphs or built-in textures used as icons", function()
	local bad: { string } = {}
	for _, f in files do
		local src = fs.readFile(f)
		if string.find(src, "utf8%.char%(%s*0x[Ee]0") then
			table.insert(bad, f .. " private-use font glyph")
		end
		for path in string.gmatch(src, 'rbxasset://textures/([%w_/%.]+)') do
			if string.sub(path, 1, 10) ~= "particles/" then
				table.insert(bad, f .. " rbxasset://textures/" .. path)
			end
		end
	end
	t.eq(#bad, 0, table.concat(bad, ", "))
end)

t.test("the guard sees the cases it exists for", function()
	t.ok(string.match('Ui.icon("flock", 22)', PATTERNS[1]) == "flock")
	t.ok(string.match(' icon = "heart",', PATTERNS[4]) == "heart")
	t.ok(manifest.icons.flock ~= nil and manifest.icons.info ~= nil and manifest.icons.robux ~= nil)
end)

return t.finish()
