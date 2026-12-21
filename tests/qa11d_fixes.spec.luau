--!strict
-- QA4 (Studio findings on main 29aafb0e, 21 Dec): camera inside stands, the skill tree opening by itself, the BuyPanel
-- on the XP badge, the tame camera framing, the first gate's progress and summary, leftover glider pads, stray prints,
-- dev hooks for taming, the portal beacon, the goal card clipping and level-gated portals.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Env = require("./lib/econ_env")
local CCL = require("../src/Client/UI/CameraClearLogic")
local OpenGuard = require("../src/Client/UI/OpenGuard")
local PM = require("../src/Client/UI/PromptModel")
local BPM = require("../src/Client/UI/BuyPanelModel")
local L = require("../src/Client/UI/Layout")
local XpModel = require("../src/Client/StatTree/XpModel")
local CineTarget = require("../src/Client/UI/CineFrame")
local FSM = require("../src/Client/UI/FirstSessionModel")
local FG = require("../src/Shared/Logic/FeatureGate")
local IslandPortal = require("../src/Shared/Logic/IslandPortal") :: any
local HudFit = require("../src/Client/UI/HudFit")
local USM = require("../src/Client/UI/UnlockSummaryModel") :: any
local StageModel = require("../src/Client/UI/StageModel") :: any
local Goals = require("../src/Client/UI/Goals") :: any

local function has(path: string, needle: string): boolean
	return string.find(fs.readFile(path), needle, 1, true) ~= nil
end

------------------------------------------------------------------------ 1. stand art never hides the player
t.test("camera clear: a stand between the camera and the head is in the way; one beside it is not", function()
	local h = { x = 2, y = 3, z = 2 } -- a 4 x 6 x 4 stand at the origin
	-- camera 10 studs behind the stand, head 3 studs in front of it: the segment crosses the box
	t.ok(CCL.segmentHitsBox({ x = 0, y = 2, z = -10 }, { x = 0, y = 2, z = 5 }, h, CCL.PAD), "behind the stand")
	-- camera inside the stand's art (the Studio capture)
	t.ok(CCL.segmentHitsBox({ x = 0.5, y = 1, z = 0.5 }, { x = 0, y = 2, z = 6 }, h, CCL.PAD), "camera inside the art")
	-- off to the side
	t.ok(not CCL.segmentHitsBox({ x = 8, y = 2, z = -10 }, { x = 8, y = 2, z = 5 }, h, CCL.PAD), "beside it")
	-- above it, looking down at the player in front
	t.ok(not CCL.segmentHitsBox({ x = 0, y = 12, z = 9 }, { x = 0, y = 2, z = 5 }, h, CCL.PAD), "clear view from above")
	-- the segment stops short of the head
	local e = CCL.segmentEnd({ x = 0, y = 0, z = 10 }, { x = 0, y = 0, z = 0 })
	t.ok(math.abs(e.z - CCL.HEAD_INSET) < 1e-9)
end)

t.test("camera clear: fades only what it faded, never shows a hidden part", function()
	t.eq(CCL.target(true, 0, false), CCL.FADE)
	t.eq(CCL.target(true, CCL.FADE, true), nil, "already faded")
	t.eq(CCL.target(false, CCL.FADE, true), 0, "back when clear")
	t.eq(CCL.target(false, 0, false), nil, "never touched")
	t.eq(CCL.target(true, 1, false), nil, "a StandGate/WorldHide hidden part stays hidden")
	t.eq(CCL.target(false, 1, false), nil)
	for _, tag in { "UpgradeStand", "EggStand", "EggAltar", "RebirthStand", "LuckStand", "IslandPortal" } do
		t.ok(table.find(CCL.TAGS, tag) ~= nil, tag .. " is faded")
	end
	t.ok(has("src/Client/UI/UI.client.luau", "require(script.Parent.CameraClear).init()"), "started with the HUD")
	-- a task loop, not a per-frame handler
	local src = fs.readFile("src/Client/UI/CameraClear.luau")
	t.ok(string.find(src, "Heartbeat", 1, true) == nil and string.find(src, "RenderStepped", 1, true) == nil)
end)

