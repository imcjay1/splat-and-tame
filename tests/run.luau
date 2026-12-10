--!strict
-- Runs every tests/*.spec.luau. From the repo root: lune run tests/run.luau
local fs = require("@lune/fs")
local process = require("@lune/process")

local total, bad = 0, 0
local files = fs.readDir("tests")
table.sort(files)
for _, name in files do
	if string.match(name, "%.spec%.luau$") then
		local spec = string.gsub(name, "%.luau$", "")
		local r = require("./" .. spec) :: any
		total += r.passed + r.failed
		bad += r.failed
		print(string.format("%-28s %3d passed  %d failed", name, r.passed, r.failed))
		for _, f in r.failures do
			print("    FAIL " .. f)
		end
	end
end
print(string.format("TOTAL %d tests, %d failed", total, bad))
process.exit(if bad > 0 then 1 else 0)
