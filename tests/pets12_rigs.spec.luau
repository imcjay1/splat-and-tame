--!strict
-- The six store animals: rig files, builder table and unlock rows agree with each other and stay phone sized.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local t = require("./lib/t")
local Spec = require("../src/Client/Fx/RareSetSpec")
local Looks = require("../src/Client/Fx/RareSetLooks")
local Rows = require("../src/Client/Fx/RevealData/Store12") :: any

local DIR = "tools/studio/world/Store12/"
local IDS = { "Dribbles", "Rollodillo", "Astrotter", "Sledgehog", "Blendle", "Swatchtail" }
local CLIPS = { "Idle", "Walk", "Run", "Eat", "Celebrate", "Spawn", "Trick", "Reveal" }
local LOOPS = { Idle = true, Walk = true, Run = true }
local meta = serde.decode("json", fs.readFile(DIR .. "meta.json")) :: any
local rigs: { [string]: any } = {}
for _, id in IDS do
	rigs[id] = serde.decode("json", fs.readFile(DIR .. id .. ".json"))
end

t.test("5 to 16 parts, every bone has a parent, every part a bone", function()
	for id, rig in rigs do
		t.ok(#rig.parts >= 5 and #rig.parts <= 16, id .. " parts " .. #rig.parts)
		local names = {}
		for _, p in rig.parts do
			t.ok(names[p[1]] == nil, id .. " two parts called " .. p[1])
			names[p[1]] = true
			t.ok(rig.bones[p[2]] ~= nil, id .. " bone " .. p[2])
			t.ok(p[3] == 0 or p[3] == 1 or p[3] == 2, id .. " kind")
		end
		t.ok(names.Body and names.Head, id .. " needs Body (aura) and Head (glances)")
		for bone, b in rig.bones do
			if bone ~= "Root" then
				t.ok(rig.bones[b[1]] ~= nil, id .. "." .. bone .. " parent")
				t.ok(names[bone], id .. "." .. bone .. " has no part to carry its joint")
			end
		end
	end
end)

t.test("eight clips each; loops close; a Trick is a story and a Reveal lasts 3 to 5 seconds", function()
	for id, rig in rigs do
		for _, name in CLIPS do
			local c = rig.clips[name]
			t.ok(c ~= nil, id .. " " .. name)
			t.eq(c.loop == 1, LOOPS[name] == true, id .. " " .. name .. " loop")
			for bone, frames in c.tracks do
				t.eq(#frames, c.n + 1, id .. " " .. name .. " " .. bone)
				if c.loop == 1 then
					local a, b = frames[1], frames[#frames]
					local dot = math.abs(a[4] * b[4] + a[5] * b[5] + a[6] * b[6] + a[7] * b[7])
					t.ok(dot > 0.9999, id .. " " .. name .. " " .. bone .. " jumps at the seam")
					t.near(a[2], b[2], 0.01, id .. " " .. name .. " " .. bone)
				end
			end
		end
		t.ok(rig.clips.Trick.len >= 3 and rig.clips.Trick.len <= 5, id .. " Trick")
		t.ok(rig.clips.Reveal.len >= 3 and rig.clips.Reveal.len <= 5, id .. " Reveal")
	end
end)

t.test("the builder table and the unlock rows know every animal", function()
	for _, id in IDS do
		local row, m = Rows[id], meta[id]
		t.ok(m ~= nil and row ~= nil, id)
		t.ok(string.match(m.aura, "^%x%x%x%x%x%x$") ~= nil and string.match(m.trail, "^%x%x%x%x%x%x$") ~= nil, id .. " colours")
		t.eq(row.clipEnd, rigs[id].clips.Reveal.len, id .. " clipEnd")
		t.ok(row.burst > 0.5 and row.burst < row.clipEnd - 1, id .. " burst")
		local last = 0
		for _, b in row.beats do
			t.ok(b > last and b < row.clipEnd, id .. " beats in order")
			last = b
		end
		local s = Spec.build({ id = id }, Looks, Rows, nil)
		t.eq(s.emblem, row.emblem, id .. " emblem was refused")
		t.eq(s.finale, row.finale, id)
		local cells = #Spec.cells(s)
		t.ok(cells >= 20 and cells <= 72, id .. " cells " .. cells)
	end
end)

t.test("Blendle's veil names real parts and leaves the eyes and the grin", function()
	local v, names = Rows.Blendle.veil, {}
	for _, p in rigs.Blendle.parts do
		names[p[1]] = true
	end
	for _, part in v.order do
		t.ok(names[part], part)
		t.ok(not string.find(part, "Eye") and not string.find(part, "Lid") and part ~= "Grin", part .. " must stay")
	end
	t.ok(v.Trick.fadeIn[2] + v.Trick.stagger * #v.order < rigs.Blendle.clips.Trick.len, "solid again before the clip ends")
end)

return t.finish()
