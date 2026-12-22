--!strict
-- Runtime files cannot load in Lune, but they must compile; pure modules must stay pure.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local t = require("./lib/t")

for _, dir in { "src/Server/Commerce", "src/Server/Analytics", "src/Client/UI/Store" } do
	for _, name in fs.readDir(dir) do
		if string.match(name, "%.luau$") then
			t.test("compiles and is strict: " .. dir .. "/" .. name, function()
				local source = fs.readFile(dir .. "/" .. name)
				luau.compile(source)
				t.ok(string.sub(source, 1, 9) == "--!strict")
			end)
		end
	end
end

local FORBIDDEN = { "require%(", "game:", "game%.", "workspace", "task%.", "Instance%.", "Enum%.", "script%." }
for _, file in {
	"src/Server/Analytics/AnalyticsLogic.luau",
	"src/Server/Commerce/ReceiptLogic.luau",
	"src/Server/Commerce/LuckTime.luau",
	"src/Server/Commerce/OfferLogic.luau",
	"src/Server/Commerce/StuckLogic.luau",
	-- robux12
	"src/Server/Commerce/PassLogic.luau",
	"src/Server/Commerce/ServerBoostLogic.luau",
	"src/Server/Data/StoreRules.luau",
	"src/Shared/Logic/StoreView.luau",
	"src/Shared/Logic/StorePod.luau",
	"src/Shared/Logic/StoreHaul.luau",
	"src/Client/UI/Store/StoreModel.luau",
	"src/Client/UI/Store/StoreCopy.luau",
} do
	t.test("pure module has no requires or Roblox globals: " .. file, function()
		local source = fs.readFile(file)
		for _, line in string.split(source, "\n") do
			local code = string.gsub(line, "%-%-.*$", "")
			for _, pat in FORBIDDEN do
				t.ok(not string.find(code, pat), file .. " uses " .. pat .. ": " .. line)
			end
		end
	end)
end

-- One entry script per role, and no ModuleScript may share its name (Rojo would collide).
t.test("entry script name does not collide with a module", function()
	local names: { [string]: boolean } = {}
	for _, name in fs.readDir("src/Server/Commerce") do
		local base = string.gsub(string.gsub(name, "%.server%.luau$", ""), "%.luau$", "")
		t.ok(not names[base], "duplicate script name " .. base)
		names[base] = true
	end
end)

return t.finish()
