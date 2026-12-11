--!strict
-- Stage hooks: AlphaSpot roaming box, FlockNest/FlockRing gather bounds, Alpha offer rule, legacy zone
-- warning rule, and the Summit badge logic (with a test double for BadgeService).
local fs = require("@lune/fs")
local t = require("./lib/t")
local StageHooks = require("../src/Server/Creatures/StageHooks")
local Zones = require("../src/Server/Creatures/Zones")
local SummitLogic = require("../src/Server/World/SummitLogic")
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Badges = require("../src/Shared/Config/Badges") :: { any }

local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

t.test("alpha radius falls back on bad attributes and clamps", function()
	t.eq(StageHooks.alphaRadius(nil), 12)
	t.eq(StageHooks.alphaRadius("x"), 12)
	t.eq(StageHooks.alphaRadius(0 / 0), 12)
	t.eq(StageHooks.alphaRadius(1), 4)
	t.eq(StageHooks.alphaRadius(500), 60)
	t.eq(StageHooks.alphaRadius(20), 20)
end)

t.test("alpha roaming box: every sampled point and corner is within Radius of the spot", function()
	local r = 20
	local side = StageHooks.alphaBoxSide(r)
	local z = Zones.make(300, 50, -120, side, 8, side, 0.7)
	local rng = seeded(7)
	for _ = 1, 500 do
		local x, _, w = Zones.sample({ z }, rng, 1)
		t.ok(math.sqrt((x - 300) ^ 2 + (w + 120) ^ 2) <= r + 1e-6, "sample outside radius")
	end
	-- a creature 150 studs away is pulled back to within the radius
	local cx, cz = Zones.clampToAny({ z }, 450, -120, 1)
	t.ok(math.sqrt((cx - 300) ^ 2 + (cz + 120) ^ 2) <= r + 1e-6)
end)

t.test("gather bounds centre on the part", function()
	local a, b, c, d = StageHooks.gatherBounds(10, -20, 12)
	t.eq(a, -2)
	t.eq(b, 22)
	t.eq(c, -32)
	t.eq(d, -8)
	t.eq(StageHooks.radius(nil, StageHooks.RING_DEFAULT_RADIUS, 6, 80), 20)
	t.eq(StageHooks.radius(200, 20, 6, 80), 80)
end)

t.test("nearest nest is picked", function()
	t.eq(StageHooks.pickNearest({}, 0, 0), nil)
	t.eq(StageHooks.pickNearest({ { x = 50, z = 0 }, { x = 5, z = 5 } }, 0, 0), 2)
end)

t.test("alpha offered on first entry, and later only until tamed", function()
	t.ok(StageHooks.alphaOffered(true, false))
	t.ok(StageHooks.alphaOffered(false, false))
	t.ok(not StageHooks.alphaOffered(false, true))
end)

t.test("legacy zone warning never fires for an island with stages", function()
	t.ok(not StageHooks.legacyZoneWarning(true, false, 9999, 60))
	t.ok(not StageHooks.legacyZoneWarning(false, true, 9999, 60))
	t.ok(not StageHooks.legacyZoneWarning(false, false, 5, 60))
	t.ok(StageHooks.legacyZoneWarning(false, false, 61, 60))
end)

t.test("summit reach is a position check on the part", function()
	t.ok(SummitLogic.reached(0, 100, 0, 8, 8, 1, 103, -1))
	t.ok(not SummitLogic.reached(0, 100, 0, 8, 8, 20, 103, 0))
	t.ok(not SummitLogic.reached(0, 100, 0, 8, 8, 0, 130, 0))
	t.ok(not SummitLogic.reached(0, 100, 0, 8, 8, 0, 90, 0))
end)

t.test("summit badge key: attribute wins, else the stage's Badge reward", function()
	t.eq(SummitLogic.badgeKey("SummitCandy", nil), "SummitCandy")
	t.eq(SummitLogic.badgeKey(nil, Stages[20]), "SummitMeadow")
	t.eq(SummitLogic.badgeKey(nil, Stages[1]), nil)
end)

local function double(hasIt: boolean, awardOk: boolean)
	local calls = { award = 0, has = 0 }
	local logs: { string } = {}
	local byId: { [string]: any } = { Real = { id = "Real", robloxId = 777 }, NoId = { id = "NoId", robloxId = 0 } }
	local deps: SummitLogic.Deps = {
		badgeById = byId,
		hasBadge = function() calls.has += 1; return hasIt end,
		awardBadge = function() calls.award += 1; return awardOk end,
		log = function(m) table.insert(logs, m) end,
	}
	return deps, calls, logs
end

t.test("summit awards once per player per session", function()
	local deps, calls, logs = double(false, true)
	local awarded = {}
	t.eq(SummitLogic.award(awarded, 1, "Real", deps), "Awarded")
	t.eq(SummitLogic.award(awarded, 1, "Real", deps), "Already")
	t.eq(calls.award, 1)
	t.eq(SummitLogic.award(awarded, 2, "Real", deps), "Awarded")
	t.eq(calls.award, 2)
	t.ok(#logs >= 2)
end)

t.test("summit skips badges without a Roblox id and unknown keys, and owned badges", function()
	local deps, calls = double(false, true)
	t.eq(SummitLogic.award({}, 1, "NoId", deps), "NoId")
	t.eq(SummitLogic.award({}, 1, "Nope", deps), "Unknown")
	t.eq(calls.award, 0)
	local owned, ownedCalls = double(true, true)
	t.eq(SummitLogic.award({}, 1, "Real", owned), "Already")
	t.eq(ownedCalls.award, 0)
	local failing = double(false, false)
	t.eq(SummitLogic.award({}, 1, "Real", failing), "Failed")
end)

t.test("every island Summit badge key exists in Config Badges", function()
	local ids: { [string]: boolean } = {}
	for _, b in Badges do
		ids[b.id] = true
	end
	local n = 0
	for _, s in Stages do
		local key = SummitLogic.badgeKey(nil, s)
		if key then
			n += 1
			t.ok(ids[key], key)
		end
	end
	t.eq(n, 4)
end)

t.test("CreatureService no longer reads the Alpha tame flag from data or pcalls markAlphaTamed", function()
	local src = fs.readFile("src/Server/Creatures/CreatureService.luau")
	t.ok(not src:find("alphasTamed", 1, true))
	t.ok(src:find("DataService.isAlphaTamed", 1, true) ~= nil)
	t.ok(src:find("DataService.markAlphaTamed", 1, true) ~= nil)
	t.ok(src:find("World.Tags.AlphaSpot", 1, true) ~= nil)
	t.ok(src:find("World.Tags.FlockNest", 1, true) ~= nil)
end)

return t.finish()
