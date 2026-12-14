--!strict
-- Gate sign UI: a billboard over every StageGate showing the cost, what lives beyond (species silhouettes and the best
-- rarity) and the other requirements with ticks. It pulses when the gate can be opened and a ProximityPrompt opens it
-- through UnlockStage. The sign repaints only when what it shows changes. Roblox runtime; the maths is StageModel.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local RewardAdapter = require(script.Parent.RewardAdapter)
local StageActions = require(script.Parent.StageActions)
local Ui = require(script.Parent.UiKit)
local Theme7 = require(script.Parent.Theme7)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))
local PaintLayout = require(Onboarding:WaitForChild("PaintLayout"))

local GateSigns = {}

local T7 = Theme7
local Config = Deps.Config
local Model = Deps.StageModel
local idx = Deps.stages
local SIGN_W = 260
-- 13 Dec: the board on the gate (server BoardService) now names the stage and what it needs for everyone, so the billboard
-- only adds the live per-player part (cost bar, ticks, what lies beyond). It is ON, but only for a closed gate and only
-- when close enough to read it; it was reading as a floating poster from 90 studs.
local SHOW_WITHIN = 60 -- studs

type Sign = { stageId: string, anchor: Part, gui: BillboardGui, face: any, holder: any, key: string, ready: boolean, loop: any }
local signs: { Sign } = {}

local function reqLine(r: any): string
	local S = Copy.stage
	if r.kind == "Coins" then
		return Copy.render(S.signCoins, { have = Format.coins(math.min(r.have, r.need)), need = Format.coins(r.need) })
	elseif r.kind == "Tames" then
		return Copy.render(S.signTames, { have = math.min(r.have, r.need), need = r.need })
	elseif r.kind == "IndexSpecies" then
		local isl = Config.IslandById[r.islandId or ""]
		return Copy.render(S.signIndex, { island = if isl then isl.displayName else "", have = math.min(r.have, r.need), need = r.need })
	elseif r.kind == "Rebirths" then
		return Copy.render(S.signRebirths, { have = math.min(r.have, r.need), need = r.need })
	end
	local u = Config.UpgradeById[r.upgradeId or ""]
	return Copy.render(S.signUpgrade, { upgrade = if u then u.displayName else "", have = math.min(r.have, r.need), need = r.need })
end

-- What the sign shows, as a string: it repaints only when this changes.
local function keyFor(state: any, stage: any, gate: any): string
	local bits = { RewardAdapter.gives(stage.id) or "-", RewardAdapter.slotCountdown() or "-", tostring(Model.isUnlocked(state, stage.id)), tostring(gate.ready), tostring(math.floor(Model.coinRatio(gate.coins, gate.cost) * 50)) }
	for _, r in gate.reqs do
		table.insert(bits, r.kind .. tostring(r.ok) .. tostring(math.min(r.have, r.need)))
	end
	return table.concat(bits, "|")
