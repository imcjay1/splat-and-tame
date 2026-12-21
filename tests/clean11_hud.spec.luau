--!strict
-- clean11 (Cameron 21 Dec 18:14-18:18, live screenshots hud_mess_1814, ghost_block_1815, board_overlap_1818a):
--   1 the HUD plates hug their content (no empty bars) and never overlap, at phone, iPad, PC and Studio sizes
--   2 one guidance cue at a time (CueArbiter), tutorial cues only while the tutorial runs
--   3 world billboards: distance rules, creature bars only when aimed or hit, no stand board over the HUD
--   4 a hidden stand draws nothing (WorldHide: the "ghost block")
local t = require("./lib/t")
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Layout = require("../src/Client/UI/Layout") :: any
local HudFit = require("../src/Client/UI/HudFit") :: any
local CueArbiter = require("../src/Client/UI/CueArbiter") :: any
local BillboardRules = require("../src/Client/UI/BillboardRules") :: any
local WorldHide = require("../src/Client/UI/WorldHide") :: any
local StandBoard = require("../src/Client/UI/StandBoard") :: any
local GuideMath = require("../src/Client/Onboarding/GuideMath") :: any

local function read(p: string): string
	return fs.readFile(p)
end
local function has(src: string, needle: string): boolean
	return string.find(src, needle, 1, true) ~= nil
end

-- the four sizes Cameron plays at: iPhone 14 landscape, iPad Pro 11 (2388 x 1668 px = 1194 x 834 pt), PC, Studio
local SIZES = {
	{ "phone 844x390", 844, 390, true },
	{ "iPad 2388x1668", 1194, 834, true },
	{ "PC 1920x1080", 1920, 1080, false },
	{ "Studio 1482x593", 1482, 593, false },
}

local WORDLESS = { coinText = "0", coinSize = 34, goalText = "", goalSize = 20, goalBar = false, chipText = "640", chipSize = 16, home = true, wordless = true }
local WORDS = { coinText = "18.5K", coinSize = 34, incomeW = 96, goalText = "Tame 5 creatures", goalSize = 20, goalBar = true, chipText = "Next gate 1.2K", chipSize = 16, home = false, wordless = false }

------------------------------------------------------------------------ 1
t.test("1: every top-bar plate hugs its content (no empty width) at the 4 sizes", function()
	for _, sz in SIZES do
		local info = Layout.compute(sz[2], sz[3], sz[4], nil)
		local rects = Layout.hud(info, 6, { quest = false, utility = 4, players = false })
		local tag = sz[1]
		local f = HudFit.fit(rects, WORDLESS)
		-- the goal card with no words and no bar is its icon tile in a square plate
		local tile = math.floor(rects.goal.h * 0.72)
		t.ok(f.goal.w <= math.max(rects.goal.h, tile + 20) + 0.5, tag .. ": empty goal card is a square tile (" .. f.goal.w .. ")")
		t.ok(f.goal.w < rects.goal.w * 0.5 or rects.compact, tag .. ": not a long empty bar")
		-- the coin plate hugs "0"
		if not rects.compact then
			local need = HudFit.coinW(rects.pill.h, HudFit.estimate("0", 34), nil)
			t.eq(HudFit.slack(f.coins.w, need), 0, tag .. ": coin plate hugs its count")
			t.ok(f.coins.w < rects.pill.w, tag .. ": narrower than its slot")
			t.near(f.coins.x + f.coins.w / 2, rects.pill.x + rects.pill.w / 2, 0.5, tag .. ": still centred")
		end
		-- the gate chip hugs "640" and keeps the right edge
		local gc = rects.gateChip
		local iconW = if rects.gateIcon == false then 0 else math.min(21, gc.h - 4)
		local needC = HudFit.chipW(gc.h, iconW, HudFit.estimate("640", 16))
		t.eq(HudFit.slack(f.gateChip.w, needC), 0, tag .. ": gate chip hugs the price")
		t.near(f.gateChip.x + f.gateChip.w, gc.x + gc.w, 0.01, tag .. ": chip keeps the right edge")
		-- the wordless Home card: badge, arrow, map glyph
		if not rects.compact then
			t.ok(f.stage.w <= HudFit.homeCardW(rects.stage.h), tag .. ": home card hugs badge, arrow and map")
			t.near(f.stage.x + f.stage.w, rects.stage.x + rects.stage.w, 0.01, tag .. ": card keeps the right edge")
		end
		-- with words the plates grow back, never past their slots
		local g = HudFit.fit(rects, WORDS)
		for _, k in { "coins", "goal", "stage", "gateChip" } do
			local slot = if k == "coins" then rects.pill else rects[k]
			t.ok((g :: any)[k].w <= slot.w + 0.01, tag .. ": " .. k .. " within its slot")
		end
		t.ok(g.goal.w > f.goal.w, tag .. ": the goal card widens for its line")
	end
end)