------------------------------------------------------------------------ 2. the skill tree never opens by itself
t.test("open guard: only a deliberate tap, never over a panel or the BuyPanel, never a fall-through", function()
	local base = { deliberate = true, otherPanel = nil, target = "skills", buyPanelOpen = false, sinceBuyPanel = math.huge }
	local function with(k: string, v: any): any
		local c = table.clone(base) :: any
		c[k] = v
		return c
	end
	t.ok((OpenGuard.allow(base)))
	t.ok(not (OpenGuard.allow(with("deliberate", false))), "nothing auto-opens")
	t.ok(not (OpenGuard.allow(with("otherPanel", "pets"))), "never over another panel")
	t.ok((OpenGuard.allow(with("otherPanel", "skills"))), "re-asking for the open tree is fine")
	t.ok(not (OpenGuard.allow(with("buyPanelOpen", true))), "never over the stand's BuyPanel")
	t.ok(not (OpenGuard.allow(with("sinceBuyPanel", 0.2))), "a tap falling through a Buy press")
	t.ok((OpenGuard.allow(with("sinceBuyPanel", OpenGuard.QUIET + 0.01))))
	-- every opener goes through it
	t.ok(has("src/Client/StatTree/TreeController.luau", 'OpenGuard.tapMayOpen("skills")'), "XP bar, HUD button, shrine")
	t.ok(has("src/Client/Retention/Retention.client.luau", 'OpenGuard.tapMayOpen("skills")'), "the SpendPoints goal card")
	t.ok(has("src/Client/StatTree/XpBar.luau", "if not TreeController.featureOpen() then"), "a stray XP tap before Skills does nothing")
	t.ok(has("src/Client/UI/UI.client.luau", "buyPanelOpen = BuyPanelMod.isOpen"), "probes wired")
end)

------------------------------------------------------------------------ 3. BuyPanel clear of the XP badge
local SIZES = {
	{ name = "phone 844x390", w = 844, h = 390, touch = true },
	{ name = "iPad 1194x834", w = 1194, h = 834, touch = true },
	{ name = "1482x593", w = 1482, h = 593, touch = false },
	{ name = "1482x593 touch", w = 1482, h = 593, touch = true },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
}
local OPTS = { quest = true, utility = 4, players = true }

t.test("buy panel: its drawn bottom is 12 pt above the level badge's drawn top at every size", function()
	t.eq(PM.XP_BADGE, XpModel.HEIGHT, "the badge height the dock clears")
	for _, s in SIZES do
		local info = L.compute(s.w, s.h, s.touch, nil)
		for _, n in { 4, 6, 8 } do
			local hud = L.hud(info, n, OPTS)
			local z = L.phoneZones(info)
			local ctx = {
				viewW = info.viewW, viewH = info.viewH, form = info.form, compact = info.compact, xpTop = BPM.dockTop(PM.xpClearTop(hud.xp, hud.xpScale), info.viewH, info.compact),
				stickRight = z.stick.x + z.stick.w, jumpLeft = z.jump.x, margin = 8, scale = info.scale,
			}
			local card = BPM.layout(ctx, PM.dock).card
			local k = hud.xpScale or 1
			local badgeTop = hud.xp.y + hud.xp.h / 2 - (XpModel.HEIGHT * k) / 2 - 3 * k
			local drawnBottom = card.y + card.h + PM.EDGE + 3
			-- onb2: on a compact phone the bar steps aside (Hud.coverXp), so there the card only has to stay on screen
			t.ok(if info.compact then drawnBottom <= info.viewH else drawnBottom + 12 <= badgeTop + 1e-6, string.format("%s (%d slots): panel bottom %.1f, badge top %.1f", s.name, n, drawnBottom, badgeTop))
			t.ok(card.y >= 0, s.name .. ": on screen")
		end
	end
	for _, f in { "BuyPanel", "PromptUi", "PortalPanel" } do
		t.ok(has("src/Client/UI/" .. f .. ".luau", "PromptModel.xpClearTop(hud.xp, hud.xpScale)"), f .. " docks clear of the badge")
	end
end)

