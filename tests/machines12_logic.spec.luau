--!strict
-- premium12: how the podiums, stands and machines move (Client/World/Machines). Every pose is a function of the clock, so
-- the promises can be checked: loops close, nothing teleports in view, a performance hands back to the loop.
local t = require("./lib/t")
local Logic = require("../src/Client/World/Machines/MachineLogic") :: any
local Spec = require("../src/Client/World/Machines/MachineSpec")
local State = require("../src/Client/World/Machines/MachineState")

local TAU = math.pi * 2
type Pose = { number }

local function pose(kind: string, p: Spec.Part, at: number, near: number, use: number, on: number, grow: number?): Pose
	local x, y, z, rx, ry, rz, k = Logic.pose(kind, p.name, p.index, at, near, use, grow or 1, on, 0)
	return { x, y, z, rx, ry, rz, k or 1 }
end
local function turn(a: number, b: number, whole: number): number
	local d = (a - b) % whole
	return math.min(d, whole - d)
end
-- the biggest difference between two poses: studs (or scale), and radians
local function apart(a: Pose, b: Pose, whole: number): (number, number)
	local move, spin = math.abs(a[7] - b[7]), 0
	for i = 1, 3 do
		move = math.max(move, math.abs(a[i] - b[i]))
		spin = math.max(spin, turn(a[i + 3], b[i + 3], whole))
	end
	return move, spin
end

-- parts that look the same after a quarter (or half) turn may end their loop there
local QUARTER = { ["PortalMeadow.PetalA"] = true, ["PortalMeadow.PetalB"] = true, ["PortalCrystal.Heart"] = true, ["SpawnPad.Ring"] = true,
	["Waypoint.Ring"] = true, ["Waypoint.Star"] = true }
-- parts that go back to their start out of sight: inside the gun, the pot or the cup, or shrunk to a speck
local HIDDEN = { ["FireRate.Shot"] = true, ["Forge.BallL"] = true, ["Forge.BallR"] = true, ["Luck.Coin"] = true, ["Gift.Eyelids"] = true,
	["StoreA.DropA"] = true, ["StoreA.DropB"] = true, ["StoreB.Drop"] = true }

local function every(fn: (kind: string, p: Spec.Part, id: string) -> ())
	for kind, m in Spec do
		for _, p in m.parts do
			fn(kind, p, kind .. "." .. p.name)
		end
	end
end