t.test("1: no two HUD pieces overlap and all sit inside the safe margins at the 4 sizes", function()
	for _, sz in SIZES do
		local info = Layout.compute(sz[2], sz[3], sz[4], nil)
		local rects = Layout.hud(info, 6, { quest = false, utility = 4, players = false })
		local m = Layout.hudMargins(info)
		for _, content in { WORDLESS, WORDS } do
			local f = HudFit.fit(rects, content)
			local list = {
				{ "coins", f.coins }, { "goal", f.goal }, { "stage", f.stage }, { "gateChip", f.gateChip },
				{ "rail", rects.side }, { "xp", rects.xp },
			}
			if rects.utility.w > 0 and not rects.compact then
				table.insert(list, { "utility", rects.utility })
			end
			for i = 1, #list do
				local a = list[i]
				if a[2].w > 0 and a[2].h > 0 then
					t.ok(Layout.inside(a[2], info.viewW, info.viewH, m), sz[1] .. ": " .. a[1] .. " inside the safe margins")
				end
				for j = i + 1, #list do
					local b = list[j]
					if a[2].w > 0 and b[2].w > 0 then
						t.ok(not Layout.overlaps(a[2], b[2]), sz[1] .. ": " .. a[1] .. " clear of " .. b[1])
					end
				end
			end
			-- one coherent top row: the three top plates share a top edge
			t.near(f.coins.y, f.stage.y, 0.5, sz[1] .. ": coin plate and stage card on one line")
		end
	end
end)

t.test("1: the runtime uses the fit (Hud, StageStrip, Coach)", function()
	local hud = read("src/Client/UI/Hud.luau")
	t.ok(has(hud, "HudFit.coinW(h, textW"), "coin plate hugs via HudFit (no 220 minimum)")
	t.ok(not has(hud, "math.min(220, fullW)"), "the old 220 floor is gone")
	t.ok(has(hud, "local function goalFitW") and has(hud, "refitGoal()"), "goal card fits its content")
	local strip = read("src/Client/UI/StageStrip.luau")
	t.ok(has(strip, "local function fitStrip") and has(strip, "HudFit.chipW"), "stage card and chip fit")
	local coach = read("src/Client/Onboarding/Coach.luau")
	t.ok(has(coach, 'if text == "" then\n\t\ttext = nil'), "a wordless step shows no empty bubble")
	t.ok(has(coach, "b.holder.Size = UDim2.fromOffset(side, side)"), "the done tick is a round badge, not a wide pill")
	local ui = read("src/Client/UI/UI.client.luau")
	t.ok(has(ui, "LeaderboardModel.place(info.viewW, info.viewH, hm.right"), "the player list lines up with the HUD's right edge")
end)

