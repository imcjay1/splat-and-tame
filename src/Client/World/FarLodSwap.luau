--!strict
-- Client side of the island far LOD (tools/voxel/README.md "Island far LOD"). The far meshes live out of the world
-- in ReplicatedStorage.WorldLod.<IslandId> (BuildStages.buildFarLod), so Edit mode and the server never draw them.
-- Here each one is cloned into a client-only Workspace folder and parented in only while the camera is beyond the
-- hide distance. While an island's far mesh is in, that island's own detail (Stages, the Shell's massif cells and
-- chunks, Landmark; never Shell.Rim or Shell.Underside, the island's outside) is hidden locally with
-- LocalTransparencyModifier: set once on the swap, and on parts that stream in
-- afterwards (DescendantAdded), so the far mesh and the detail never draw together and z-fight. When the far mesh
-- goes, the detail comes back. LandmarkFar is the mirror image: shown with the far mesh, hidden near the island
-- once the Landmark has streamed in. Checked twice a second. Roblox runtime; the rules are in FarLodLogic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FarLodLogic = require(script.Parent.FarLodLogic)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local FarLodSwap = {}

local LOD_FOLDER = (World.Folders and World.Folders.WorldLod) or "WorldLod"
-- swap distances from the streaming radius, so the far mesh and the streamed stages hand over at the same place
local HIDE, SHOW = FarLodLogic.thresholds(World.Streaming and World.Streaming.targetRadius)
local CLIENT_FOLDER = (World.Folders and World.Folders.ClientWorldLod) or "ClientWorldLod"
local ISLANDS = (World.Folders and World.Folders.Islands) or "Islands"

type State = {
	id: string,
	clone: Model?,
	shown: boolean?, -- far mesh shown (nil: not decided yet)
	island: Instance?, -- the island Model the detail state was applied to
	hidden: boolean, -- detail currently hidden
	conn: RBXScriptConnection?,
	landmarkFarHidden: boolean?,
}

local states: { [string]: State } = {}
local clientFolder: Folder? = nil

local function boundsFor(id: string): FarLodLogic.Bounds?
	for _, isl in Config.Islands or {} do
		if isl.id == id then
			return isl.bounds
		end
	end
	return nil
end

local function islandModel(id: string): Instance?
	local root = Workspace:FindFirstChild(ISLANDS)
	return root and root:FindFirstChild(id)
end

local function pathFrom(isl: Instance, d: Instance): { string }
	local names = {}
	local x: Instance? = d
	while x and x ~= isl do
		table.insert(names, 1, x.Name)
		x = x.Parent
	end
	return if x == isl then names else {}
end

-- Walks only the detail subtrees (FarLodLogic.subtreeRule): Shell.Rim and Shell.Underside, the Persistent outside
-- that stays drawn, are never visited, and no per-part name path is built, so the swap does not hitch.
local function setSubtree(inst: Instance, names: { string }, modifier: number)
	local rule = FarLodLogic.subtreeRule(names)
	if rule == "keep" then
		return
	elseif rule == "hide" then
		if inst:IsA("BasePart") then
			inst.LocalTransparencyModifier = modifier
		end
		for _, d in inst:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = modifier
			end
		end
		return
	end
	for _, child in inst:GetChildren() do
		local sub = table.clone(names)
		table.insert(sub, child.Name)
		setSubtree(child, sub, modifier)
	end
end

local function setDetail(isl: Instance, modifier: number)
	setSubtree(isl, {}, modifier)
end

local function hideDetail(st: State, isl: Instance)
	setDetail(isl, 1)
	st.conn = isl.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and FarLodLogic.hidesDetail(pathFrom(isl, d)) then
			d.LocalTransparencyModifier = 1
		end
	end)
	st.island, st.hidden = isl, true
end

local function showDetail(st: State)
	if st.conn then
		st.conn:Disconnect()
		st.conn = nil
	end
	if st.island and st.island.Parent then
		setDetail(st.island, 0)
	end
	st.island, st.hidden = nil, false
end

local function setLandmarkFar(isl: Instance?, hidden: boolean)
	local far = isl and isl:FindFirstChild("LandmarkFar")
	if not far then
		return
	end
	local m = if hidden then 1 else 0
	for _, d in far:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = m
		end
	end
end

local function landmarkStreamed(isl: Instance?): boolean
	local lm = isl and isl:FindFirstChild("Landmark")
	return lm ~= nil and lm:FindFirstChildWhichIsA("BasePart", true) ~= nil
end

local function cloneFor(st: State): Model?
	if st.clone and st.clone.Parent ~= nil and st.clone.Parent ~= clientFolder then
		st.clone = nil -- removed by someone else; clone again
	end
	if not st.clone then
		local lod = ReplicatedStorage:FindFirstChild(LOD_FOLDER)
		local template = lod and lod:FindFirstChild(st.id)
		if template and template:IsA("Model") then
			local c = template:Clone()
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					d.CastShadow = false
					d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
				end
			end
			st.clone = c
		end
	end
	return st.clone
end

local function islandIds(): { string }
	local ids = {}
	local lod = ReplicatedStorage:FindFirstChild(LOD_FOLDER)
	for _, c in if lod then lod:GetChildren() else {} do
		table.insert(ids, c.Name)
	end
	return ids
end

local function step()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local p = cam.CFrame.Position
	local pos = { x = p.X, y = p.Y, z = p.Z }
	for _, id in islandIds() do
		local b = boundsFor(id)
		if b then
			local st = states[id] or { id = id, hidden = false }
			states[id] = st
			local was = st.shown
			local now = FarLodLogic.nextShown(if was == nil then true else was, FarLodLogic.distanceToBounds(pos, b), HIDE, SHOW)
			local isl = islandModel(id)
			local vis = FarLodLogic.visibility(now, landmarkStreamed(isl))
			if now ~= was then
				local c = cloneFor(st)
				if c then
					c.Parent = if vis.farMesh then clientFolder else nil
				end
				st.shown = now
			end
			-- detail: hidden exactly while the far mesh is in (re-applied if the island Model was replaced)
			if not vis.detail and isl and (not st.hidden or st.island ~= isl) then
				showDetail(st)
				hideDetail(st, isl)
			elseif vis.detail and st.hidden then
				showDetail(st)
			end
			local lfHidden = not vis.landmarkFar
			if lfHidden ~= st.landmarkFarHidden then
				setLandmarkFar(isl, lfHidden)
				st.landmarkFarHidden = lfHidden
			end
		end
	end
end

function FarLodSwap.start()
	local f = Instance.new("Folder")
	f.Name = CLIENT_FOLDER -- made on the client, so it never replicates
	f.Parent = Workspace
	clientFolder = f
	task.spawn(function()
		while true do
			local ok, err = pcall(step)
			if not ok then
				warn("FarLodSwap: " .. tostring(err))
			end
			task.wait(0.5)
		end
	end)
end

return FarLodSwap
