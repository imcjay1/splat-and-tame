--!strict
-- The unlock moments (docs/unlock_moments.md): timing sheets, layout, the animal's performance, the queue and who
-- waits for whom.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Layout = require("../src/Client/UI/CinematicLayout")
local Perform = require("../src/Client/UI/CinematicPerform")
local Q = require("../src/Client/UI/CinematicQueue")
local State = require("../src/Client/UI/CinematicState")
local TL = require("../src/Client/UI/CinematicTimeline")
local CineTarget = require("../src/Client/UI/CineFrame")
local Rarities = require("../src/Shared/Config/Rarities")

------------------------------------------------------------------------ sheets
t.test("the seven lengths climb, stay inside the brief and match the page", function()
	local want = { 1.15, 1.42, 1.90, 2.60, 4.60, 6.40, 8.00 }
	for rank = 1, 7 do
		t.near(TL.plan({ rank = rank }).total, want[rank], 1e-9, "rank " .. rank)
	end
end)

t.test("plan ids follow Config.Rarities, and phases are contiguous with a Flash for the jingle", function()
	for _, r in Rarities do
		local p = TL.plan({ rank = r.rank })
		t.eq(p.id, r.cinematic, r.id)
		local last, flash = 0, false
		for _, ph in p.phases do
			t.near(ph.t0, last, 1e-9, r.id .. " gap at " .. ph.name)
			t.ok(ph.t1 > ph.t0, r.id .. " empty " .. ph.name)
			last = ph.t1
			flash = flash or (ph.name == "Flash" and math.abs(ph.t0 - p.beats.flash) < 1e-9)
		end
		t.near(last, p.total, 1e-9)
		t.ok(flash, r.id .. " Flash is the burst")
	end
end)

t.test("beats and card beats run in order, one at a time, and leave time to read", function()
	for rank = 1, 7 do
		for _, reduced in { false, true } do
			local p = TL.plan({ rank = rank, reduced = reduced })
			local b, u = p.beats, p.ui
			t.ok(b.arrive < b.wind and b.wind < b.flash and b.flash < b.trick and b.trick < b.hero and b.hero < b.out and b.out < p.total)
			t.ok(u.ribbon >= b.flash - 1e-9 and u.word >= b.flash - 1e-9, "nothing before the burst")
			t.ok(u.ribbon < u.name and u.name < u.stamp and u.stamp < u.odds + 0.2 and u.odds <= u.income + 0.11, "rank " .. rank)
			t.ok(b.out - u.name >= (if rank <= 2 then 0.6 elseif reduced then 0.75 else 0.9), "the name can be read, rank " .. rank)
		end
	end
end)

t.test("only Legendary and up take the screen; only they offer Skip", function()
	for rank = 1, 7 do
		local p = TL.plan({ rank = rank })
		t.eq(p.style, if rank >= 5 then "stage" else "sticker")
		t.eq(p.camera, if rank >= 5 then "Stage" elseif rank == 4 then "Nod" else "None")
		t.eq(p.skipFrom ~= nil, rank >= 5)
	end
	local p = TL.plan({ rank = 7 })
	t.ok(not TL.sample(p, p.beats.flash).skipAvailable, "not before it opens")
	t.ok(TL.sample(p, p.beats.flash + 0.5).skipAvailable)
	t.ok(not TL.sample(p, p.beats.out + 0.1).skipAvailable, "not on the way out")
end)

t.test("each rank is at least as loud as the one below, and never blinding", function()
	local prev = TL.plan({ rank = 1 })
	for rank = 2, 7 do
		local p = TL.plan({ rank = rank })
		t.ok(p.confetti >= prev.confetti and p.coins >= prev.coins, "rank " .. rank)
		prev = p
	end
	for rank = 1, 7 do
		local p = TL.plan({ rank = rank })
		for i = 0, 100 do
			local f = TL.sample(p, p.total * i / 100)
			t.ok(f.vignette <= 0.45 and f.edge <= 0.4 and math.abs(f.fovDelta) <= 10 + 1e-9 and math.abs(f.arc) <= math.rad(12) + 1e-9, "a small arc, never a turn round its back")
		end
		local last = TL.sample(p, p.total)
		t.near(last.vignette, 0, 1e-9)
		t.near(last.edge, 0, 1e-9)
		t.near(last.shake, 0, 1e-9)
		t.ok(last.done)
	end
end)

