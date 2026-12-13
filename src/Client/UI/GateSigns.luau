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
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local GateSigns = {}

local C = Theme.colours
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
	local isl = Config.IslandById[stage.island]
	local accent = if isl then isl.palette[1] else C.button

	local title = Ui.text({ Name = "Title", text = stage.displayName, font = "display", size = 24, fit = true, minSize = 14, Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 6), ZIndex = 6 }, face)
	part(title)
	local sub = Ui.text({ Name = "Sub", text = Copy.render(Copy.stage.bannerStage, { n = stage.index }), font = "heavy", size = 13, colour = Theme.lerpHex(accent, 0xFFFFFF, 0.5), fit = true, minSize = 11, Size = UDim2.new(1, -20, 0, 16), Position = UDim2.fromOffset(10, 34), ZIndex = 6 }, face)
	part(sub)
	if open then
		local ok = Ui.chip({ text = Copy.stage.signOpened, icon = "check", variant = "good", width = 130, height = 30 }, face)
		ok.AnchorPoint = Vector2.new(0.5, 0)
		ok.Position = UDim2.new(0.5, 0, 0, 62)
		ok.ZIndex = 6
		part(ok)
		s.gui.Size = UDim2.fromOffset(SIGN_W, 108)
		return
	end

	-- cost row: coin icon, amount, bar
	local y = 56
	local coin = Ui.coin(30, face)
	coin.Position = UDim2.fromOffset(12, y)
	coin.ZIndex = 6
	part(coin)
	local cost = Ui.text({ Name = "Cost", text = Format.coins(gate.cost), font = "display", size = 30, fit = true, minSize = 16, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.5, -50, 0, 32), Position = UDim2.fromOffset(48, y - 1), ZIndex = 6 }, face)
	Ui.textGradient(cost, "coin")
	part(cost)
	local bar = Ui.progress(face, { height = 12, variant = if gate.affordable then "gold" else "good", ratio = Model.coinRatio(gate.coins, gate.cost), stroke = Theme.stroke.thin })
	bar.frame.AnchorPoint = Vector2.new(1, 0.5)
	bar.frame.Position = UDim2.new(1, -12, 0, y + 15)
	bar.frame.Size = UDim2.new(0.5, -22, 0, 12)
	bar.frame.ZIndex = 6
	part(bar.frame)
	y += 40

	-- other requirements with ticks
	for _, r in gate.reqs do
		if r.kind ~= "Coins" then
			local row = Ui.make("Frame", { Name = "Req", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, y), ZIndex = 6, Active = false }, face)
			part(row)
			local ic = Ui.icon(if r.ok then "check" else "lock", 18, if r.ok then Theme.grad.good.top else C.faint, row)
			ic.Position = UDim2.fromOffset(0, 1)
			ic.ZIndex = 7
			Ui.text({ text = reqLine(r), font = "heavy", size = 14, fit = true, minSize = 11, align = Enum.TextXAlignment.Left, colour = if r.ok then Theme.grad.good.top else C.white, Size = UDim2.new(1, -26, 1, 0), Position = UDim2.fromOffset(24, 0), ZIndex = 7 }, row)
			y += 22
		end
	end

	-- what the gate gives, and when the next pet slot comes
	local gives = RewardAdapter.gives(stage.id)
	local nextLocked = Model.nextLocked(state, idx)
	local countdown = if nextLocked and nextLocked.id == stage.id then RewardAdapter.slotCountdown() else nil
	for _, line in { gives, countdown } do
		local row = Ui.text({
			Name = "Gives", text = line, font = "heavy", size = 14, fit = true, minSize = 11, colour = Theme.grad.gold.top,
			Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, y + 2), ZIndex = 6,
		}, face)
		part(row)
		y += 20
	end

	-- beyond the gate: silhouettes, rarest first, and the best rarity
	local list, topRarity = Model.preview(stage, Config.CreatureById, Config.RarityById)
	if #list > 0 then
		local lab = Ui.text({ Name = "Beyond", text = Copy.stage.signBeyond, font = "heavy", size = 12, colour = C.muted, outline = false, fit = true, minSize = 11, align = Enum.TextXAlignment.Left, Size = UDim2.new(0.5, -12, 0, 14), Position = UDim2.fromOffset(12, y + 2), ZIndex = 6 }, face)
		part(lab)
		if topRarity then
			local rar = Config.RarityById[topRarity]
			local top = Ui.text({ Name = "Top", text = Copy.render(Copy.stage.signTopRarity, { rarity = if rar then rar.displayName else topRarity }), font = "heavy", size = 13, colour = Theme.rarityText(topRarity), fit = true, minSize = 11, align = Enum.TextXAlignment.Right, Size = UDim2.new(0.5, -12, 0, 14), Position = UDim2.new(0.5, 0, 0, y + 2), ZIndex = 6 }, face)
			part(top)
		end
		y += 20
		local shown = math.min(#list, 5)
		local cell = math.min(40, math.floor((SIGN_W - 24 - (shown - 1) * 6) / shown))
		local row = Ui.make("Frame", { Name = "Species", BackgroundTransparency = 1, Size = UDim2.new(1, -24, 0, cell), Position = UDim2.fromOffset(12, y), ZIndex = 6, Active = false }, face)
		part(row)
		Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		for i = 1, shown do
			local sp = list[i]
			local tile = Ui.frame({ Name = "Tile", Size = UDim2.fromOffset(cell, cell), BackgroundColor3 = Ui.rgb(C.sunkDeep), LayoutOrder = i, ZIndex = 7 }, row)
			Ui.corner(tile, 8)
			local st = Ui.stroke(tile, 2, Theme.rarityText(sp.rarity))
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			local ic = Ui.creatureIcon(tile, Config.Icons, sp.id, false, { Size = UDim2.fromScale(0.86, 0.86), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 8 })
			if ic then
				ic.ImageTransparency = 0.15
			end
		end
		y += cell + 6
	end

	-- footer: the call to action
	local foot = Ui.text({
		Name = "Foot", text = if gate.ready then Copy.stage.signReady else Copy.stage.signOpen, font = "heavy", size = 14, fit = true, minSize = 11,
		colour = if gate.ready then Theme.grad.gold.top else C.muted, Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, y), ZIndex = 6,
	}, face)
	part(foot)
	y += 22
	s.gui.Size = UDim2.fromOffset(SIGN_W, y + 8)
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
			s.loop = Motion.breathe(s.holder, { peak = 1.04, glow = C.gold })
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
	local holder, face = Ui.surface({ Name = "Sign", radius = Theme.radius.large, elevation = 2, fill = "surface", stroke = Theme.stroke.thick, ZIndex = 2 }, bb)
	holder.Size = UDim2.new(1, -8, 1, -8)
	holder.Position = UDim2.fromOffset(4, 2)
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