------------------------------------------------------------------------ 2
t.test("2: the arbiter never shows more than one cue", function()
	CueArbiter._reset()
	local shown: { [string]: boolean } = {}
	local function mk(id: string, kind: string)
		return CueArbiter.cue(id, kind, function(on: boolean)
			shown[id] = on
		end)
	end
	local function count(): number
		local n = 0
		for _, v in shown do
			if v then
				n += 1
			end
		end
		return n
	end
	local cues = {
		mk("hud", "hud"), mk("guide", "tutorial"), mk("extra1", "extra"), mk("extra2", "extra"),
		mk("goalBeam", "goal"), mk("stand", "goal"), mk("chest", "chest"), mk("nest", "nest"),
	}
	-- a deterministic shuffle of wants and drops
	local seed = 7
	for _ = 1, 400 do
		seed = (seed * 1103515245 + 12345) % 2147483648
		local c = cues[seed % #cues + 1]
		c.want(seed % 3 ~= 0)
		if seed % 17 == 0 then
			CueArbiter.setTutorial(seed % 2 == 0)
		end
		t.ok(count() <= 1, "at most one cue drawn")
		t.ok(CueArbiter.shownCount() <= 1)
	end
	CueArbiter._reset()
end)

t.test("2: priority, tutorial gating and drop", function()
	CueArbiter._reset()
	local on: { [string]: boolean } = {}
	local function mk(id: string, kind: string)
		return CueArbiter.cue(id, kind, function(v: boolean)
			on[id] = v
		end)
	end
	local chest, guide, hud, nest = mk("chest", "chest"), mk("guide", "tutorial"), mk("hud", "hud"), mk("nest", "nest")
	chest.want(true)
	t.ok(chest.granted() and on.chest, "alone: the chest hint shows")
	guide.want(true)
	t.ok(guide.granted() and not on.chest, "the tutorial arrow outranks the chest")
	hud.want(true)
	t.ok(hud.granted() and not on.guide, "the HUD pointer outranks the world arrow")
	hud.want(false)
	t.ok(guide.granted() and on.guide, "back to the world arrow")
	guide.drop()
	CueArbiter.setTutorial(true)
	nest.want(true)
	t.eq(CueArbiter.winner(), nil, "during the tutorial a nest or chest cue never shows")
	CueArbiter.setTutorial(false)
	t.eq(CueArbiter.winner(), "nest", "after it, the nest (above the chest)")
	t.eq(CueArbiter.kindOfArrow("Guide"), "tutorial")
	t.eq(CueArbiter.kindOfArrow("GuideExtra"), "extra")
	t.eq(CueArbiter.kindOfArrow("Guide_bridge"), "goal")
	CueArbiter._reset()
end)

t.test("2: every guidance producer goes through the arbiter", function()
	t.ok(has(read("src/Client/UI/WorldArrow.luau"), "CueArbiter.cue("), "WorldArrow (GuidePath, Guide, Stands, ChestHint)")
	local gp = read("src/Client/Onboarding/GuidePath.luau")
	t.ok(has(gp, "main.arrow.granted()"), "the path, ring and edge arrow follow the granted arrow")
	t.ok(has(gp, "GuideMath.arrowShown(flatToGoal)"), "the arrow steps aside at the target (not over the player)")
	t.ok(has(read("src/Client/UI/Guide.luau"), "e.arrow.granted()"), "goal beams draw only when granted")
	t.ok(has(read("src/Client/UI/NestSpot.luau"), 'CueArbiter.cue("nest:'), "the nest arrow")
	t.ok(has(read("src/Client/Onboarding/HudPointer.luau"), 'CueArbiter.cue("hud:pointer"'), "the HUD pointer")
	local dir = read("src/Client/Onboarding/Director.luau")
	t.ok(has(dir, "CueArbiter.setTutorial(true)") and has(dir, "CueArbiter.setTutorial(false)"), "the tutorial gate")
	t.eq(GuideMath.arrowShown(3), false, "at the target: no arrow over the player")
	t.eq(GuideMath.arrowShown(20), true)
	-- approach11: the pod shop sign is the LandmarkLabels "shop" pill, gated on EggShop like before
	t.ok(has(read("src/Client/UI/LandmarkLabels.luau"), 'feature = "EggShop"'), "no pod shop sign before the shop opens")
end)

------------------------------------------------------------------------ 2b
-- Tester (p11c): the guide sent a new player ~205 studs to Clover Steps although the goal card opens it from home.
local serde = require("@lune/serde")
local hub = serde.decode("json", read("assets/world/layouts/Hub/hub.json")) :: any
local Onboarding = require("../src/Shared/Config/Onboarding") :: any
local home = (require("../src/Shared/Config/FirstSession") :: any).home
local Zones = require("../src/Server/Creatures/Zones") :: any

t.test("2b: during the tutorial only home cues guide; every guided target <= 40 studs from the pad (8 plots)", function()
	-- only the tutorial's own kinds may win while either tutorial source is on
	CueArbiter._reset()
	local gate = CueArbiter.cue("gate", "goal", nil)
	local pod = CueArbiter.cue("pod", "podGuide", nil)
	local tap = CueArbiter.cue("tap", "goal", nil)
	gate.want(true)
	pod.want(true)
	tap.want(true)
	CueArbiter.setTutorial(true, "gate") -- the flow has finished, the first gate is not open yet
	t.eq(CueArbiter.winner(), nil, "no beam to the far gate, no pod walk, no tap guide until the gate opens")
	local pointer = CueArbiter.cue("hud", "hud", nil)
	pointer.want(true)
	t.eq(CueArbiter.winner(), "hud", "the goal-card pointer is the one cue")
	CueArbiter.setTutorial(false, "gate")
	t.eq(CueArbiter.winner(), "hud")
	pointer.want(false)
	t.ok(CueArbiter.winner() ~= nil, "after the tutorial the goal cues come back")
	CueArbiter._reset()
	-- the producers: only the Director's GuidePath is a tutorial cue
	t.ok(has(read("src/Client/UI/UI.client.luau"), 'CueArbiter.setTutorial(not FeatureGateClient.tutorialDone(), "gate")'), "the gate source")
	t.ok(has(read("src/Client/Retention/Retention.client.luau"), 'GuidePath.point(target, { kind = "goal" })'), "goal-card tap guide is a goal cue")
	t.ok(has(read("src/Client/UI/PodGuide.luau"), 'kind = "podGuide"'), "pod walk")
	t.ok(has(read("src/Client/UI/PodShopMarker.luau"), 'kind = "podGuide"'), "pod shop hint")
	t.eq(CueArbiter.kindOfArrow("Guide_gate"), "goal", "the next-gate beam is a goal cue")
	-- the Director's guide targets for every tutorial step, on every plot
	local endIdx = 0
	for i, st in Onboarding.steps do
		if st.id == Onboarding.tutorialEnd then
			endIdx = i
		end
	end
	local function flat(a: { number }, b: { number }): number
		return math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2)
	end
	local worst, plots = 0, 0
	for id, pl in hub.functional.plots do
		plots += 1
		local sp = pl.spawn.p
		local z = pl.startSpawnZone
		local zone = Zones.make(z.p[1], z.p[2], z.p[3], z.size[1], z.size[2], z.size[3], math.rad(z.yaw or 0))
		for i = 1, endIdx do
			local g = Onboarding.steps[i].guide
			local far = 0
			if g == "FirstCreature" or g == "Creatures" then
				for _, dist in { 10, home.maxStuds } do
					for _, side in { 5, -5 } do
						local x, w = Zones.firstTamePoint(zone, sp[1], sp[3], dist, side)
						far = math.max(far, flat({ x, 0, w }, sp))
					end
				end
			elseif string.match(g, "^Stand:") then
				for _, stn in pl.stands do
					if stn.upgradeId == string.match(g, "^Stand:(%w+)$") then
						far = flat(stn.p, sp)
					end
				end
			end
			worst = math.max(worst, far)
			t.ok(far <= 40, string.format("%s step %d (%s): %.1f studs", id, i, g, far))
		end
	end
	t.eq(plots, 8, "all 8 plots")
	t.ok(worst <= 40, string.format("worst %.1f studs", worst))
end)

