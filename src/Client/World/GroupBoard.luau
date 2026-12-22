--!strict
-- The plaza's "Join Kaizen Games" board (pass 9, retention9 R4; art H_GroupBoard_A, hub.json interactable GroupBoard).
-- Client-side: draws the board's words and gives its Prompt part a ProximityPrompt (PromptKind "GroupBoard", so the
-- shared Paintbox prompt card shows it). Using it opens the same flow as the Settings group card: Roblox's join prompt,
-- then the CheckGroup remote (PromptUi.style(prompt) gives it the shared card), which grants the perk on the server. While Config.Boosts.group.groupId is 0 (perk off)
-- the board is a neutral Kaizen Games sign (no perk text, no prompt); for a member it shows their bonus and the prompt
-- is off. (hub9b, Studio v137: the words are placed from the art piece's own pivot; the Model's pivot is the Prompt
-- part's centre, 4 studs up, which pushed the title over the board's top.)
-- Analytics: ClientEvent GroupBoardUsed (value = 1 when the player was already a member, else 0).

local CollectionService = game:GetService("CollectionService")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World")) :: any
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = require(script.Parent.HubSignLogic)
local Copy = require(script.Parent.WorldCopy) :: any

local GroupBoard = {}

local TAG = (World.Tags and World.Tags.GroupBoard) or "GroupBoard"
local INK = Color3.fromRGB(27, 29, 66)
local BLUE = Color3.fromRGB(20, 80, 168)
local DISPLAY = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
-- H_GroupBoard_A plateFront socket (tools/voxel/defs/hub/H_GroupBoard.py): 10 x 8.5 studs, centre 6.25 up, face 1 stud
-- in front of the pivot
local PLATE = { w = 9.6, h = 8.1, y = 6.25, z = -1.0 }

local player = Players.LocalPlayer

-- The shared Paintbox prompt card (UI/PromptUi, ui9 prompts): every client prompt is styled through it. Optional so a
-- missing UI only loses the card, never the prompt.
local PromptUi: any = nil
local promptUiTried = false
local function promptUi(): any
	if not promptUiTried then
		promptUiTried = true
		local ui = script.Parent.Parent:FindFirstChild("UI")
		local mod = ui and ui:FindFirstChild("PromptUi")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok then
				PromptUi = m
			end
		end
	end
	return PromptUi
end

local function group(): any
	local b = Config.Boosts
	return if type(b) == "table" and type(b.group) == "table" then b.group else nil
end

local function luckPct(): string
	local g = group()
	return tostring(math.floor(((g and g.luck) or 0) * 100 + 0.5))
end

local function member(): boolean
	local attr = (World.PlayerAttributes and World.PlayerAttributes.GroupMember) or "GroupMember"
	return player:GetAttribute(attr) == true
end

local function perkOn(): boolean
	local g = group()
	return g ~= nil and type(g.groupId) == "number" and g.groupId > 0
end

local function lines(): (string, string)
	if not perkOn() then
		return Copy.groupBoardNeutral, ""
	end
	if member() then
		return Copy.groupBoardTitle, Logic.fill(Copy.groupBoardMember, { luck = luckPct() })
	end
	return Copy.groupBoardTitle, Logic.fill(Copy.groupBoardBody, { luck = luckPct() })
end

