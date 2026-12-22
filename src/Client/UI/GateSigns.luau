--!strict
-- premium12: what a gate says is decided here, and shown by the real board on the arch (World/Signs/GateBoards: price on
-- the front, padlock, tick on the back). The billboard below is only for a gate with no board on it yet.
-- Gate sign UI: a billboard over every StageGate showing the price with a padlock, or "Ready!" with a gold glow when
-- the gate can be opened (pass 9; the requirements and what lives beyond are on the approach card, PromptUi). World's
-- ProximityPrompt opens it through UnlockStage. The sign repaints only when what it shows changes. Roblox runtime; the maths is StageModel.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local StageActions = require(script.Parent.StageActions)
local Ui = require(script.Parent.UiKit)
local Theme7 = require(script.Parent.Theme7)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))
local PaintLayout = require(Onboarding:WaitForChild("PaintLayout"))

local GateButton = require(script.Parent.Store.GateButton)
local GateBoards = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Signs"):WaitForChild("GateBoards"))

local GateSigns = {}

local T7 = Theme7
local Config = Deps.Config
local Model = Deps.StageModel
local idx = Deps.stages
-- 13 Dec: the board on the gate (server BoardService) now names the stage and what it needs for everyone, so the billboard
-- only adds the live per-player part. Pass 9: just the price and a padlock (or "Ready!" with a gold glow), big enough
-- to read from 40 studs; the detail is the approach card at the gate (PromptUi). Shown within 60 studs.
local SHOW_WITHIN = 60 -- studs
local BOARD_WITHIN = 200 -- studs: a real board is read from further off, so its colour must be right from there
local PHONE_H, PHONE_SCALE = 500, 0.6 -- viewport height under which the sign is drawn smaller

type Sign = { stageId: string, anchor: Part, gui: BillboardGui, face: any, holder: any, key: string, ready: boolean, loop: any, board: Instance?, fit: UIScale }
local signs: { Sign } = {}

-- What the sign shows, as a string: it repaints only when this changes.
local function keyFor(state: any, stage: any, gate: any): string
	return table.concat({ tostring(Model.isUnlocked(state, stage.id)), tostring(gate.ready), tostring(gate.affordable), tostring(gate.cost) }, "|")
end

-- Pass 9: the sign says two things you can read from 40 studs: the price, with a padlock while the gate is shut, and
-- "Ready!" with a gold glow once it can be opened. Everything else (requirements, what lives beyond, the time to
-- afford it) moved to the gate approach card the player gets on walking up (PromptUi), so the sign is short and big.
GateSigns.SIGN = { w = 236, h = 84, priceFont = 40, readyFont = 34 }

-- gate11: studs toward the camera. At 0 the sign hung inside the arch (6 deep) and the stone cut through the words.
GateSigns.FORWARD = 7

local function paint(s: Sign, state: any, stage: any, gate: any)
	local face = s.face
	for _, ch in face:GetChildren() do
		if ch:GetAttribute("SignPart") then
			ch:Destroy()
		end
	end
	local function part(inst: Instance): Instance
		inst:SetAttribute("SignPart", true)
		return inst
	end
	local SG = GateSigns.SIGN
	s.gui.Size = UDim2.fromOffset(SG.w, SG.h + T7.edge.hud + 8)
	local open = Model.isUnlocked(state, stage.id)
	if open then
		local ok = Paint.chip(face, Copy.stage.signOpened, "green", { icon = "check", position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), zindex = 6 })
		part(ok.holder)
		return
	end
	if gate.ready then
		-- ready: the word, big and gold, with the check
		local row = Paint.make("Frame", { Name = "Ready", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Active = false }, face)
		part(row)
		Paint.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local ic = Paint.icon(row, "check", 44, 7)
		ic.LayoutOrder = 1
		local word = Ui.text({ text = Copy.promptUi.signReady, font = "hero", size = SG.readyFont, colour = T7.accent.gold.top, ZIndex = 7 }, row)
		word.Size = UDim2.new(0, 0, 1, 0)
		word.AutomaticSize = Enum.AutomaticSize.X
		word.LayoutOrder = 2
		return
	end
	-- shut: the padlock, the coin and the price, red while the player is short
	local row = Paint.make("Frame", { Name = "Price", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Active = false }, face)
	part(row)
	Paint.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local lock = Paint.icon(row, "lock", 44, 7)
	lock.LayoutOrder = 1
	local coin = Paint.icon(row, "coin", 40, 7)
	coin.LayoutOrder = 2
	local price = Ui.text({ text = Format.coins(gate.cost), font = "hero", size = SG.priceFont, colour = if gate.affordable then T7.colours.white else PaintLayout.RED_ON_DARK, ZIndex = 7 }, row)
	price.Size = UDim2.new(0, 0, 1, 0)
	price.AutomaticSize = Enum.AutomaticSize.X
	price.LayoutOrder = 3