t.test("2c: the goal card's bottom row holds one thing (no next-unlock line over the reward tail)", function()
	local hud = read("src/Client/UI/Hud.luau")
	t.ok(has(hud, "local withLine = not compact and not goalRewardOn and not barOn"), "the line yields to the bar and the tail")
	t.ok(has(hud, "goalRewardOn = text ~= nil"), "the tail is tracked")
	t.ok(has(hud, "if goalLineShown and nextUnlockLine"), "the fit measures the line only when it shows")
end)

------------------------------------------------------------------------ 3
t.test("3: billboard distance rules", function()
	for kind, k in BillboardRules.KINDS do
		t.eq(BillboardRules.alpha(kind, k.range + 1), 0, kind .. ": gone beyond its range")
		t.eq(BillboardRules.alpha(kind, k.range * 0.5), 1, kind .. ": full in its band")
		local mid = BillboardRules.alpha(kind, k.range * (1 - BillboardRules.FADE / 2))
		t.ok(mid > 0 and mid < 1, kind .. ": fades over the outer band")
		if k.near > 0 then
			t.eq(BillboardRules.alpha(kind, k.near * 0.4), 0, kind .. ": steps aside when the camera is on top of it")
		end
	end
	t.ok(StandBoard.MAX_DISTANCE <= BillboardRules.KINDS.stand.range, "stand boards within the stand range")
	local ps = read("src/Client/World/PlotSigns.luau")
	t.ok(has(ps, "local SIGN_RANGE = " .. BillboardRules.KINDS.sign.range), "pen signs use the sign range")
	t.ok(has(ps, 'Rules.step("sign"'), "and fade by distance")
	t.ok(has(read("src/Client/UI/NestSpot.luau"), "gui.MaxDistance = " .. BillboardRules.KINDS.nest.range), "nest sign range")
	local hr = read("src/Client/Blaster/HealthRing.luau")
	t.ok(not has(hr, "nearSet[model] then"), "creature bars only when aimed or hit, not for every creature near you")
	local st = read("src/Client/UI/Stands.luau")
	t.ok(has(st, 'e.model:GetAttribute("FgHidden") ~= true and e ~= panelEntry'), "no board for a hidden stand or the open buy card's stand")
	t.ok(has(read("src/Client/UI/UI.client.luau"), "Hud.blockRects()"), "stand boards keep clear of every HUD block")
end)

