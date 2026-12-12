--!strict
-- Retention funnel (12 Dec): the contract entries, the pure bucket and island rules, and the AnalyticsService wiring.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Contract = require("../src/Shared/Contracts/Analytics")
local Events = require("../src/Shared/Contracts/Events")
local A = require("../src/Server/Analytics/AnalyticsLogic")

local byName: { [string]: any } = {}
for _, f in Contract.Funnel do byName[f.name] = f end

t.test("funnel keeps steps 1 to 14 and adds the nine once-ever steps in order", function()
	t.eq(#Contract.Funnel, 23)
	t.eq(Contract.Funnel[14].name, "TenMinutesPlayed")
	for i, f in Contract.Funnel do
		t.eq(f.step, i)
		if i <= 14 then
			t.ok(f.once == nil, f.name .. " stays an ordered step")
		else
			t.eq(f.once, "firsts", f.name)
			t.eq(f.clientReported, false)
		end
	end
	for _, name in { "FirstPetEquip", "FirstChestFound", "FirstAlphaTamed", "FirstGliderFlight", "Island2Reached", "Island3Reached", "Island4Reached", "FirstRebirth", "FirstQuestClaimed" } do
		t.ok(byName[name] ~= nil, name)
	end
end)

t.test("every retention step has a trigger in AnalyticsService", function()
	local src = fs.readFile("src/Server/Analytics/AnalyticsService.luau")
	for _, needle in {
		'AnalyticsService.first(p.player, "FirstPetEquip")', 'AnalyticsService.first(p.player, "FirstChestFound")',
		'AnalyticsService.first(p.player, "FirstAlphaTamed")', 'AnalyticsService.first(p.player, "FirstRebirth")',
		'AnalyticsService.first(p.player, "FirstQuestClaimed")', 'AnalyticsService.first(player, "FirstGliderFlight")',
		"Logic.ISLAND_FUNNEL[", 'AnalyticsService.custom(player, "SessionBucket"', 'AnalyticsService.custom(p.player, "QuestClaimed"',
		'"QuestsCompletedDay"',
	} do
		t.ok(src:find(needle, 1, true) ~= nil, needle)
	end
	-- the bus names it listens to exist
	for _, n in { "PetEquipped", "ChestOpened", "AlphaTamed", "QuestClaimed", "Rebirth", "IslandUnlocked" } do
		t.ok(Events.Names[n] ~= nil, n)
	end
end)

t.test("custom events added for quests and sessions fit three fields", function()
	for _, name in { "SessionBucket", "QuestClaimed", "QuestsCompletedDay", "SessionEnd" } do
		local e = Contract.Custom[name]
		t.ok(e ~= nil, name)
		t.ok(#e.fields <= 3, name)
		t.eq(e.clientReported, false)
	end
	t.eq(#Contract.Custom.SessionEnd.fields, 3)
end)

t.test("the client cannot send the new events (server only)", function()
	t.eq(select(1, Contract.parseClientValue("QuestClaimed", "5|a|b|c")), nil)
	t.eq(select(1, Contract.parseClientValue("SessionBucket", "5|5m")), nil)
end)

t.test("island 2, 3 and 4 map to their funnel steps; the hub, Meadow and junk map to none", function()
	t.eq(A.ISLAND_FUNNEL.Candy, "Island2Reached")
	t.eq(A.ISLAND_FUNNEL.Crystal, "Island3Reached")
	t.eq(A.ISLAND_FUNNEL.Storm, "Island4Reached")
	t.eq(A.ISLAND_FUNNEL.Meadow, nil); t.eq(A.ISLAND_FUNNEL.Home, nil)
	for _, name in A.ISLAND_FUNNEL do
		t.ok(A.isFirstsStep(byName[name]))
	end
	t.ok(not A.isFirstsStep(byName.FirstTame)); t.ok(not A.isFirstsStep(nil))
end)

t.test("the glider flight hook reads the attribute World/Glider sets", function()
	local glider = fs.readFile("src/Server/World/Glider.luau")
	t.ok(glider:find('Start = "GlideStart"', 1, true) ~= nil)
	t.eq(A.GLIDE_ATTRIBUTE, "GlideStart")
end)

t.test("session buckets: labels, the highest passed, and newly crossed ones", function()
	local b = Contract.SessionBuckets
	t.eq(A.bucketLabel(5), "5m"); t.eq(A.bucketLabel(120), "120m"); t.eq(A.bucketLabel(0), "0m")
	t.eq(A.bucketFor(0.5, b), 0)
	t.eq(A.bucketFor(1, b), 1)
	t.eq(A.bucketFor(9.9, b), 5)
	t.eq(A.bucketFor(10, b), 10)
	t.eq(A.bucketFor(500, b), 120)
	t.eq(#A.newBuckets(0.9, 0, b), 0)
	t.eq(table.concat(A.newBuckets(3.2, 0, b), ","), "1,3")
	t.eq(table.concat(A.newBuckets(3.4, 3, b), ","), "")
	t.eq(table.concat(A.newBuckets(21, 5, b), ","), "10,20", "a late check logs every bucket crossed, once")
	t.eq(table.concat(A.newBuckets(500, 90, b), ","), "120")
	t.eq(#A.newBuckets(500, 120, b), 0)
end)

t.test("session buckets rise and are positive whole minutes", function()
	local last = 0
	for _, b in Contract.SessionBuckets do
		t.ok(b > last and b == math.floor(b))
		last = b
	end
end)

t.test("quest claims reach analytics from the Engine event (names and payload fields line up)", function()
	local flow = fs.readFile("src/Server/Data/QuestFlow.luau")
	for _, field in { "questId =", "kind =", "tier =", "coins =", "totalClaimed =", "claimedToday =", "cap =" } do
		t.ok(flow:find(field, 1, true) ~= nil, field)
	end
	local data = fs.readFile("src/Server/Data/DataService.luau")
	t.ok(data:find("function DataService.markFirst", 1, true) ~= nil)
end)

return t.finish()
