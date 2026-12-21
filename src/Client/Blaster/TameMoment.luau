--!strict
-- The tame moment in the world (pass 9 game feel), before the server's bubble takes the creature:
--   * the creature spins (CreatureHit.spin) and glows in its rarity colour (one pooled Highlight per tame, max 3);
--   * at the end of the spin it pops into a paint burst sized by rarity (JuiceMath.burstCount); Rare and up add a
--     spark shower and a bigger stinger;
--   * a creature tamed for the first time plays the new-species stinger; its wordless star popup is UI/PetPopup
--     (pass 11: the worded NEW SPECIES stamp is gone); a team tame gets a TEAM TAME
--     stamp (teal) with a puff in each member's paint colour. Stamps queue one behind the other.
-- Client-local and cosmetic. Reduced motion skips the spin and the slam (the glow, burst and stamp still show);
-- low effects halves the burst.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local CombatCopy = require(script.Parent.CombatCopy)
local CreatureHit = require(script.Parent.CreatureHit)
local Effects = require(script.Parent.Effects)
local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)
local Sfx = require(script.Parent.Sfx)

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme7 = require(UI:WaitForChild("Theme7")) :: any
local Blocks7 = require(UI:WaitForChild("Blocks7")) :: any

local TameMoment = {}

local FB = Config.Combat.feedback
local SND = Config.Combat.feelSounds
local MAX_GLOWS = 3

-- Live spins and the stamp are advanced by TameMoment.step, called from BlasterController's frame (no handler of
-- its own: tests/perf_budget counts them).
type Spin = { model: Model, glow: Highlight?, t0: number, rank: number, colour: number }
local spins: { Spin } = {}

local glowPool: { Highlight } = {}
local glowLive = 0
local lastTamed: { model: Model?, pos: Vector3?, at: number } = { model = nil, pos = nil, at = -math.huge }

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function centreOf(model: Model): Vector3?
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok then
		return (cf :: CFrame).Position + Vector3.new(0, (size :: Vector3).Y * 0.1, 0)
	end
	local root = model.PrimaryPart
	return if root then root.Position else nil
end

local function topOf(model: Model): Vector3?
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok then
		return (cf :: CFrame).Position + Vector3.new(0, (size :: Vector3).Y * 0.5 + 1.5, 0)
	end
	return nil
end

local function takeGlow(): Highlight?
	if glowLive >= MAX_GLOWS then
		return nil
	end
	glowLive += 1
	local h = table.remove(glowPool)
	if not h then
		h = Instance.new("Highlight")
		h.Name = "TameGlow"
		h.DepthMode = Enum.HighlightDepthMode.Occluded
	end
	return h
end

local function giveGlow(h: Highlight)
	h.Parent = nil
	h.Adornee = nil
	glowLive = math.max(0, glowLive - 1)
	table.insert(glowPool, h)
end

-- The tame shot landed (ShotResult "Tamed"): spin, glow, then the burst. rarityId: the creature's Rarity attribute
-- (the TameResult may later say it rolled rarer; the cinematic covers that).
function TameMoment.play(model: Model, rarityId: string?)
	local rarity = Config.RarityById[rarityId or ""] or Config.RarityById.Common
	local rank = rarity.rank or 1
	local colour = if type(rarity.colour) == "number" then rarity.colour else 0xFFFFFF
	lastTamed = { model = model, pos = topOf(model), at = os.clock() }
	CreatureHit.spin(model)
	Sfx.cue(SND.tameSpin, centreOf(model))
	local glow = takeGlow()
	if glow then
		glow.FillColor = rgb(colour)
		glow.OutlineColor = Color3.new(1, 1, 1)
		glow.FillTransparency = 1
		glow.OutlineTransparency = 0.2
		glow.Adornee = model
		glow.Parent = model
	end
	table.insert(spins, { model = model, glow = glow, t0 = os.clock(), rank = rank, colour = colour })
end

local function finishSpin(sp: Spin)
	local model = sp.model
	local at = (if model.Parent then centreOf(model) else nil) or lastTamed.pos
	if at then
		local n = JuiceMath.burstCount(sp.rank, FB, FxSettings.low())
		local big = JuiceMath.bigTame(sp.rank, FB)
		Effects.emit({
			pos = at, colour = rgb(sp.colour), puff = n, splat = math.floor(n / 3), drops = math.floor(n / 2),
			spark = if big then math.floor(n / 2) else nil, sparkColour = if big then Color3.new(1, 0.95, 0.7) else nil,
		})
		Sfx.cue(if big then SND.tameBurstBig else SND.tameBurst, at)
	end
	local glow = sp.glow
	if glow then
		task.delay(0.12, giveGlow, glow)
	end
end

local function stepSpins(now: number)
	for i = #spins, 1, -1 do
		local sp = spins[i]
		local t = now - sp.t0
		if sp.glow then
			sp.glow.FillTransparency = 1 - 0.75 * JuiceMath.spinGlow(t, FB.tameSpinSeconds)
		end
		if t >= FB.tameSpinSeconds or not sp.model.Parent then
			table.remove(spins, i)
			finishSpin(sp)
		end
	end
end

-------------------------------------------------------------------------------- stamps: NEW SPECIES and TEAM TAME
-- One stamp at a time (a BillboardGui, built once): a Paintbox block set at an angle that slams in, holds and fades.
-- NEW SPECIES is gold; TEAM TAME (pass 9 Team Tame) is teal and also bursts a puff in every team member's paint
-- colour. A second stamp queues behind the first (at most 2 waiting).
type Stamp = { text: string, ramp: string, sound: any, team: { number }? }
local queue: { Stamp } = {}
local MAX_QUEUE = 2

