--!strict
-- Orchestrator Studio tool (Edit mode only): puts the premium12 pods and podiums into the place.
--   local E = (loadstring :: any)(game.ServerStorage.WorldTools.EggsBuild.Source)()
--   print(E.check())      -- what is there, what is missing (changes nothing)
--   print(E.run())        -- templates, 19 altars, 4 hub slots; run it again any time, it replaces its own work
--   print(E.undo())       -- takes ours out and brings the old altar art back
-- Needs the E_ pieces and the `pods` atlas uploaded and in Kit.Manifest first; run() refuses while one is missing
-- (run({ placeholder = true }) builds grey boxes instead, for a layout check).
--
-- What it does and does not touch:
--   * ReplicatedStorage.EggTemplates: one Model per egg id, MeshParts only, all on one texture. EggShow (hub slots, the
--     store) and the hatch screen copy eggs from here.
--   * every model tagged EggAltar gets a child Model "EggArt" (tag EggPod12, PodId, Seat): podium and egg.
--   * every model tagged EggStand gets a child Model "EggArt" (tag EggPod12, Slot, Seat): the podium only; the client
--     puts the egg on it, because each player's shop sells different pods.
--   * the old O_EggAltar_A art moves to ServerStorage.RetiredArt12.Eggs. Prompt parts, tags, attributes and collision stay
--     exactly as they were. A summit podium is wider than the old altar, so it brings one low step of its own to stand on.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local E = {}

E.TAG = "EggPod12"
E.ART = "EggArt"
E.OLD = "O_EggAltar_A"
E.TEMPLATES = "EggTemplates"

type Options = { placeholder: boolean? }

local function spec(): any
	local mod = (StarterPlayer :: any).StarterPlayerScripts.Client.World.Eggs.EggSpec
	return (loadstring :: any)(mod.Source)()
end

-- The manifest through a clone: `require` remembers the first answer for the whole session, and this tool is run right
-- after an upload has changed it. Read once a run.
local kitNow: { loader: any, manifest: any }? = nil
local function kit(): (any, any)
	local have = kitNow
	if not have then
		local k = (ServerStorage :: any).Kit
		have = { loader = (require :: any)(k.KitLoader), manifest = (require :: any)(k.Manifest:Clone()) }
		kitNow = have
	end
	return (have :: any).loader, (have :: any).manifest
end

local function sorted(map: { [string]: any }): { string }
	local out: { string } = {}
	for k in map do
		table.insert(out, k)
	end
	table.sort(out)
	return out
end

local function assetOf(manifest: any, id: string): any
	return (manifest.assets or manifest.pieces)[id]
end

-- Pieces that are not ready: not in the manifest, or a part with no mesh.
local function missing(S: any, manifest: any): { string }
	local want = S.allKits()
	for id in S.SEAT do
		table.insert(want, id)
	end
	local out: { string } = {}
	for _, id in want do
		local a = assetOf(manifest, id)
		local ok = a ~= nil
		for _, p in if a then a.parts else {} do
			ok = ok and p.meshId ~= nil
		end
		if not ok then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- One kit piece as loose parts inside `into`, labelled for EggRig. at: where this copy of it goes.
local function pieces(S: any, loader: any, manifest: any, kitId: string, at: CFrame, into: Model, label: string, copy: number, neon: number?, shadow: boolean, o: Options)
	local tmp = Instance.new("Model")
	local m = loader.spawn(manifest, kitId, S.PALETTE, at, tmp, { collision = false, placeholder = o.placeholder == true })
	for _, c in m:GetChildren() do
		if c:IsA("BasePart") then
			local glow = c.Material == Enum.Material.Neon
			local paint = c.Material == Enum.Material.Plastic -- the `window` role: the tintable paint (palettes/pods.json)
			c.Name = kitId
			c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
			c.CastShadow = shadow and not glow
			c:SetAttribute("Part", label)
			c:SetAttribute("Copy", copy)
			if glow then
				c:SetAttribute("Neon", true)
				if neon then
					c.Color = Color3.fromRGB(bit32.extract(neon, 16, 8), bit32.extract(neon, 8, 8), bit32.extract(neon, 0, 8))
				end
			elseif paint then
				c.Material = Enum.Material.SmoothPlastic
				c:SetAttribute("Paint", true)
			end
			if label ~= "Podium" then
				-- where it belongs in the egg before its copy is turned, so a client can bind it in any pose
				c:SetAttribute("Built", at:Inverse() * c.CFrame)
				c:SetAttribute("BuiltSize", c.Size)
				c:SetAttribute("BuiltClear", c.Transparency)
			end
			c.Parent = into
		end
	end
	tmp:Destroy()
