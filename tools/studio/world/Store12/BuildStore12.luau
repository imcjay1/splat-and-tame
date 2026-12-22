--!strict
-- Studio build step (Edit mode only): makes ReplicatedStorage.CreatureModels.<Id> for the six store animals. The work is
-- done by Set3/BuildSet3 (a copy of it runs beside our own rig files); this module only adds what those rigs have that set 3
-- did not: clear glass (Astrotter's visor), joints that rest at an angle (Swatchtail's cards) and Blendle's coats.
--
--   1. Import each assets/creatures/ours12/<Id>_static.fbx (File > Import 3D, "Insert in workspace", one Model each).
--   2. local S = game.ServerStorage.WorldTools.Store12
--      loadstring(S.BuildStore12.Source)().run({ Dribbles = { base = 1 }, Blendle = { base = 2, coats = { Red = 3 } } })
--      `from` may name the imported Model; without it the Model called <Id>_static in Workspace or ServerStorage is used.
--   3. loadstring(...)().check()   says what is in place and what is wrong, changes nothing
--   4. ClipPack.run()              packs the clips (tools/studio/world/ClipPack.luau); run it after every rebuild
-- undo() puts the animals aside in ServerStorage.RetiredArt12. Safe to run again: a rebuilt animal replaces its old self.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local S = {}
S.IDS = { "Dribbles", "Rollodillo", "Astrotter", "Sledgehog", "Blendle", "Swatchtail" }
S.CLIPS = { "Idle", "Walk", "Run", "Eat", "Celebrate", "Spawn", "Trick", "Reveal" }
S.GLASS = { colour = Color3.fromHex("BFEAFF"), transparency = 0.88 }

local function tools(): any
	return (ServerStorage :: any).WorldTools
end

local function data(name: string): any
	local m = tools().Store12:FindFirstChild(name)
	assert(m, "no " .. name .. ".json beside BuildStore12")
	local copy = m:Clone() -- a required module is remembered: a copy always reads the newest file
	local ok, value = pcall(require, copy)
	copy:Destroy()
	assert(ok, name .. ": " .. tostring(value))
	return value
end

local function assetId(v: any, where: string): string
	local n = string.match(tostring(v), "(%d+)$")
	assert(n and n ~= "0", where .. ": not an asset id: " .. tostring(v))
	return n :: string
end

local function imported(id: string): Instance?
	for _, place in { workspace, ServerStorage } do
		for _, d in place:GetChildren() do
			if d.Name == id .. "_static" then
				return d
			end
		end
	end
	return nil
end

-- What BuildSet3 does not know about.
local function finish(id: string, ids: any): string
	local model = (ReplicatedStorage :: any).CreatureModels:FindFirstChild(id) :: Model
	local rig = data(id)
	local glass, turned = 0, 0
	for _, p in rig.parts do
		local part = model:FindFirstChild(p[1]) :: MeshPart
		if p[3] == 2 then
			part.TextureID = ""
			part.Color, part.Material, part.Transparency = S.GLASS.colour, Enum.Material.SmoothPlastic, S.GLASS.transparency
			part.CastShadow = false
			glass += 1
		end
	end
	for bone, q in (rig.rest or {}) :: { [string]: { number } } do
		for _, j in model:GetDescendants() do
			if j:IsA("Motor6D") and j.Name == bone and j.Part0 and j.Part1 then
				j.C0 *= CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4])
				j.Part1.CFrame = j.Part0.CFrame * j.C0 * j.C1:Inverse()
				turned += 1
			end
		end
	end
	local coats = 0
	for name, v in (ids.coats or {}) :: { [string]: any } do
		model:SetAttribute("Coat_" .. name, "rbxassetid://" .. assetId(v, id .. "." .. name))
		coats += 1
	end
	model:SetAttribute("StoreAnimal", true)
	model:SetAttribute("Trick", "Trick") -- the clip the store's 3D view and a tap on the pet may play
	model:SetAttribute("TrickSeconds", rig.clips.Trick.len)
	return string.format("%s glass=%d turned=%d coats=%d", id, glass, turned, coats)
