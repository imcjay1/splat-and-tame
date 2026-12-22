--!strict
-- Pass 11 QA1: a "LEVEL 2 / +1 skill point" banner showed top-centre at the first tame, inside the tutorial. Every
-- centre or top-centre producer must route through the tutorial hold: Present (FirstSessionModel holds every item
-- until the tutorial ends), Toasts (paused, owner "tutorial"), or TutorialHold (everything else). The table below is
-- the audit; a new producer has to be added to it.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Model = require("../src/Client/UI/TutorialHoldModel")

-- file, the token that proves its route, what it shows
local PRODUCERS: { { string } } = {
	{ "src/Client/Retention/Retention.client.luau", 'TutorialHold.run("levelUp"', "LEVEL N banner, +1 skill point" },
	{ "src/Client/UI/Banners.luau", "TutorialHold.active()", "top banners (flock, rare, ladder, pen full, events)" },
	{ "src/Client/UI/StageBanner.luau", "TutorialHold.active()", "old-stage entering banner" },
	{ "src/Client/UI/StageBanner.luau", "Present.enqueue", "gate cards and beats" },
	{ "src/Client/UI/Notify.luau", "Present.enqueue", "every Notify.popup and Notify.levelUp card" },
	{ "src/Client/UI/LevelUpStage.luau", "LevelUpStage", "big level-up stage (built only by Notify)" },
	{ "src/Client/UI/Celebrations.luau", "Present.enqueue", "island and rebirth celebrations" },
	{ "src/Client/UI/RewardCard.luau", "Present.enqueue", "batched reward card" },
	{ "src/Client/UI/RewardCard.luau", "Toasts.showText", "reward chips" },
	{ "src/Client/UI/RevealCard.luau", "Present.enqueue", "feature reveal cards" },
	{ "src/Client/UI/BlasterReveal.luau", "Notify", "new blaster card" },
	{ "src/Client/UI/StampMoment.luau", "RewardCard", "stage stamp" },
	{ "src/Client/Retention/Sessions.luau", "Banners.showText", "event banner (Banners holds)" },
	{ "src/Client/UI/FirstSession.luau", 'Toasts.setPaused(true, "tutorial")', "every toast" },
}

t.test("every centre / top-centre producer routes through the tutorial hold", function()
	for _, p in PRODUCERS do
		local src = fs.readFile(p[1])
		t.ok(string.find(src, p[2], 1, true) ~= nil, p[1] .. " routes " .. p[3] .. " via " .. p[2])
	end
end)

-- Pass 11 summary11 (Cameron, 18:18: "hundreds of pop-ups one after the other"): every reward and unlock producer
-- above also routes to the ONE unlock summary panel (UnlockSummary) by giving its Present item summary tiles; its own
-- card is only the fallback. file, the token that proves it, what becomes a tile
local SUMMARY: { { string } } = {
	{ "src/Client/UI/RevealCard.luau", 'kind = "feature"', "feature reveal cards" },
	{ "src/Client/Onboarding/UnlockCards.luau", 'kind = "feature"', "unlock cards for features with no reveal" },
	{ "src/Client/Onboarding/Card.luau", "summary = spec.summary", "onboarding Card passthrough" },
	{ "src/Client/UI/RewardCard.luau", "summary = tiles", "batched rewards: level, stamp, badge, achievement, quest, milestone, pet slot" },
	{ "src/Client/UI/Notify.luau", "summary = spec.summary", "Notify.popup passthrough" },
	{ "src/Client/UI/Notify.luau", 'kind = "petlevel"', "pet level-up card" },
	{ "src/Client/UI/Notify.luau", 'kind = "skillpoint"', "level-up skill point, pod and boost rows" },
	{ "src/Client/Retention/Retention.client.luau", 'kind = "level"', "LEVEL N banner and its point" },
	{ "src/Client/UI/StageBanner.luau", "summary = StageBanner.summaryTiles(stage)", "gate moment: stage and first-entry coins" },
	{ "src/Client/UI/Celebrations.luau", 'kind = "island"', "island unlock ribbon" },
	{ "src/Client/UI/BlasterReveal.luau", 'kind = "blaster"', "new blaster card" },
	{ "src/Client/Onboarding/Coach.luau", 'key = "ready"', "end-of-flow READY moment" },
	{ "src/Client/UI/Present.luau", "Present.setCollector", "Present hands tiles to the collector" },
	{ "src/Client/UI/UnlockSummary.luau", "Present.setCollector(collect)", "the collector" },
	{ "src/Client/UI/UI.client.luau", "require(UI.UnlockSummary)", "installed at start" },
}
-- Centre items that stay their own moment: the player has to act (buy, claim, answer) or it is a reset, not a reward.
local NOT_SUMMARY: { [string]: string } = {
	["src/Client/UI/Offers.luau"] = "offer with a buy button",
	["src/Client/UI/BusierOffer.luau"] = "server-hop choice",
	["src/Client/UI/Store/Thanks.luau"] = "the receipt of a real purchase: the player pays, then opens each bought animal in turn; a summary tile would never call its show()",
	["src/Client/Retention/Boosts.client.luau"] = "Roblox favourite prompt (external)",
	["src/Client/UI/UnlockSummary.luau"] = "the summary panel itself",
	["src/Client/UI/RewardCard.luau"] = "its fallback card (the summary route above it is checked in SUMMARY)",
}
local NOT_SUMMARY_IDS = { '"rebirth"', '"rush"', '"rushDone"', '"offline"', '"panel:"', "onboard_" }

t.test("summary11: every reward/unlock producer routes to the one unlock summary", function()
	for _, p in SUMMARY do
		local src = fs.readFile(p[1])
		t.ok(string.find(src, p[2], 1, true) ~= nil, p[1] .. " routes " .. p[3] .. " via " .. p[2])
	end
end)

