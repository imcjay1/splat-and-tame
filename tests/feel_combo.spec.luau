--!strict
-- Pass 9 tame combos: the server's ComboLogic (window, cap, banked bonus, analytics steps), the Combat.combo config,
-- the ComboState remote and the Combo coin reason.
local t = require("./lib/t")
local Combat = require("../src/Shared/Config/Combat")
local Schema = require("../src/Shared/Config/Schema")
local Remotes = require("../src/Shared/Contracts/Remotes")
local Events = require("../src/Shared/Contracts/Events")
local Analytics = require("../src/Shared/Contracts/Analytics")
local ComboLogic = require("../src/Server/Feel/ComboLogic")

local CFG = Combat.combo :: any

t.test("combo: tames inside the window climb to x10 and stop there; a late tame starts over", function()
	local st = ComboLogic.new()
	t.eq(ComboLogic.onTame(st, 100, CFG), 1)
	t.eq(ComboLogic.onTame(st, 105, CFG), 2)
	t.eq(ComboLogic.onTame(st, 105 + CFG.windowSeconds, CFG), 3, "exactly on the window still counts")
	local now = 105 + CFG.windowSeconds
	for _ = 1, 20 do
		now += 1
		ComboLogic.onTame(st, now, CFG)
	end
	t.eq(st.count, 23, "the count goes on past maxStep (the Combo25 and Combo50 achievements)")
	t.eq(ComboLogic.bonus(23, 10, CFG), ComboLogic.bonus(CFG.maxStep, 10, CFG), "but the bonus stopped growing at maxStep")
	t.eq(st.best, 23)
	t.eq(ComboLogic.onTame(st, now + CFG.windowSeconds + 0.01, CFG), 1, "a break starts a new combo")
	t.eq(st.best, 23, "the peak is remembered")
	local capped = ComboLogic.new()
	for i = 1, 1200 do
		ComboLogic.onTame(capped, i, CFG)
	end
	t.eq(capped.count, CFG.chainCap, "a safety cap")
	t.ok(ComboLogic.expired(st, now + CFG.windowSeconds * 3, CFG))
	-- a clock that runs backwards (a server hiccup) never extends a combo
	local st2 = ComboLogic.new()
	ComboLogic.onTame(st2, 50, CFG)
	t.eq(ComboLogic.onTame(st2, 40, CFG), 1)
end)

t.test("combo: the bonus is income x seconds per step, capped, with a floor; nothing below x2", function()
	local ips = 10
	t.eq(ComboLogic.bonus(1, ips, CFG), 0)
	t.eq(ComboLogic.bonus(2, ips, CFG), math.floor(ips * CFG.bonusIncomeSecondsPerStep))
	t.eq(ComboLogic.bonus(3, ips, CFG), math.floor(ips * CFG.bonusIncomeSecondsPerStep * 2))
	local capped = math.floor(ips * CFG.maxBonusIncomeSeconds)
	t.eq(ComboLogic.bonus(CFG.maxStep, ips, CFG), math.min(capped, math.floor(ips * CFG.bonusIncomeSecondsPerStep * (CFG.maxStep - 1))))
	t.eq(ComboLogic.bonus(999, ips, CFG), ComboLogic.bonus(CFG.maxStep, ips, CFG), "a forged count is clamped")
	t.eq(ComboLogic.bonus(5, 0, CFG), CFG.minBonusCoins, "zero income still pays the floor")
	t.eq(ComboLogic.bonus(5, -50, CFG), CFG.minBonusCoins)
	t.eq(ComboLogic.bonus(5, 0 / 0, CFG), CFG.minBonusCoins)
	t.eq(ComboLogic.bonus(0 / 0, 10, CFG), 0)
	-- never more than maxBonusIncomeSeconds of the creature's income
	for k = 2, CFG.maxStep do
		t.ok(ComboLogic.bonus(k, 1000, CFG) <= 1000 * CFG.maxBonusIncomeSeconds)
	end
end)

t.test("combo: banked at the peak - a full x10 run pays every step and a break takes nothing back", function()
	local st = ComboLogic.new()
	local banked, now = 0, 0
	for _ = 1, 10 do
		now += 2
		banked += ComboLogic.bonus(ComboLogic.onTame(st, now, CFG), 20, CFG)
	end
	local before = banked
	ComboLogic.onTame(st, now + 100, CFG) -- the combo ran out; a fresh tame
	t.eq(banked, before, "nothing is clawed back")
	t.ok(before > 0)
end)

t.test("combo: blaster sources only; analytics steps once per combo", function()
	t.ok(ComboLogic.counts("Tag", CFG) and ComboLogic.counts("Flock", CFG) and ComboLogic.counts("Alpha", CFG))
	t.ok(ComboLogic.counts("Lure", CFG) and ComboLogic.counts("Pity", CFG), "Lure and Pity tames count (coordinator, pass 9)")
	t.ok(not ComboLogic.counts("Egg", CFG) and not ComboLogic.counts(nil, CFG))
	local st = ComboLogic.new()
	local hits = {}
	for i = 1, 12 do
		ComboLogic.onTame(st, i, CFG)
		local m = ComboLogic.milestone(st, CFG)
		if m then
			table.insert(hits, m)
		end
	end
	t.eq(table.concat(hits, ","), "3,5,10")
	for i = 13, 60 do
		ComboLogic.onTame(st, i, CFG)
		local m = ComboLogic.milestone(st, CFG)
		if m then
			table.insert(hits, m)
		end
	end
	t.eq(table.concat(hits, ","), "3,5,10,25,50")
	ComboLogic.onTame(st, 500, CFG)
	ComboLogic.onTame(st, 501, CFG)
	ComboLogic.onTame(st, 502, CFG)
	t.eq(ComboLogic.milestone(st, CFG), 3, "a new combo logs its steps again")
end)

t.test("combo config passes Schema; a jackpot cap or egg source is caught", function()
	local errs: { string } = {}
	Schema.validateFeel9(Combat, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	for _, change in { { "maxBonusIncomeSeconds", 600 }, { "maxStep", 50 }, { "windowSeconds", 1 } } do
		local bad = table.clone(Combat) :: any
		bad.combo = table.clone(Combat.combo)
		bad.combo[change[1]] = change[2]
		local n = 0
		Schema.validateFeel9(bad, function()
			n += 1
		end)
		t.ok(n >= 1, change[1] .. " caught")
	end
	local eggs = table.clone(Combat) :: any
	eggs.combo = table.clone(Combat.combo)
	eggs.combo.sources = { Tag = true, Egg = true }
	local n = 0
	Schema.validateFeel9(eggs, function()
		n += 1
	end)
	t.ok(n >= 1, "eggs never count")
end)

t.test("contracts: ComboState remote, Combo coin reason, ComboReached analytics", function()
	local r = Remotes.ComboState :: any
	t.ok(r ~= nil)
	t.eq(r.dir, "S2C")
	t.eq(r.kind, "Event")
	t.eq(#r.args, 4)
	t.eq(r.args[1].name, "combo")
	t.eq(Events.CoinReason.Combo, "Combo")
	local a = Analytics.Custom.ComboReached :: any
	t.ok(a and a.value == "combo" and #a.fields <= 3 and a.clientReported == false)
	t.ok(string.find((Remotes.Notify :: any).notes, "ComboIntro", 1, true) ~= nil)
end)

return t.finish()
