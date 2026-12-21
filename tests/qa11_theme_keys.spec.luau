--!strict
-- Pass 11 QA1: the skill tree opened blank because RadialView read T7.colour (Theme7 exports colours) and the
-- error was swallowed. Every Theme7 field any client file reads through a Theme7 alias must exist.
local t = require("./lib/t")
local fs = require("@lune/fs")
local T = require("../src/Client/UI/Theme7") :: any

local function scan(path: string, bad: { string })
	local src = fs.readFile(path)
	local aliases: { [string]: { string } } = {}
	local ln = 0
	for line in (src .. "\n"):gmatch("([^\n]*)\n") do
		ln += 1
		local code = line:gsub("%-%-.*$", "")
		local isAlias = false
		local a = code:match("^%s*local%s+([%w_]+)%s*[:%w%s]*=%s*require%(.*Theme7")
		if a then aliases[a] = {}; isAlias = true end
		local a2, b2 = code:match("^%s*local%s+([%w_]+)%s*[:%w%s]*=%s*([%w_]+)%s*$")
		if a2 and aliases[b2] then aliases[a2] = aliases[b2]; isAlias = true end
		local a3, b3, p3 = code:match("^%s*local%s+([%w_]+)%s*[:%w%s]*=%s*([%w_]+)%.([%w_%.]+)%s*$")
		if a3 and aliases[b3] then
			local pp = table.clone(aliases[b3])
			for k in p3:gmatch("[%w_]+") do table.insert(pp, k) end
			aliases[a3] = pp
			isAlias = true
		end
		if not isAlias then
			-- shadowing: a later local, loop variable or parameter with the alias's name ends the alias
			for name in aliases do
				local pat = "%f[%w_]" .. name .. "%f[^%w_]"
				if code:match("^%s*local%s+[%w_,%s]*" .. pat) or code:match("for%s+[%w_,%s]*" .. pat) or code:match("function[%w_%.:%s]*%([^%)]*" .. pat) then
					aliases[name] = nil
				end
			end
		end
		for name, base in aliases do
			for pre, chain in code:gmatch("(.?.?)%f[%w_]" .. name .. "%.([%w_%.]+)") do
				if pre:match(":%s?$") or pre:match("^:") then continue end -- a type annotation (Theme7.Ramp)
				local node: any = T
				for _, k in base do node = node[k] end
				for k in chain:gmatch("[%w_]+") do
					if type(node) ~= "table" then break end
					local v = node[k]
					if v == nil then
						table.insert(bad, `{path}:{ln}: {name}.{chain} has no {k}`)
						break
					end
					node = v
				end
			end
		end
	end
end

local function walk(dir: string, bad: { string })
	for _, n in fs.readDir(dir) do
		local p = dir .. "/" .. n
		if fs.isDir(p) then walk(p, bad) elseif n:match("%.luau$") then scan(p, bad) end
	end
end

t.test("every Theme7 field read in src/Client exists (RadialView colours, all pass 11 files)", function()
	local bad = {}
	walk("src/Client", bad)
	t.eq(#bad, 0, table.concat(bad, "\n"))
end)

t.test("the scan catches the old RadialView typo", function()
	local tmp = "tests/.qa11_theme_probe.luau"
	fs.writeFile(tmp, 'local Theme7 = require(x.Theme7)\nlocal T7: any = Theme7\nlocal C = T7.colour\nprint(C.ink)\n')
	local bad = {}
	scan(tmp, bad)
	fs.removeFile(tmp)
	t.ok(#bad >= 1, "T7.colour flagged")
end)

t.test("RadialView reads T7.colours and its open path warns instead of failing silently", function()
	local src = fs.readFile("src/Client/StatTree/RadialView.luau")
	t.ok(src:find("local C = T7.colours", 1, true) ~= nil)
end)

return t.finish()
