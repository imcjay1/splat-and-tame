--!strict
-- Studio build step (Edit mode only): makes ReplicatedStorage.CreatureModels.<Id> for set 3 from the uploaded static
-- meshes and the rig data beside this module. Run: require(BuildSet3:Clone()).run(ids)
--   ids = { Acornip = { from = <the imported Model>, base = 123 }, Cherrynip = { base = 456 }, ... }
--   from = what Studio's Import made of <Id>_static.fbx. A recolour needs no `from`: it takes its parent's meshes and
--   rig (meta.recolour_of) with its own Base texture, so the parent must be in the same ids table or carry `from`.
-- Beside this module: <Id>.json for each non-recolour (art rbx/<Id>.json) and meta.json (make_meta.py).
-- 1 rig unit = 1 stud. Main parts hang on Motor6Ds named like the pack's; Neon twins and dabs are welded to them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local B = {}
local function beside(name: string): any
	local m = (script.Parent :: any):FindFirstChild(name)
	return if m then require(m:Clone()) :: any else nil
end

local function v3(a: any): Vector3
	return Vector3.new(a[1], a[2], a[3])
end

local function clip(name: string, c: any): KeyframeSequence
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name
	ks.Loop = c.loop == 1
	for i = 0, c.n do
		local kf = Instance.new("Keyframe")
		kf.Time = c.len * i / c.n
		for bone, tr in c.tracks do
			local k = tr[i + 1]
			local p = Instance.new("Pose")
			p.Name = bone
			p.EasingStyle = Enum.PoseEasingStyle.Linear
			p.CFrame = CFrame.new(k[1], k[2], k[3], k[4], k[5], k[6], k[7])
			p.Parent = kf
		end
		kf.Parent = ks
	end
	return ks
end

