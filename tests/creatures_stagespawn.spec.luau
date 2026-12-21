--!strict
-- Pure parts of per-stage spawning: roll tables, the pending-art filter, Alphas, stage activity,
-- the flock plan, toughness, Reach range and the first-tame starter.
local fs = require("@lune/fs")
local t = require("./lib/t")
local StageRolls = require("../src/Server/Creatures/StageRolls")
local ArtReady = require("../src/Server/Creatures/ArtReady")
local AlphaLogic = require("../src/Server/Creatures/AlphaLogic")
local StageActivity = require("../src/Server/Creatures/StageActivity")
local SpawnLogic = require("../src/Server/Creatures/SpawnLogic")
local ShotMath = require("../src/Server/Creatures/ShotMath")
local TameLogic = require("../src/Server/Creatures/TameLogic")
local AimAssist = require("../src/Client/Blaster/AimAssist")
local Stages = require("../src/Shared/Config/Stages") :: { any }
local Creatures = require("../src/Shared/Config/Creatures") :: { any }
local Rarities = require("../src/Shared/Config/Rarities") :: { any }
local Economy = require("../src/Shared/Config/Economy") :: any
-- Fixed fixture for the art-filter tests: these species are treated as "model not built yet" here, whatever
-- tests/lib/pending_art says today (that list empties as art lands, which must not break the filter tests).
local pending: { [string]: boolean } = {
	Hopsprout = true, Pebblit = true, Burrowpup = true, Mossloth = true, Bloomtrunk = true,
	Jellybob = true, Mallowseal = true, Swirlpus = true, Sugarsphinx = true,
	Glintpip = true, Spiralshell = true, Lanternfin = true, Geodeback = true,
	Zapwing = true, Rumblecrab = true, Gustfin = true, Thunderback = true,
}

local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

local byId: { [string]: any } = {}
for _, c in Creatures do
	byId[c.id] = c
end
local rank: { [string]: number } = {}
for _, r in Rarities do
	rank[r.id] = r.rank
end

-- every model key present, minus the species whose art is still pending
local function presentExceptPending(): { [string]: boolean }
	local present: { [string]: boolean } = {}
	for _, c in Creatures do
		if not pending[c.id] then
			present[c.modelKey] = true
		end
	end
	return present
end

local allReady: { [string]: boolean } = {}
for _, c in Creatures do
	allReady[c.id] = true
end

