--!strict
-- Pass 9 audio: the pure sound rules (cooldowns, pitch variance, key validation against Config.Sounds, the rarity
-- jingle, the egg build-up, group volumes, the volume steps, emitter picks), the config's own validation, and a
-- scan that every sound key the client code names is a declared key.
local t = require("./lib/t")
local fs = require("@lune/fs")
local L = require("../src/Client/Audio/SoundLogic")
local SoundTable = require("../src/Client/Audio/SoundTable")
local cfg = require("../src/Shared/Config/Sounds") :: any
local Schema = require("../src/Shared/Config/Schema")
local Combat = require("../src/Shared/Config/Combat") :: any
local Rarities = require("../src/Shared/Config/Rarities") :: any

local function errorsOf(s: any): { string }
	local out = {}
	Schema.validateSounds(s, function(fmt: string, ...)
		table.insert(out, string.format(fmt, ...))
	end)
	return out
end

t.test("Config.Sounds validates, and the validator catches the mistakes that would silence a moment", function()
	local errs = errorsOf(cfg)
	t.eq(#errs, 0, table.concat(errs, "; "))
	local bad = table.clone(cfg)
	bad.keys = table.clone(cfg.keys)
	bad.keys.broken = { id = "12345", group = "SFX" } -- missing the rbxassetid:// prefix
	bad.keys.silent = { id = "", group = "SFX" } -- no id and no fallback
	bad.keys.lost = { id = "rbxassetid://1", group = "Speech" } -- unknown group
	bad.keys.squeal = { id = "rbxassetid://1", group = "SFX", pitchVar = 0.6 }
	local e = table.concat(errorsOf(bad), "\n")
	t.ok(string.find(e, "broken", 1, true) ~= nil, "bad id")
	t.ok(string.find(e, "silent", 1, true) ~= nil, "no id, no fallback")
	t.ok(string.find(e, "lost", 1, true) ~= nil, "bad group")
	t.ok(string.find(e, "squeal", 1, true) ~= nil, "wild variation")
	local badJingle = table.clone(cfg)
	badJingle.jingle = table.clone(cfg.jingle)
	badJingle.jingle.stings = { [5] = "noSuchSting" }
	t.ok(#errorsOf(badJingle) > 0, "a sting that is not a key")
end)

t.test("every asset is a Creator Store id or a built-in sound; every key has a group", function()
	local n = 0
	for key, e in cfg.keys do
		n += 1
		t.ok(e.id == "" or L.isAssetId(e.id), key .. " id")
		t.ok(cfg.groupInstance[e.group] ~= nil, key .. " group")
	end
	t.eq(n, 101)
	for _, g in cfg.groups do
		t.ok(cfg.volumeSetting[g] ~= nil and cfg.switchSetting[g] ~= nil, g)
	end
end)

t.test("key validation: known keys resolve, fallbacks resolve one level, unknown keys do not", function()
	t.eq((L.resolveKey(cfg.keys, "uiClick")), "uiClick")
	t.eq((L.resolveKey(cfg.keys, "bounceBoing")), "bubbleLaunch", "no id yet: its fallback plays")
	t.eq((L.resolveKey(cfg.keys, "uiClik")), nil, "a typo plays nothing")
	t.eq((L.resolveKey(cfg.keys, 42)), nil)
	t.ok(L.isKey(cfg.keys, "bounceBoing") and not L.isKey(cfg.keys, "nope"))
	-- a fallback chain is not followed (one level only) and a fallback without an id is refused
	local keys = { a = { id = "", group = "SFX", fallback = "b" }, b = { id = "", group = "SFX", fallback = "c" }, c = { id = "rbxassetid://1", group = "SFX" } }
	t.eq((L.resolveKey(keys, "a")), nil)
	t.eq((L.resolveKey(keys, "b")), "c")
	t.eq((L.resolveKey({ x = { id = "rbxasset://sounds/electronicpingshort.wav", group = "UI" } }, "x")), "x", "built-in sounds play")
	for key in cfg.keys do
		t.ok(L.resolveKey(cfg.keys, key) ~= nil, key .. " plays something")
	end
end)

t.test("cooldown: a key waits its cooldown, keys are independent, 0 always plays", function()
	local cd = L.newCooldowns()
	t.ok(L.cooldownOk(cd, "rareSpawn", 10, 3))
	t.ok(not L.cooldownOk(cd, "rareSpawn", 11, 3), "inside the cooldown")
	t.ok(L.cooldownOk(cd, "hatchCrack", 11, 0.1), "another key is free")
	t.ok(not L.cooldownOk(cd, "rareSpawn", 12.99, 3))
	t.ok(L.cooldownOk(cd, "rareSpawn", 13, 3), "exactly the cooldown later")
	t.ok(L.cooldownOk(cd, "uiOpen", 13, nil) and L.cooldownOk(cd, "uiOpen", 13, nil), "no cooldown: every play")
	t.ok(L.cooldownOk(cd, "rareSpawn", 5, 3), "a clock that went back (new session) plays")
	-- a refused play does not push the window out
	local c2 = L.newCooldowns()
	L.cooldownOk(c2, "k", 0, 1)
	L.cooldownOk(c2, "k", 0.5, 1)
	t.ok(L.cooldownOk(c2, "k", 1, 1))
end)

t.test("pitch variance stays inside +-variance around the base, volume only dips", function()
	t.near(L.variedPitch(1, 0.1, 0), 0.9, 1e-9)
	t.near(L.variedPitch(1, 0.1, 1), 1.1, 1e-9)
	t.near(L.variedPitch(2, 0.1, 0.5), 2, 1e-9)
	t.eq(L.variedPitch(1, nil, 0.9), 1)
	t.near(L.variedPitch(1, 5, 1), 1.5, 1e-9, "a huge variance is clamped to 0.5")
	for i = 0, 20 do
		local r = i / 20
		local v = L.variedPitch(1.2, 0.06, r)
		t.ok(v >= 1.2 * 0.94 - 1e-9 and v <= 1.2 * 1.06 + 1e-9)
		local d = L.volumeDip(0.15, r)
		t.ok(d <= 1 and d >= 0.85 - 1e-9)
	end
	-- resolve: base pitch x caller pitch x variance x combo; trim in the volume
	local e = { id = "rbxassetid://1", group = "SFX", pitch = 1.2, pitchVar = 0.1, volVar = 0.2, trim = 0.5, comboStep = 1, comboMax = 3 }
	local sp, vm = L.resolve(e :: any, 0.5, 0, 0, nil)
	t.near(sp, 1.2, 1e-9); t.near(vm, 0.5, 1e-9)
	sp = L.resolve(e :: any, 0.5, 0, 2, 1.5)
	t.near(sp, 1.2 * 1.5 * L.semitones(2), 1e-9)
	sp = L.resolve(e :: any, 0.5, 0, 10, nil)
	t.near(sp, 1.2 * L.semitones(3), 1e-9, "combo capped at comboMax")
end)

t.test("combo: coin ticks climb while they keep coming and restart after a gap", function()
	local c = L.newCombo()
	local e = cfg.keys.coinTick
	local steps = {}
	for i = 0, 11 do
		steps[i + 1] = L.comboStep(c, "coinTick", i * 0.1, e.comboWindow)
	end
	t.eq(steps[1], 0); t.eq(steps[5], 4)
	local last = L.resolve(e, 0.5, 0, steps[12], nil)
	local first = L.resolve(e, 0.5, 0, steps[1], nil)
	t.ok(last > first, "the count-up rises")
	t.ok(last <= L.semitones(e.comboStep * e.comboMax) + 1e-9, "and stops climbing")
	t.eq(L.comboStep(c, "coinTick", 5, e.comboWindow), 0, "a gap starts low again")
end)

t.test("tame jingle: one more note per rarity, always climbing, Epic and up end on a sting", function()
	local prevNotes = 0
	for _, r in Rarities do
		local notes = L.jingle(cfg.jingle, r.rank)
		local melodic = 0
		local lastPitch, lastT = 0, -1
		for _, n in notes do
			t.ok(L.isKey(cfg.keys, n.key), n.key)
			t.ok(n.t > lastT, "in time order")
			lastT = n.t
			if n.key == cfg.jingle.key then
				melodic += 1
				t.ok(n.pitch > lastPitch, r.id .. " climbs")
				lastPitch = n.pitch
				t.ok(n.volume > 0 and n.volume <= 1)
			end
		end
		t.ok(melodic > prevNotes, r.id .. " has more notes than the rarity below")
		prevNotes = melodic
		t.eq(#notes - melodic, if r.rank >= 4 then 1 else 0, r.id .. " sting")
	end
	t.eq(#L.jingle(cfg.jingle, 99), #L.jingle(cfg.jingle, 7), "out-of-range ranks clamp")
end)

t.test("egg hatch: every key UI/Hatch plays is declared, cracks climb, the reveal grows with rarity", function()
	local HM = require("../src/Client/UI/HatchModel") :: any
	for name, c in HM.SOUNDS do
		t.ok(L.isKey(cfg.keys, c.key), name .. " -> " .. c.key)
	end
	local stingDuck = 0
	for _, r in Rarities do
		local key = HM.revealSound(r.id, r.rank)
		t.ok(L.isKey(cfg.keys, key) and L.resolveKey(cfg.keys, key) ~= nil, key)
		t.ok((cfg.keys[key].duck or 0) >= stingDuck or r.rank >= 6, key .. " is at least as big a moment as the rarity below")
		stingDuck = math.max(stingDuck, cfg.keys[key].duck or 0)
	end
	local crack = cfg.keys.hatchCrack
	t.ok((crack.comboStep or 0) > 0, "cracks climb")
end)

t.test("reveal time: the jingle lands on the Flash, else the Card or Pop phase", function()
	local names = cfg.jingle.revealPhases
	t.eq(L.revealAt({ { name = "Splat", t0 = 0, t1 = 0.18 }, { name = "Pop", t0 = 0.18, t1 = 0.45 } }, names), 0.18)
	t.eq(L.revealAt({ { name = "Zoom", t0 = 0, t1 = 0.5 }, { name = "Flash", t0 = 0.5, t1 = 1 }, { name = "Card", t0 = 1, t1 = 3 } }, names), 0.5)
	t.eq(L.revealAt({ { name = "Splat", t0 = 0, t1 = 0.15 }, { name = "Card", t0 = 0.15, t1 = 2 } }, names), 0.15)
	t.eq(L.revealAt(nil, names), 0, "an older payload plays at once")
end)

t.test("group volumes: switches mute, levels scale, missing fields mean full", function()
	t.eq(L.groupVolume(cfg, nil, "Music"), 1)
	t.eq(L.groupVolume(cfg, { music = false, volMusic = 1 }, "Music"), 0)
	t.eq(L.groupVolume(cfg, { music = true, volMusic = 0.5 }, "Music"), 0.5)
	t.eq(L.groupVolume(cfg, { sfx = false, volUi = 1 }, "UI"), 0, "the effects switch also mutes menu sounds")
	t.eq(L.groupVolume(cfg, { sfx = false }, "Ambient"), 0)
	t.eq(L.groupVolume(cfg, { sfx = true, volAmbient = 0.25 }, "Ambient"), 0.25)
	t.eq(L.groupVolume(cfg, { volSfx = 7 }, "SFX"), 1, "clamped")
	t.eq(L.groupVolume(cfg, { volSfx = 0 / 0 }, "SFX"), 1, "NaN is full")
end)

t.test("volume steps: snap, step down and up, held at the ends", function()
	local steps = cfg.volumeSteps
	t.eq(L.stepVolume(steps, 1, 1), 1)
	t.eq(L.stepVolume(steps, 1, -1), 0.75)
	t.eq(L.stepVolume(steps, 0, -1), 0)
	t.eq(L.stepVolume(steps, 0.3, 1), 0.5, "0.3 snaps to 0.25 first")
	t.eq(L.stepIndex(steps, 0.5), 3)
	local v = 1
	for _ = 1, 10 do
		v = L.stepVolume(steps, v, -1)
	end
	t.eq(v, 0)
end)

t.test("emitters: nearest few within the radius, nearest first; waterfalls by kit id", function()
	local pts = { { 100, 0, 0 }, { 10, 0, 0 }, { 50, 0, 0 }, { 500, 0, 0 }, { 30, 0, 0 } }
	local pick = L.nearest(pts, 0, 0, 0, 3, 110)
	t.eq(table.concat(pick, ","), "2,5,3")
	t.eq(#L.nearest(pts, 0, 0, 0, 10, 60), 3)
	t.eq(#L.nearest({}, 0, 0, 0, 3, 100), 0)
	local w = cfg.waterfall
	t.eq(L.waterfallSpeed(w, "T_Waterfall_8x32"), 1)
	t.eq(L.waterfallSpeed(w, "St_Waterfall_8x32"), 1)
	t.eq(L.waterfallSpeed(w, "C_ToffeeFall"), 0.8)
	t.eq(L.waterfallSpeed(w, "X_FrozenFall"), nil, "frozen falls are silent")
	t.eq(L.waterfallSpeed(w, "X_IceFall"), nil)
	t.eq(L.waterfallSpeed(w, "N_Tree_Oak"), nil)
	t.eq(L.waterfallSpeed(w, nil), nil)
end)

t.test("rare spawn cue: Rare and up, near only, louder from Legendary", function()
	local r = cfg.rareSpawn
	t.eq(L.rareSpawnVolume(r, 2, 10), nil, "Uncommon is quiet")
	t.eq(L.rareSpawnVolume(r, 3, 10), r.volume)
	t.eq(L.rareSpawnVolume(r, 5, 10), r.loudVolume)
	t.eq(L.rareSpawnVolume(r, 6, r.radius + 1), nil, "too far")
end)

t.test("beds: every island and the hub has its own bed key", function()
	local seen = {}
	for _, island in { "Home", "Meadow", "Candy", "Crystal", "Storm" } do
		local k = L.bedFor(cfg.beds, island)
		t.ok(k ~= nil and L.isKey(cfg.keys, k :: string), island)
		t.ok(not seen[k :: string], island .. " bed is its own")
		seen[k :: string] = true
		t.eq(cfg.keys[k :: string].group, "Ambient")
	end
	t.eq(L.bedFor(cfg.beds, nil), nil)
end)

t.test("the UI.Sounds view keeps its shape (ids, fallback, profiles, cues)", function()
	local S = SoundTable.build(cfg)
	t.eq(S.ids.uiClick, cfg.keys.uiClick.id)
	t.eq(S.fallback.bounceBoing, "bubbleLaunch")
	t.eq(S.profiles.coinTick.comboStep, 0.5)
	t.eq(S.profiles.blasterFire.pitchJitter, 0.06)
	t.eq(S.profiles.muzzlePop.pitch, 1.6)
	t.ok(S.cues.Mythic ~= nil and S.mix.duckDepth == 0.4 and S.volumes.music == 0.3)
end)

-- Every literal sound key the client code plays must be declared (a typo would be a silent moment in game).
t.test("every sound key named in src/Client and Config.Combat is declared in Config.Sounds", function()
	local files: { string } = {}
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local p = dir .. "/" .. name
			if fs.isDir(p) then
				walk(p)
			elseif string.sub(name, -5) == ".luau" then
				table.insert(files, p)
			end
		end
	end
	walk("src/Client")
	local PATTERNS = {
		'Audio%.play%(%s*"([%w_]+)"', 'Sfx%.play%(%s*"([%w_]+)"', 'SoundService%.play%(%s*"([%w_]+)"', 'audio%.play%(%s*"([%w_]+)"',
		'Audio%.loop%(%s*"([%w_]+)"', 'Sfx%.loop%(%s*"([%w_]+)"', 'SoundService%.loop%(%s*"([%w_]+)"', '[%s{,]sound%s*=%s*"([%w_]+)"',
	}
	local bad, found = {}, 0
	for _, f in files do
		local src = fs.readFile(f)
		for _, pat in PATTERNS do
			for key in string.gmatch(src, pat) do
				found += 1
				if not L.isKey(cfg.keys, key) then
					table.insert(bad, f .. ": " .. key)
				end
			end
		end
	end
	for name, cue in Combat.sounds do
		if not L.isKey(cfg.keys, cue.key) then
			table.insert(bad, "Combat.sounds." .. name .. ": " .. cue.key)
		end
	end
	for name, cue in (Combat :: any).feelSounds or {} do
		if not L.isKey(cfg.keys, cue.key) then
			table.insert(bad, "Combat.feelSounds." .. name .. ": " .. cue.key)
		end
	end
	t.ok(found > 80, "the scan sees the calls (" .. found .. ")")
	t.eq(#bad, 0, table.concat(bad, ", "))
end)

return t.finish()