function B.build(id: string, ids: any): string
	local meta = beside("meta")[id]
	assert(meta, "no meta.json row for " .. id)
	local rig = beside(meta.recolour_of or id)
	assert(rig, "no rig json for " .. (meta.recolour_of or id))
	local got = ids.from
	assert(got, "no imported model for " .. id)
	local src: { [string]: MeshPart } = {}
	local n = 0
	for _, d in got:GetDescendants() do
		if d:IsA("MeshPart") then
			src[d.Name] = d
			n += 1
		end
	end
	local lo, hi = Vector3.one * 1e6, Vector3.one * -1e6
	for _, p in rig.parts do
		local c, s = v3(p[4]), v3(p[5])
		lo, hi = lo:Min(c - s / 2), hi:Max(c + s / 2)
	end
	local size = hi - lo
	local m = Instance.new("Model")
	m.Name = id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = size
	root.CFrame = CFrame.new((lo + hi) / 2)
	root.PivotOffset = CFrame.new(-root.CFrame.Position) -- the floor point between the feet
	root.Transparency = 1
	root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = true, false, false, false
	root.Parent = m
	m.PrimaryPart = root
	local main: { [string]: BasePart } = { Root = root }
	-- where the importer put the model against the rig: the middle value of every part's offset. Neon twins are culled
	-- to their visible faces, so the imported sizes and centres are kept as they are, never forced to the voxel box
	local ox, oy, oz = {}, {}, {}
	for _, p in rig.parts do
		local mp = src[p[1]]
		if mp then
			local o = mp.Position - v3(p[4])
			table.insert(ox, o.X)
			table.insert(oy, o.Y)
			table.insert(oz, o.Z)
		end
	end
	for _, t in { ox, oy, oz } do
		table.sort(t)
	end
	local mid = math.ceil(#ox / 2)
	local shift = Vector3.new(ox[mid], oy[mid], oz[mid])
	local missing, worst = {}, 0
	for _, p in rig.parts do
		local mp = src[p[1]]
		if not mp then
			table.insert(missing, p[1])
			continue
		end
		mp = mp:Clone()
		for _, k in mp:GetChildren() do
			k:Destroy()
		end
		local d = mp.Size - v3(p[5]) -- never bigger than its voxel box
		worst = math.max(worst, d.X, d.Y, d.Z)
		mp.CFrame = CFrame.new(mp.Position - shift)
		mp.PivotOffset = CFrame.identity
		if p[3] == 1 and p[1] ~= "HeadGlow" then -- HeadGlow holds the eye highlights, which must stay white
			-- a texture hides the Neon glow, so glow parts are plain colour, deepened because Neon washes out to white
			-- a recolour shares the parent's rig, so its own glow colour comes from meta
			local h, s, v = Color3.fromHex(meta.glow or p[6]):ToHSV()
			mp.TextureID = ""
			mp.Color = Color3.fromHSV(h, math.min(1, s * 1.35 + 0.1), v * 0.86)
			mp.Material = Enum.Material.Neon
		else
			mp.TextureID = "rbxassetid://" .. ids.base
			mp.Color = Color3.new(1, 1, 1)
			mp.Material = Enum.Material.SmoothPlastic
		end
		mp.Reflectance = 0
		mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.Massless = false, false, false, false, true
		mp.DoubleSided = false
		mp.Parent = m
		if p[1] == p[2] then
			main[p[2]] = mp
		end
	end
	for _, p in rig.parts do
		local part = m:FindFirstChild(p[1]) :: BasePart?
		local bone = rig.bones[p[2]]
		if part and p[1] == p[2] then
			local parent = main[bone[1]] or root
			local at = CFrame.new(v3(bone[2]))
			local j = Instance.new("Motor6D")
			j.Name = p[1]
			j.Part0, j.Part1 = parent, part
			j.C0, j.C1 = parent.CFrame:ToObjectSpace(at), part.CFrame:ToObjectSpace(at)
			j.Parent = parent
		elseif part then
			local parent = main[p[2]] or root
			local w = Instance.new("Weld")
			w.Name = "TwinWeld"
			w.Part0, w.Part1 = parent, part
			w.C0 = parent.CFrame:ToObjectSpace(part.CFrame)
			w.Parent = part
		end
	end
	local clips = Instance.new("Folder")
	clips.Name = "Clips"
	for name, c in rig.clips do
		clip(name, c).Parent = clips
	end
	clips.Parent = m
	local ac = Instance.new("AnimationController")
	ac.Parent = m
	local core = Instance.new("Attachment")
	core.Name = "AuraCore"
	core.Parent = main.Body or root
	for k, v in {
		AnimalId = id, CreatureId = id, SourceAnimal = "original", Species = id, RigType = "statue", Rarity = meta.rarity, World = meta.world,
		RestHeight = size.Y, RestHover = 0, Tex_Base = "rbxassetid://" .. ids.base, FxTier = meta.rarity,
		AuraColour = Color3.fromHex(meta.aura), TrailColour = Color3.fromHex(meta.trail),
	} :: any do
		m:SetAttribute(k, v)
	end
	m:AddTag("VoxelAnimal")
	m:AddTag("RareSet")
	local folder = ReplicatedStorage.CreatureModels
	local old = folder:FindFirstChild(id)
	if #missing == 0 then
		if old then
			old:Destroy()
		end
		m.Parent = folder
	end
	-- the unlock plays the model's own Reveal clip (Clips folder), so say loudly when a rig has none
	return ("%s meshes=%d missing=[%s] oversize=%.3f size=%.1fx%.1fx%.1f clips=%d%s"):format(id, n, table.concat(missing, ","), worst, size.X, size.Y, size.Z, #clips:GetChildren(),
		if clips:FindFirstChild("Reveal") then "" else " NO REVEAL CLIP")
end

function B.run(all: any): string
	local meta = beside("meta")
	local out = {}
	for id, ids in all do
		local parent = meta[id] and meta[id].recolour_of
		local use = ids
		if parent and not ids.from then
			use = { base = ids.base, from = all[parent] and all[parent].from }
		end
		local ok, r = pcall(B.build, id, use)
		table.insert(out, if ok then r else id .. " FAILED " .. tostring(r))
		task.wait()
	end
	return table.concat(out, "\n")
end

return B