end

local function copyTurn(def: any, i: number): CFrame
	local c = def.copies and def.copies[i]
	if not c then
		return CFrame.identity
	end
	local ctr = def.centre
	local at = if ctr then Vector3.new(ctr[1], ctr[2], ctr[3]) else Vector3.zero
	return CFrame.new(at) * CFrame.Angles(0, math.rad(c.yaw or 0), math.rad(c.roll or 0)) * CFrame.new(-at)
end

local SHADOWS = { Low = true, Up = true, Body = true, Frame = true }
local function eggInto(S: any, loader: any, manifest: any, podId: string, egg: CFrame, into: Model, o: Options)
	local pod = S.PODS[podId]
	for _, def in pod.parts do
		for i = 1, if def.copies then #def.copies else 1 do
			pieces(S, loader, manifest, S.kitId(pod, def.id), egg * copyTurn(def, i), into, def.id, i, def.neon, SHADOWS[def.id] == true, o)
		end
	end
	if pod.eyes then
		-- built with its own base centre at the origin; its middle (0.625 up) goes to the joint
		local at = egg * CFrame.new(0, pod.eyes[1] - 0.625, pod.eyes[2])
		pieces(S, loader, manifest, S.EYES, at, into, "Eyes", 1, nil, false, o)
		for _, c in into:GetChildren() do
			if c:GetAttribute("Part") == "Eyes" then
				c:SetAttribute("Built", egg:Inverse() * (c :: BasePart).CFrame)
				;(c :: BasePart).Transparency = 1 -- shut inside; EggRig shows them when they peep
				c:SetAttribute("BuiltClear", 0)
			end
		end
	end
end

local function podiumInto(S: any, loader: any, manifest: any, podiumId: string, at: CFrame, into: Model, paint: number, o: Options)
	pieces(S, loader, manifest, podiumId, at, into, "Podium", 1, paint, true, o)
	local c3 = Color3.fromRGB(bit32.extract(paint, 16, 8), bit32.extract(paint, 8, 8), bit32.extract(paint, 0, 8))
	for _, c in into:GetChildren() do
		if c:GetAttribute("Paint") then
			(c :: BasePart).Color = c3
		end
	end
end

------------------------------------------------------------------------ where things are
local function store(): Folder
	local root = ServerStorage:FindFirstChild("RetiredArt12")
	if not root then
		root = Instance.new("Folder")
		root.Name = "RetiredArt12"
		root.Parent = ServerStorage
	end
	local f = (root :: Instance):FindFirstChild("Eggs")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Eggs"
		f.Parent = root
	end
	return f :: Folder
end

local function oldArt(host: Instance): Model?
	for _, c in host:GetChildren() do
		if c:IsA("Model") and c:GetAttribute("KitId") == E.OLD then
			return c
		end
	end
	return nil
end

-- The bottom centre of the spot, front -Z: the old art's own anchor, or our art's from the run before.
local function anchorOf(host: Instance): CFrame?
	local old = oldArt(host)
	if old then
		return old:GetPivot()
	end
	local ours = host:FindFirstChild(E.ART)
	if ours and ours:IsA("Model") then
		return ours:GetPivot()
	end
	return nil
end

