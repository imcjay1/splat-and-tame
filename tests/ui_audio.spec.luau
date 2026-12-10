--!strict
local t = require("./lib/t")
local SL = require("../src/Client/UI/SoundLimit")
local IP = require("../src/Client/UI/IslandPick")
local MC = require("../src/Client/UI/MusicCurve")
local Sounds = require("../src/Client/UI/Sounds")
local Islands = require("../src/Shared/Config/Islands")

local function readFile(path: string): string
	local fs = require("@lune/fs")
	return fs.readFile(path)
end

t.test("no key plays more than 8 times in a second", function()
	local l = SL.new()
	local ok = 0
	for i = 0, 29 do
		if SL.allow(l, "coinTick", i * 0.01) then -- 30 requests in 0.3 s
			ok += 1
		end
	end
	t.eq(ok, 8)
	t.ok(not SL.allow(l, "coinTick", 0.99), "still inside the window")
	t.ok(SL.allow(l, "coinTick", 1.05), "first play has aged out")
	t.ok(SL.allow(l, "uiClick", 0.5), "keys are independent")
end)

t.test("minimum gap thins a key to once per gap", function()
	local l = SL.new()
	t.ok(SL.allow(l, "penIncomeTick", 0, 2))
	t.ok(not SL.allow(l, "penIncomeTick", 1.9, 2))
	t.ok(SL.allow(l, "penIncomeTick", 2.0, 2))
end)

t.test("island pick: footprint, then nearest ground below", function()
	local g: { IP.Ground } = {
		{ id = "Meadow", x = 0, z = 0, hx = 100, hz = 100, topY = 0 },
		{ id = "Candy", x = 400, z = 0, hx = 100, hz = 100, topY = 150 },
	}
	t.eq(IP.pick(10, 3, 10, g), "Meadow")
	t.eq(IP.pick(400, 153, 20, g), "Candy")
	t.eq(IP.pick(250, 3, 0, g), nil, "between islands: nobody")
	-- overlapping footprints: the higher ground at or below the feet wins
	local stacked: { IP.Ground } = { { id = "Meadow", x = 0, z = 0, hx = 100, hz = 100, topY = 0 }, { id = "Crystal", x = 0, z = 0, hx = 100, hz = 100, topY = 200 } }
	t.eq(IP.pick(0, 203, 0, stacked), "Crystal")
	t.eq(IP.pick(0, 3, 0, stacked), "Meadow")
end)

t.test("every island has a track key backed by an id", function()
	for _, island in Islands do
		local key = IP.trackKey(island.id)
		t.ok((Sounds.ids :: any)[key] ~= nil, island.id .. " -> " .. key)
		t.ok((Sounds.ids :: any)[key] ~= "", key .. " has an id")
	end
	t.eq(IP.trackKey(nil), "musicMeadow")
end)

t.test("crossfade is equal-power over 2 s and loop seams fade 1.5 s", function()
	local o0, i0 = MC.crossfade(0)
	t.near(o0, 1, 1e-9)
	t.near(i0, 0, 1e-9)
	local o1, i1 = MC.crossfade(1)
	t.near(o1, 0, 1e-9)
	t.near(i1, 1, 1e-9)
	local oh, ih = MC.crossfade(0.5)
	t.near(oh * oh + ih * ih, 1, 1e-9)
	t.eq(MC.progress(1, 2), 0.5)
	t.eq(MC.progress(5, 2), 1)
	t.near(MC.loopGain(0, 141), 0, 1e-9)
	t.near(MC.loopGain(0.75, 141), 0.5, 1e-9)
	t.eq(MC.loopGain(70, 141), 1)
	t.near(MC.loopGain(140.25, 141), 0.5, 1e-9)
	t.eq(MC.loopGain(5, 0), 1, "unloaded track plays at full share")
	t.ok(MC.loopGain(1, 2) <= 1 and MC.loopGain(1, 2) > 0, "very short track still valid")
end)

t.test("Sounds holds every key from sounds.json, with README volumes", function()
	local json = readFile("assets/audio/sounds.json")
	local n = 0
	for key, id in string.gmatch(json, '"(%w+)"%s*:%s*"(rbxassetid://%d+)"') do
		n += 1
		t.eq((Sounds.ids :: any)[key], id, key)
	end
	t.eq(n, 30)
	t.eq(Sounds.volumes.music, 0.3)
	t.eq(Sounds.volumes.coinTick, 0.35)
end)

return t.finish()
