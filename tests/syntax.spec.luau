--!strict
-- Compiles every .luau file under src/ so syntax errors are caught without Studio.
local t = require("./lib/t")
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function walk(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
end

local files = {}
walk("src", files)
table.sort(files)
for _, path in files do
	t.test("compiles " .. path, function()
		luau.compile(fs.readFile(path))
	end)
end

return t.finish()