end

function S.run(all: { [string]: any }): string
	local folder = tools().Store12
	local B = tools().Set3.BuildSet3:Clone()
	B.Name = "BuildSet3_running"
	B.Parent = folder -- it looks for meta and the rigs beside itself
	local ok, result = pcall(function()
		local build = require(B) :: any
		local out = {}
		for _, id in S.IDS do
			local ids = all[id]
			if ids then
				local from = ids.from or imported(id)
				if not from then
					table.insert(out, id .. " SKIPPED: import " .. id .. "_static.fbx first")
					continue
				end
				local good, line = pcall(build.build, id, { base = assetId(ids.base, id), from = from })
				if good and string.find(line, "missing=[]", 1, true) then
					local fine, more = pcall(finish, id, ids)
					line ..= if fine then "\n  " .. more else "\n  FAILED " .. tostring(more)
				elseif good then
					line ..= " NOT PLACED"
				end
				table.insert(out, if good then line else id .. " FAILED " .. tostring(line))
				task.wait()
			end
		end
		return table.concat(out, "\n")
	end)
	B:Destroy()
	assert(ok, result)
	return result
end

function S.check(): string
	local meta = data("meta")
	local out = {}
	for _, id in S.IDS do
		local m = (ReplicatedStorage :: any).CreatureModels:FindFirstChild(id) :: Model?
		if not m then
			table.insert(out, id .. ": not built")
			continue
		end
		local rig, bad = data(id), {}
		local bones = 0
		for _, p in rig.parts do
			local part = m:FindFirstChild(p[1])
			if not part then
				table.insert(bad, "no part " .. p[1])
			elseif p[3] == 0 and (part :: MeshPart).TextureID == "" then
				table.insert(bad, "no texture on " .. p[1])
			end
			bones += if p[1] == p[2] then 1 else 0
		end
		local joints = 0
		for _, d in m:GetDescendants() do
			joints += if d:IsA("Motor6D") then 1 else 0
		end
		if joints ~= bones then
			table.insert(bad, string.format("%d joints for %d bones", joints, bones))
		end
		local clips: Instance? = m:FindFirstChild("Clips")
		local packed = false
		if not clips then
			local lib = ReplicatedStorage:FindFirstChild("CreatureClips")
			clips = if lib then lib:FindFirstChild(m:GetAttribute("ClipSet") :: string? or id) else nil
			packed = clips ~= nil
		end
		for _, name in S.CLIPS do
			if not (clips and clips:FindFirstChild(name)) then
				table.insert(bad, "no clip " .. name)
			end
		end
		local h = m:GetAttribute("RestHeight") :: number? or 0
		if math.abs(h - meta[id].height) > 0.6 then
			table.insert(bad, string.format("%.1f studs tall, wanted %.1f", h, meta[id].height))
		end
		table.insert(out, string.format("%s: %s%s", id, if #bad == 0 then "ok" else table.concat(bad, "; "), if packed then "" else " (clips not packed yet: ClipPack.run())"))
	end
	return table.concat(out, "\n")
end

function S.undo(): string
	local aside = ServerStorage:FindFirstChild("RetiredArt12")
	if not aside then
		local f = Instance.new("Folder")
		f.Name = "RetiredArt12"
		f.Parent = ServerStorage
		aside = f
	end
	local n = 0
	for _, id in S.IDS do
		local m = (ReplicatedStorage :: any).CreatureModels:FindFirstChild(id)
		if m then
			m.Parent = aside
			n += 1
		end
		local lib = ReplicatedStorage:FindFirstChild("CreatureClips")
		local set = if lib then lib:FindFirstChild(id) else nil
		if set then
			set.Parent = aside
		end
	end
	return n .. " store animals put aside in ServerStorage.RetiredArt12"
end

return S