t.test("summary11: no centre producer is left out (each Present.enqueue / Notify.popup is routed or listed)", function()
	local function walk(dir: string, out: { string })
		for _, n in fs.readDir(dir) do
			local path = dir .. "/" .. n
			if fs.isDir(path) then
				walk(path, out)
			elseif n:match("%.luau$") then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	walk("src/Client", files)
	local bad: { string } = {}
	for _, path in files do
		local src = fs.readFile(path)
		local pos = 1
		while true do
			local a, b = string.find(src, "Present%.enqueue%(%{", pos)
			local c, d = string.find(src, "Notify%.popup%(%{", pos)
			if c and (not a or c < a) then
				a, b = c, d
			end
			if not a then
				break
			end
			local lineStart = a
			while lineStart > 1 and string.sub(src, lineStart - 1, lineStart - 1) ~= "\n" do
				lineStart -= 1
			end
			local isComment = string.find(string.sub(src, lineStart, a), "--", 1, true) ~= nil
			local body = string.sub(src, a, a + 900)
			local ok = isComment or string.find(body, "summary", 1, true) ~= nil or NOT_SUMMARY[path] ~= nil
			if not ok then
				for _, id in NOT_SUMMARY_IDS do
					if string.find(string.sub(body, 1, 260), id, 1, true) then
						ok = true
					end
				end
			end
			if not ok and path == "src/Client/UI/Notify.luau" and string.find(string.sub(src, math.max(1, a - 400), a), "function Notify.offlineEarnings", 1, true) then
				ok = true
			end
			if not ok and path == "src/Client/Onboarding/Director.luau" then
				ok = true -- the onboarding cards (popup = false in pass 11, wordless coach instead)
			end
			if not ok then
				local line = select(2, string.gsub(string.sub(src, 1, a), "\n", "\n")) + 1
				table.insert(bad, path .. ":" .. line)
			end
			pos = (b :: number) + 1
		end
	end
	t.eq(#bad, 0, "centre items with no summary tiles and no reason: " .. table.concat(bad, ", "))
end)

t.test("LevelUpStage is only built by Notify (so it rides Present)", function()
	local users = {}
	local function walk(dir: string)
		for _, n in fs.readDir(dir) do
			local path = dir .. "/" .. n
			if fs.isDir(path) then
				walk(path)
			elseif n:match("%.luau$") and n ~= "LevelUpStage.luau" then
				if string.find(fs.readFile(path), "LevelUpStage.build", 1, true) then
					table.insert(users, path)
				end
			end
		end
	end
	walk("src/Client")
	t.eq(#users, 1, table.concat(users, ","))
	t.eq(users[1], "src/Client/UI/Notify.luau")
end)

t.test("no direct floatText level-up banner outside the hold", function()
	local src = fs.readFile("src/Client/Retention/Retention.client.luau")
	local holdAt = string.find(src, 'TutorialHold.run("levelUp"', 1, true) :: number
	local bannerAt = string.find(src, "RC.level.title", 1, true) :: number
	t.ok(holdAt ~= nil and bannerAt ~= nil and bannerAt > holdAt, "the LEVEL banner is inside TutorialHold.run")
end)

t.test("banners and Sessions do not draw past the hold", function()
	local b = fs.readFile("src/Client/UI/Banners.luau")
	local guard = string.find(b, "if TutorialHold.active() then", 1, true) :: number
	local disp = string.find(b, "display(table.remove(pending, 1)", 1, true) :: number
	t.ok(guard ~= nil and disp ~= nil and guard < disp, "the pump checks the hold before it displays")
end)

t.test("the hold model: queue during the tutorial, one per id, release in order", function()
	local st = Model.new()
	local ran = {}
	t.eq(Model.push(st, false, "a", function() table.insert(ran, "a") end), "now")
	t.eq(Model.push(st, true, "levelUp", function() table.insert(ran, "L2") end), "held")
	t.eq(Model.push(st, true, "banner", function() table.insert(ran, "B") end), "held")
	t.eq(Model.push(st, true, "levelUp", function() table.insert(ran, "L3") end), "held")
	t.eq(Model.count(st), 2, "one per id")
	local e = Model.pop(st)
	while e do
		e.fn()
		e = Model.pop(st)
	end
	t.eq(table.concat(ran, ","), "L3,B", "latest level wins, first-push order kept")
	for i = 1, Model.MAX + 3 do
		Model.push(st, true, "x" .. i, function() end)
	end
	t.eq(Model.count(st), Model.MAX, "bounded")
end)

-- Pass 11 pet popups: the hold is for centre-screen items only. A world-anchored popup above a pet (luck spin, jackpot,
-- shiny, new pet, hatch) is wordless feedback, so it still plays during the tutorial; it must stay world-anchored
-- (seated on the animal every frame, no buttons; live11: on its own layer, as an AlwaysOnTop billboard never showed) so it can never become a centre card that dodges the hold.
t.test("world-anchored pet popups play during the tutorial and stay off the screen layer", function()
	local pop = fs.readFile("src/Client/UI/PetPopup.luau")
	t.ok(string.find(pop, "cam:WorldToViewportPoint(t.last)", 1, true) ~= nil, "PetPopup follows the animal")
	for _, bad in { "TextButton", "Present.", "TutorialHold" } do
		t.ok(not string.find(pop, bad, 1, true), "PetPopup has no " .. bad)
	end
	local spin = fs.readFile("src/Client/UI/LuckSpin.luau")
	t.ok(string.find(spin, "PetPopup.show", 1, true) ~= nil and not string.find(spin, "TutorialHold", 1, true), "LuckSpin is not held")
end)

return t.finish()