t.test("the rim climbs three tiers for a Mythic and five for a Secret, then is gone", function()
	for _, c in { { 6, 3 }, { 7, 5 } } do
		local p = TL.plan({ rank = c[1] })
		t.eq(#p.ticks, c[2])
		for i, at in p.ticks do
			t.ok(at >= p.beats.wind - 1e-9 and at < p.beats.flash)
			t.eq(TL.sample(p, at + 0.01).rim, p.fakeOut[i])
		end
		t.eq(TL.sample(p, p.beats.flash).rim, nil)
	end
end)

t.test("the silhouette is dark until the burst and open just after", function()
	for rank = 4, 7 do
		local p = TL.plan({ rank = rank })
		t.eq(TL.sample(p, p.beats.flash - 0.01).silhouette, 1)
		t.eq(TL.sample(p, p.beats.flash + 0.13).silhouette, 0)
	end
	t.eq(TL.sample(TL.plan({ rank = 2 }), 0.05).silhouette, 0, "a Common is never hidden")
end)

t.test("the Secret holds its breath: no shake in the hush", function()
	local p = TL.plan({ rank = 7 })
	t.near(TL.sample(p, p.beats.flash - 0.06).shake, 0, 1e-9)
	t.ok(TL.sample(p, p.beats.flash + 0.02).shake > 0.3)
end)

t.test("heartbeat: quicker and quicker, never inside the hush, only from Rare up", function()
	for rank = 1, 7 do
		local p = TL.plan({ rank = rank })
		if rank < 3 then
			t.eq(#p.hearts, 0)
		else
			t.ok(#p.hearts >= 1, "rank " .. rank)
		end
		local prev, gap = nil :: number?, math.huge
		for _, h in p.hearts do
			t.ok(h >= 0 and h < p.beats.flash - p.hush, "rank " .. rank)
			if prev then
				t.ok(h - prev <= gap + 1e-9 and h - prev >= 0.15, "rank " .. rank)
				gap = h - prev
			end
			prev = h
		end
	end
	t.ok(TL.hushFor(5) < TL.hushFor(6) and TL.hushFor(6) < TL.hushFor(7))
end)

t.test("skip setting, a full queue and a repeat give the sticker alone, for any rank", function()
	for rank = 1, 7 do
		for _, o in { { skipSetting = true }, { quick = true } } do
			local p = TL.plan({ rank = rank, skipSetting = o.skipSetting, quick = o.quick })
			t.eq(p.id, "Card")
			t.eq(p.style, "sticker")
			t.eq(p.camera, "None")
			t.ok(p.total <= 1.9 + 1e-9)
			t.eq(p.silhouette, false)
		end
	end
	t.eq(TL.plan({ rank = 7, repeatTame = true }).style, "sticker")
end)

t.test("reduced motion: shorter, no camera move, no shake, no confetti; low effects: no shake, half the confetti", function()
	for rank = 4, 7 do
		local p = TL.plan({ rank = rank, reduced = true })
		t.eq(#p.tracks.fov + #p.tracks.push + #p.tracks.arc + #p.tracks.shake, 0)
		t.eq(p.confetti, 0)
		if rank >= 5 then
			t.near(p.total, TL.plan({ rank = rank }).total * 0.7, 1e-9)
		end
		local low = TL.plan({ rank = rank, lowEffects = true })
		t.eq(#low.tracks.shake, 0)
		t.ok(low.confetti <= TL.plan({ rank = rank }).confetti / 2)
		t.ok(low.coins <= 5)
	end
	t.near(TL.plan({ rank = 7 }).total, 8, 1e-9, "a shaped plan never changes the sheet")
	t.eq(TL.plan({ rank = 1, isFirst = true }).coins, 18)
end)

t.test("every sound cue is a key of Config.Sounds and inside the plan", function()
	local Sounds = require("../src/Shared/Config/Sounds")
	for rank = 1, 7 do
		local p = TL.plan({ rank = rank })
		for _, c in p.cues do
			t.ok((Sounds.keys :: any)[c[2]] ~= nil, tostring(c[2]))
			t.ok(c[1] >= 0 and c[1] < p.beats.out and c[3] > 0 and c[3] <= 1)
		end
	end
end)

------------------------------------------------------------------------ layout
local SCREENS = { { 390, 844 }, { 844, 390 }, { 820, 1180 }, { 1180, 820 }, { 1280, 720 }, { 720, 1280 } }

t.test("stage: word, animal, ribbon and plates never meet, on every screen, for the longest tier word", function()
	for _, s in SCREENS do
		local vw, vh = s[1], s[2]
		for _, letters in { 6, 9 } do
			local l = Layout.stage(vw, vh, if vh > vw then 58 else 8, 16, letters, if vw >= 1180 then 84 elseif vw >= 700 and vh >= 700 then 72 else 56)
			local name = vw .. "x" .. vh
			local top, bottom = (l.centreY - l.fill / 2) * vh, (l.centreY + l.fill / 2) * vh
			t.ok(l.word.y >= 0 and l.word.y + l.word.h <= top + 1, name .. " word above the animal")
			t.ok(bottom <= l.ribbon.y - Layout.STAMP + 1, name .. " animal above the ribbon and its stamp")
			t.ok(l.ribbon.y + l.ribbon.h + 8 <= l.chips.y, name .. " plates under the ribbon")
			t.ok(l.chips.y + l.chips.h <= vh - 16, name .. " plates on the screen")
			t.ok(l.ribbon.w <= vw * 0.9 and l.chips.w <= vw, name)
			t.ok(l.fill >= 0.18, name .. " the animal is big enough to see")
			t.ok(l.wordSize * letters * 0.66 <= vw * 0.9, name .. " the word fits")
		end
	end
end)

t.test("sticker: steps the shortest way clear of the coin bar", function()
	local bar = { x = 540, y = 60, w = 200, h = 45 }
	for _, px in { 500, 560, 640, 700, 800 } do
		local x, y = Layout.sticker(px, 130, true, 180, 80, 1280, 720, 0, bar)
		t.ok(x >= bar.x + bar.w or x + 180 <= bar.x or y >= bar.y + bar.h, "clear at " .. px)
	end
	local x, y = Layout.sticker(200, 130, true, 180, 80, 1280, 720, 0, bar)
	t.eq(x, 110, "not near it: left alone")
	t.eq(y, 50)
end)

t.test("sticker: whole on the screen wherever the head is, and never lost behind the camera", function()
	for _, s in SCREENS do
		for _, p in { { -500, -500 }, { s[1] / 2, 30 }, { s[1] + 400, s[2] + 400 }, { 5, s[2] / 2 } } do
			for _, front in { true, false } do
				local x, y = Layout.sticker(p[1], p[2], front, 240, 100, s[1], s[2], 58)
				t.ok(x >= 0 and x + 240 <= s[1] and y >= 58 and y + 100 <= s[2])
			end
		end
	end
	local x, y = Layout.sticker(400, 300, true, 200, 100, 1280, 720, 0)
	t.eq(x, 300)
	t.eq(y, 200)
end)

t.test("letters: side by side, centred, shrunk only when they must", function()
	local at, w, k = Layout.letters({ 10, 20, 10 }, 100)
	t.eq(k, 1)
	t.eq(w, 40)
	t.eq(at[1], -15)
	t.eq(at[2], 0)
	t.eq(at[3], 15)
	local _, w2, k2 = Layout.letters({ 50, 50, 50 }, 75)
	t.near(w2, 75, 1e-9)
	t.near(k2, 0.5, 1e-9)
	local none, w0 = Layout.letters({}, 75)
	t.eq(#none, 0)
	t.eq(w0, 0)
end)

t.test("framing: tall and long animals both fit the gap, on a phone held upright too", function()
	for _, s in SCREENS do
		local aspect = s[1] / s[2]
		for _, body in { { 4, 4 }, { 12, 5 }, { 6, 14 }, { 30, 12 } } do
			local d = CineTarget.distanceToFit(body[1], body[2], 60, aspect, 0.36, 0.7)
			local tall = 2 * d * math.tan(math.rad(30))
			t.ok(body[2] / tall <= 0.36 + 1e-9)
			t.ok(body[1] / (tall * aspect) <= 0.7 + 1e-9)
		end
	end
	t.eq(CineTarget.framedLookY(5, 10, 60), CineTarget.framedLookY(5, 10, 60, CineTarget.FRAME_Y), "the old call reads the same")
end)

------------------------------------------------------------------------ the performance
local function params(rank: number, move: string, own: boolean, reduced: boolean?): any
	local p = TL.plan({ rank = rank, reduced = reduced })
	return {
		move = move, rank = rank, stage = p.style == "stage", beats = p.beats, total = p.total, w = 5, h = 5, room = 4, side = 1, own = own,
		burst = if own then 2 else nil, clipEnd = if own then 6 else nil, reduced = reduced == true, stays = false,
	}
end

local function turn(a: number, b: number): number
	local d = (b - a) % (math.pi * 2)
	return math.min(d, math.pi * 2 - d)
end

t.test("every body moves without a jump, at every rank", function()
	for rank = 1, 7 do
		for _, move in { "Walk", "Fly", "Hover" } do
			for _, own in { false, true } do
				local q = params(rank, move, own)
				local prev = Perform.sample(q, 0)
				local dt = 1 / 240
				local n = math.floor(q.total / dt)
				for i = 1, n do
					local at = i * dt
					local c = Perform.sample(q, at)
					local where = string.format("rank %d %s own %s at %.3f", rank, move, tostring(own), at)
					t.ok(math.abs(c.x - prev.x) + math.abs(c.y - prev.y) + math.abs(c.f - prev.f) < 0.55, where .. " step")
					t.ok(turn(prev.yaw, c.yaw) < 0.4 and turn(prev.pitch, c.pitch) < 0.25 and turn(prev.roll, c.roll) < 0.25, where .. " turn")
					t.ok(math.abs(c.tall - prev.tall) < 0.2, where .. " stretch")
					t.ok(math.abs(c.scale - prev.scale) < 0.2, where .. " scale")
					prev = c
				end
			end
		end
	end
end)

t.test("it stays on its mark: inside its room, on or above the floor, facing front for the hero pose", function()
	for rank = 1, 7 do
		for _, move in { "Walk", "Fly", "Hover" } do
			local q = params(rank, move, false)
			for i = 0, 200 do
				local at = q.total * i / 200
				local c = Perform.sample(q, at)
				t.ok(c.y >= -0.01, move .. " under the floor")
				t.ok(c.scale > 0 and c.scale < 1.2)
				if at > q.beats.wind then
					t.ok(math.abs(c.x) <= q.room + 0.01 and math.abs(c.f) <= q.room * 1.2 + 0.01, move .. " wandered off")
				end
				if at > q.beats.hero + 0.01 and at < q.beats.out - 0.01 then
					t.ok(turn(c.yaw, 0) < 0.01 and math.abs(c.x) < 0.01 and math.abs(c.f) < 0.01, move .. " hero pose")
				end
			end
			t.ok(Perform.sample(q, q.total).scale < 0.05, "gone at the end")
		end
	end
end)

t.test("with no room it does not wander", function()
	local q = params(6, "Walk", false)
	q.room = 0
	for i = 0, 100 do
		local at = q.total * i / 100
		local c = Perform.sample(q, at)
		t.near(c.x, 0, 1e-9)
		t.near(c.f, 0, 1e-9)
	end
end)

t.test("reduced motion: no travel, no spin; stays: no leap away", function()
	local q = params(7, "Fly", false, true)
	for i = 0, 100 do
		local c = Perform.sample(q, q.total * i / 100)
		t.eq(c.x + c.f + c.yaw + c.pitch + c.roll, 0)
	end
	local s = params(5, "Walk", false)
	s.stays = true
	t.eq(Perform.sample(s, s.total).scale, 1)
end)

t.test("clips: a pet's own Reveal lands its burst on the plan's; the rest use what they have", function()
	for _, flash in { 0.12, 0.6, 1.6, 3.0 } do
		t.near(Perform.revealTime(2, 6, flash, flash + 3, flash), 2, 1e-9)
		t.ok(Perform.revealTime(2, 6, flash, flash + 3, 0) >= 0)
		t.ok(Perform.revealTime(2, 6, flash, flash + 3, flash + 99) == 6)
	end
	t.eq((Perform.clip(params(7, "Walk", true), {}, 1) :: any).name, "Reveal")
	local pack = { Idle = 2, Walk = 0.8, Run = 0.4, Spawn = 0.85, Celebrate = 1.2 }
	local q = params(5, "Walk", false)
	local b = q.beats
	t.eq((Perform.clip(q, pack, 0.2) :: any).name, "Run", "comes in")
	t.eq((Perform.clip(q, pack, b.wind + 0.1) :: any).name, "Idle")
	t.eq((Perform.clip(q, pack, b.flash + 0.05) :: any).name, "Spawn")
	t.eq((Perform.clip(q, pack, b.trick + 0.1) :: any).name, "Run")
	t.eq((Perform.clip(q, pack, b.hero + 0.1) :: any).name, "Celebrate")
	t.eq((Perform.clip(params(1, "Walk", false), pack, 0.2) :: any).name, "Celebrate")
	t.eq(Perform.clip(q, {}, 1), nil, "a model with no clips is still moved as a whole")
	for i = 0, 300 do
		local at = q.total * i / 300
		local c = Perform.clip(q, pack, at) :: any
		t.ok(c.t >= 0 and c.t <= (pack :: any)[c.name] + 1e-9, c.name .. " inside its clip")
	end
end)

------------------------------------------------------------------------ queue and waiting
t.test("queue: de-duplicates by uid, big tames jump ahead, backlog collapses to quick cards", function()
	local q = Q.new(2)
	t.ok(Q.push(q, "a", 1, "A"))
	t.ok(not Q.push(q, "a", 1, "A again"), "duplicate ignored")
	t.ok(Q.push(q, "b", 1, "B"))
	t.ok(Q.push(q, "c", 2, "C"))
	t.ok(Q.push(q, "d", 1, "D"))
	t.ok(not q.items[1].quick and not q.items[2].quick)
	t.ok(q.items[3].quick and q.items[4].quick, "third and fourth are quick")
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
	for i = 1, 100 do
		Q.push(q, "u" .. i, 1, i)
		Q.pop(q)
	end
	t.ok(Q.push(q, "u1", 1, "again"), "old uids age out of the seen set")
	t.ok(not Q.push(q, "u100", 1, "dup"))
end)

t.test("state: a claim covers the pet and the wild creature until it is released", function()
	State.claim("pet", "wild")
	t.ok(State.covers("pet") and State.covers("wild"))
	State.claim("pet", "wild")
	State.release("pet", "wild")
	t.ok(State.covers("pet"), "counted")
	State.release("pet", "wild")
	t.ok(not State.covers("pet") and not State.covers("wild"))
	State.release("pet", nil)
	t.ok(not State.covers(nil))
	State.wait("pet", true)
	t.ok(State.wanted("pet"))
	State.wait("pet", false)
	t.ok(not State.wanted("pet"))
end)

t.test("the animal is never turned to the camera frame by frame", function()
	local src = fs.readFile("src/Client/UI/Cinematics.luau")
	t.ok(string.find(src, "StandIn.face", 1, true) == nil)
	local stand = fs.readFile("src/Client/UI/StandIn.luau")
	local _, n = string.gsub(stand, "StandIn%.face%(", "")
	t.eq(n, 2, "defined once, used once, as it is put down")
end)

return t.finish()
