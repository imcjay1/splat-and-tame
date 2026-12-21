--!strict
-- Locked gates on the client: a soft paint barrier the local character cannot walk through, and a
-- ProximityPrompt that asks the server to open the gate (UnlockStage). The server is the real
-- enforcement (StageZones pushes anyone out of a locked stage), this just stops honest players
-- walking into it. When ClientState.stages shows the gate open, the barrier does a 1 s burst.
--
-- Hooks for Ambient (barrier look and splat-burst FX), no dependency on it:
--   Gates.onBarrierCreated(fn(part, stageId))        style the barrier part
--   Gates.onBarrierOpening(fn(part, stageId, secs))  play the splat-burst; the part is destroyed after secs
--   Gates.onUnlockResult(fn(stageId, result))        UI can toast the ActionResult
-- Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World"))
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local BarrierLogic = require(script.Parent.BarrierLogic)
local PaintLayout = require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("PaintLayout"))
local WorldCopy = require(script.Parent.WorldCopy)
local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local Gates = {}

local BARRIER_NAME = "Barrier" -- the anchor Part inside the Gate Model (contract request: name it in World.luau)
local BARRIER_COLOUR = Color3.fromRGB(255, 120, 190)
local BARRIER_TRANSPARENCY = 0.5 -- live2: a solid-looking wall, not a faint shimmer (Cameron could not see locked gates)
local GATE_HOLD = 0.6 -- same as PromptModel.GATE_HOLD: every gate opens with this hold (tests/qa9_fixes)

type Entry = {
	stageId: string,
	gate: Instance,
	barrier: Part?,
	prompt: ProximityPrompt?,
	busy: boolean,
}

local entries: { [Instance]: Entry } = {}
local wasOpen: { [string]: boolean } = {}
local createdFns: { (Part, string) -> () } = {}
local openingFns: { (Part, string, number) -> () } = {}
local resultFns: { (string, any) -> () } = {}
local folder: Folder? = nil
local ClientState: any = nil
local PromptUi: any = nil
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("World: " .. msg)
	end
end

local function add(list: { any }, fn: any): () -> ()
	table.insert(list, fn)
	return function()
		local i = table.find(list, fn)
		if i then
			table.remove(list, i)
		end
	end
end

function Gates.onBarrierCreated(fn: (Part, string) -> ()): () -> ()
	return add(createdFns, fn)
end

function Gates.onBarrierOpening(fn: (Part, string, number) -> ()): () -> ()
	return add(openingFns, fn)
end

function Gates.onUnlockResult(fn: (string, any) -> ()): () -> ()
	return add(resultFns, fn)
end

local function stagesState(): { [string]: boolean }?
	local s = ClientState and ClientState.get()
	return if s then s.stages else nil
end

local function barrierFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "WorldClientBarriers"
	f.Parent = Workspace
	folder = f
	return f
end

local function buildPrompt(entry: Entry, parent: Part)
	local stage = Config.StageById[entry.stageId]
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = WorldCopy.gateAction
	prompt.ObjectText = if stage then stage.displayName else ""
	-- Same distance the server enforces for UnlockStage (Economy.stage.gateRadius).
	prompt.MaxActivationDistance = Config.Economy.stage.gateRadius
	-- a hold until PromptUi has worked the gate out (it then sets 0 for an instant "not yet", or keeps the hold once
	-- ready): a fresh prompt never opens on a tap (QA pass 9 m5)
	prompt.HoldDuration = GATE_HOLD
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	-- pass 9: the gate approach card (PromptUi) reads these; it is screen UI, the attachment stays the world anchor
	prompt:SetAttribute("PromptKind", "Gate")
	prompt:SetAttribute("PromptIcon", "gate")
	prompt:SetAttribute("StageId", entry.stageId)
	-- UI pass 7 (QA ui7c B2): the prompt hangs from a low attachment about 4 studs above the barrier's base, not the
	-- barrier centre, so its card shows in the lower middle of the screen at the gate (it sat under the coin plate)
	local anchor = Instance.new("Attachment")
	anchor.Name = "PromptAnchor"
	anchor.Position = Vector3.new(0, PaintLayout.promptLift(parent.Size.Y), 0)
	anchor.Parent = parent
	prompt.Parent = anchor
	if PromptUi then
		pcall(function()
			PromptUi.style(prompt, "StageGate")
		end)
	end
	prompt.Triggered:Connect(function()
		if entry.busy then
			return
		end
		-- not ready (PromptUi worked it out from the same state the server checks): say so on the card, no round trip
		if prompt:GetAttribute("PromptReady") == false then
			if PromptUi and PromptUi.deny then
				pcall(PromptUi.deny, prompt)
			end
			return
		end
		-- every gate opens with a hold: a tap that got through (the prompt had no hold) only arms it
		if prompt.HoldDuration < GATE_HOLD - 0.05 then
			prompt.HoldDuration = GATE_HOLD
			return
		end
		entry.busy = true
		local result = Net.invoke("UnlockStage", entry.stageId)
		entry.busy = false
		for _, fn in resultFns do
			task.spawn(fn, entry.stageId, result)
		end
	end)
	entry.prompt = prompt
end