t.test("every kind has a period, and every part's parent comes before it", function()
	for kind, m in Spec do
		t.ok(type(Logic.PERIOD[kind]) == "number", kind .. " has no period")
		t.eq(m.parts[1].name, "Body", kind)
		local seen: { [string]: boolean } = {}
		for _, p in m.parts do
			t.ok(p.parent == nil or seen[p.parent], kind .. "." .. p.name .. " before its parent")
			seen[p.name] = true
			t.eq(#p.joint, 3)
			t.ok(string.sub(p.kit, 1, 2) == "M_", p.kit)
		end
		if m.mount then
			t.ok(m.mountParent ~= nil and seen[m.mountParent :: string], kind .. ": mount on no part")
		end
	end
end)

t.test("a loop ends where it began, near or far, on or off", function()
	every(function(kind, p, id)
		if string.sub(p.name, 1, 4) == "Drop" and (kind == "StoreA" or kind == "StoreB") then
			return -- a drop is a speck at both ends of its climb (its own test below)
		end
		for _, near in { 0, 0.5, 1 } do
			for _, on in { 0, 1 } do
				local move, spin = apart(pose(kind, p, 0, near, 99, on), pose(kind, p, Logic.PERIOD[kind] - 1e-4, near, 99, on), if QUARTER[id] then TAU / 4 else TAU)
				t.ok(move < 0.06 and spin < 0.06, string.format("%s near %g on %g: %.3f studs, %.3f rad", id, near, on, move, spin))
			end
		end
	end)
end)

t.test("nothing in view jumps between two frames at 60 fps", function()
	every(function(kind, p, id)
		if HIDDEN[id] then
			return
		end
		for _, near in { 0, 1 } do
			local last: Pose? = nil
			for i = 0, math.floor(Logic.PERIOD[kind] * 60) - 1 do
				local now = pose(kind, p, i / 60, near, 99, 1)
				for _, v in now do
					t.ok(v == v and math.abs(v) < 1e4, id .. " is not a number")
				end
				if last then
					local move, spin = apart(now, last, TAU)
					t.ok(move < 1 and spin < 0.75, string.format("%s at %.2f s: %.2f studs, %.2f rad", id, i / 60, move, spin))
				end
				last = now
			end
		end
	end)
end)

t.test("a performance hands back to the loop, and is over when it says", function()
	every(function(kind, p, id)
		local length = Logic.USE[kind]
		if length and not HIDDEN[id] then
			for _, at in { 0.3, 2.2, 4.1 } do
				for _, on in { 0, 1 } do
					local move, spin = apart(pose(kind, p, at + length, 1, length - 1e-3, on), pose(kind, p, at + length, 1, 99, on), TAU)
					t.ok(move < 0.12 and spin < 0.12, string.format("%s from %.1f s: %.3f studs, %.3f rad", id, at, move, spin))
				end
			end
		end
	end)
end)

t.test("drops start and end as specks", function()
	for _, kind in { "StoreA", "StoreB" } do
		for _, p in Spec[kind].parts do
			if string.sub(p.name, 1, 4) == "Drop" then
				local lowest, highest = 1, 0
				for i = 0, 800 do
					local v = pose(kind, p, i / 100, 0, 99, 0)
					if v[2] < 0.02 then
						lowest = math.min(lowest, v[7])
					end
					highest = math.max(highest, v[7])
				end
				t.ok(lowest <= 0.03 and highest > 0.95, kind)
			end
		end
	end
end)

t.test("a bought level shows: every upgrade stand's machine grows", function()
	for _, id in { "FireRate", "BlasterRange", "PaintStrength", "PenSpace", "PetPower", "PetRange" } do
		local grows = 0
		for _, p in Spec[id].parts do
			for i = 0, 40 do
				local at = Logic.PERIOD[id] * i / 40
				local move = apart(pose(id, p, at, 0, 99, 0, 1), pose(id, p, at, 0, 99, 0, 3), TAU)
				grows = math.max(grows, move)
			end
		end
		t.ok(grows > 0.3, id .. " looks the same at every level")
	end
	t.eq(State.size(1, 12), 1)
	t.eq(State.size(4, 12), 2)
	t.eq(State.size(12, 12), 3)
	t.eq(State.size(1, 1), 1)
	for level = 1, 99 do
		t.ok(State.size(level, 100) <= State.size(level + 1, 100))
	end
end)

t.test("the gift sleeps until it is ready, and a chest you opened stays open", function()
	local lid, eyes, chest = Spec.Gift.parts[4], Spec.Gift.parts[3], Spec.Chest.parts[3]
	t.eq(lid.name, "Lid")
	t.eq(eyes.name, "Eyelids")
	t.eq(chest.name, "Lid")
	local asleep, awake = 0, 0
	for i = 0, 50 do
		asleep = math.max(asleep, pose("Gift", lid, i / 10, 1, 99, 0)[4])
		awake = math.max(awake, pose("Gift", lid, i / 10, 1, 99, 1)[4])
		t.eq(pose("Gift", eyes, i / 10, 1, 99, 0)[7], 1, "eyes shut")
		t.ok(pose("Chest", chest, i / 10, 0, 99, 1)[4] > 1.5, "an opened chest shut itself")
	end
	t.ok(asleep < 0.05 and awake > 0.7)
end)

t.test("beats: known looks, inside the loop, at a spot the machine has", function()
	for kind, beats in State.BEATS do
		for _, b in beats do
			t.ok(b.at > 0 and b.at < Logic.PERIOD[kind], kind)
			t.ok(Spec[kind].spots[b.spot] ~= nil, kind .. " has no spot " .. b.spot)
			t.ok(b.n <= 10, "sparingly")
		end
	end
	t.ok(State.crossed(5, 5.5, 5.4) and not State.crossed(5.5, 6, 5.4))
	t.ok(State.crossed(7.9, 0.1, 7.95) and State.crossed(7.9, 0.1, 0.05) and not State.crossed(7.9, 0.1, 4), "over the end of the loop")
end)

t.test("nearness, standing on a pad, easing", function()
	t.eq(State.nearness(0, 5), 1)
	t.eq(State.nearness(60, 5), 0)
	t.ok(State.nearness(20, 5) > 0 and State.nearness(20, 5) < 1)
	t.ok(State.standsOn(1, 1, -1, 3.6, 1) and not State.standsOn(5, 1, 0, 3.6, 1) and not State.standsOn(0, 12, 0, 3.6, 1))
	local v = 0
	for _ = 1, 200 do
		v = State.ease(v, 1, 1 / 60, 4)
		t.ok(v <= 1)
	end
	t.ok(v > 0.99)
end)

t.test("the podium: stage, then rebirths, then the older account; at most three", function()
	local top = State.podium({
		{ id = 9, name = "d", stage = 5, rebirths = 0 }, { id = 4, name = "a", stage = 20, rebirths = 1 }, { id = 3, name = "b", stage = 20, rebirths = 2 },
		{ id = 2, name = "c", stage = 5, rebirths = 0 }, { id = 1, name = "e", stage = 1, rebirths = 9 },
	})
	t.eq(#top, 3)
	t.eq(top[1].name, "b")
	t.eq(top[2].name, "a")
	t.eq(top[3].name, "c")
	t.eq(#State.podium({}), 0)
end)

t.test("the showcase: rarest first, then most experienced, steady on a tie", function()
	local rank = { Common = 1, Epic = 4 } :: { [string]: number }
	local function of(r: string): number
		return rank[r] or 0
	end
	local best = State.bestPet({
		{ uid = "z", rarity = "Common", petXp = 900 }, { uid = "b", rarity = "Epic", petXp = 5 }, { uid = "a", rarity = "Epic", petXp = 5 }, { uid = "c", rarity = "Epic", petXp = 1 },
	}, of)
	t.eq(best.uid, "a")
	t.eq(State.bestPet({}, of), nil)
	t.eq(State.bestPet(nil, of), nil)
end)

return t.finish()