end

-- The wooden board beside the gate is painted once by the server for everybody (padlock and price). For a player who
-- has opened the gate, this client swaps that for a green tick (and back, should a rebirth shut the gate again).
local function refreshBoard(s: Sign, open: boolean)
	local board = s.board
	if not board or not board:IsDescendantOf(workspace) then
		board = nil
		for _, p in CollectionService:GetTagged(Deps.World.Tags.Board) do
			if p:GetAttribute("BoardKind") == "stage" and p:GetAttribute("Key") == s.stageId and p:IsDescendantOf(workspace) then
				board = p
				break
			end
		end
		s.board = board
	end
	local gui = board and board:FindFirstChild("BoardGui")
	local panel = gui and gui:FindFirstChild("Panel")
	if not panel or not panel:FindFirstChild("Lock") then
		return -- streamed out, or a sign with no price on it
	end
	local tick = panel:FindFirstChild("OpenTick")
	if (tick ~= nil) == open then
		return
	end
	for _, ch in panel:GetChildren() do
		if ch:IsA("GuiObject") and (ch.Name == "Lock" or string.match(ch.Name, "^Need%d+$")) then
			ch.Visible = not open
		end
	end
	if tick then
		tick:Destroy()
	elseif open then
		local ic = Paint.icon(panel, "check", 64, 7)
		ic.Name = "OpenTick"
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.Size = UDim2.fromScale(0.6, 0.6)
		local ar = Instance.new("UIAspectRatioConstraint")
		ar.Parent = ic
	end
end