local function retire(host: Instance)
	local old = oldArt(host)
	if not old then
		return
	end
	for _, d in old:GetDescendants() do -- anything a player stands on or a script needs stays with the altar
		if d:IsA("BasePart") and d.CanCollide then
			d.Parent = host
		end
	end
	local home = Instance.new("ObjectValue")
	home.Name = "Home"
	home.Value = host
	home.Parent = old
	CollectionService:RemoveTag(old, "KitPiece")
	old.Name = host.Name .. "_" .. tostring(host:GetAttribute("StageId") or host:GetAttribute("Slot"))
	old.Parent = store()
end

local function clear(host: Instance)
	for _, name in { E.ART, "EggStep" } do
		local c = host:FindFirstChild(name)
		if c then
			c:Destroy()
		end
	end
end

local function artModel(host: Instance, anchor: CFrame, seat: number, podiumId: string): Model
	local art = Instance.new("Model")
	art.Name = E.ART
	art:SetAttribute("Seat", seat)
	art:SetAttribute("KitId", podiumId) -- Finish.plant keeps its flowers off pieces it can name
	art.WorldPivot = anchor
	art.Parent = host
	return art
end

local function hosts(tag: string): { Model }
	local out: { Model } = {}
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:IsA("Model") and inst:IsDescendantOf(Workspace) then
			table.insert(out, inst)
		end
	end
	table.sort(out, function(a, b)
		return a:GetFullName() .. tostring(a:GetAttribute("StageId") or a:GetAttribute("Slot")) < b:GetFullName() .. tostring(b:GetAttribute("StageId") or b:GetAttribute("Slot"))
	end)
	return out
end

------------------------------------------------------------------------ the three jobs
function E.templates(o: Options?): number
	local S = spec()
	local loader, manifest = kit()
	local old = ReplicatedStorage:FindFirstChild(E.TEMPLATES)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = E.TEMPLATES
	local n = 0
	for _, id in sorted(S.PODS) do
		local m = Instance.new("Model")
		m.Name = id
		eggInto(S, loader, manifest, id, CFrame.identity, m, o or {})
		m.WorldPivot = CFrame.identity
		n += #m:GetChildren() + 1
		m.Parent = folder
		task.wait()
	end
	folder.Parent = ReplicatedStorage
	return n
end

local function build(host: Model, o: Options): string?
	local S = spec()
	local loader, manifest = kit()
	local anchor = anchorOf(host)
	if not anchor then
		return host:GetFullName() .. ": no old altar art and none of ours, so no place to build"
	end
	local slot = host:GetAttribute("Slot")
	local podId = host:GetAttribute("EggId")
	local isSlot = CollectionService:HasTag(host, "EggStand")
	local podiumId: string, paint: number
	if isSlot then
		local star = slot == S.HUB_STAR_SLOT
		podiumId = if star then S.PODS.PrismPod.podium else S.HUB_PODIUM
		paint = if star then S.PODS.PrismPod.paint else S.PODS.MeadowPod.paint
	else
		local pod = if type(podId) == "string" then S.PODS[podId] else nil
		if not pod then
			return host:GetFullName() .. ": EggId " .. tostring(podId) .. " has no pod in EggSpec"
		end
		podiumId, paint = pod.podium, pod.paint
	end
	local seat = S.SEAT[podiumId]
	retire(host)
	clear(host)
	local art = artModel(host, anchor, seat, podiumId)
	podiumInto(S, loader, manifest, podiumId, anchor, art, paint, o)
	if isSlot then
		art:SetAttribute("Slot", slot)
	else
		eggInto(S, loader, manifest, podId :: string, anchor * CFrame.new(0, seat, 0), art, o)
		art:SetAttribute("PodId", podId)
	end
	if string.sub(podiumId, -2) == "_C" then
		local step = Instance.new("Part")
		step.Name = "EggStep"
		step.Anchored, step.CanCollide, step.CanQuery, step.CanTouch, step.CastShadow = true, true, false, false, false
		step.Transparency = 1
		step.Size = Vector3.new(8, 1, 8)
		step.CFrame = anchor * CFrame.new(0, 0.5, 0)
		step.Parent = host
	end
	art.WorldPivot = anchor
	CollectionService:AddTag(art, E.TAG)
	return nil
end

