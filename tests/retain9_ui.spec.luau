--!strict
-- Pass 9 boosts on screen (docs/retention9.md R2, R4, R6, R8): the HUD boost chip's text and placement on every
-- device class, its fan tile on compact phones, the welcome-back card's boost row, and the copy.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local BM = require("../src/Client/UI/BoostModel")
local BoostCopy = require("../src/Client/UI/BoostCopy") :: any
local Copy = require("../src/Client/UI/Copy") :: any
local O = require("../src/Client/UI/OfflineModel")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
local BoostsCfg = require("../src/Shared/Config/Boosts") :: any
Kit7.use(T7)

local NOW = 1_800_000_000

------------------------------------------------------------------------ chip text
t.test("chip entries: welcome-back timer first, then friends, then group", function()
	local on = table.clone(BoostsCfg)
	on.group = table.clone(BoostsCfg.group)
	on.group.groupId = 777
	local list = BM.entries({ now = NOW, comebackUntil = NOW + 1085, friends = 2, groupMember = true }, on, BoostCopy.chip)
	t.eq(#list, 3)
	t.eq(list[1].kind, "comeback")
	t.eq(list[1].text, "2x coins 18:05")
	t.eq(list[2].text, "2 friends: +20% coins")
	t.eq(list[3].text, "Group +5% luck")
	-- 5 friends count as 3; the group line waits for the group id; an ended boost is gone
	local capped = BM.entries({ now = NOW, comebackUntil = NOW - 1, friends = 5, groupMember = true }, BoostsCfg, BoostCopy.chip)
	t.eq(#capped, 1)
	t.eq(capped[1].text, "3 friends: +30% coins")
	t.eq(#BM.entries({ now = NOW }, BoostsCfg, BoostCopy.chip), 0, "nothing running: no chip")
	t.eq(BM.entries({ now = NOW, friends = 1 }, BoostsCfg, BoostCopy.chip)[1].text, "1 friend: +10% coins")
end)

t.test("chip text: first entry and +N, short form when narrow; clock format", function()
	local list = BM.entries({ now = NOW, comebackUntil = NOW + 60, friends = 3 }, BoostsCfg, BoostCopy.chip)
	t.eq(BM.text(list, 230, BoostCopy.chip.more), "2x coins 1:00  +1")
	local friendsOnly = BM.entries({ now = NOW, friends = 3 }, BoostsCfg, BoostCopy.chip)
	t.eq(BM.text(friendsOnly, BM.MIN_W, BoostCopy.chip.more), "Friends +30%")
	t.eq(BM.text({}, 200, BoostCopy.chip.more), nil)
	t.eq(BM.clock(3723), "1:02:03")
	t.eq(BM.clock(-5), "0:00")
	t.ok(BM.want("Friends +30%") >= BM.MIN_W and BM.want(string.rep("x", 80)) == BM.MAX_W)
end)

------------------------------------------------------------------------ placement
local DEVICES = {
	{ "iPad landscape 1024x768", 1024, 768, true },
	{ "iPad landscape 1180x820", 1180, 820, true },
	{ "iPad portrait 820x1180", 820, 1180, true },
	{ "iPad Pro 1366x1024", 1366, 1024, true },
	{ "PC 1280x720", 1280, 720, false },
	{ "PC 1199x655", 1199, 655, false },
	{ "PC 1920x1080", 1920, 1080, false },
}
local COMPACT = {
	{ "iPhone 14 landscape 844x390", 844, 390 },
	{ "iPhone 14 HUD frame 750x330", 750, 330 },
	{ "iPhone SE landscape 667x375", 667, 375 },
	{ "iPhone 14 Plus 932x430", 932, 430 },
}

local function overlaps(a: any, b: any, gap: number): boolean
	if a.w <= 0 or a.h <= 0 or b.w <= 0 or b.h <= 0 then
		return false
	end
	return a.x < b.x + b.w + gap - 1e-6 and b.x < a.x + a.w + gap - 1e-6 and a.y < b.y + b.h + gap - 1e-6 and b.y < a.y + a.h + gap - 1e-6
end

t.test("tablets and PCs: the chip stands clear of every HUD block, the centre box and the touch zones", function()
	for _, d in DEVICES do
		local info = L.compute(d[2], d[3], d[4], nil)
		local r = L.hud(info, 6, { quest = true, utility = 4, players = d[4] })
		for _, want in { BM.MAX_W, 130 } do
			local p = BM.place(r, info, L, want)
			t.ok(p ~= nil, d[1] .. ": a spot for a " .. want .. " px chip")
			local c = p :: any
			t.ok(c.w >= BM.MIN_W and c.w <= want, d[1] .. ": width " .. c.w)
			local gap = L.groupPx(info)
			t.ok(not overlaps(c, L.drawn(r.coins, true), gap), d[1] .. ": clear of the coin plate")
			for _, key in { "goal", "quest", "strip", "gateChip", "side", "utility", "players", "xp", "toasts", "tip" } do
				t.ok(not overlaps(c, L.drawn(r[key]), gap), d[1] .. ": " .. want .. " px chip clear of " .. key)
			end
			t.ok(not overlaps(c, r.centre, 0), d[1] .. ": outside the centre box")
			for _, k in r.keepOuts or {} do
				t.ok(not overlaps(c, k, 0), d[1] .. ": outside the touch zones")
			end
			local m = L.hudMargins(info)
			t.ok(c.x >= m.left and c.y >= m.top and c.x + c.w <= info.viewW - m.right + 1e-6, d[1] .. ": inside the margins")
			-- 30 design px tall: at least 24 pt on screen
			t.ok(c.h * info.scale >= 24, d[1] .. ": readable height")
		end
	end
end)

t.test("compact phones: no standing chip; a 44 pt tile in the fan's free cell instead", function()
	for _, d in COMPACT do
		local info = L.compute(d[2], d[3], true, nil)
		t.ok(info.compact, d[1] .. " is compact")
		local r = L.hud(info, 6, { quest = true, utility = 4, players = true })
		t.eq(BM.place(r, info, L, BM.MAX_W), nil, d[1] .. ": nothing added to the standing HUD")
		local cell = BM.fanCell(r, 5) :: any
		t.ok(cell ~= nil, d[1] .. ": the fan has a free cell")
		t.ok(cell.w * info.scale >= 44 - 1e-6, d[1] .. ": the tile is a 44 pt target")
		t.ok(cell.x >= 0 and cell.y >= 0 and cell.x + cell.w <= r.utility.w + 1e-6 and cell.y + cell.h <= r.utility.h + 1e-6, d[1] .. ": inside the fan")
		-- the cell is not where the Players tile (the last tile) sits
		local pc, pr = L.gridCell(5, r.utilCols)
		local px, py = pc * (r.utilSize + r.utilGap), pr * (r.utilSize + r.utilGapV)
		t.ok(not (math.abs(px - cell.x) < 1 and math.abs(py - cell.y) < 1), d[1] .. ": not on the Players tile")
		t.eq(BM.fanCell(r, r.utilCols * r.utilRows), nil, "a full fan has no cell")
	end
end)

------------------------------------------------------------------------ welcome-back card
t.test("welcome-back card: the boost row is kept and the card asks for its room", function()
	for _, form in { "phone", "tablet", "desktop" } do
		local plain, with = O.want(T7, form), O.want(T7, form, true)
		t.ok(with > plain, form .. ": the card grows for the row")
		local rows = O.layout(T7, form, with, true)
		t.ok(rows.boost > 0 and rows.total <= with, form .. ": the row fits the body it asked for")
		t.eq(rows.scene, T7.pick(O.scene, form), form .. ": nothing else gave way")
		-- a short phone body: the scene gives way first, never the boost row, the amount or Collect
		local tight = O.layout(T7, form, plain, true)
		t.ok(tight.boost > 0 and tight.total <= plain, form .. ": still fits a plain-card body")
		t.eq(O.layout(T7, form, with).boost, 0, form .. ": no row without a boost")
	end
end)

------------------------------------------------------------------------ copy
t.test("copy: Notify keys exist, no emojis, plain text", function()
	for _, key in { "FriendsBonusUp", "GroupPerk", "ComebackBoost" } do
		t.ok(Copy.toasts[key] ~= nil, key)
	end
	local function walk(v: any, path: string)
		if type(v) == "table" then
			for k, x in v do
				walk(x, path .. "." .. tostring(k))
			end
		elseif type(v) == "string" then
			-- printable ASCII only: no emojis, no smart punctuation
			t.ok(not string.find(v, "[\128-\255]"), path .. " is plain ASCII")
			t.ok(not string.find(string.lower(v), "bot"), path .. " says no bot")
		end
	end
	walk(BoostCopy, "BoostCopy")
	walk({ Copy.toasts.FriendsBonusUp, Copy.toasts.GroupPerk, Copy.toasts.ComebackBoost }, "toasts")
	t.eq(Copy.render(BoostCopy.codesError.TooManyTries, { minutes = 1 }), "Too many tries. Wait 1 minute.")
end)

return t.finish()
