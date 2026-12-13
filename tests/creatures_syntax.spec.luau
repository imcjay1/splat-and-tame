--!strict
-- The Roblox-only runtime files cannot be loaded in Lune (no game, no Instance), but they can be
-- compiled: this catches syntax errors, unbalanced blocks and bad operators before Studio does.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local t = require("./lib/t")

for _, dir in { "src/Server/Creatures", "src/Client/Blaster", "src/Client/Ambient" } do
	if not fs.isDir(dir) then
		continue
	end
	for _, name in fs.readDir(dir) do
		if string.match(name, "%.luau$") then
			t.test("compiles: " .. dir .. "/" .. name, function()
				local source = fs.readFile(dir .. "/" .. name)
				luau.compile(source)
				t.ok(string.sub(source, 1, 9) == "--!strict", "starts with --!strict")
			end)
		end
	end
end

-- Pure modules must stay pure: no requires, no Roblox globals (AGENTS.md code rules).
for _, file in {
	"src/Server/Creatures/Zones.luau",
	"src/Server/Creatures/ShotMath.luau",
	"src/Server/Creatures/Steering.luau",
	"src/Server/Creatures/FlockClock.luau",
	"src/Server/Creatures/TameLogic.luau",
	"src/Server/Creatures/SpawnLogic.luau",
	"src/Server/Creatures/MotionLogic.luau",
	"src/Server/Creatures/PathLogic.luau",
	"src/Server/Creatures/Placement.luau",
	"src/Server/Creatures/PenFootprint.luau",
	"src/Server/Creatures/AutoTagLogic.luau",
	"src/Server/Creatures/StageRolls.luau",
	"src/Server/Creatures/ArtReady.luau",
	"src/Server/Creatures/AlphaLogic.luau",
	"src/Server/Creatures/StageActivity.luau",
	"src/Client/Blaster/AimAssist.luau",
	"src/Server/Creatures/CombatMath.luau",
	"src/Server/Creatures/EvasionLogic.luau",
	"src/Client/Blaster/FeelMath.luau",
	"src/Shared/Config/Combat.luau",
	"src/Client/Blaster/Smoothing.luau",
	"src/Client/Blaster/FxMath.luau",
	"src/Client/Blaster/SfxLogic.luau",
	"src/Client/Blaster/MeterMath.luau",
	"src/Client/Blaster/GoldMath.luau",
	"src/Client/Blaster/VfxMath.luau",
	"src/Client/Ambient/AmbientModel.luau",
} do
	t.test("pure: " .. file, function()
		local source = fs.readFile(file)
		t.ok(not string.find(source, "require%("), "no require")
		t.ok(not string.find(source, "game:"), "no game")
		t.ok(not string.find(source, "Instance%.new"), "no Instance")
	end)
end

return t.finish()
