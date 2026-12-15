--!strict
local t = require("./lib/t")
local TL = require("../src/Client/UI/CinematicTimeline")
local Q = require("../src/Client/UI/CinematicQueue")
local Sounds = require("./lib/sounds") -- pass 9: UI.Sounds is built from Config.Sounds
local Rarities = require("../src/Shared/Config/Rarities")
local Theme = require("../src/Client/UI/Theme")

local function opts(over: any): any
	local o: any = { cinematic = "Mythic", seconds = 7, rank = 6, repeatTame = false, skipSetting = false, lowEffects = false }
	for k, v in over do o[k] = v end
	return o
end

t.test("every Config rarity cinematic has a plan with a card that finishes on time", function()
	for _, r in Rarities do
		local plan = TL.plan(opts({ cinematic = r.cinematic, seconds = r.cinematicSeconds, rank = r.rank }))
		t.ok(plan.total >= r.cinematicSeconds - 1e-9, r.id .. " total")
		t.ok(plan.total <= r.cinematicSeconds + 1.0, r.id .. " not much longer than config")
		local end_ = TL.sample(plan, plan.total)
		t.ok(end_.done, r.id)
		local mid = TL.sample(plan, plan.total - 0.3)
		t.ok(mid.card.alpha > 0.5, r.id .. " card visible before the end")
		t.ok(plan.total - plan.cardStart >= (if plan.id == "Pop" then 0.75 else 1.0), r.id .. " card stays up long enough to read")
		-- phases are contiguous and ordered
		local last = 0
		for _, p in plan.phases do
			t.near(p.t0, last, 1e-9, r.id .. " phase gap at " .. p.name)
			t.ok(p.t1 >= p.t0)
			last = p.t1
		end
		t.near(last, plan.total, 1e-9, r.id .. " phases cover the total")
		t.ok((Sounds.cues :: any)[plan.id] ~= nil, r.id .. " has sound cues")
	end
end)

