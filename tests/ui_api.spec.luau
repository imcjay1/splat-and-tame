--!strict
-- Every `Alias.fn(` call in src/Client/UI where Alias is a required UI module must name something that module
-- defines. A missing Motion.press once broke the HUD in Studio and no other test noticed (syntax tests only compile).
local t = require("./lib/t")
local fs = require("@lune/fs")

local ROOT = "src/Client/UI"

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

local files: { string } = {}
walk(ROOT, files)
table.sort(files)

-- module file stem -> set of defined names (nil when the module is not a `local X = {}` ... `return X` table)
local function stem(path: string): string
	local s = string.match(path, "([^/]+)%.luau$") :: string
	if s == "init" then
		s = string.match(path, "([^/]+)/init%.luau$") :: string
	end
	return s
end

local defs: { [string]: { [string]: boolean } } = {}
for _, path in files do
	local src = fs.readFile(path)
	local var = string.match(src, "\nreturn ([%a_][%w_]*)%s*$")
	if var then
		local set: { [string]: boolean } = {}
		for name in string.gmatch(src, "function " .. var .. "[%.:]([%w_]+)") do
			set[name] = true
		end
		for name in string.gmatch(src, "\n" .. var .. "%.([%w_]+)%s*=") do
			set[name] = true
		end
		-- table-constructor members: `Mod.group = { a = ..., b = ... }` are data, not calls: only functions are checked
		defs[stem(path)] = set
	end
end

t.test("every Module.fn( call into a UI module exists", function()
	local checked = 0
	for _, path in files do
		local src = fs.readFile(path)
		local alias: { [string]: string } = {}
		for var, mod in string.gmatch(src, "local ([%a_][%w_]*)%s*:?%s*[%w_]*%s*=%s*require%([^\n]-%.([%w_]+)%)") do
			alias[var] = mod
		end
		for var, name in string.gmatch(src, "\n[^\n%-]*[^%w_%.]([%a_][%w_]*)%.([%a_][%w_]*)%(") do
			local mod = alias[var]
			local set = if mod then defs[mod] else nil
			if set and defs[mod] then
				checked += 1
				-- a field that holds data (Theme.colours.x) never appears before `(`; function fields must be defined
				t.ok(set[name] == true, path .. ": " .. var .. "." .. name .. "( is not defined in " .. (mod :: string))
			end
		end
	end
	t.ok(checked > 100, "the check actually looked at calls (" .. checked .. ")")
end)

t.test("the Motion and Ui entry points other builders rely on still exist", function()
	local m = defs.Motion
	for _, n in { "pop", "punch", "breathe", "shine", "rays", "countTo", "loop", "shake", "floatText", "flash", "confetti", "tween", "cancelAll", "scaleOf", "press", "badge", "closeInstant",
		-- pass 4 (docs/ui_motion_api.md): wave 2 builders code against these
		"spring", "popIn", "entrance", "swap", "squash", "isSquashing", "flyTo", "flyFrom", "flyFromWorld", "effects", "stagger", "open", "close" } do
		t.ok(m[n] == true, "Motion." .. n)
	end
	local u = defs.UiKit
	for _, n in { "surface", "button", "text", "icon", "prompt", "fitLine", "slice", "badge", "chip", "progress" } do
		t.ok(u[n] == true, "Ui." .. n)
	end
end)

t.test("pass 4 modules keep the entry points the wave 2 builders were given", function()
	local want: { [string]: { string } } = {
		Locks = { "bind", "guard", "set", "setResolver", "refresh", "isLocked", "onChanged", "text" },
		Notify = { "toast", "text", "popup", "cancelPopup", "side", "offlineEarnings", "levelUp", "pending", "init", "applyLayout" },
		Panels = { "open", "close", "setTab", "current", "isOpen" },
		Toasts = { "show", "showText", "showCollect", "showCode", "setPaused", "setPanelOpen" },
	}
	for mod, list in want do
		for _, n in list do
			t.ok(defs[mod] ~= nil and defs[mod][n] == true, mod .. "." .. n)
		end
	end
end)

return t.finish()