function E.run(o: Options?): string
	assert(RunService:IsEdit(), "EggsBuild: Edit mode only")
	local opts: Options = o or {}
	kitNow = nil
	local S = spec()
	local _, manifest = kit()
	local gaps = missing(S, manifest)
	assert(#gaps == 0 or opts.placeholder, "EggsBuild: not uploaded yet: " .. table.concat(gaps, ", "))
	assert((manifest.atlases and manifest.atlases[S.PALETTE]) or opts.placeholder, "EggsBuild: the pods atlas is not uploaded")
	local n = E.templates(opts)
	local problems: { string } = {}
	local built = 0
	for _, tag in { "EggAltar", "EggStand" } do
		for _, host in hosts(tag) do
			local why = build(host, opts)
			if why then
				table.insert(problems, why)
			else
				built += 1
			end
			task.wait()
		end
	end
	return string.format("EggsBuild: %d template instances, %d altars and slots built%s\n%s", n, built, if #problems > 0 then "\nPROBLEMS\n" .. table.concat(problems, "\n") else "", E.check())
end

function E.check(): string
	local S = spec()
	local out: { string } = {}
	local _, manifest = kit()
	local gaps = missing(S, manifest)
	table.insert(out, if #gaps == 0 then "pieces: all uploaded" else "pieces missing: " .. table.concat(gaps, ", "))
	table.insert(out, "atlas pods: " .. tostring(manifest.atlases and manifest.atlases[S.PALETTE]))
	local folder = ReplicatedStorage:FindFirstChild(E.TEMPLATES)
	local want = #sorted(S.PODS)
	if folder then
		local textures: { [string]: boolean } = {}
		local tn = 0
		for _, d in folder:GetDescendants() do
			if d:IsA("MeshPart") and d.TextureID ~= "" and not textures[d.TextureID] then
				textures[d.TextureID] = true
				tn += 1
			end
		end
		table.insert(out, string.format("templates: %d of %d pods, %d instances, %d texture(s) (1 is right)", #folder:GetChildren(), want, #folder:GetDescendants() + 1, tn))
	else
		table.insert(out, "templates: none")
	end
	for _, tag in { "EggAltar", "EggStand" } do
		local good, bad = 0, {} :: { string }
		for _, host in hosts(tag) do
			local art = host:FindFirstChild(E.ART)
			local name = host.Name .. " " .. tostring(host:GetAttribute("StageId") or host:GetAttribute("Slot"))
			if not art or not CollectionService:HasTag(art, E.TAG) then
				table.insert(bad, name .. ": no art")
			elseif tag == "EggAltar" and art:GetAttribute("PodId") ~= host:GetAttribute("EggId") then
				table.insert(bad, name .. ": shows " .. tostring(art:GetAttribute("PodId")) .. ", sells " .. tostring(host:GetAttribute("EggId")))
			elseif oldArt(host) then
				table.insert(bad, name .. ": the old altar is still there")
			elseif not host:FindFirstChild("Prompt", true) then
				table.insert(bad, name .. ": its Prompt part is gone")
			else
				good += 1
			end
		end
		table.insert(out, string.format("%s: %d good%s", tag, good, if #bad > 0 then ", WRONG " .. table.concat(bad, "; ") else ""))
	end
	return table.concat(out, "\n")
end

function E.undo(): string
	assert(RunService:IsEdit(), "EggsBuild: Edit mode only")
	for _, tag in { "EggAltar", "EggStand" } do
		for _, host in hosts(tag) do
			clear(host)
		end
	end
	local back = 0
	for _, old in store():GetChildren() do
		local home = old:FindFirstChild("Home")
		if home and home:IsA("ObjectValue") and home.Value and home.Value:IsDescendantOf(Workspace) then
			old.Name = E.OLD
			old.Parent = home.Value
			CollectionService:AddTag(old, "KitPiece")
			home:Destroy()
			back += 1
		end
	end
	local t = ReplicatedStorage:FindFirstChild(E.TEMPLATES)
	if t then
		t:Destroy()
	end
	return string.format("EggsBuild: %d old altars back, templates gone", back)
end

return E
