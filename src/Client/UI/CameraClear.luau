--!strict
-- QA4: stand, altar, pod shop and portal art never hides the player from the camera. Rules: CameraClearLogic.
-- A task loop at 10 Hz (not a per-frame handler): each tagged model near the character is tested as its bounding
-- box against the camera-to-head segment; the parts of a model in the way fade to CameraClearLogic.FADE through
-- LocalTransparencyModifier and come back when it clears. A part StandGate/WorldHide has hidden (modifier 1) is
-- never touched.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Logic = require(script.Parent.CameraClearLogic)
local Scenery = require(script.Parent.Scenery)

local CameraClear = {}

type Entry = { root: Instance, cf: CFrame, size: Vector3, parts: { BasePart }, guis: { SurfaceGui }, at: number, fence: boolean? }
local entries: { [Instance]: Entry } = {}
local faded: { [BasePart]: number } = {} -- part -> the modifier we wrote
-- live11 (seen at a Puff Tree Crown stand): the art faded but its painted board (a SurfaceGui, which no transparency
-- modifier reaches) stayed a solid black slab over the player's head. Boards go off with the art and come back on.
local boardsOff: { [SurfaceGui]: Instance } = {} -- board -> its model
local started = false

local function rootOf(inst: Instance): Instance?
	if inst:IsA("Model") then
		return inst
	end
	local p = inst.Parent
	if p and p:IsA("Model") and p ~= Workspace then
		-- a tagged Part inside a whole plot / island Functional model: fade the part's own model only when it is
		-- stand-sized, never a whole plot
		local ok, _, size = pcall(function()
			return (p :: Model):GetBoundingBox()
		end)
		if ok and math.max(size.X, size.Y, size.Z) <= Logic.MAX_MODEL then
			return p
		end
	end
	if inst:IsA("BasePart") then
		return inst
	end
	return nil
end

local function measure(e: Entry)
	local r = e.root
	local parts: { BasePart } = {}
	local guis: { SurfaceGui } = {}
	for _, d in r:GetDescendants() do
		if d:IsA("SurfaceGui") then
			table.insert(guis, d)
		end
	end
	e.guis = guis
	if r:IsA("BasePart") then
		table.insert(parts, r)
		e.cf, e.size = r.CFrame, r.Size
	elseif r:IsA("Model") then
		for _, d in r:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.99 then
				table.insert(parts, d)
			end
		end
		local ok, cf, size = pcall(function()
			return r:GetBoundingBox()
		end)
		if ok then
			e.cf, e.size = cf, size
		end
	end
	if e.fence then
		e.guis = {} -- the name board is on the arch, above the walls
		local mesh: BasePart? = nil
		for _, p in parts do
			if mesh == nil or p.Size.Magnitude > (mesh :: BasePart).Size.Magnitude then
				mesh = p
			end
		end
		if mesh then
			e.cf, e.size = (mesh :: BasePart).CFrame, (mesh :: BasePart).Size
		end
	end
	e.parts = parts
	e.at = os.clock()
end

local function add(inst: Instance, fence: boolean?)
	local r = if fence then inst else rootOf(inst)
	if not r or entries[r] then
		return
	end
	local e: Entry = { root = r, cf = CFrame.identity, size = Vector3.zero, parts = {}, guis = {}, at = 0, fence = fence }
	entries[r] = e
	measure(e)
	r.AncestryChanged:Connect(function()
		if not r:IsDescendantOf(Workspace) then
			for _, p in e.parts do
				if faded[p] then
					local was = faded[p]
					faded[p] = nil
					if math.abs(p.LocalTransparencyModifier - was) < 0.01 then
						p.LocalTransparencyModifier = 0
					end
				end
			end
			entries[r] = nil
		end
	end)
end

local function v(p: Vector3): Logic.V
	return { x = p.X, y = p.Y, z = p.Z }
end

-- live11: while a reveal has the camera, clear the line to its subject instead of the player's head.
-- Every kit piece round it counts then, not just the tagged stands: trees, the nest, banners.
local subject: Vector3? = nil
local cineEntries: { [Instance]: Entry } = {}
function CameraClear.setSubject(at: Vector3?)
	if at and subject == nil then
		table.clear(cineEntries)
		for _, p in Scenery.near(at, Logic.CINE_RANGE) do
			if entries[p.model] == nil then
				cineEntries[p.model] = { root = p.model, cf = p.cf, size = p.size, parts = {}, guis = {}, at = 0 }
			end
		end
	end
	subject = at