local function buildBarrier(entry: Entry)
	local anchor = entry.gate:FindFirstChild(BARRIER_NAME, true)
	local cf: CFrame
	local size: BarrierLogic.Vec
	if anchor and anchor:IsA("BasePart") then
		cf = anchor.CFrame
		size = BarrierLogic.size({ x = anchor.Size.X, y = anchor.Size.Y, z = anchor.Size.Z })
	else
		warnOnce("nobarrier:" .. entry.stageId, "gate " .. entry.stageId .. " has no '" .. BARRIER_NAME .. "' part, using the gate pivot")
		cf = if entry.gate:IsA("PVInstance") then entry.gate:GetPivot() else CFrame.new()
		size = BarrierLogic.DEFAULT_SIZE
	end
	local lift: number
	size, lift = BarrierLogic.fill(size)
	cf = cf * CFrame.new(0, lift, 0)
	local p = Instance.new("Part")
	p.Name = "Barrier_" .. entry.stageId
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false -- the blaster and spawn raycasts must pass through
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon -- ForceField renders near-invisible in daylight
	p.Color = BARRIER_COLOUR
	p.Transparency = BARRIER_TRANSPARENCY
	p.Size = Vector3.new(size.x, size.y, size.z)
	p.CFrame = cf
	-- WorldProp: players collide, the blaster passes through (World.CollisionGroups).
	pcall(function()
		p.CollisionGroup = World.CollisionGroups.WorldProp
	end)
	-- A lock sign on both faces so the wall reads as "locked" from either side; it goes with the part when the gate opens.
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "LockSign"
		sg.Face = face
		sg.AlwaysOnTop = false
		sg.CanvasSize = Vector2.new(256, 256 * size.y / size.x)
		sg.LightInfluence = 0
		-- pass 11 QA2 (wordless): the padlock picture, not the word LOCKED
		local img = Instance.new("ImageLabel")
		img.Name = "Lock"
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(0.6, 0.6)
		img.SizeConstraint = Enum.SizeConstraint.RelativeXX
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = Icons7.get("lock")
		img.Parent = sg
		sg.Parent = p
	end
	p.Parent = barrierFolder()
	entry.barrier = p
	buildPrompt(entry, p)
	for _, fn in createdFns do
		task.spawn(fn, p, entry.stageId)
	end
end

-- Gate opened: stop blocking at once, burst for OPEN_SECONDS, then remove.
local function openBarrier(entry: Entry, animate: boolean)
	local p = entry.barrier
	if not p then
		return
	end
	entry.barrier = nil
	if entry.prompt then
		entry.prompt:Destroy()
		entry.prompt = nil
	end
	p.CanCollide = false
	for _, c in p:GetChildren() do
		if c.Name == "LockSign" then
			c:Destroy()
		end
	end
	if not animate then
		p:Destroy()
		return
	end
	local secs = BarrierLogic.OPEN_SECONDS
	for _, fn in openingFns do
		task.spawn(fn, p, entry.stageId, secs)
	end
	-- Default look: the barrier swells and fades. Ambient replaces or adds to it through the hook.
	local goal = { Transparency = 1, Size = p.Size + Vector3.new(4, 4, 0) }
	TweenService:Create(p, TweenInfo.new(secs, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	task.delay(secs + 0.1, function()
		p:Destroy()
	end)
end

local function sync()
	local stages = stagesState()
	if not stages then
		return
	end
	for _, entry in entries do
		local open = BarrierLogic.isOpen(stages, entry.stageId)
		if open and entry.barrier then
			openBarrier(entry, true)
		elseif not open and not entry.barrier then
			buildBarrier(entry)
		end
		wasOpen[entry.stageId] = open
	end
end

local function addGate(gate: Instance)
	if entries[gate] then
		return
	end
	local id = gate:GetAttribute(World.StageAttributes.StageId)
	if type(id) ~= "string" then
		gate:GetAttributeChangedSignal(World.StageAttributes.StageId):Once(function()
			addGate(gate)
		end)
		return
	end
	if not Config.StageById[id] then
		warnOnce("badgate:" .. id, "gate with unknown StageId '" .. id .. "'")
		return
	end
	local entry: Entry = { stageId = id, gate = gate, barrier = nil, prompt = nil, busy = false }
	entries[gate] = entry
	local stages = stagesState()
	if stages and not BarrierLogic.isOpen(stages, id) then
		buildBarrier(entry) -- no burst for a gate that was already locked when it streamed in
		wasOpen[id] = false
	elseif stages then
		wasOpen[id] = true
	end
end

local function removeGate(gate: Instance)
	local entry = entries[gate]
	if entry then
		if entry.barrier then
			entry.barrier:Destroy()
		end
		entries[gate] = nil
	end
end

function Gates.start()
	local ui = script.Parent.Parent:WaitForChild("UI", 10)
	local csModule = ui and ui:WaitForChild("ClientState", 10)
	if not csModule then
		warn("World: UI/ClientState not found, gate barriers are off")
		return
	end
	ClientState = require(csModule)
	local pu = ui and ui:FindFirstChild("PromptUi")
	if pu then
		local ok, mod = pcall(require, pu)
		if ok then
			PromptUi = mod
		end
	end
	ClientState.waitForReady()

	for _, gate in CollectionService:GetTagged(World.Tags.StageGate) do
		addGate(gate)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.StageGate):Connect(addGate)
	CollectionService:GetInstanceRemovedSignal(World.Tags.StageGate):Connect(removeGate)
	ClientState.onChanged("stages", sync)
	-- Geometry may arrive after this script: say once if there are no gates after a while.
	task.delay(20, function()
		if next(entries) == nil then
			warnOnce("nogates", "no StageGate found yet (BuildStages has not run?); no barriers drawn")
		end
	end)
end

return Gates
