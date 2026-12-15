--!strict
-- Pass 9 follow-ups (feel/juice9b): one toast on a team tame, the TEAM TAME stamp's words and sound, combo peaks
-- reported to achievements, and reduce-motion turning off the hit-stop, the FOV punch and the shake.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Combat = require("../src/Shared/Config/Combat")
local Copy = require("../src/Client/UI/Copy")
local Sounds = require("./lib/sounds") -- pass 9 audio: UI.Sounds is built from Config.Sounds (needs Roblox); this is the same table
local CollectRule = require("../src/Client/UI/CollectRule")

t.test("team tame: no Collected toast (the TeamTame toast is the one toast); solo tames unchanged", function()
	local solo = { creatureId = "PuffBun", rarity = "Common", finish = "None" }
	t.ok(CollectRule.toast(solo, "Puff Bun", nil) ~= nil)
	t.ok(not CollectRule.isTeam(solo))
	local team = { creatureId = "PuffBun", rarity = "Common", finish = "None", teamUserIds = { 2, 3 } }
	t.ok(CollectRule.isTeam(team))
	t.eq(CollectRule.toast(team, "Puff Bun", nil), nil)
	local helper = { creatureId = "PuffBun", rarity = "Common", finish = "None", assist = true, teamUserIds = { 9 } }
	t.eq(CollectRule.toast(helper, "Puff Bun", nil), nil, "helpers too")
	t.ok(not CollectRule.isTeam({ creatureId = "PuffBun", teamUserIds = {} }), "an empty team is a solo tame")
	t.ok(string.find(Copy.toasts.TeamTame.text, "{creature}", 1, true) ~= nil, "the finisher's toast names the creature")
	t.ok(string.find(Copy.toasts.TeamTameAssist.text, "{creature}", 1, true) ~= nil)
end)

t.test("team tame stamp: words in the copy table, a sound key with a real fallback", function()
	t.eq(Copy.combat.teamTame, "Team tame!")
	local cue = (Combat.feelSounds :: any).teamTame
	t.ok(cue and cue.key == "teamTameStamp")
	t.ok(type((Sounds.ids :: any)[cue.fallback]) == "string" and (Sounds.ids :: any)[cue.fallback] ~= "")
	local tm = fs.readFile("src/Client/Blaster/TameMoment.luau")
	t.ok(string.find(tm, "function TameMoment.teamTame", 1, true) ~= nil)
	local ctl = fs.readFile("src/Client/Blaster/BlasterController.luau")
	t.ok(string.find(ctl, "TameMoment.teamTame(team)", 1, true) ~= nil, "the controller shows it on teamUserIds")
end)

t.test("combo peaks reach AchievementService.reportCombo (the Combo10/25/50 achievements)", function()
	local src = fs.readFile("src/Server/Feel/ComboService.luau")
	t.ok(string.find(src, "reportCombo(player, count)", 1, true) ~= nil)
	t.ok(string.find(src, "AchievementService", 1, true) ~= nil)
	local A = require("../src/Shared/Config/Achievements") :: any
	for _, a in A.list do
		if a.metric == "bestCombo" then
			t.ok(a.target <= (Combat.combo :: any).chainCap, a.id .. " is reachable")
		end
	end
end)

t.test("reduce motion: FxSettings follows UI Motion; hit-stop, FOV punch and shake all check it", function()
	local fx = fs.readFile("src/Client/Blaster/FxSettings.luau")
	t.ok(string.find(fx, "isReduced", 1, true) ~= nil, "FxSettings.reduced asks Motion.isReduced")
	for _, f in { "HitStop", "CritFov", "CameraBounce" } do
		local src = fs.readFile("src/Client/Blaster/" .. f .. ".luau")
		t.ok(string.find(src, "FxSettings.reduced()", 1, true) ~= nil, f .. " checks reduced motion")
	end
	local hs = fs.readFile("src/Client/Blaster/HitStop.luau")
	local holdAt = string.find(hs, "function HitStop.hold", 1, true) or 0
	local reducedAt = string.find(hs, "FxSettings.reduced()", holdAt, true) or math.huge
	local setAt = string.find(hs, "holds[model] = os.clock()", holdAt, true) or 0
	t.ok(reducedAt < setAt, "the hold is skipped before it is set")
end)

return t.finish()