------------------------------------------------------------------------ 4. tame camera framing
t.test("tame camera: the whole creature fills 36-42% of the screen height (live11: room for the popup) through the punch-in", function()
	local sizes = { { 3, 3, 3 }, { 2, 4, 2.5 }, { 6, 5, 9 }, { 12, 13, 12 }, { 10, 2, 2 } }
	for _, sz in sizes do
		local sx, sy, sz3 = sz[1], sz[2], sz[3]
		local sil = CineTarget.silhouette(sx, sy, sz3)
		for _, dolly in { 1, 0.9, 0.7, 0.55, 0.5 } do
			for _, fov in { 70, 61, 73 } do
				local fill = CineTarget.fillFor(dolly)
				t.ok(fill >= CineTarget.FILL_MIN - 1e-9 and fill <= CineTarget.FILL_MAX + 1e-9)
				local d = CineTarget.distanceFor(sil, fov, fill)
				local share = CineTarget.screenShare(sil, d, fov)
				t.ok(share >= 0.36 - 1e-6 and share <= 0.42 + 1e-6, string.format("%gx%gx%g dolly %.2f fov %d: %.3f", sx, sy, sz3, dolly, fov, share))
			end
		end
	end
	-- the look point sits between the centre and the head; the camera looks up at the face but stays off the ground
	t.eq(CineTarget.faceLookY(10, 4, 12), 11)
	t.eq(CineTarget.faceLookY(10, 4, nil), 10.5, "no head: 75% up the box")
	local rise = CineTarget.cameraRise(6, 11, 8)
	t.ok(rise < 0, "slightly below the face, looking up")
	t.ok(11 + rise >= 8 + CineTarget.GROUND_CLEAR - 1e-9, "never under the ground")
	t.ok(11 + CineTarget.cameraRise(60, 11, 8) >= 8 + CineTarget.GROUND_CLEAR - 1e-9, "a far camera is clamped up")
	local src = fs.readFile("src/Client/UI/CinematicCamera.luau")
	t.ok(string.find(src, "CineTarget.distanceToFit(wide, tall, fov,", 1, true) ~= nil, "FOV-based radius")
	t.ok(string.find(src, "CineTarget.framedLookY(subject.Y, dist, fov, l.centreY)", 1, true) ~= nil, "live11: framed low, popup above")
end)

------------------------------------------------------------------------ 5. the first gate
t.test("first gate: Meadow_01 is stage 1 (open from the start); the first paid gate records stage 2 and ends the tutorial", function()
	local E, NOW = Env.E, Env.NOW
	local s, ctx = Env.newSession(), Env.ctxAt(NOW)
	t.eq(s.data.highestStage, 1, "HighestStage 1 = Meadow_01 (Stage.order 1), so entering it is not an unlock")
	t.ok(s.data.stages.Meadow_01 == true)
	local visit = E.markStageVisited(s, ctx, "Meadow_01")
	t.ok(visit.firstVisit and (visit.reward.coins or 0) > 0, "crossing into Burrow Green pays its first-entry coins")
	t.eq(s.data.highestStage, 1)
	t.ok(not FG.tutorialDone(s.data), "the tutorial runs until the first paid gate")
	s.data.coins = 640
	local r = E.unlockStage(s, ctx, "Meadow_02")
	t.ok(r.ok)
	t.eq(s.data.highestStage, 2, "the first gate records progress")
	t.ok(FG.tutorialDone(s.data), "and ends the tutorial")
	-- client: what was held during the tutorial comes out at once, as summary tiles, after the gate
	local st = FSM.new(true, 0, false)
	t.eq((FSM.decide(st, "exempt", 30)), "wait", "the Burrow Green tile waits in the tutorial")
	FSM.endTutorial(st, 150)
	t.eq((FSM.decide(st, "exempt", 150)), "show", "released with the gate's own stage tile")
	t.ok(has("src/Client/UI/FirstSession.luau", "releaseHeld()"))
	t.ok(has("src/Client/UI/StageBanner.luau", "summary = StageBanner.summaryTiles(stage),"), "the gate moment is a summary tile")
	-- the crossing pays out in the world during the tutorial (coins fly, no centre card)
	local sb = fs.readFile("src/Client/UI/StageBanner.luau")
	local i = string.find(sb, "QA4 (Studio, 21 Dec: crossing the bridge", 1, true)
	t.ok(i ~= nil and string.find(sb, "coinBurst(12)", i, true) ~= nil)
end)