end

local function step()
	local cam = Workspace.CurrentCamera
	local char = Players.LocalPlayer.Character
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	local inWay: { [BasePart]: boolean } = {}
	local boardsInWay: { [SurfaceGui]: boolean } = {}
	local target: Vector3? = subject
	if target == nil and cam and cam.CameraType ~= Enum.CameraType.Scriptable and head and head:IsA("BasePart") then
		target = head.Position
	end
	if cam and target then
		local camPos = cam.CFrame.Position
		local headPos = target
		local segEnd = Vector3.new(0, 0, 0)
		do
			local e = Logic.segmentEnd(v(camPos), v(headPos))
			segEnd = Vector3.new(e.x, e.y, e.z)
		end
		local now = os.clock()
		local function test(e: Entry)
			if (e.cf.Position - headPos).Magnitude <= Logic.RANGE + e.size.Magnitude / 2 then
				if e.at > 0 and now - e.at > 5 then
					measure(e) -- stands rarely move; a slow re-measure keeps up with StandGate swaps and rebuilds
				end
				local a = e.cf:PointToObjectSpace(camPos)
				local b = e.cf:PointToObjectSpace(segEnd)
				local hit = false
				if e.fence then
					for _, w in Logic.fenceWalls(e.size.X, e.size.Y, e.size.Z) do
						local c = Vector3.new(w.x, w.y, w.z)
						hit = hit or Logic.segmentHitsBox(v(a - c), v(b - c), { x = w.sx / 2, y = w.sy / 2, z = w.sz / 2 }, Logic.PAD)
					end
				else
					hit = Logic.segmentHitsBox(v(a), v(b), v(e.size / 2), Logic.PAD)
				end
				if hit then
					if e.at == 0 then
						measure(e)
					end
					for _, p in e.parts do
						inWay[p] = true
					end
					for _, g in e.guis do
						boardsInWay[g] = true
						if g.Enabled then
							g.Enabled = false
							boardsOff[g] = e.root
						end
					end
				end
			end
		end
		for _, e in entries do
			test(e)
		end
		if subject then
			for _, e in cineEntries do
				test(e)
			end
		end
	end
	local fade = if subject then Logic.CINE_FADE else Logic.FADE
	for g, root in boardsOff do
		if not boardsInWay[g] then
			boardsOff[g] = nil
			if g.Parent and root:GetAttribute("FgHidden") ~= true then -- a stand StandGate has hidden meanwhile stays so
				g.Enabled = true
			end
		end
	end
	for p in inWay do
		local was = faded[p]
		local ours = was ~= nil and math.abs(p.LocalTransparencyModifier - was) < 0.01
		local want = Logic.target(true, p.LocalTransparencyModifier, ours, fade)
		if want then
			p.LocalTransparencyModifier = want
		end
		if want or ours then
			faded[p] = fade
		end
	end
	for p, was in faded do
		if not inWay[p] then
			local ours = math.abs(p.LocalTransparencyModifier - was) < 0.01
			local want = Logic.target(false, p.LocalTransparencyModifier, ours)
			if want then
				p.LocalTransparencyModifier = want
			end
			faded[p] = nil
		end
	end
end

function CameraClear.init()
	if started then
		return
	end
	started = true
	Scenery.start()
	for _, tag in Logic.TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			add(inst)
		end)
	end
	local function addFence(inst: Instance)
		if inst:IsA("Model") and string.sub(inst.Name, 1, #Logic.FENCE_PREFIX) == Logic.FENCE_PREFIX then
			add(inst, true)
		end
	end
	for _, inst in CollectionService:GetTagged("KitPiece") do
		addFence(inst)
	end
	CollectionService:GetInstanceAddedSignal("KitPiece"):Connect(addFence)
	task.spawn(function()
		while true do
			task.wait(Logic.INTERVAL)
			local ok: boolean, err: any = pcall(step)
			if not ok then
				warn("CameraClear: " .. tostring(err))
				task.wait(2)
			end
		end
	end)
end

return CameraClear