end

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
	local open = Model.isUnlocked(state, stage.id)
	local isl = T7.island[stage.island] or T7.island.Home
	local white, soft = T7.colours.white, T7.accent.grey.top

	-- Paintbox gate sign (brand section 6): ink plate, the stage name in white with the ink stroke, the stage number in
	-- an island-coloured chip, the price in a gold chip (red on the plate while short), a gold bar in an ink well.
	local title = Paint.text(face, { name = "Title", text = stage.displayName, token = "heading", onColour = true, align = Enum.TextXAlignment.Left, size = UDim2.new(1, -96, 0, 28), position = UDim2.fromOffset(12, 6), zindex = 6 })
	part(title)
	local badge = Paint.block(face, {
		name = "Badge", ramp = "blue", size = UDim2.fromOffset(72, 26), position = UDim2.new(1, -12, 0, 8), anchor = Vector2.new(1, 0),
		radius = T7.radius.chip, outline = T7.outline.thin, edge = T7.edge.chip, zindex = 6, bevel = false, flat = true,
	})
	badge.holder.BackgroundColor3 = Paint.rgb(isl.deep)
	badge.face.BackgroundColor3 = Paint.rgb(isl.primary)
	Paint.text(badge.face, { text = Copy.render(Copy.stage.bannerStage, { n = stage.index }), token = "label", onColour = isl.label ~= "ink", colour = if isl.label == "ink" then T7.colours.ink else nil, size = UDim2.new(1, -8, 1, 0), position = UDim2.fromOffset(4, 0), zindex = 8 })
	part(badge.holder)
	if open then
		local ok = Paint.chip(face, Copy.stage.signOpened, "green", { icon = "check", position = UDim2.new(0.5, 0, 0, 62), anchor = Vector2.new(0.5, 0), zindex = 6 })
		part(ok.holder)
		s.gui.Size = UDim2.fromOffset(SIGN_W, 108)
		return
	end

	-- cost row: the price chip and the bar
	local y = 44
	local chip = Paint.chip(face, Format.coins(gate.cost), if gate.affordable then "gold" else "plate", {
		icon = "coin", position = UDim2.fromOffset(12, y), zindex = 6, textColour = if gate.affordable then nil else PaintLayout.RED_ON_DARK,
	})
	part(chip.holder)
	local wellW = SIGN_W - 24 - chip.holder.Size.X.Offset - 12
	local well = Paint.make("Frame", { Name = "Bar", BackgroundColor3 = Paint.rgb(T7.colours.plateEdge), BorderSizePixel = 0, Size = UDim2.fromOffset(math.max(40, wellW), 14), Position = UDim2.new(1, -12, 0, y + 8), AnchorPoint = Vector2.new(1, 0), ZIndex = 6, Active = false }, face)
	Paint.corner(well, 999)
	Paint.stroke(well, T7.outline.thin)
	local fill = Paint.make("Frame", { Name = "Fill", BackgroundColor3 = Paint.rgb(T7.accent.gold.base), BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(Model.coinRatio(gate.coins, gate.cost), 0, 1), 1), ZIndex = 7, Active = false }, well)
	Paint.corner(fill, 999)
	Paint.make("UIGradient", { Color = ColorSequence.new(Paint.rgb(T7.accent.gold.top), Paint.rgb(T7.accent.gold.bottom)), Rotation = 90 }, fill)
	part(well)
	y += 40

	-- other requirements with ticks
	for _, r in gate.reqs do
		if r.kind ~= "Coins" then
			local row = Paint.make("Frame", { Name = "Req", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, y), ZIndex = 6, Active = false }, face)
			part(row)
			local ic = Paint.icon(row, if r.ok then "check" else "lock", 20, 7)
			ic.Position = UDim2.fromOffset(0, 1)
			Paint.text(row, { text = reqLine(r), token = "label", colour = if r.ok then T7.accent.green.top else white, align = Enum.TextXAlignment.Left, size = UDim2.new(1, -28, 1, 0), position = UDim2.fromOffset(26, 0), zindex = 7 })
			y += 24
		end
	end

	-- what the gate gives, and when the next pet slot comes
	local gives = RewardAdapter.gives(stage.id)
	local nextLocked = Model.nextLocked(state, idx)
	local countdown = if nextLocked and nextLocked.id == stage.id then RewardAdapter.slotCountdown() else nil
	for _, line in { gives, countdown } do
		local row = Paint.text(face, { name = "Gives", text = line, token = "label", colour = T7.accent.gold.top, size = UDim2.new(1, -24, 0, 18), position = UDim2.fromOffset(12, y + 2), zindex = 6 })
		part(row)
		y += 20
	end

	-- beyond the gate: silhouettes, rarest first, and the best rarity
	local list, topRarity = Model.preview(stage, Config.CreatureById, Config.RarityById)
	if #list > 0 then
		local lab = Paint.text(face, { name = "Beyond", text = Copy.stage.signBeyond, token = "micro", colour = soft, align = Enum.TextXAlignment.Left, size = UDim2.new(0.5, -12, 0, 14), position = UDim2.fromOffset(12, y + 2), zindex = 6 })
		part(lab)
		if topRarity then
			local rar = Config.RarityById[topRarity]
			local tr = T7.rarity[topRarity]
			local top = Paint.text(face, { name = "Top", text = Copy.render(Copy.stage.signTopRarity, { rarity = if rar then rar.displayName else topRarity }), token = "label", colour = if tr then tr.onDark else white, align = Enum.TextXAlignment.Right, size = UDim2.new(0.5, -12, 0, 14), position = UDim2.new(0.5, 0, 0, y + 2), zindex = 6 })
			part(top)
		end
		y += 20
		local shown = math.min(#list, 5)
		local cell = math.min(40, math.floor((SIGN_W - 24 - (shown - 1) * 6) / shown))
		local row = Paint.make("Frame", { Name = "Species", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, cell), Position = UDim2.fromOffset(12, y), ZIndex = 6, Active = false }, face)
		part(row)
		Paint.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		for i = 1, shown do
			local sp = list[i]
			local tile = Paint.make("Frame", { Name = "Tile", Size = UDim2.fromOffset(cell, cell), BackgroundColor3 = Paint.rgb(T7.colours.plateEdge), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 7 }, row)
			Paint.corner(tile, T7.radius.chip)
			local tr = T7.rarity[sp.rarity]
			Paint.stroke(tile, T7.outline.thin, if tr then tr.base else T7.colours.white)
			local ic = Ui.creatureIcon(tile, Config.Icons, sp.id, false, { Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 8 })
			if ic then
				ic.ImageTransparency = 0.15
			end
		end
		y += cell + 6
	end

	-- footer: the call to action
	local foot = Paint.text(face, {
		name = "Foot", text = if gate.ready then Copy.stage.signReady else Copy.stage.signOpen, token = "label",
		colour = if gate.ready then T7.accent.gold.top else soft, size = UDim2.new(1, -20, 0, 18), position = UDim2.fromOffset(10, y), zindex = 6,
	})
	part(foot)
	y += 22
	s.gui.Size = UDim2.fromOffset(SIGN_W, y + 8 + T7.edge.hud)