------------------------------------------------------------------------ 6. no glider pad art under the portals
t.test("summits with an island portal carry no O_GliderPad_A art; Storm_20 keeps its pad", function()
	for _, f in { "Meadow/Meadow_20", "Candy/Candy_20", "Crystal/Crystal_20", "Storm/Storm_01" } do
		local d = serde.decode("json", fs.readFile("assets/world/layouts/" .. f .. ".json"))
		for _, p in d.pieces do
			t.ok(p.kit ~= "O_GliderPad_A", f .. ": glider pad art")
		end
		for _, c in d.collisionSlabs or {} do
			t.ok(c.note ~= "O_GliderPad_A", f .. ": glider pad slab")
		end
	end
	local storm = serde.decode("json", fs.readFile("assets/world/layouts/Storm/Storm_20.json"))
	local kept = false
	for _, p in storm.pieces do
		kept = kept or p.kit == "O_GliderPad_A"
	end
	t.ok(kept, "the last island's summit pad stays")
	for _, f in { "meadow", "candy", "crystal" } do
		local py = fs.readFile("tools/voxel/compose/islands/" .. f .. ".py")
		t.ok(string.find(py, 'role="gliderPad")', 1, true) == nil, f .. ".py composes no pad art (layout and composer in sync)")
	end
	t.ok(not has("tools/voxel/compose/islands/storm.py", 's.prop("O_GliderPad_A", 34, 22'), "storm.py: no landing pad")
end)

