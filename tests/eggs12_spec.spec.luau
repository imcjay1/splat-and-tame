--!strict
-- premium12 eggs: the spec against the game. Every pod the game sells has a model entry and every entry is one the game
-- (or the store) sells; ranks match the stages; the kit entries exist, sit on one shared texture and inside budget; the
-- summit podiums fit; the hatch templates stay small.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Spec = require("../src/Client/World/Eggs/EggSpec") :: any
local Eggs = require("../src/Shared/Config/Eggs") :: any

local function entry(kit: string): string?
	local path = "assets/kit/entries/" .. kit .. ".json"
	return if fs.isFile(path) then fs.readFile(path) else nil
end
local function num(json: string, key: string): number
	return tonumber(string.match(json, '\n  "' .. key .. '": (%d+)')) or 0
end

t.test("every pod sold has its own egg, and nothing is left over", function()
	local sold: { [string]: boolean } = {}
	for _, e in Eggs.Eggs do
		sold[e.id] = true
	end
	for _, e in Eggs.StageEggs do
		sold[e.id] = true
		local rank = Spec.PODS[e.id] and Spec.PODS[e.id].rank
		local stage = tonumber(string.sub(e.stageId, -2)) or 0
		t.eq(rank, stage / 5, e.id .. ": rank by stage")
		t.eq(Spec.PODS[e.id].island, e.island)
	end
	local n = 0
	for id in sold do
		n += 1
		t.ok(Spec.PODS[id] ~= nil, id .. " has no egg")
	end
	t.eq(n, 21)
	for id, pod in Spec.PODS do
		t.ok(sold[id] or pod.premium, id .. " is not sold anywhere")
	end
end)

t.test("every part is built, textured from the shared atlas, and the whole set is inside the hero budget", function()
	local worst, worstId = 0, ""
	for id, pod in Spec.PODS do
		local tris = 0
		local podium = entry(pod.podium)
		t.ok(podium ~= nil, pod.podium)
		tris += num(podium :: string, "tris")
		for _, p in pod.parts do
			local e = entry(Spec.kitId(pod, p.id))
			t.ok(e ~= nil, Spec.kitId(pod, p.id) .. " is not built")
			t.ok(string.find(e :: string, '"texture": "shared"', 1, true) ~= nil, Spec.kitId(pod, p.id) .. " must use the shared atlas")
			t.ok(string.find(e :: string, '"overBudget": false', 1, true) ~= nil, Spec.kitId(pod, p.id) .. " is over budget")
			tris += num(e :: string, "tris") * (if p.copies then #p.copies else 1)
		end
		if tris > worst then
			worst, worstId = tris, id
		end
	end
	t.ok(worst <= 7000, string.format("%s is %d triangles with its podium", worstId, worst))
end)

t.test("joints, riders and copies are sound", function()
	local kits: { [string]: string } = {}
	local ideas: { [string]: boolean } = {}
	for id, pod in Spec.PODS do
		t.ok(kits[pod.kit] == nil, id .. " shares a model")
		kits[pod.kit] = id
		t.ok(#pod.idea > 20 and not ideas[pod.idea], id .. " needs its own idea")
		ideas[pod.idea] = true
		t.ok(Spec.SEAT[pod.podium] ~= nil, id .. ": podium")
		local has: { [string]: any } = {}
		for _, p in pod.parts do
			has[p.id] = p
			t.eq(#p.joint, 3)
		end
		if pod.open == "tear" then
			t.ok(has.Body and has.Canvas_L and has.Canvas_R and has.Brush and has.Frame, id)
		else
			t.ok(has.Low and has.Up, id .. " splits in two")
			t.ok(pod.seam > 1 and pod.seam < pod.height, id .. ": its seam is on it")
		end
		t.ok(#pod.parts >= 3, id .. " has a moving part of its own")
		for _, p in pod.parts do
			if p.on then
				t.ok(has[p.on] ~= nil and has[p.on].on == nil, id .. "." .. p.id .. " rides one level deep")
				t.ok(not p.free, id .. "." .. p.id .. " is free or a rider, not both")
			end
		end
		t.ok(pod.beat.at > 0.5 and pod.beat.at < pod.period - 0.5, id .. ": its beat is inside the story")
	end
end)

t.test("the hatch templates stay small: everything here is downloaded by every phone before play", function()
	local parts = 0
	for _, pod in Spec.PODS do
		for _, p in pod.parts do
			local e = entry(Spec.kitId(pod, p.id)) :: string
			local meshes = 0
			for _ in string.gmatch(e, '"textured":') do
				meshes += 1
			end
			parts += meshes * (if p.copies then #p.copies else 1)
		end
		if pod.eyes then
			parts += 1
		end
	end
	t.ok(parts <= 230, parts .. " MeshParts in ReplicatedStorage.EggTemplates")
end)

return t.finish()