local function label(parent: Instance, name: string, font: Font, colour: Color3, pos: UDim2, size: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.FontFace = font
	l.TextColor3 = colour
	l.TextScaled = true
	l.TextWrapped = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 60
	cap.Parent = l
	l.Parent = parent
	return l
end

type Board = { title: TextLabel, body: TextLabel, prompt: ProximityPrompt? }

-- Title and body frames (scale of the panel): with no body the title fills the panel's middle.
local TITLE_WITH_BODY = { pos = UDim2.fromScale(0.08, 0.08), size = UDim2.fromScale(0.84, 0.26) }
local TITLE_ALONE = { pos = UDim2.fromScale(0.08, 0.3), size = UDim2.fromScale(0.84, 0.36) }
local boards: { [Instance]: Board } = {}

local function refresh(b: Board)
	local t, body = lines()
	b.title.Text = t
	b.body.Text = body
	b.body.Visible = body ~= ""
	local frame = if body ~= "" then TITLE_WITH_BODY else TITLE_ALONE
	b.title.Position = frame.pos
	b.title.Size = frame.size
	if b.prompt then
		b.prompt.Enabled = perkOn() and not member()
	end
end

local busy = false
local function use()
	local g = group()
	if busy or not perkOn() or not g then
		return
	end
	busy = true
	pcall(function()
		Net.send("ClientEvent", "GroupBoardUsed", if member() then "1" else "0")
	end)
	pcall(function()
		(GroupService :: any):PromptJoinAsync(g.groupId)
	end)
	-- the server re-reads membership and grants the perk; a player who did not join just sees the board unchanged
	pcall(function()
		Net.invoke("CheckGroup")
	end)
	busy = false
end

-- The board art's own pivot (bottom centre of H_GroupBoard_A); the Model's pivot is its Prompt part.
local function artPivot(m: Model): CFrame
	for _, d in m:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("KitId") == "H_GroupBoard_A" then
			return d:GetPivot()
		end
	end
	local prompt = m:FindFirstChild("Prompt")
	if prompt and prompt:IsA("BasePart") then
		return prompt.CFrame * CFrame.new(0, -prompt.Size.Y / 2, 0)
	end
	return m:GetPivot()
end

local function onBoard(m: Instance)
	if boards[m] or not m:IsA("Model") then
		return
	end
	local model = m :: Model
	local promptPart = m:FindFirstChild("Prompt")
	local plate = Instance.new("Part")
	plate.Name = "GroupBoardFace"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = Vector3.new(PLATE.w, PLATE.h, 0.1)
	plate.CFrame = artPivot(model) * CFrame.new(0, PLATE.y, PLATE.z - 0.06)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 26 -- premium12: no text over about 60 px (see HubSigns)
	gui.LightInfluence = 0
	gui.MaxDistance = 260
	gui.Adornee = plate
	gui.Parent = plate
	local title = label(gui, "Title", DISPLAY, BLUE, TITLE_WITH_BODY.pos, TITLE_WITH_BODY.size)
	title.TextWrapped = false -- one line, scaled to the frame (Studio v137: it wrapped over the board's top)
	local body = label(gui, "Body", BODY, INK, UDim2.fromScale(0.1, 0.42), UDim2.fromScale(0.8, 0.46))
	plate.Parent = m
	local prompt: ProximityPrompt? = nil
	if promptPart and promptPart:IsA("BasePart") then
		local p = Instance.new("ProximityPrompt")
		p.Name = "GroupPrompt"
		p.ActionText = Copy.groupBoardAction
		p.ObjectText = Copy.groupBoardObject
		p.MaxActivationDistance = 10
		p.RequiresLineOfSight = false
		p:SetAttribute("PromptKind", "GroupBoard")
		p.Triggered:Connect(function()
			task.spawn(use)
		end)
		p.Parent = promptPart
		local pu = promptUi()
		if pu then
			pcall(function()
				pu.style(p, "GroupBoard")
			end)
		end
		prompt = p
	end
	local b = { title = title, body = body, prompt = prompt }
	boards[m] = b
	refresh(b)
	m.Destroying:Once(function()
		boards[m] = nil
	end)
end

function GroupBoard.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(onBoard)
	for _, m in CollectionService:GetTagged(TAG) do
		onBoard(m)
	end
	local attr = (World.PlayerAttributes and World.PlayerAttributes.GroupMember) or "GroupMember"
	player:GetAttributeChangedSignal(attr):Connect(function()
		for _, b in boards do
			refresh(b)
		end
	end)
end

return GroupBoard