---------------------------------------------------------------- art filter
t.test("art: species without a model are excluded and listed", function()
	local ready, missing, unchecked = ArtReady.evaluate(Creatures, presentExceptPending())
	t.ok(not unchecked, "art is checked")
	for id in pending do
		t.ok(not ready[id], id .. " must not spawn")
		t.ok(table.find(missing, id) ~= nil, id .. " is reported missing")
	end
	t.ok(ready.PuffBun and ready.Mudlet, "approved species are ready")
	t.eq(#missing, 17)
end)

t.test("art: adding the model turns the species on, no other change", function()
	local present = presentExceptPending()
	local ready1 = ArtReady.evaluate(Creatures, present)
	t.ok(not ready1.Hopsprout)
	present[byId.Hopsprout.modelKey] = true
	local ready2, missing2 = ArtReady.evaluate(Creatures, present)
	t.ok(ready2.Hopsprout)
	t.ok(table.find(missing2, "Hopsprout") == nil)
	t.ok(ArtReady.signature(missing2) ~= ArtReady.signature((select(2, ArtReady.evaluate(Creatures, presentExceptPending())))), "signature changes so caches rebuild")
end)

t.test("art: an empty model folder disables the filter instead of stopping the game", function()
	local ready, missing, unchecked = ArtReady.evaluate(Creatures, {})
	t.ok(unchecked)
	t.eq(#missing, 0)
	t.ok(ready.Hopsprout)
end)

t.test("art: each missing species is logged once", function()
	local logged: { [string]: boolean } = {}
	local _, missing = ArtReady.evaluate(Creatures, presentExceptPending())
	t.eq(#ArtReady.takeUnlogged(missing, logged), 17)
	t.eq(#ArtReady.takeUnlogged(missing, logged), 0)
	local more = table.clone(missing)
	table.insert(more, "NewThing")
	local fresh = ArtReady.takeUnlogged(more, logged)
	t.eq(#fresh, 1)
	t.eq(fresh[1], "NewThing")
end)

t.test("art: filter keeps order and drops not-ready creatures", function()
	local ready = ArtReady.evaluate(Creatures, presentExceptPending())
	local out = ArtReady.filter(Creatures, ready)
	for _, c in out do
		t.ok(not pending[c.id])
	end
	t.eq(#out, #Creatures - 17)
end)

---------------------------------------------------------------- roll tables
t.test("rolls: every stage rolls only its own species, at its own rarity weights", function()
	local rng = seeded(11)
	for _, st in Stages do
		local tbl = StageRolls.build(st, byId, allReady, rank)
		t.ok(not StageRolls.isEmpty(tbl), st.id .. " has a table")
		local own: { [string]: boolean } = {}
		for _, id in st.species do
			own[id] = true
		end
		for _ = 1, 60 do
			local id = StageRolls.pick(tbl, rng) :: string
			t.ok(own[id], st.id .. " rolled foreign species " .. id)
		end
		for _, b in tbl.buckets do
			t.near(b.weight, st.rarityWeights[b.id], 1e-9, st.id .. " weight " .. b.id)
		end
	end
end)

t.test("rolls: Meadow_01 spawns only its two starters", function()
	local tbl = StageRolls.build(Stages[1], byId, allReady, rank)
	local rng = seeded(3)
	for _ = 1, 50 do
		local id = StageRolls.pick(tbl, rng)
		t.ok(id == "PuffBun" or id == "Acornip", id)
	end
end)

t.test("rolls: spotlight triples a species within its rarity", function()
	local st = Stages[4] -- Meadow_04, spotlight Hopsprout (Common) beside PuffBun
	t.eq(st.spotlight, "Hopsprout")
	local p = StageRolls.probabilities(StageRolls.build(st, byId, allReady, rank))
	t.near(p.Hopsprout / p.PuffBun, 3, 1e-9)
	local sum = 0
	for _, v in p do
		sum += v
	end
	t.near(sum, 1, 1e-9)
end)

t.test("rolls: a spotlight on a pending species is dropped with it", function()
	local ready = ArtReady.evaluate(Creatures, presentExceptPending())
	local tbl = StageRolls.build(Stages[4], byId, ready, rank)
	local p = StageRolls.probabilities(tbl)
	t.eq(p.Hopsprout, nil)
	t.ok(p.PuffBun ~= nil and p.Mudlet ~= nil)
end)

t.test("rolls: pending species never roll on any stage, and rarities with none drop out", function()
	local ready = ArtReady.evaluate(Creatures, presentExceptPending())
	local rng = seeded(99)
	for _, st in Stages do
		local tbl = StageRolls.build(st, byId, ready, rank)
		for _, b in tbl.buckets do
			for _, s in b.species do
				t.ok(not pending[s.id], st.id .. " lists pending " .. s.id)
			end
		end
		if not StageRolls.isEmpty(tbl) then
			for _ = 1, 80 do
				t.ok(not pending[StageRolls.pick(tbl, rng) :: string], st.id .. " rolled a pending species")
			end
		end
	end
	-- Pass 4 bands: Meadow_06 is the first stage with an Epic. Glimmerhorn (approved) stays, Hopsprout (pending) goes
	local m6 = StageRolls.build(Stages[6], byId, ready, rank)
	t.ok(table.find(StageRolls.rarities(m6), "Epic") ~= nil)
	-- a rarity whose every species is pending has no bucket: Meadow_12 without Bloomtrunk and Palettail
	local fewer = table.clone(ready)
	fewer.Palettail = false
	local m12 = StageRolls.build(Stages[12], byId, fewer, rank)
	t.ok(table.find(StageRolls.rarities(m12), "Legendary") == nil)
end)

t.test("rolls: a stage whose only species are pending gives an empty table, not an error", function()
	local ready: { [string]: boolean } = {}
	local tbl = StageRolls.build(Stages[1], byId, ready, rank)
	t.ok(StageRolls.isEmpty(tbl))
	t.eq(StageRolls.pick(tbl, seeded(1)), nil)
end)

t.test("rolls: flock weights restrict to Rare and above where the stage has them", function()
	local st = Stages[10]
	local tbl = StageRolls.build(st, byId, allReady, rank, Economy.flock.rarityWeights)
	for _, b in tbl.buckets do
		t.ok(b.id == "Rare" or b.id == "Epic" or b.id == "Legendary", b.id)
	end
	t.ok(StageRolls.isEmpty(StageRolls.build(Stages[1], byId, allReady, rank, Economy.flock.rarityWeights)), "stage 1 has no Rare+: caller falls back")
end)

t.test("rolls: pickOfRarity stays inside the rarity", function()
	local tbl = StageRolls.build(Stages[6], byId, allReady, rank)
	local rng = seeded(5)
	for _ = 1, 30 do
		local id = StageRolls.pickOfRarity(tbl, "Rare", rng) :: string
		t.eq(byId[id].rarity, "Rare")
	end
	t.eq(StageRolls.pickOfRarity(tbl, "Legendary", rng), nil)
end)

---------------------------------------------------------------- starter
t.test("first tame: the starter is PuffBun", function()
	t.eq(StageRolls.starterSpecies(Stages), "PuffBun")
	t.eq(StageRolls.starterSpecies({}), "PuffBun")
	t.eq(Stages[1].species[1], "PuffBun")
end)

---------------------------------------------------------------- toughness
t.test("toughness: paint needed = base hits x stage toughness", function()
	local rarity = Rarities[5] -- Legendary, 6 hits
	t.near(StageRolls.hitsNeeded(rarity.hitsToTame, 1, false, false, 3, 0.5), 6, 1e-9)
	t.near(StageRolls.hitsNeeded(rarity.hitsToTame, Stages[80].toughness, false, false, 3, 0.5), 6 * Stages[80].toughness, 1e-6)
	-- pass 4 (design section 1): Storm_20 is x12,100, from Config.Rebalance.gates
	t.near(Stages[80].toughness, 12140, 1)
end)

t.test("toughness: Alpha x3, flock x0.5, both compose with the stage", function()
	t.near(StageRolls.hitsNeeded(4, 2, true, false, 3, 0.5), 24, 1e-9)
	t.near(StageRolls.hitsNeeded(4, 2, false, true, 3, 0.5), 4, 1e-9)
	t.near(StageRolls.hitsNeeded(4, 1, false, false, 3, 0.5), 4, 1e-9)
end)

---------------------------------------------------------------- alphas
t.test("alpha: every Alpha stage names its species from Config, others none", function()
	local n = 0
	for _, st in Stages do
		local id = AlphaLogic.speciesFor(st)
		if st.index == 10 or st.index == 20 then
			t.ok(id ~= nil, st.id .. " needs an Alpha")
			t.ok(table.find(st.species, id :: string) ~= nil, st.id .. " Alpha is one of its species")
			n += 1
		else
			t.eq(id, nil, st.id)
		end
	end
	t.eq(n, 8)
	t.eq(AlphaLogic.speciesFor(Stages[10]), "Glimmerhorn")
	t.eq(AlphaLogic.speciesFor(Stages[20]), "Bloomtrunk")
end)

t.test("alpha: scale and hits come from Economy.alpha, with defaults", function()
	t.eq(AlphaLogic.scale(Economy.alpha), 1.6)
	t.eq(AlphaLogic.hitsMultiplier(Economy.alpha), 3)
	t.eq(AlphaLogic.scale(nil), 1.6)
	t.eq(AlphaLogic.hitsMultiplier({}), 3)
end)

t.test("alpha: respawn delay is the Economy value or the default, never below the stage's", function()
	t.eq(AlphaLogic.respawnSeconds(nil, 3), AlphaLogic.DEFAULT_RESPAWN_SECONDS)
	t.eq(AlphaLogic.respawnSeconds({ respawnSeconds = 90 }, 3), 90)
	t.eq(AlphaLogic.respawnSeconds({ respawnSeconds = 1 }, 3), 3)
end)

t.test("alpha: eligibility is first entry, or an untamed Alpha when the save tracks them", function()
	t.ok(AlphaLogic.eligible(true, nil, "Meadow_10"))
	t.ok(not AlphaLogic.eligible(false, nil, "Meadow_10"))
	t.ok(AlphaLogic.eligible(false, {}, "Meadow_10"))
	t.ok(not AlphaLogic.eligible(false, { Meadow_10 = true }, "Meadow_10"))
end)

t.test("alpha: timer - waits for entry, spawns, comes back after the delay, stops once tamed", function()
	local s = AlphaLogic.new()
	t.ok(not AlphaLogic.shouldSpawn(s, 100, true, true), "idle until offered")
	AlphaLogic.offer(s)
	t.ok(not AlphaLogic.shouldSpawn(s, 100, false, true), "player must be on the stage")
	t.ok(not AlphaLogic.shouldSpawn(s, 100, true, false), "art must be ready")
	t.ok(AlphaLogic.shouldSpawn(s, 100, true, true))
	AlphaLogic.onSpawned(s)
	t.ok(not AlphaLogic.shouldSpawn(s, 101, true, true), "one at a time")
	AlphaLogic.onLost(s, 200, 45)
	t.ok(not AlphaLogic.shouldSpawn(s, 244, true, true), "still cooling down")
	t.ok(AlphaLogic.shouldSpawn(s, 245, true, true), "back after the delay")
	AlphaLogic.onSpawned(s)
	AlphaLogic.onTamed(s)
	AlphaLogic.offer(s)
	t.ok(not AlphaLogic.shouldSpawn(s, 9999, true, true), "never again once tamed")
	AlphaLogic.onLost(s, 1, 45) -- a stray late call changes nothing
	t.eq(s.phase, "Done")
end)

t.test("alpha: Alpha tame skips the Mythic and Secret upgrade roll", function()
	local deps: TameLogic.Deps = {
		rarities = {}, creatures = {}, finishes = {},
		rollTameUpgrade = function()
			return "Mythic"
		end,
		pickRareSpecies = function()
			return "HaloRam"
		end,
		rollFinish = function()
			return "None"
		end,
		oddsOneIn = function()
			return 10
		end,
	}
	local base = { speciesId = "Glimmerhorn", speciesRarity = "Epic", available = { "Epic" }, luck = 1, finishLuckMultiplier = 1, rng = seeded(1) }
	t.eq(TameLogic.resolve(deps, base).creatureId, "HaloRam", "normal tame can upgrade")
	local alphaInput = table.clone(base)
	alphaInput.noUpgrade = true
	local plan = TameLogic.resolve(deps, alphaInput)
	t.eq(plan.creatureId, "Glimmerhorn")
	t.eq(plan.rarity, "Epic")
	t.ok(not plan.upgraded)
end)

---------------------------------------------------------------- stage activity
t.test("activity: a stage is active while a player is near, and 30 s after", function()
	local s = StageActivity.new()
	local on, off = StageActivity.update(s, { Meadow_03 = true }, 100, 30)
	t.eq(#on, 1)
	t.eq(#off, 0)
	t.ok(StageActivity.isActive(s, "Meadow_03"))
	on, off = StageActivity.update(s, {}, 120, 30)
	t.eq(#off, 0, "inside the grace")
	on, off = StageActivity.update(s, {}, 129.9, 30)
	t.eq(#off, 0)
	on, off = StageActivity.update(s, {}, 130, 30)
	t.eq(off[1], "Meadow_03")
	t.ok(not StageActivity.isActive(s, "Meadow_03"))
end)

t.test("activity: coming back inside the grace keeps the stage and its creatures", function()
	local s = StageActivity.new()
	StageActivity.update(s, { A = true }, 0, 30)
	StageActivity.update(s, {}, 20, 30)
	local on, off = StageActivity.update(s, { A = true }, 25, 30)
	t.eq(#on, 0, "no second activation")
	t.eq(#off, 0)
	local _, off2 = StageActivity.update(s, {}, 54, 30)
	t.eq(#off2, 0, "grace restarted from 25")
	local _, off3 = StageActivity.update(s, {}, 55, 30)
	t.eq(#off3, 1)
end)

t.test("activity: 80 stages, only the occupied ones run", function()
	local s = StageActivity.new()
	local present: { [string]: boolean } = { Meadow_05 = true, Candy_02 = true }
	StageActivity.update(s, present, 0, 30)
	t.eq(StageActivity.activeCount(s), 2)
end)

t.test("activity: ambient spawn respects stage max, respawn timer and the server cap reserve", function()
	local cap = 120
	t.ok(StageActivity.canSpawnAmbient(3, 8, 10, cap, 5, 4))
	t.ok(not StageActivity.canSpawnAmbient(8, 8, 10, cap, 5, 4), "stage full")
	t.ok(not StageActivity.canSpawnAmbient(3, 8, 10, cap, 3, 4), "timer")
	t.ok(StageActivity.canSpawnAmbient(3, 8, cap - StageActivity.AMBIENT_RESERVE - 1, cap, 5, 4))
	t.ok(not StageActivity.canSpawnAmbient(3, 8, cap - StageActivity.AMBIENT_RESERVE, cap, 5, 4), "keeps room for flock and Alphas")
end)

t.test("activity: the 120 cap holds with every stage at its maxAlive", function()
	-- worst case 8 players over 2 stages each: 16 stages x up to 12 maxAlive must still be cut by the cap
	local live = 0
	for _ = 1, 16 do
		for _ = 1, 12 do
			if StageActivity.canSpawnAmbient(0, 12, live, 120, 1, 0) then
				live += 1
			end
		end
	end
	t.ok(live <= 120 - StageActivity.AMBIENT_RESERVE)
end)

t.test("flock plan: perPlayer in each player's stage, hub for home, capped at 12", function()
	local plan = StageActivity.flockPlan({ "Meadow_03", "Home", "Candy_02" }, 2, 4, 12)
	t.eq(plan.Meadow_03, 2)
	t.eq(plan.Home, 2)
	t.eq(plan.Candy_02, 2)
	local keys: { string } = {}
	for i = 1, 8 do
		table.insert(keys, "S" .. i)
	end
	local total = 0
	for _, n in StageActivity.flockPlan(keys, 2, 4, 12) do
		total += n
	end
	t.eq(total, 12)
	local solo = StageActivity.flockPlan({ "Meadow_09" }, 2, 4, 12)
	t.eq(solo.Meadow_09, 4, "the minimum count tops a lone player up")
	t.eq(next(StageActivity.flockPlan({}, 2, 4, 12)), nil)
end)

---------------------------------------------------------------- mode switch
t.test("mode: per-stage spawning only when stage zones exist; legacy otherwise", function()
	t.ok(not SpawnLogic.useStageSpawning(false, nil))
	t.ok(SpawnLogic.useStageSpawning(true, nil))
	t.ok(not SpawnLogic.useStageSpawning(true, "Off"))
	t.ok(not SpawnLogic.useStageSpawning(false, "On"), "On cannot conjure geometry")
	t.ok(SpawnLogic.useStageSpawning(true, "On"))
end)

t.test("mode: legacy island zone scan skips stage parts", function()
	local src = fs.readFile("src/Server/Creatures/CreatureService.luau")
	t.ok(string.find(src, "StageAttributes.StageId", 1, true) ~= nil, "ensureZones checks the StageId attribute")
	t.ok(string.find(src, "FindFirstAncestor(World.Folders.Stages)", 1, true) ~= nil)
end)

---------------------------------------------------------------- reach
t.test("reach: range grows by the buff and is capped on the server", function()
	t.near(ShotMath.effectiveRange(40, 0, 0.3), 40, 1e-9)
	t.near(ShotMath.effectiveRange(40, 0.25, 0.3), 50, 1e-9)
	t.near(ShotMath.effectiveRange(40, 5, 0.3), 52, 1e-9, "a bad buff is clamped to the cap")
	t.near(ShotMath.effectiveRange(40, -1, 0.3), 40, 1e-9, "negative buffs do nothing")
	t.near(ShotMath.effectiveRange(40, 0 / 0, 0.3), 40, 1e-9, "NaN does nothing")
end)

t.test("reach: client and server formulas agree", function()
	for _, reach in { 0, 0.1, 0.3, 0.9 } do
		t.near(AimAssist.reachRange(64, reach, 0.3), ShotMath.effectiveRange(64, reach, 0.3), 1e-9)
	end
end)

return t.finish()