t.test("mythic: freeze at 0.2x, fake-out grey to blue to purple, flash, orbit 180 degrees", function()
	local plan = TL.plan(opts({}))
	t.eq(plan.total, 7)
	local f0 = TL.sample(plan, 0.5)
	t.eq(f0.phase, "Freeze"); t.near(f0.timeScale, 0.2, 1e-9)
	t.ok(f0.splat.visible)
	t.eq(f0.colourPos, 0 + 1, "stage 1 before the fake-out") -- 1 = Common
	local early = TL.sample(plan, 1.5)
	t.eq(early.phase, "FakeOut")
	t.ok(early.colourPos > 1 and early.colourPos < 2, "between Common and Rare")
	t.ok(early.shake > 0)
	local late = TL.sample(plan, 2.9)
	t.ok(late.colourPos > 2.5, "approaching Epic")
	t.eq(#plan.fakeOut, 3)
	t.eq(plan.fakeOut[1], "Common"); t.eq(plan.fakeOut[3], "Epic")
	local peak = TL.sample(plan, 3.25)
	t.eq(peak.phase, "Flash"); t.ok(peak.flash.alpha > 0.95)
	local after = TL.sample(plan, 4.0)
	t.eq(after.phase, "Orbit"); t.near(after.flash.alpha, 0, 1e-9); t.eq(after.tierMix, 1)
	t.near(TL.sample(plan, 6.6).orbit, math.pi, 1e-6)
	t.ok(TL.sample(plan, 5).orbit > 0.5)
	t.ok(TL.sample(plan, 3.2).fovDelta < TL.sample(plan, 3.4).fovDelta, "FOV punches out at the flash")
end)

t.test("secret: longer fake-out through Legendary and Mythic colours, sky takeover", function()
	local plan = TL.plan(opts({ cinematic = "Secret", seconds = 9, rank = 7 }))
	t.eq(plan.total, 9)
	t.eq(#plan.fakeOut, 5)
	t.ok(plan.sky)
	t.eq(TL.sample(plan, 1).sky, 0)
	t.ok(TL.sample(plan, 6).sky > 0.9)
	t.eq(TL.sample(plan, 9).sky, 0)
end)

t.test("card sits in the last part and the odds card appears after the flash", function()
	for _, id in { "Mythic", "Secret" } do
		local plan = TL.plan(opts({ cinematic = id, seconds = if id == "Mythic" then 7 else 9 }))
		t.ok(plan.cardStart >= (plan.flashEnd :: number), id)
		t.eq(TL.sample(plan, plan.cardStart - 0.05).card.alpha, 0)
		t.ok(TL.sample(plan, plan.cardStart + 0.5).card.alpha > 0.95)
	end
end)

t.test("pop has no camera, no flash and a card from the start", function()
	local plan = TL.plan(opts({ cinematic = "Pop", seconds = 1.2, rank = 1 }))
	t.eq(plan.camera, "None")
	local f = TL.sample(plan, 0.5)
	t.eq(f.flash.alpha, 0); t.eq(f.fovDelta, 0); t.eq(f.dolly, 1)
	t.ok(f.card.alpha > 0.9)
	t.eq(plan.skipFrom, nil, "too short to need a skip button")
end)

t.test("skip rules: repeats from 1 s, first-time reveals once the card is up", function()
	local rep = TL.plan(opts({ repeatTame = true }))
	t.eq(rep.skipFrom, 1.0)
	t.ok(not TL.sample(rep, 0.9).skipAvailable)
	t.ok(TL.sample(rep, 1.1).skipAvailable)
	t.ok(not TL.sample(rep, 6.9).skipAvailable, "no skip in the final fade")
	local new = TL.plan(opts({ repeatTame = false }))
	t.eq(new.skipFrom, new.cardStart)
	t.ok(not TL.sample(new, 2).skipAvailable)
	t.ok(TL.sample(new, 5).skipAvailable)
end)

t.test("settings.skipCinematics collapses to a card-only presentation", function()
	local plan = TL.plan(opts({ skipSetting = true }))
	t.eq(plan.id, "Card"); t.eq(plan.camera, "None")
	t.near(plan.total, 2.2, 1e-9)
	t.eq(#plan.fakeOut, 0)
	local common = TL.plan(opts({ cinematic = "Pop", seconds = 1.0, rank = 1, skipSetting = true }))
	t.ok(common.total <= 1.5)
	local f = TL.sample(plan, 1)
	t.eq(f.flash.alpha, 0); t.eq(f.shake, 0)
end)

t.test("low effects: no shake, flash halved, camera and card kept", function()
	local full = TL.plan(opts({}))
	local low = TL.plan(opts({ lowEffects = true }))
	t.ok(TL.sample(full, 2.9).shake > 0.5)
	t.eq(TL.sample(low, 2.9).shake, 0)
	t.near(TL.sample(low, 3.25).flash.alpha, TL.sample(full, 3.25).flash.alpha * 0.5, 1e-9)
	t.near(TL.sample(low, 6.6).orbit, math.pi, 1e-6)
end)

t.test("sampling out of range is safe", function()
	local plan = TL.plan(opts({}))
	local a, b = TL.sample(plan, -5), TL.sample(plan, 99)
	t.eq(a.phase, "Freeze"); t.ok(b.done)
	t.ok(not a.done)
end)

t.test("splat colour cycles then settles on the tier colour", function()
	local plan = TL.plan(opts({}))
	local colours: any = {}
	for _, r in Rarities do colours[r.id] = r.colour end
	local tier = colours.Mythic
	local function at(time: number): number
		return TL.splatColour(plan, TL.sample(plan, time), tier, function(id: string) return colours[id] end, Theme.lerpHex)
	end
	t.eq(at(0.2), colours.Common)
	t.ok(at(1.5) ~= colours.Common and at(1.5) ~= colours.Rare)
	t.eq(at(5), tier)
end)

t.test("queue: de-duplicates by uid, big tames jump ahead, backlog collapses to quick cards", function()
	local q = Q.new(2)
	t.ok(Q.push(q, "a", 1, "A"))
	t.ok(not Q.push(q, "a", 1, "A again"), "duplicate ignored")
	t.ok(Q.push(q, "b", 1, "B"))
	t.ok(Q.push(q, "c", 2, "C"))
	t.ok(Q.push(q, "d", 1, "D"))
	local items = q.items
	t.ok(not items[1].quick and not items[2].quick)
	t.ok(items[3].quick and items[4].quick, "third and fourth are quick")
	t.ok(Q.push(q, "big", 6, "BIG"))
	t.eq((Q.pop(q) :: any).uid, "big", "mythic goes first")
	t.ok(Q.push(q, "leg", 5, "LEG"))
	t.ok(Q.push(q, "myth", 6, "MYTH"))
	t.eq((Q.pop(q) :: any).uid, "myth", "higher rank ahead of lower big ones")
	t.eq((Q.pop(q) :: any).uid, "leg")
	t.eq(Q.size(q), 4)
end)

t.test("queue: seen set is bounded", function()
	local q = Q.new()
	for i = 1, 100 do Q.push(q, "u" .. i, 1, i); Q.pop(q) end
	t.ok(Q.push(q, "u1", 1, "again"), "old uids age out of the seen set")
	t.ok(not Q.push(q, "u100", 1, "dup"))
end)


t.test("reduced motion: no orbit or shake, card still visible for a second", function()
	for _, r in { { "Reveal", 4, 5 }, { "Mythic", 7, 6 }, { "Secret", 9, 7 } } do
		local plan = TL.plan(opts({ cinematic = r[1], seconds = r[2], rank = r[3], reduced = true }))
		t.eq(#plan.tracks.orbit, 0)
		t.eq(#plan.tracks.shake, 0)
		t.ok(plan.cardEnd - plan.cardStart >= 1.0)
	end
end)

return t.finish()
