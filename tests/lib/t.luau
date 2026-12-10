--!strict
-- Minimal test helper shared by every spec. Usage in a spec file:
--   local t = require("./lib/t")
--   t.test("name", function() t.eq(1 + 1, 2) end)
--   return t.finish()
local t = {}
local passed, failed = 0, 0
local failures: { string } = {}

function t.test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, name .. ": " .. tostring(err))
	end
end

function t.eq(a: any, b: any, msg: string?)
	if a ~= b then
		error(string.format("%sexpected %s, got %s", if msg then msg .. ": " else "", tostring(b), tostring(a)), 2)
	end
end

function t.ok(v: any, msg: string?)
	if not v then
		error(msg or "expected truthy", 2)
	end
end

function t.near(a: number, b: number, tol: number, msg: string?)
	if math.abs(a - b) > tol then
		error(string.format("%sexpected %s within %s, got %s", if msg then msg .. ": " else "", b, tol, a), 2)
	end
end

function t.finish(): { passed: number, failed: number, failures: { string } }
	local r = { passed = passed, failed = failed, failures = failures }
	passed, failed, failures = 0, 0, {}
	return r
end

return t