end

local function refresh(s: Sign, force: boolean?)
	local state = ClientState.get()
	local stage = idx.byId[s.stageId]
	if not state or not stage then
		return
	end
	local gate = Model.gateView(state, stage, ClientState.coinsNow(), { creatures = Config.Creatures, rarityById = Config.RarityById })
	local open = Model.isUnlocked(state, stage.id)
	s.gui.Enabled = not open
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
		if ready then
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
		Name = "GateSign", Adornee = anchor, Size = UDim2.fromOffset(SIGN_W, 200), StudsOffset = Vector3.new(0, 9, 0),
		AlwaysOnTop = false, MaxDistance = SHOW_WITHIN, LightInfluence = 0, ResetOnSpawn = false, Active = false, Enabled = true,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	local block = Paint.block(bb, {
		name = "Sign", ramp = "plate", size = UDim2.new(1, -8, 1, -8), position = UDim2.fromOffset(4, 2),
		radius = T7.component.hudPlate.radius, outline = T7.outline.thick, edge = T7.edge.hud, zindex = 2, bevel = false,
	})
	local holder, face = block.holder, block.face
	local s: Sign = { stageId = stageId, anchor = anchor, gui = bb, face = face, holder = holder, key = "", ready = false, loop = nil }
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
			end
			refresh(s, true)
		end
	end
end

function GateSigns.init()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.4 then
			return
		end
		acc = 0
		local char = Players.LocalPlayer.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		for _, s in signs do
			local near = root ~= nil and root:IsA("BasePart") and (root.Position - s.anchor.Position).Magnitude < SHOW_WITHIN + 20
			if near then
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
