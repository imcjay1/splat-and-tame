--!strict
-- Pass 9 QA, Studio v144: blasters (R15 shoulder joints, the R6 grip, first person, Buy in two taps, the phone shelf,
-- the dev reset) and the phone at 667x375 (the edge arrow, the coach hint, the pet-slot toast).
local fs = require("@lune/fs")
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local G = require("../src/Client/Onboarding/GuideMath")
local MoveTiles = require("./lib/movetiles")
local ML = require("../src/Client/Movement/MovementLayout")
local HPL = require("../src/Client/Blaster/HoldPoseLogic")
local BSM = require("../src/Client/UI/BlasterShopModel")

local function read(p: string): string
	return fs.readFile(p)
end

---------------------------------------------------------------- 1, 2, 3: the hold
-- a fake character: { name = { ClassName, children } }
local function node(class: string, kids: { [string]: any }?): any
	return { ClassName = class, kids = kids or {} }
end
local function find(p: any, n: string): any?
	return p.kids[n]
end
local function classOf(i: any): string
	return i.ClassName
end

t.test("1: the right shoulder is found as a Motor6D or an AnimationConstraint, R15 and R6", function()
	for _, cls in { "Motor6D", "AnimationConstraint" } do
		local j = node(cls)
		local r15 = node("Model", { RightUpperArm = node("MeshPart", { RightShoulder = j }) })
		local got, r6 = HPL.shoulderOf(r15, find, classOf)
		t.ok(got == j and r6 == false, "R15 " .. cls)
		local j6 = node(cls)
		local rig6 = node("Model", { Torso = node("Part", { ["Right Shoulder"] = j6 }) })
		local got6, isR6 = HPL.shoulderOf(rig6, find, classOf)
		t.ok(got6 == j6 and isR6 == true, "R6 " .. cls)
	end
	-- anything else is not a shoulder
	local bad = node("Model", { RightUpperArm = node("MeshPart", { RightShoulder = node("Weld") }) })
	t.eq((HPL.shoulderOf(bad, find, classOf)), nil)
	t.eq((HPL.shoulderOf(node("Model"), find, classOf)), nil)
	-- the raise: about X on R15 (the tester's CFrame.Angles(rad(88), 0, 0)), about Z on R6
	local x, y, z = HPL.raiseAngles(false, math.rad(88))
	t.near(x, math.rad(88), 1e-9)
	t.eq(y, 0)
	t.eq(z, 0)
	local x6, _, z6 = HPL.raiseAngles(true, 1)
	t.eq(x6, 0)
	t.eq(z6, 1)
	local hp = read("src/Client/Blaster/HoldPose.luau")
	t.ok(string.find(hp, "HoldPoseLogic.shoulderOf(", 1, true) ~= nil and not string.find(hp, ':IsA("Motor6D")', 1, true), "HoldPose takes either joint")
	t.ok(string.find(hp, "for _, p in Players:GetPlayers()", 1, true) ~= nil, "every player's character is posed")
end)

t.test("2 and 3: the R6 grip lays the nozzle forward; the blaster stays visible in first person", function()
	local rig = read("src/Server/Creatures/BlasterRig.luau")
	t.ok(string.find(rig, "att.CFrame * R6_TURN", 1, true) ~= nil, "R6 with a grip attachment turns it like R6_GRIP")
	t.ok(string.find(rig, "local R6_TURN = CFrame.Angles(-math.pi / 2, 0, 0)", 1, true) ~= nil)
	local fp = read("src/Client/Blaster/FirstPersonBlaster.luau")
	t.ok(string.find(fp, "LocalTransparencyModifier", 1, true) ~= nil and not string.find(fp, "RenderStepped", 1, true)
		and not string.find(fp, "Heartbeat", 1, true), "first person is noticed by an event; the bind is transient (qa9e)")
	t.ok(string.find(read("src/Client/Blaster/BlasterController.luau"), "FirstPersonBlaster.start()", 1, true) ~= nil)
end)

---------------------------------------------------------------- 4, 5, 6: the shop and the reset
t.test("4: Buy is two taps, and a tap right after the card draws is ignored", function()
	t.eq(BSM.buyStep(10.2, 10, 0), "ignore", "the click that opened the tab")
	t.eq(BSM.buyStep(11, 10, 0), "arm", "first tap: Buy for X?")
	t.eq(BSM.buyStep(12, 10, 11), "buy", "second tap inside the window")
	t.eq(BSM.buyStep(15, 10, 11), "arm", "after 3 s it asks again")
	t.eq(BSM.BUY_ARM, 3)
	local shelf = read("src/Client/UI/BlasterShelf.luau")
	t.ok(string.find(shelf, "BlasterShopModel.buyStep(", 1, true) ~= nil and string.find(shelf, "BlasterShopModel.confirmText(", 1, true) ~= nil)
end)

t.test("6: a dev reset sends every client path, the blasters too, and the equipped blaster", function()
	local pd = read("src/Shared/Contracts/PlayerData.luau")
	local body = string.match(pd, "function PlayerData%.toClientState.-\nend") or ""
	local eng = read("src/Server/Data/Engine.luau")
	local reset = string.match(eng, "function E%.devReset.-\n\tend") or ""
	local computed = { incomePerSecond = true, penCapacity = true }
	local n = 0
	for key in string.gmatch(body, "\n%s+([%a]+) = ") do
		if not computed[key] then
			n += 1
			t.ok(string.find(reset, '"' .. key .. '"', 1, true) ~= nil, "devReset sends " .. key)
		end
	end
	t.ok(n > 40, "read the client fields")
	t.ok(string.find(read("src/Server/Data/DevCommands.luau"), "BTS.resync(player)", 1, true) ~= nil, "the hand follows")
end)

---------------------------------------------------------------- 7: the edge arrow
local TOP = 58
local SCREENS = { { 667, 375 }, { 844, 390 }, { 932, 430 } }

local function screenRect(r: any, s: number): any
	return { x = r.x * s, y = TOP + r.y * s, w = r.w * s, h = r.h * s }
end

t.test("7: the edge arrow, swept round 48 angles, never sits on a control or behind the top bar", function()
	for _, sc in { { 667, 375 }, { 844, 390 }, { 932, 430 }, { 750, 388 } } do
		local w, h = sc[1], sc[2]
		local info = L.compute(w, h - TOP, true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		local s = info.scale
		local avoid: { any } = {}
		local named: { { name: string, r: any } } = {}
		local function add(name: string, r: any)
			if r and r.w > 0 and r.h > 0 then
				local sr = screenRect(r, s)
				table.insert(avoid, sr)
				table.insert(named, { name = name, r = sr })
			end
		end
		for _, n in { "rail", "coins", "goal", "stage", "more", "xp" } do
			add(n, (hud :: any)[n])
		end
		add("stick zone", hud.keepOuts[1])
		add("jump zone", hud.keepOuts[2])
		add("fire button", hud.fire)
		add("centre box", hud.centre)
		add("GateChip", (hud :: any).gateChip)
		local p = MoveTiles.place(info, hud)
		add("Sprint", p.sprint)
		add("Auto-run slot", p.autoRun) -- QA pass 10, v150: avoided even while the tile is hidden
		add("auto-run", (p :: any).autoRun)
		-- Roblox's top bar band (v145 sweep: nothing may sit on it)
		table.insert(avoid, { x = 0, y = 0, w = w, h = TOP })
		table.insert(named, { name = "top bar", r = { x = 0, y = 0, w = w, h = TOP } })
		-- Roblox's own buttons, screen pt
		local jump = ML.robloxJump(w, h)
		local fire = ML.reticleFire(jump)
		table.insert(avoid, jump)
		table.insert(named, { name = "jump button", r = jump })
		table.insert(named, { name = "fire (real)", r = fire })
		table.insert(avoid, fire)
		local ins = G.insetsFrom({ screenRect(hud.rail, s), screenRect(hud.coins, s), screenRect(hud.xp, s) }, w, h)
		local shownN = 0
		for k = 0, 47 do
			local a = k / 48 * math.pi * 2
			local tx, ty = w / 2 + math.sin(a) * w * 2, h / 2 - math.cos(a) * h * 2
			-- v145: 56 pt, allowed to shrink to 44 (the runtime's EDGE_SIZE and EDGE_MIN)
			local shown, x, y, _, size = G.placeEdge(tx, ty, true, w, h, { insets = ins, avoid = avoid, size = 56, minSize = 44, topBar = TOP })
			if shown then
				t.ok(size >= 44, "the arrow never shrinks under 44 pt")
				shownN += 1
				local box = { x = x - size / 2, y = y - size / 2, w = size, h = size }
				t.ok(box.y >= TOP and box.x >= 0 and box.x + box.w <= w and box.y + box.h <= h,
					string.format("%dx%d angle %d: arrow at %d,%d off the play area", w, h, k, x, y))
				for _, nr in named do
					local r = nr.r
					local clear = box.x + box.w <= r.x or box.x >= r.x + r.w or box.y + box.h <= r.y or box.y >= r.y + r.h
					t.ok(clear, string.format("%dx%d angle %d: arrow at %d,%d on the %s", w, h, k, x, y, nr.name))
				end
			end
		end
		t.ok(shownN >= 40, string.format("%dx%d: the arrow shows for %d of 48 angles", w, h, shownN))
	end
	local gp = read("src/Client/Onboarding/GuidePath.luau")
	t.ok(string.find(gp, "GuideMath.placeEdge(", 1, true) ~= nil, "the runtime uses placeEdge")
	t.ok(string.find(read("src/Client/Onboarding/HudRects.luau"), "SprintTile", 1, true) ~= nil, "HudRects lists Sprint")
end)

---------------------------------------------------------------- 8, 9: the coach lane and the gate chip
t.test("8: the coach's tip lane goes through the HUD's own scale and stays inside the view", function()
	local PaintLayout = require("../src/Client/Onboarding/PaintLayout")
	local r = PaintLayout.insideView({ x = 300, y = 347, w = 240, h = 41 }, 667, 374, 4)
	t.ok(r.y + r.h <= 370 and r.y >= 4, "pulled back inside a 374 pt view")
	local same = PaintLayout.insideView({ x = 10, y = 10, w = 100, h = 40 }, 667, 374, 4)
	t.eq(same.x, 10)
	t.eq(same.y, 10)
	local coach = read("src/Client/Onboarding/Coach.luau")
	t.ok(string.find(coach, "HudRects.fromHud(lane)", 1, true) ~= nil and string.find(coach, "PaintLayout.insideView(lane", 1, true) ~= nil)
	-- the lane itself ends inside the HUD frame at every phone frame
	for _, v in { { 667, 317 }, { 750, 330 }, { 844, 332 }, { 838, 372 } } do
		local info = L.compute(v[1], v[2], true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		t.ok(hud.tip.y + hud.tip.h <= info.viewH + 1e-6, string.format("%dx%d: the tip lane ends inside the frame", v[1], v[2]))
	end
end)

t.test("9: the pet-slot line fits the phone gate chip whole", function()
	local Copy = require("../src/Client/UI/Copy") :: any
	local Theme = require("../src/Client/UI/Theme")
	for _, v in { { 667, 317 }, { 750, 330 }, { 844, 332 } } do
		local info = L.compute(v[1], v[2], true, nil)
		local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
		local chip = hud.gateChip
		local is = math.min(math.ceil(21 / info.scale), chip.h - 4)
		-- StageStrip: the icon and the label's sides; a chip narrowed clear of the touch tiles drops the icon (qa9e)
		local room = if hud.gateIcon == false then chip.w - 12 else chip.w - (10 + is + 6 + 10)
		for _, n in { 2, 7, 19 } do
			local text = string.gsub(string.gsub(Copy.stage.slotIn, "{n|stage|stages}", if n == 1 then "stage" else "stages"), "{n}", tostring(n))
			local need = #text * 10 * Theme.glyphWidth.bodyBold -- at the chip's smallest size (fitLine min 10)
			t.ok(need <= room, string.format("%dx%d: %q needs %d of %d", v[1], v[2], text, need, room))
		end
	end
end)

return t.finish()