------------------------------------------------------------------------ 4
-- a small Instance fake with Roblox's real class tree (reflection database), so IsA matches subclasses
local db = roblox.getReflectionDatabase()
local function isA(cls: string, want: string): boolean
	local c = db:GetClass(cls)
	while c do
		if c.Name == want then
			return true
		end
		c = if c.Superclass then db:GetClass(c.Superclass) else nil
	end
	return false
end
local function fake(cls: string, props: { [string]: any }, parent: any?): any
	local o: any = { ClassName = cls, __children = {}, __attrs = {} }
	for k, v in props do
		o[k] = v
	end
	function o:IsA(w: string): boolean
		return isA(self.ClassName, w)
	end
	function o:GetDescendants(): { any }
		local out = {}
		local function walk(n: any)
			for _, ch in n.__children do
				table.insert(out, ch)
				walk(ch)
			end
		end
		walk(self)
		return out
	end
	function o:GetAttribute(k: string): any
		return self.__attrs[k]
	end
	function o:SetAttribute(k: string, v: any)
		self.__attrs[k] = v
	end
	if parent then
		table.insert(parent.__children, o)
	end
	return o
end

t.test("4: a hidden stand has no visible descendants (the ghost block)", function()
	local stand = fake("Model", {})
	local base = fake("MeshPart", { Transparency = 0, LocalTransparencyModifier = 0, CanQuery = true, CanTouch = true }, stand)
	fake("Part", { Transparency = 0.4, LocalTransparencyModifier = 0, CanQuery = false, CanTouch = false }, stand)
	fake("Decal", { LocalTransparencyModifier = 0 }, base)
	fake("Texture", { LocalTransparencyModifier = 0 }, base)
	fake("Highlight", { Enabled = true }, stand)
	fake("SelectionBox", { Visible = true }, stand)
	fake("BoxHandleAdornment", { Visible = true }, stand)
	fake("CylinderHandleAdornment", { Visible = true }, stand)
	fake("BillboardGui", { Enabled = true }, stand)
	fake("SurfaceGui", { Enabled = true }, base)
	local light = fake("PointLight", { Enabled = false }, base) -- a light the builder left off stays off
	fake("SpotLight", { Enabled = true }, base)
	fake("ParticleEmitter", { Enabled = true }, base)
	fake("Beam", { Enabled = true }, stand)
	fake("Trail", { Enabled = true }, stand)
	fake("Fire", { Enabled = true }, base)
	fake("Sparkles", { Enabled = true }, base)
	fake("ProximityPrompt", { Enabled = true }, base)
	local cd = fake("ClickDetector", { MaxActivationDistance = 32 }, base)
	t.ok(#WorldHide.stillDrawn(stand) > 10, "shown: plenty draws")
	WorldHide.set(stand, true)
	local left = WorldHide.stillDrawn(stand)
	local names = {}
	for _, d in left do
		table.insert(names, d.ClassName)
	end
	t.eq(#left, 0, "hidden: nothing draws (" .. table.concat(names, ", ") .. ")")
	t.eq(base.CanQuery, false, "and nothing can be hit")
	t.eq(cd.MaxActivationDistance, 0, "or clicked")
	WorldHide.set(stand, false)
	t.eq(base.LocalTransparencyModifier, 0, "shown again")
	t.eq(base.CanQuery, true, "queryable again")
	t.eq(light.Enabled, false, "the light that was off stays off")
	t.eq(cd.MaxActivationDistance, 32)
	-- every class Roblox draws in the world has a rule
	for _, cls in { "MeshPart", "UnionOperation", "Decal", "Texture", "Highlight", "SelectionBox", "SphereHandleAdornment",
		"ConeHandleAdornment", "LineHandleAdornment", "ImageHandleAdornment", "BillboardGui", "SurfaceGui", "ParticleEmitter", "Beam",
		"Trail", "Fire", "Smoke", "Sparkles", "PointLight", "SpotLight", "SurfaceLight" } do
		t.ok(WorldHide.ruleFor(fake(cls, {})) ~= nil, cls .. " has a hide rule")
	end
	local sg = read("src/Client/UI/StandGate.luau")
	t.ok(has(sg, "WorldHide.set(inst, not shown)"), "StandGate hides through WorldHide")
	t.ok(not has(sg, 'inst:SetAttribute("FgHidden", false)\n\t\t\ttask.defer(check'), "a streamed-in part never strands a stand hidden")
	local st = read("src/Client/UI/Stands.luau")
	t.ok(has(st, 'on = on and e.model:GetAttribute("FgHidden") ~= true'), "never a goal glow on a hidden stand")
end)

return t.finish()
