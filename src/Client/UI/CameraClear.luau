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

local CameraClear = {}

type Entry = { root: Instance, cf: CFrame, size: Vector3, parts: { BasePart }, at: number }
local entries: { [Instance]: Entry } = {}
local faded: { [BasePart]: boolean } = {}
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
	e.parts = parts
	e.at = os.clock()
end

local function add(inst: Instance)
	local r = rootOf(inst)
	if not r or entries[r] then
		return
	end
	local e: Entry = { root = r, cf = CFrame.identity, size = Vector3.zero, parts = {}, at = 0 }
	entries[r] = e
	measure(e)
	r.AncestryChanged:Connect(function()
		if not r:IsDescendantOf(Workspace) then
			for _, p in e.parts do
				if faded[p] then
					faded[p] = nil
					if math.abs(p.LocalTransparencyModifier - Logic.FADE) < 0.01 then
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

local function step()
	local cam = Workspace.CurrentCamera
	local char = Players.LocalPlayer.Character
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	local inWay: { [BasePart]: boolean } = {}
	if cam and head and head:IsA("BasePart") and cam.CameraType ~= Enum.CameraType.Scriptable then
		local camPos = cam.CFrame.Position
		local headPos = head.Position
		local segEnd = Vector3.new(0, 0, 0)
		do
			local e = Logic.segmentEnd(v(camPos), v(headPos))
			segEnd = Vector3.new(e.x, e.y, e.z)
		end
		local now = os.clock()
		for _, e in entries do
			if (e.cf.Position - headPos).Magnitude <= Logic.RANGE + e.size.Magnitude / 2 then
				if now - e.at > 5 then
					measure(e) -- stands rarely move; a slow re-measure keeps up with StandGate swaps and rebuilds
				end
				local a = e.cf:PointToObjectSpace(camPos)
				local b = e.cf:PointToObjectSpace(segEnd)
				local h = e.size / 2
				if Logic.segmentHitsBox(v(a), v(b), v(h), Logic.PAD) then
					for _, p in e.parts do
						inWay[p] = true
					end
				end
			end
		end
	end
	for p in inWay do
		local ours = faded[p] == true and math.abs(p.LocalTransparencyModifier - Logic.FADE) < 0.01
		local want = Logic.target(true, p.LocalTransparencyModifier, ours)
		if want then
			p.LocalTransparencyModifier = want
		end
		if want or ours then
			faded[p] = true
		end
	end
	for p in faded do
		if not inWay[p] then
			local ours = math.abs(p.LocalTransparencyModifier - Logic.FADE) < 0.01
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
	for _, tag in Logic.TAGS do
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	end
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
