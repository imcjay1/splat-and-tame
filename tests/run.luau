--!strict
-- Runs every tests/*.spec.luau. From the repo root: lune run tests/run.luau
local fs = require("@lune/fs")
local process = require("@lune/process")

-- Lune 0.10.4's JIT crashes (exit 139, no message) on eggs12_motion.spec, so the suite runs itself again with it off.
if process.env.LUNE_LUAU_JIT ~= "false" then
	local env = table.clone(process.env :: any)
	env.LUNE_LUAU_JIT = "false"
	local r = process.exec("lune", { "run", "tests/run.luau" }, { env = env, stdio = "forward" })
	process.exit(r.code)
end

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