local function refresh(s: Sign, force: boolean?)
	local state = ClientState.get()
	local stage = idx.byId[s.stageId]
	if not state or not stage then
		return
	end
	local gate = Model.gateView(state, stage, ClientState.coinsNow(), { creatures = Config.Creatures, rarityById = Config.RarityById })
	local open = Model.isUnlocked(state, stage.id)
	-- the same three facts the billboard shows: open, ready, or the price (red while the coins are short). A gate that
	-- costs nothing says the ready word, as before
	local onArch = GateBoards.set(s.stageId, {
		state = if open then "open" elseif gate.ready then "ready" elseif gate.affordable then "locked" else "short",
		text = if gate.cost > 0 then Format.coins(gate.cost) else (if gate.ready then Copy.promptUi.signReady else ""),
		coin = gate.cost > 0,
	})
	s.gui.Enabled = not open and not onArch
	local cam = workspace.CurrentCamera
	s.fit.Scale = if cam and cam.ViewportSize.Y < PHONE_H then PHONE_SCALE else 1
	refreshBoard(s, open)
	if onArch then
		s.key = "" -- nothing to draw; painted afresh should the board ever go
		return
	end
	local key = keyFor(state, stage, gate)
	if key == s.key and not force then
		return
	end
	s.key = key
	paint(s, state, stage, gate)
	local ready = gate.ready and not open
	if ready ~= s.ready then
		s.ready = ready
		if s.loop then
			s.loop:cancel(false)
			s.loop = nil
		end
		local glow = s.holder:FindFirstChild("ReadyGlow")
		if glow then
			glow:Destroy()
		end
		if ready then
			-- the "Ready!" glow: a gold ring outside the ink outline, breathing with the sign
			local ring = Paint.make("Frame", { Name = "ReadyGlow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, 12, 1, 12), ZIndex = 1, Active = false }, s.holder)
			Paint.corner(ring, T7.component.hudPlate.radius + 6)
			Paint.stroke(ring, T7.outline.thick, T7.accent.gold.base)
			Motion.pop(s.holder)
			s.loop = Motion.breathe(s.holder, { peak = 1.04, glow = T7.accent.gold.base })
		end
	end
end

-- Attach the sign (World owns the prompt) for the gate at `anchor` (an invisible part Interact placed on the StageGate).
function GateSigns.attach(anchor: Part, stageId: string)
	local stage = idx.byId[stageId]
	if not stage then
		return
	end
	local bb = Ui.make("BillboardGui", {
		Name = "GateSign", Adornee = anchor, Size = UDim2.fromOffset(236, 100), StudsOffset = Vector3.new(0, 9, GateSigns.FORWARD),
		AlwaysOnTop = false, MaxDistance = SHOW_WITHIN, LightInfluence = 0, ResetOnSpawn = false, Active = false, Enabled = true,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	-- 22 Dec: 236 px is a third of a phone's width, so the sign covered the arch it names. Scaled in its own frame:
	-- the holder's scale belongs to the pop and the breathing.
	local fit = Ui.make("Frame", { Name = "Fit", BackgroundTransparency = 1, Active = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) }, bb)
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = fit
	local block = Paint.block(fit, {
		name = "Sign", ramp = "plate", size = UDim2.new(1, -8, 1, -8), position = UDim2.fromOffset(4, 2),
		radius = T7.component.hudPlate.radius, outline = T7.outline.thick, edge = T7.edge.hud, zindex = 2, bevel = false,
	})
	local holder, face = block.holder, block.face
	local s: Sign = { stageId = stageId, anchor = anchor, gui = bb, face = face, holder = holder, key = "", ready = false, loop = nil, board = nil, fit = fitScale }
	table.insert(signs, s)
	anchor.Destroying:Once(function()
		bb:Destroy()
		for i, other in signs do
			if other == s then
				table.remove(signs, i)
				break
			end
		end
	end)
	task.spawn(function()
		ClientState.waitForReady()
		refresh(s, true)
	end)
end

-- World's gate prompt reports every UnlockStage reply here (Gates.onUnlockResult): toast, celebrate, shake the sign.
function GateSigns.onResult(stageId: string, res: any)
	local ok = StageActions.unlockResult(stageId, res)
	for _, s in signs do
		if s.stageId == stageId then
			if not ok then
				Motion.shake(s.holder)
				GateBoards.refuse(stageId)
			end
			refresh(s, true)
		end
	end
end

function GateSigns.init()
	GateButton.init()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.4 then
			return
		end
		acc = 0
		GateButton.refresh() -- robux12: the coins move all the time, and with them whether the ticket is offered
		local char = Players.LocalPlayer.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		for _, s in signs do
			local dist = if root ~= nil and root:IsA("BasePart") then (root.Position - s.anchor.Position).Magnitude else math.huge
			-- gate11: up close the approach card (PromptUi) shows the same price, so the sign steps aside
			s.gui.MaxDistance = if dist < Config.Economy.stage.gateRadius + 10 then 0.1 else SHOW_WITHIN
			if dist < BOARD_WITHIN then
				refresh(s)
			end
		end
	end)
	for _, path in { "stages", "stats", "upgrades", "rebirths", "index" } do
		ClientState.onChanged(path, function()
			for _, s in signs do
				refresh(s)
			end
		end)
	end
end

return GateSigns
