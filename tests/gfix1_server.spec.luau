--!strict
-- Gameplay fix round 1, server side: duplicate Notify, buy radii, stage activity, Auto Tag limits, DevHooks passes.
local fs = require("@lune/fs")
local t = require("./lib/t")
local World = require("../src/Shared/Contracts/World")
local Activity = require("../src/Server/Creatures/StageActivity")
local Auto = require("../src/Server/Creatures/AutoTagLogic")

local function read(path: string): string
	return fs.readFile(path)
end

local function srcFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			srcFiles(p, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, p)
		end
	end
end

-- 1. Duplicate Notify -------------------------------------------------------------------------------------------
t.test("ChestFound and StageFirstEntry are sent only by Engine", function()
	local files: { string } = {}
	srcFiles("src/Server", files)
	for _, f in files do
		if f ~= "src/Server/Data/Engine.luau" then
			local s = read(f)
			for _, key in { "ChestFound", "StageFirstEntry" } do
				t.ok(not string.find(s, 'Net.fire("Notify", [%w_]+, "' .. key .. '"'), f .. " fires " .. key)
			end
		end
	end
end)

t.test("Engine still sends both with the fields the client reads", function()
	local s = read("src/Server/Data/Engine.luau")
	t.ok(string.find(s, 'notify(s, "ChestFound", { stageId = stageId, coins = coins })', 1, true) ~= nil)
	t.ok(string.find(s, 'notify(s, "StageFirstEntry", { stageId = stageId })', 1, true) ~= nil)
end)

-- 2. Stand radius ------------------------------------------------------------------------------------------------
t.test("stand buy radius is under the 12 stud stand spacing and shared by server and client", function()
	t.ok(World.StandBuyRadius <= 10 and World.StandBuyRadius >= 8, "about 9 studs")
	t.ok(string.find(read("src/Server/Data/Handlers.luau"), "STAND_RANGE = World.StandBuyRadius", 1, true) ~= nil)
	t.ok(string.find(read("src/Client/UI/Stands.luau"), "Anchoring.promptSpec(cf.Position, size, Deps.World.StandBuyRadius)", 1, true) ~= nil)
end)

-- 7. BuyEgg proximity -------------------------------------------------------------------------------------------
t.test("BuyEgg checks distance to the EggStand before touching the Engine", function()
	local s = read("src/Server/Data/Handlers.luau")
	local at = string.find(s, 'Net.onInvoke("BuyEgg"', 1, true)
	t.ok(at ~= nil)
	local body = string.sub(s, at :: number, (at :: number) + 300)
	local check = string.find(body, "nearEggStand(player, slot)", 1, true)
	local buy = string.find(body, "E.buyEgg", 1, true)
	t.ok(check ~= nil and (buy == nil or check < buy), "check comes first")
	t.ok(World.EggStandBuyRadius > 0)
end)

-- 3. Stage activity ----------------------------------------------------------------------------------------------
t.test("spawning only near the stage zone, with a short grace", function()
	t.ok(Activity.NEAR_STUDS <= 16, "no more 64 stud halo")
	t.ok(Activity.GRACE_SECONDS <= 15)
	t.eq(Activity.DESPAWN_SECONDS, 60)
	local s = Activity.new()
	Activity.update(s, { A = true }, 0, Activity.GRACE_SECONDS)
	t.ok(Activity.isActive(s, "A"))
	Activity.update(s, {}, 5, Activity.GRACE_SECONDS)
	t.ok(Activity.isActive(s, "A"), "still active inside the grace")
	Activity.update(s, {}, 11, Activity.GRACE_SECONDS)
	t.ok(not Activity.isActive(s, "A"), "paused after the grace")
end)

t.test("wild creatures on an empty stage go after 60 s, not before", function()
	local s = Activity.new()
	Activity.trackEmpty(s, { Here = true }, { "Here", "Far" }, 100)
	t.ok(not Activity.shouldDespawn(s, "Here", 0, false, false, 1000, 60), "occupied stage is safe")
	t.ok(not Activity.shouldDespawn(s, "Far", 0, false, false, 159, 60), "59 s")
	t.ok(Activity.shouldDespawn(s, "Far", 0, false, false, 160, 60), "60 s")
	-- the clock does not restart on later ticks
	Activity.trackEmpty(s, { Here = true }, { "Here", "Far" }, 150)
	t.ok(Activity.shouldDespawn(s, "Far", 0, false, false, 160, 60))
	-- a player returns: the clock clears
	Activity.trackEmpty(s, { Far = true }, { "Far" }, 170)
	t.ok(not Activity.shouldDespawn(s, "Far", 0, false, false, 400, 60))
end)

t.test("Alphas and flock go with the stage; lures, first tames and tamed ones stay", function()
	local s = Activity.new()
	Activity.trackEmpty(s, {}, { "S" }, 0)
	t.ok(Activity.shouldDespawn(s, "S", 77, true, false, 61, 60), "Alpha is reserved but belongs to the stage")
	t.ok(Activity.shouldDespawn(s, "S", 0, false, false, 61, 60), "ambient or flock")
	t.ok(not Activity.shouldDespawn(s, "S", 77, false, false, 61, 60), "lure or first tame follows its player")
	t.ok(not Activity.shouldDespawn(s, "S", 0, false, true, 61, 60), "tamed")
	t.ok(not Activity.shouldDespawn(s, nil, 0, false, false, 61, 60), "no home stage")
end)

-- 4. Auto Tag ------------------------------------------------------------------------------------------------------
t.test("Auto Tag skips Alphas and Golden Flock", function()
	t.ok(Auto.eligible(false, false))
	t.ok(not Auto.eligible(true, false))
	t.ok(not Auto.eligible(false, true))
	t.ok(not Auto.eligible(true, true))
end)

-- robux12 changed 3.5 s to "half the blaster's fire rate, at least 1 s" on purpose (tests/creatures_autotag)
t.test("Auto Tag never fires faster than half the blaster's own rate", function()
	t.ok(Auto.MIN_INTERVAL >= 1)
	t.ok(Auto.intervalReady(nil, 0, 0.5))
	t.ok(not Auto.intervalReady(10, 10.9, 0.5))
	t.ok(Auto.intervalReady(10, 11, 0.5))
	local src = read("src/Server/Creatures/CreatureService.luau")
	t.ok(string.find(src, "AutoTagLogic.eligible(l.alpha, l.isFlock)", 1, true) ~= nil, "wired into the candidate list")
	t.ok(string.find(src, "AutoTagLogic.intervalReady(lastAutoShot[p], now, ShotMath.intervalFor(", 1, true) ~= nil, "wired into the shot gate")
end)

-- 8. DevHooks passes -----------------------------------------------------------------------------------------------
t.test("DevHooks passes is Studio only and documented", function()
	local s = read("src/Server/Data/DevCommands.luau")
	t.ok(string.find(s, 'action == "passes"', 1, true) ~= nil)
	local at = string.find(s, 'action == "passes"', 1, true) :: number
	t.ok(string.find(string.sub(s, at, at + 300), "IsStudio", 1, true) ~= nil, "guarded inside the action")
	local agents = read("AGENTS.md")
	t.ok(string.find(agents, "`passes`", 1, true) ~= nil and string.find(agents, "none", 1, true) ~= nil)
end)

return t.finish()