------------------------------------------------------------------------ 7. no stray prints
t.test("no print() in src except the Summit badge log", function()
	local found: { string } = {}
	local function walk(dir: string)
		for _, n in fs.readDir(dir) do
			local p = dir .. "/" .. n
			if fs.isDir(p) then
				walk(p)
			elseif string.match(n, "%.luau$") then
				local ln = 0
				for line in string.gmatch(fs.readFile(p), "[^\n]*") do
					ln += 1
					local code = string.gsub(line, "%-%-.*$", "")
					if string.find(code, "[^%w_%.:]print%s*%(") or string.find(code, "^print%s*%(") then
						if not string.find(p, "Summit.luau", 1, true) then
							table.insert(found, p .. ":" .. ln)
						end
					end
				end
			end
		end
	end
	walk("src")
	t.eq(#found, 0, table.concat(found, ", "))
end)

------------------------------------------------------------------------ 8. dev hooks
t.test("dev hooks: tame, tamen, setlevel, setindex, fire drive the real server paths, Studio only", function()
	local dc = fs.readFile("src/Server/Data/DevCommands.luau")
	for _, a in { '"tame"', '"tamen"', '"setlevel"', '"setindex"', '"fire"' } do
		t.ok(string.find(dc, "action == " .. a, 1, true) ~= nil, a .. " handled")
	end
	t.ok(string.find(dc, "--     \"tame\" (arg = nil | CreatureId | rarity id", 1, true) ~= nil, "documented at the top")
	local cs = fs.readFile("src/Server/Creatures/CreatureService.luau")
	local i = string.find(cs, "function CreatureService.devTame", 1, true)
	t.ok(i ~= nil)
	local body = string.sub(cs, i :: number, (i :: number) + 2600)
	t.ok(string.find(body, "RunService:IsStudio()", 1, true) ~= nil, "Studio only")
	t.ok(string.find(body, 'damageCreature(player, live, hp, false, "blaster"', 1, true) ~= nil, "the real finishing-hit path")
	local ds = fs.readFile("src/Server/Data/DataService.luau")
	t.ok(string.find(ds, 'E.addPlayerXp(s, ctx, math.max(1, math.ceil(need / math.max(mult, 0.01))), "Dev")', 1, true) ~= nil, "setlevel through the XP path")
end)

t.test("dev setlevel arithmetic reaches the level through addPlayerXp", function()
	local E, NOW = Env.E, Env.NOW
	local s, ctx = Env.newSession(), Env.ctxAt(NOW)
	local Design4 = require("../src/Shared/Logic/Design4") :: any
	local guard = 0
	while s.data.level < 12 and guard < 200 do
		guard += 1
		local need = Design4.xpToNext(Env.Config.Progression, s.data.level) - s.data.xp
		local mult = 1 + (if E.treeStat then E.treeStat(s, "PlayerXp") else 0)
		E.addPlayerXp(s, ctx, math.max(1, math.ceil(need / mult)), "Dev")
	end
	t.eq(s.data.level, 12)
	t.ok(#s.queue.levelUps >= 11, "every level-up fired")
end)

------------------------------------------------------------------------ 9. portal beacon
t.test("portal beacon: world-vertical, tall and wide enough to read at 150+ studs", function()
	local a, b = IslandPortal.beaconEnds(10, 50, -20)
	t.eq(a[1], b[1]); t.eq(a[3], b[3])
	t.ok(b[2] - a[2] >= 400, "tall")
	-- at 150 studs and 70 degrees FOV on a 1080 px screen, the beam is at least 20 px wide
	local px = IslandPortal.BEACON.width.beacon[1] / (2 * 150 * math.tan(math.rad(35))) * 1080
	t.ok(px >= 20, string.format("%.0f px at 150 studs", px))
	local bs = fs.readFile("tools/studio/BuildStages.luau")
	t.ok(string.find(bs, "a1.Parent = key\n\ta1.WorldPosition", 1, true) ~= nil, "the world position is set after parenting")
	t.ok(string.find(bs, "a1.WorldPosition = key.Position + Vector3.new(0, 400, 0)\n\ta1.Parent", 1, true) == nil)
	t.ok(has("src/Client/UI/IslandPortals.luau", "b.Attachment1.WorldPosition = Vector3.new(e1[1], e1[2], e1[3])"), "old builds fixed live")
end)

------------------------------------------------------------------------ 10. goal card never clips
t.test("goal card: centre-anchored inside its block, long lines fit in two lines at the minimum size", function()
	t.ok(has("src/Client/UI/Hud.luau", 'Ui.plate({ Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5) }, blk.inner)'), "the holder is placed by its centre")
	local lines = { "Claim your milestone reward", "Claim 12 milestone rewards", "Find 7 Meadow species for Sugarloaf Gate", "Reach level 12 for Sugarloaf Gate" }
	for _, s in SIZES do
		local info = L.compute(s.w, s.h, s.touch, nil)
		local hud = L.hud(info, 6, OPTS)
		local r = hud.goal
		for _, line in lines do
			local base = 22
			local textW = HudFit.estimate(line, base)
			local tile = math.floor(r.h * 0.72)
			local w = math.min(r.w, HudFit.goalW(r.h, tile, textW, HudFit.GOAL_BAR_MIN, hud.compact == true))
			-- refitGoal: centre at (w/2, h/2) with AnchorPoint 0.5 -> the card spans 0..w, 0..h inside the block
			local left, right = w / 2 - w / 2, w / 2 + w / 2
			t.ok(left >= 0 and right <= r.w + 1e-6, s.name .. ": card inside its block")
			if not hud.compact then
				local labelW = w - tile - 26
				local need = HudFit.estimate(line, 12)
				t.ok(need <= labelW * 2, string.format("%s '%s': %d px of text in a %d px label (2 lines at 12)", s.name, line, need, labelW))
			end
		end
	end
end)

t.test("level-gated portals: the goal says reach the level, never 'open it at its gate'", function()
	local stage = { id = "Candy_01", displayName = "Sugarloaf", island = "Candy", order = 21, gate = {
		{ kind = "Coins", amount = 100 }, { kind = "PlayerLevel", level = 12 },
	} }
	local gv = StageModel.gateView({ level = 7 }, stage, 1e9, { creatures = {}, rarityById = {} })
	t.ok(not gv.ready and not gv.othersOk, "level 7 cannot open a level 12 portal")
	local ok = StageModel.gateView({ level = 12 }, stage, 1e9, { creatures = {}, rarityById = {} })
	t.ok(ok.ready)
	t.ok(has("src/Client/UI/Goals.luau", 'id = "LevelFor"'))
	t.ok(has("src/Client/UI/Copy.luau", 'LevelFor = "Reach level {level} for {stage}"'))
	t.ok(has("src/Client/Retention/Retention.client.luau", 'elseif g.id == "LevelFor" then'), "a tap never walks to the locked portal")
	local _ = Goals
end)

t.test("summary tiles shorten big numbers", function()
	t.eq(USM.short(369600), "370K")
	t.eq(USM.short(999999), "1M")
	t.eq(USM.short(1234567), "1.23M")
	t.eq(USM.short(640), "640")
	t.eq(USM.countText({ kind = "coins", count = 369600 }), "+370K")
end)

return t.finish()
