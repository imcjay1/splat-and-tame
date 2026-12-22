--!strict
-- Pass 9 performance budgets (docs/perf9.md). Mobile first: frame drops and long loads cost retention, so the
-- per-frame work, the patch rate and the server creature update rate are pinned here.
local t = require("./lib/t")
local fs = require("@lune/fs")

local Perf = require("../src/Shared/Config/Perf")
local Schema = require("../src/Shared/Config/Schema")
local UpdateLod = require("../src/Server/Creatures/UpdateLod")
local FarLodLogic = require("../src/Client/World/FarLodLogic")

------------------------------------------------------------------------ config
t.test("Perf config passes the schema", function()
	local errs: { string } = {}
	Schema.validatePerf(Perf, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local bad = table.clone(Perf) :: any
	bad.statePatchMinInterval = 1
	local n = 0
	Schema.validatePerf(bad, function()
		n += 1
	end)
	t.ok(n > 0, "a 1 s patch interval is refused")
end)

t.test("StatePatch: at most 10 sends a second per player", function()
	t.ok(Perf.statePatchMinInterval >= 0.1 - 1e-9, "interval at least 0.1 s")
	t.ok(1 / Perf.statePatchMinInterval <= 10 + 1e-9)
end)

------------------------------------------------------------------------ server creatures
local lod = Perf.creatureLod

t.test("creature LOD: full rate near a player, slower past farStuds and idleStuds", function()
	local players = { [1] = { x = 0, z = 0 }, [2] = { x = 1000, z = 0 } }
	t.eq(UpdateLod.nearestSq(10, 0, players), 100)
	t.eq(UpdateLod.nearestSq(990, 0, players), 100)
	t.eq(UpdateLod.nearestSq(0, 0, {}), math.huge)
	t.eq(UpdateLod.divisor(150 * 150, lod), 1)
	t.eq(UpdateLod.divisor(300 * 300, lod), lod.farDivisor)
	t.eq(UpdateLod.divisor(800 * 800, lod), lod.idleDivisor)
	t.eq(UpdateLod.divisor(math.huge, lod), lod.idleDivisor, "no players at all")
	t.eq(UpdateLod.divisor(800 * 800, lod, true), 1, "flock sweep or painted: always full rate")
end)

t.test("creature LOD: a creature in blaster reach never slows", function()
	-- BlasterRange tops out at 40 + 8 x 11 = 128 studs; tree Reach and the server's slack stay well inside farStuds
	t.ok(lod.farStuds >= 128 * 1.25, "farStuds leaves at least 25% headroom over the longest reach")
end)

t.test("creature LOD: slow creatures spread over passes and still move", function()
	local d = lod.farDivisor
	local moves = 0
	for round = 0, d * 10 - 1 do
		if UpdateLod.due(round, d, 7) then
			moves += 1
		end
	end
	t.eq(moves, 10)
	-- two slots land on different passes
	local a, b = 0, 0
	for round = 0, d - 1 do
		if UpdateLod.due(round, d, 0) then
			a = round
		end
		if UpdateLod.due(round, d, 1) then
			b = round
		end
	end
	t.ok(a ~= b)
	t.ok(UpdateLod.due(5, 1, 3), "divisor 1 is every pass")
	-- the longest gap between moves stays under CreatureService's 0.5 s dt cap at 60 fps with 3 buckets
	t.ok(lod.idleDivisor * 3 / 60 <= 0.5 + 1e-9, "idle gap within the dt cap")
end)

t.test("creature replication budget: 120 creatures, 2 of 3 out of every player's reach", function()
	-- World.MaxLiveCreatures = 120. Old: every creature at 20 Hz = 2,400 CFrame writes a second.
	local before = UpdateLod.movesPerSecond(120, 1, 3, 60)
	t.eq(before, 2400)
	local after = UpdateLod.movesPerSecond(40, 1, 3, 60) + UpdateLod.movesPerSecond(40, lod.farDivisor, 3, 60)
		+ UpdateLod.movesPerSecond(40, lod.idleDivisor, 3, 60)
	t.ok(after <= 1200, "at most half the writes: " .. after)
end)

------------------------------------------------------------------------ far LOD walk
t.test("FarLod subtree rule agrees with the per-part rule", function()
	local paths = {
		{ "Stages", "Meadow_01", "Art", "NW", "T_Ground" },
		{ "Shell", "Rim", "T_Rock_Lip" },
		{ "Shell", "Underside", "T_Rock_UnderRim" },
		{ "Shell", "Collision", "Box" },
		{ "Shell", "Massif_1_2", "T_Rock_MassifTop" },
		{ "Shell", "Chunks", "Piece", "Part" },
		{ "Landmark", "L_Spire", "Mesh" },
		{ "LandmarkFar", "Mesh" },
		{ "Functional", "Gate" },
	}
	for _, names in paths do
		-- walk down the path like FarLodSwap does: the first non-split rule decides
		local decided: boolean? = nil
		for i = 0, #names do
			local prefix = table.move(names, 1, i, 1, {})
			local rule = FarLodLogic.subtreeRule(prefix)
			if rule ~= "split" then
				decided = rule == "hide"
				break
			end
		end
		t.eq(decided, FarLodLogic.hidesDetail(names), table.concat(names, "."))
	end
	t.eq(FarLodLogic.subtreeRule({}), "split")
	t.eq(FarLodLogic.subtreeRule({ "Shell" }), "split")
end)

------------------------------------------------------------------------ client per-frame handlers
-- Every RenderStepped, Heartbeat, Stepped and BindToRenderStep connection in src/Client, by file. A new per-frame
-- handler (or a new file with one) fails here until it is registered with a reason, and the total stays within
-- Config.Perf.maxFrameHandlers. Prefer a throttled accumulator, an event, or Motion's shared loop over a new one.
-- "transient": connected only while something plays (intro, glide, a card), so it costs nothing at rest.
local REGISTRY: { [string]: { n: number, why: string } } = {
	["Ambient/AmbientController.luau"] = { n = 1, why = "island ambience, lightning, pen sparkles" },
	["Ambient/AmbientZone.luau"] = { n = 1, why = "which island or stage the camera is in" },
	["Ambient/IslandLighting.luau"] = { n = 1, why = "lighting fades (writes only while fading), sea and clouds" },
	["Blaster/BlasterController.luau"] = { n = 2, why = "aim and fire; aim11 camera friction and pull (touch and gamepad, early out on mouse)" },
	["Blaster/BubbleFx.luau"] = { n = 2, why = "tame bubbles (one transient)" },
	["Blaster/CameraBounce.luau"] = { n = 1, why = "camera kick" },
	["Blaster/CreatureFx.luau"] = { n = 1, why = "creature part FX, 120-stud gate, 0.25 s budget pass" },
	["Blaster/CreatureHit.luau"] = { n = 1, why = "hit flash and wobble of active creatures only" },
	["Blaster/Effects.luau"] = { n = 1, why = "paint projectiles (pooled)" },
	["Blaster/FlockFx.luau"] = { n = 1, why = "golden flock sky" },
	["Blaster/HealthRing.luau"] = { n = 1, why = "big1: paint bars over near creatures, the boss bar and the camera-inside fade (fill easing per frame, picking at 4 Hz)" },
	["Blaster/HitNumbers.luau"] = { n = 1, why = "damage numbers (pooled)" },
	["Intro/StudioLoader.luau"] = { n = 1, why = "transient: draws the loading screen, then disconnects" },
	["UI/FirstSessionArrival.luau"] = { n = 1, why = "transient: the 1.4 s arrival camera drop on a first join, then unbound" },
	["Blaster/FirstPersonBlaster.luau"] = { n = 1, why = "transient: the first-person blaster viewmodel, bound only while the camera is in first person" },
	["Blaster/PoseSmoother.luau"] = { n = 1, why = "eases replicated creature poses (see perf9 item 1)" },
	["Blaster/Reticle.luau"] = { n = 1, why = "reticle" },
	["Blaster/RingPulse.luau"] = { n = 1, why = "creature ground rings at 30 Hz" },
	["Blaster/SkyTakeover.luau"] = { n = 1, why = "transient: rare reveal sky" },
	["Blaster/Stickers.luau"] = { n = 1, why = "paint stickers fade" },
	["Fx/FxKit.luau"] = { n = 1, why = "transient: one-shot FX driver" },
	["Movement/MovementController.luau"] = { n = 1, why = "sprint and auto-run input" },
	["Onboarding/GuidePath.luau"] = { n = 1, why = "onboarding route line" },
	["Pen/PenController.luau"] = { n = 1, why = "pen life, 8 full-rate creatures, 10 Hz for the rest, 120-stud gate" },
	["Pets/PetController.luau"] = { n = 1, why = "pet follow, render cap 12/20/32" },
	["Audio/SoundService.luau"] = { n = 1, why = "music duck and sound loops (pass 9: moved from UI/Audio)" },
	["StatTree/RadialView.luau"] = { n = 1, why = "transient: one-page skill tree gamepad pan, connected only while the right stick is held over and the tree is open" },
	["UI/Banners.luau"] = { n = 1, why = "banner queue" },
	["UI/BlasterView.luau"] = { n = 1, why = "transient: turns the blaster previews (Blasters shop tab, new-blaster card); disconnects with the last view" },
	["UI/Cinematics.luau"] = { n = 3, why = "aim snapshot at 10 Hz; render binds are transient (a cinematic)" },
	["UI/Cursor.luau"] = { n = 1, why = "transient: free cursor while a panel is open" },
	["UI/FeedbackFx.luau"] = { n = 1, why = "bounce pad check at 10 Hz" },
	["UI/GateSigns.luau"] = { n = 1, why = "near-gate refresh at 2.5 Hz" },
	["UI/Guide.luau"] = { n = 1, why = "guide beams; writes only when the route or pulse changes" },
	["UI/Hatch.luau"] = { n = 1, why = "transient: the egg hatch clock (tier beats, slow motion, hold-to-speed, the reveal model spin), connected only while a hatch plays; the altar grid reveal uses task.wait and Motion" },
	["UI/Hud.luau"] = { n = 1, why = "coins roll; the rest at 4 Hz" },
	["UI/Motion.luau"] = { n = 1, why = "the single UI motion loop" },
	["UI/Music.luau"] = { n = 1, why = "music crossfades" },
	["UI/PadNav.luau"] = { n = 1, why = "gamepad selection ring breathe; early-outs when nothing is selected" },
	["UI/PetsUi/DetailCard.luau"] = { n = 1, why = "transient: pet detail card spin" },
	["UI/PetPopup.luau"] = { n = 1, why = "transient: seats the popup above its animal (live11), connected only while a popup is up" },
	["UI/StandIn.luau"] = { n = 1, why = "transient: poses the unlock animal's stand-in, connected only while one is up" },
	["Fx/RareSetFx.luau"] = { n = 1, why = "transient: paint, cubes and emblem of one unlock moment, unbound when it ends" },
	["UI/CardFx.luau"] = { n = 1, why = "living rarity cards: one stepped loop for all of them, on-screen cards only and capped per device, disconnected when the last card goes" },
	["UI/UnlockCard.luau"] = { n = 1, why = "transient: one unlock card's flight, disconnected when it ends" },
	["UI/Stands.luau"] = { n = 2, why = "stand focus at 6.7 Hz, affordability at 4 Hz (writes only on change)" },
	["UI/Toasts.luau"] = { n = 1, why = "toast queue" },
	["UI/WorldArrow.luau"] = { n = 1, why = "every guide arrow billboard (pixel bob each frame, distance size at 10 Hz) in one loop; GuidePath, Guide, Stands and ChestHint no longer bob their own" },
	["World/WorldLife.luau"] = { n = 1, why = "worlds12: one loop for the centrepiece shows (every frame only on the island you are on, 30 Hz on phones, 1/15 s far off), swaying props (nearest 40 on a phone, 30 Hz) and balloons" },
	["World/ShowLoop.luau"] = { n = 1, why = "premium12: one loop for every animated sign, egg, altar, podium and machine; nearest only, capped per device, off under Reduce motion" },
	["World/DeviceTuning.luau"] = { n = 1, why = "transient: counts frames for the first 4 minutes to find a slow phone, then disconnects" },
	["World/BounceClient.luau"] = { n = 1, why = "transient: a bounce-pad launch" },
	["World/GliderClient.luau"] = { n = 1, why = "transient: gliding" },
}

local PATTERNS = {
	"RenderStepped:Connect", "Heartbeat:Connect", "%.Stepped:Connect", "PreRender:Connect", "PreSimulation:Connect",
	"PostSimulation:Connect", "PreAnimation:Connect", ":BindToRenderStep%(",
}

local function luauFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			luauFiles(p, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, p)
		end
	end
end

local function countHandlers(src: string): number
	local n = 0
	for line in string.gmatch(src .. "\n", "([^\n]*)\n") do
		if not string.match(line, "^%s*%-%-") then
			for _, pat in PATTERNS do
				local _, c = string.gsub(line, pat, "")
				n += c
			end
		end
	end
	return n
end

t.test("client per-frame handlers are registered and within budget", function()
	local files: { string } = {}
	luauFiles("src/Client", files)
	table.sort(files)
	local total = 0
	local problems: { string } = {}
	for _, f in files do
		local n = countHandlers(fs.readFile(f))
		if n > 0 then
			total += n
			local rel = string.sub(f, #"src/Client/" + 1)
			local reg = REGISTRY[rel]
			if not reg then
				table.insert(problems, rel .. " has " .. n .. " per-frame handler(s) and is not in the perf registry")
			elseif n > reg.n then
				table.insert(problems, rel .. " has " .. n .. " per-frame handlers, registered " .. reg.n)
			end
		end
	end
	t.eq(#problems, 0, table.concat(problems, "; "))
	t.ok(total <= Perf.maxFrameHandlers, "total " .. total .. " over Config.Perf.maxFrameHandlers " .. Perf.maxFrameHandlers)
end)

t.test("the counter sees handlers and skips comments", function()
	t.eq(countHandlers("RunService.Heartbeat:Connect(f)\n-- RunService.RenderStepped:Connect(g)\nRunService:BindToRenderStep('x', 1, f)"), 2)
	t.eq(countHandlers("RunService.Stepped:Connect(f) RunService.PreRender:Connect(g)"), 2)
end)

return t.finish()