local stampGui: BillboardGui? = nil
local stampScale: UIScale? = nil
local stampFrame: Frame? = nil
local stampLabel: TextLabel? = nil
local stampGrad: UIGradient? = nil
local stampT0 = -1 -- os.clock when the shown stamp went up, -1 none
local stampAnchor: Part? = nil

local function buildStamp()
	if stampGui then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "TameStampAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	stampAnchor = anchor
	local gui = Instance.new("BillboardGui")
	gui.Name = "TameStamp"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(220, 64)
	gui.Adornee = anchor
	gui.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(190, 46)
	frame.Rotation = -6 -- a stamp, set at an angle like the brand's corner tags
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme7.radius.button)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = Theme7.outline.thick
	stroke.Color = rgb(Theme7.colours.ink)
	stroke.Parent = frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextColor3 = rgb(Theme7.colours.ink)
	label.TextScaled = true
	label.FontFace = Blocks7.font(Theme7.typeFont("micro")) -- the brand's caption face (upper case)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label
	label.Parent = frame
	frame.Parent = gui
	stampGui, stampScale, stampFrame, stampLabel, stampGrad = gui, scale, frame, label, grad
end

-- Over the creature just tamed (within 2 s), else over the local player.
local function stampPos(): Vector3?
	if os.clock() - lastTamed.at < 2 then
		local p = (if lastTamed.model and lastTamed.model.Parent then topOf(lastTamed.model) else nil) or lastTamed.pos
		if p then
			return p
		end
	end
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position + Vector3.new(0, 5, 0) else nil
end

local function showStamp(st: Stamp): boolean
	buildStamp()
	local gui, frame, label, anchor, grad = stampGui, stampFrame, stampLabel, stampAnchor, stampGrad
	if not gui or not frame or not label or not anchor or not grad then
		return false
	end
	local pos = stampPos()
	if not pos then
		return false
	end
	local ramp = Theme7.ramp(st.ramp)
	grad.Color = ColorSequence.new(rgb(ramp.top), rgb(ramp.bottom))
	label.Text = string.upper(st.text)
	-- brand rule: white on colour carries an ink stroke; ink on a light face does not
	local white = ramp.label == "white"
	label.TextColor3 = rgb(if white then Theme7.colours.white else Theme7.colours.ink)
	label.TextStrokeColor3 = rgb(Theme7.colours.ink)
	label.TextStrokeTransparency = if white then 0 else 1
	anchor.Position = pos
	anchor.Parent = Workspace
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Sfx.cue(st.sound, pos)
	if st.team then
		-- one puff in each team member's paint colour (World.PlayerAttributes.PaintColour)
		for _, id in st.team do
			local p = Players:GetPlayerByUserId(id)
			local c = p and p:GetAttribute("PaintColour")
			if type(c) == "number" then
				Effects.emit({ pos = pos, colour = rgb(c), puff = if FxSettings.low() then 5 else 10, splat = 2 })
			end
		end
	end
	stampT0 = os.clock()
	return true
end

local function enqueue(st: Stamp)
	if #queue >= MAX_QUEUE then
		return
	end
	table.insert(queue, st)
	if stampT0 < 0 then
		local first = table.remove(queue, 1)
		if first then
			showStamp(first)
		end
	end
end

-- A creature tamed for the first time (TameResult.isNewToIndex). Pass 11 pet popups (wordless rule): the worded
-- NEW SPECIES stamp is gone; the new pet's world popup above the creature (UI/PetPopup "new": the pet's icon with a
-- gold star badge) is the stamp now. The stinger still plays here, at the creature.
function TameMoment.newSpecies()
	local pos = stampPos()
	if pos then
		Sfx.cue(SND.newSpecies, pos)
	end
end

-- A team tame (TameResult.teamUserIds): the TEAM TAME stamp and a puff in every member's colour (this player too).
function TameMoment.teamTame(teamUserIds: { number })
	local team = table.clone(teamUserIds)
	table.insert(team, Players.LocalPlayer.UserId)
	enqueue({ text = CombatCopy.teamTame, ramp = "teal", sound = SND.teamTame, team = team })
end

local function stepStamp(now: number)
	if stampT0 < 0 then
		return
	end
	local gui, scale, frame, label, anchor = stampGui, stampScale, stampFrame, stampLabel, stampAnchor
	if not gui or not scale or not frame or not label or not anchor then
		stampT0 = -1
		return
	end
	local t = now - stampT0
	local life = FB.newSpeciesSeconds
	scale.Scale = if FxSettings.reduced() then 1 else JuiceMath.stampScale(t)
	local a = JuiceMath.stampFade(t, life)
	frame.BackgroundTransparency = a
	label.TextTransparency = a
	if label.TextStrokeTransparency < 1 then
		label.TextStrokeTransparency = a
	end
	local st = frame:FindFirstChildOfClass("UIStroke")
	if st then
		st.Transparency = a
	end
	if t >= life then
		stampT0 = -1
		gui.Parent = nil
		anchor.Parent = nil
		local nextStamp = table.remove(queue, 1)
		if nextStamp then
			showStamp(nextStamp)
		end
	end
end

-- Every frame, from BlasterController.
function TameMoment.step()
	if #spins == 0 and stampT0 < 0 then
		return
	end
	local now = os.clock()
	stepSpins(now)
	stepStamp(now)
end

return TameMoment
