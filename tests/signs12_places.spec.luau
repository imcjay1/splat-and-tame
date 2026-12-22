--!strict
-- premium12: where the signs stand. Every piece named has a kit entry inside its budget; the hub pieces keep clear of what
-- players walk through; the boards' text rules hold.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Spec = require("../src/Shared/Boards/SignSpec")
local Props = require("../src/Shared/Boards/PropSpec")

local function has(s: string, needle: string): boolean
	return string.find(s, needle, 1, true) ~= nil
end
local function built(kit: string): boolean
	return fs.isFile("assets/kit/entries/" .. kit .. ".json")
end

t.test("every piece of every sign is in the kit", function()
	for id, s in Spec do
		for _, p in s.parts do
			t.ok(built(p.kit), id .. " needs " .. p.kit)
		end
	end
	for _, isl in { "Meadow", "Candy", "Crystal", "Storm" } do
		for _, n in { "Bracket", "Board", "Lock", "Shackle" } do
			t.ok(built("S_Gate_" .. n .. isl), n .. isl)
		end
		t.ok(built("S_Way_Vane" .. isl))
	end
	for _, k in { "S_Way_Stake", "S_Way_Post", "S_Way_ArmCatch", "S_Way_ArmPods", "S_Way_Paw", "S_Plot_Frame", "S_Plot_Paw", "S_Plot_Hand", "S_Top_Back" } do
		t.ok(built(k), k)
	end
	for _, k in Props.board.medals do
		t.ok(built(k), k)
	end
end)

t.test("the nine names of the hub, each once, looking the right way", function()
	local n = 0
	for _ in Spec do
		n += 1
	end
	t.eq(n, 9)
	-- ring12: the terrace's signs look south over it (180); each island's sign looks back down its arm at the fountain
	for _, id in { "Pods", "Fuse", "Skills", "Top", "Catch" } do
		t.eq(Spec[id].yaw, 180, id)
	end
	local back = { Meadow = 180, Candy = 90, Crystal = 0, Storm = 270 }
	for _, id in { "Meadow", "Candy", "Crystal", "Storm" } do
		t.eq(Spec[id].yaw, back[id], id)
		t.ok(Spec[id].pos[2] >= 29, id .. " leaves the portal (29 studs) free")
	end
end)

t.test("the paw trail runs to the bridge and keeps clear of the fountain and the store podiums", function()
	local prints = Props.prints()
	t.ok(#prints > 20 and #prints < 40, #prints .. " prints")
	for i, p in prints do
		t.ok(math.sqrt(p.x ^ 2 + (p.z - 22) ^ 2) > 18, "print " .. i .. " in the fountain")
		t.ok(math.sqrt((p.x - 30) ^ 2 + (p.z - 40) ^ 2) > 13, "print " .. i .. " under a store podium")
	end
	local last = prints[#prints]
	t.ok(math.abs(last.x) < 8 and last.z < -138, "it ends on Puffmeadow's landing")
end)

t.test("a finger post stands at every plot, off the paths, the podiums and the lanterns", function()
	t.eq(#Props.plots, 8)
	for i, p in Props.plots do
		local x, z = p.side * Props.postAt.x, p.z + Props.postAt.z
		t.ok(math.abs(Props.postAt.z) > 8, "beside the mat, not on it")
		t.ok(math.sqrt((x - 30) ^ 2 + (z - 40) ^ 2) > 13, "post " .. i .. " at a store podium")
		for _, lz in { -100, -48, 4, 40, 92 } do
			t.ok(math.abs(z - lz) > 3, "post " .. i .. " in a lantern")
		end
	end
end)

t.test("text on boards is capped, light and drawn far enough", function()
	local painter = fs.readFile("src/Shared/Boards/BoardPainter.luau")
	t.ok(has(painter, "MAX_TEXT = 60") and has(painter, "MaxTextSize = MAX_TEXT"))
	t.ok(has(painter, "gui.LightInfluence = 0"), "never dark at night")
	t.ok(has(painter, "Enum.NormalId.Back"), "the stand board keeps its face")
	local hub = fs.readFile("src/Client/World/HubSigns.luau")
	t.ok(has(hub, "MAX_TEXT = 60"))
	local gate = fs.readFile("src/Client/World/Signs/GateBoards.luau")
	t.ok(has(gate, "local FAR = 240") and has(gate, "gui.MaxDistance = FAR"))
end)

t.test("no sign connects its own frame loop", function()
	for _, f in { "Signs", "GateBoards", "Rig", "SignMotion" } do
		local s = fs.readFile("src/Client/World/Signs/" .. f .. ".luau")
		t.ok(not has(s, "RenderStepped") and not has(s, "Heartbeat"), f)
	end
end)

return t.finish()
