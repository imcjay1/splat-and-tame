--!strict
-- Quest UI (12 Dec): the pure view model and the HUD quest chip's place at the 8 UI viewports.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local Model = require("../src/Client/UI/QuestModel")
local Copy = require("../src/Client/UI/Copy")
local Logic = require("../src/Shared/Logic/Quests")
local Cfg = require("../src/Shared/Config/Quests")

local DAY = 20000
local NOW = DAY * 86400 + 3600 * 5 + 17 * 60 -- 05:17 UTC

local function quest(id: string, def: string, kind: string, progress: number, target: number, extra: any?): any
	local q: any = { id = id, def = def, kind = kind, tier = "easy", target = target, progress = progress, fraction = 0.08 }
	for k, v in (extra or {}) do
		q[k] = v
	end
	return q
end

local function state(active: { any }, claimed: number?): any
	return { quests = { day = DAY, claimedToday = claimed or 0, totalClaimed = 0, counter = 3, active = active, drawn = {} } }
end

local function fmt(n: number): string
	return tostring(n)
end

t.test("view: rows, progress, ready count and the countdown", function()
	local s = state({ quest("q1", "TameHere", "Tame", 2, 5, { island = "Meadow" }), quest("q2", "OpenChest", "Chest", 1, 1), quest("q3", "EquipPet", "EquipPet", 0, 1) })
	local v = Model.view(s, Logic, Cfg, 1000, NOW)
	t.eq(#v.rows, 3)
	t.eq(v.ready, 1)
	t.eq(v.rows[2].done, true)
	t.near(v.rows[1].ratio, 0.4, 1e-9)
	t.eq(v.cap, Cfg.dailyClaimCap)
	t.eq(v.hours, 18)
	t.eq(v.minutes, 43)
	t.eq(v.lead and v.lead.id, "q2") -- a finished quest leads
	t.ok(v.rows[1].coins >= Cfg.minCoins)
end)

t.test("view: no state or no quests yet is unknown, not an empty set", function()
	t.eq(Model.view(nil, Logic, Cfg, 1000, NOW).known, false)
	t.eq(Model.view({ quests = { day = 0, claimedToday = 0, totalClaimed = 0, counter = 0, active = {}, drawn = {} } }, Logic, Cfg, 1000, NOW).known, false)
end)

t.test("chip state: hidden before the opening goals, then claim, progress, all done", function()
	local s = state({ quest("q1", "TameHere", "Tame", 0, 5), quest("q2", "OpenChest", "Chest", 0, 1), quest("q3", "EquipPet", "EquipPet", 0, 1) })
	local v = Model.view(s, Logic, Cfg, 1000, NOW)
	t.eq(Model.chipState(v, 2, 3), "hidden")
	t.eq(Model.chipState(v, 3, 3), "progress")
	local ready = Model.view(state({ quest("q1", "OpenChest", "Chest", 1, 1) }), Logic, Cfg, 1000, NOW)
	t.eq(Model.chipState(ready, 9, 3), "claim")
	local none = Model.view(state({}, Cfg.dailyClaimCap), Logic, Cfg, 1000, NOW)
	t.eq(none.allDone, true)
	t.eq(Model.chipState(none, 9, 3), "alldone")
	t.eq(Model.chipState(Model.view(nil, Logic, Cfg, 1000, NOW), 9, 3), "hidden")
end)

t.test("text: singular wording, island names, coin abbreviation", function()
	local s = state({ quest("q1", "TameHere", "Tame", 0, 5, { island = "Meadow" }), quest("q2", "TameRare", "Tame", 0, 1), quest("q3", "TameRare", "Tame", 0, 3) })
	local v = Model.view(s, Logic, Cfg, 1000, NOW)
	local name = function(id: string): string? return if id == "Meadow" then "Sunny Meadow" else nil end
	t.eq(Model.text(Copy.quests, v.rows[1], fmt, name), "Tame 5 creatures on Sunny Meadow")
	t.eq(Model.text(Copy.quests, v.rows[2], fmt, name), "Tame a Rare or better")
	t.eq(Model.text(Copy.quests, v.rows[3], fmt, name), "Tame 3 Rare or better")
end)

t.test("countdown text drops hours at zero", function()
	local v = Model.view(state({}), Logic, Cfg, 1000, NOW)
	t.eq(Model.countdownText(v, Copy.quests.allDoneSub, Copy.quests.allDoneSubMinutes), "New quests in 18h 43m")
	local late = Model.view(state({}), Logic, Cfg, 1000, (DAY + 1) * 86400 - 20 * 60)
	t.eq(Model.countdownText(late, Copy.quests.allDoneSub, Copy.quests.allDoneSubMinutes), "New quests in 20m")
end)

t.test("bonus text", function()
	t.eq(Model.bonusText(nil, Copy.quests), "")
	t.eq(Model.bonusText({ kind = "LuckBoost", minutes = 5 }, Copy.quests), "Luck boost 5 min")
	t.eq(Model.bonusText({ kind = "PetXp", amount = 40 }, Copy.quests), "Pet XP 40")
end)

t.test("every pool def has a quest line, ASCII only, no banned wording", function()
	for _, def in Cfg.pool do
		t.ok(Copy.quests.defs[def.id] ~= nil, def.id .. " has copy")
	end
	local function scan(tbl: any, path: string)
		for k, v in tbl do
			if type(v) == "table" then
				scan(v, path .. "." .. tostring(k))
			elseif type(v) == "string" then
				t.ok(not string.find(v, "[\128-\255]"), path .. "." .. tostring(k) .. " is ASCII")
				t.ok(not string.find(string.lower(v), "bot"), path .. "." .. tostring(k) .. " has no bot wording")
			end
		end
	end
	scan(Copy.quests, "quests")
	for _, key in { "QuestComplete", "QuestClaimed", "QuestsRefreshed" } do
		t.ok(Copy.toast(key) ~= nil, key)
	end
end)

local VIEWPORTS = {
	{ "iPhone 14 portrait", 390, 844, true }, { "iPhone 14 landscape", 844, 390, true }, { "small Android landscape", 640, 360, true },
	{ "iPad portrait", 820, 1180, true }, { "iPad landscape", 1180, 820, true }, { "desktop 720p", 1280, 720, false },
	{ "iPhone SE landscape", 667, 375, true }, { "desktop 1080p", 1920, 1080, false },
}

t.test("quest chip sits inside the margins and clear of every other HUD block", function()
	for _, v in VIEWPORTS do
		for _, buttons in { 5, 6 } do
			local info = L.compute(v[2], v[3], v[4], { top = 0, left = 0, bottom = 0, right = 0 })
			local hud = L.hud(info, buttons, { quest = true })
			local label = v[1] .. "/" .. buttons
			-- pass 7: phones have no quest tracker (the Quests button carries a badge); tablets and PC reserve it
			if info.form == "phone" or not info.landscape then
				t.eq(hud.quest.h, 0, label .. " no tracker on phones or in portrait")
				continue
			end
			t.ok(hud.quest.h > 0, label .. " reserved")
			t.ok(L.inside(hud.quest, info.viewW, info.viewH, info.margin), label .. " quest off screen")
			local others = { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen, side = hud.side, toasts = hud.toasts, paint = hud.paint, strip = hud.strip }
			for name, r in others do
				t.ok(not L.overlaps(hud.quest, r), label .. ": quest overlaps " .. name)
				t.ok(L.inside(r, info.viewW, info.viewH, info.margin), label .. ": " .. name .. " off screen")
			end
			if v[4] then
				t.ok(not L.overlaps(hud.quest, hud.fireZone), label .. ": quest in fire zone")
			end
			t.ok(hud.sideSize * info.scale >= 56 - 1e-9, label .. " side size")
			t.ok(hud.quest.w >= 150, label .. " wide enough")
		end
	end
end)

t.test("without the quest option the layout is unchanged", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v[2], v[3], v[4])
		t.eq(L.hud(info, 5).quest.h, 0)
	end
end)

return t.finish()
