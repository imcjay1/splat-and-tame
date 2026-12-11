--!strict
-- Client blaster: input (tap/hold on touch, mouse, gamepad R2), aim assist, firing, prediction
-- visuals, paint feedback on creatures and the tame pop. The server validates everything; this
-- only decides what to aim at and when to ask.
--
-- Public API (Services.BlasterController): setEnabled, getAimTarget. start() is called by
-- Blaster.client.luau.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local AimAssist = require(script.Parent.AimAssist)
local StateView = require(script.Parent.StateView)
local Effects = require(script.Parent.Effects)
local PoseSmoother = require(script.Parent.PoseSmoother)
local MeterMath = require(script.Parent.MeterMath)
local Sfx = require(script.Parent.Sfx)
local SfxLogic = require(script.Parent.SfxLogic)
local RingPulse = require(script.Parent.RingPulse)
local FlockFx = require(script.Parent.FlockFx)
local CreatureFx = require(script.Parent.CreatureFx)
local CreatureHit = require(script.Parent.CreatureHit)
local BubbleFx = require(script.Parent.BubbleFx)
local SkyTakeover = require(script.Parent.SkyTakeover)
local HeldGuard = require(script.Parent.HeldGuard)

local A = World.CreatureAttributes
local player = Players.LocalPlayer
local clientFolder = script.Parent.Parent

local STICKINESS = 1.3
local RANGE_PAD = 2 -- aim at things the server will still accept at the edge of range
local FALLBACK_COLOURS = Config.Economy.paintColours

local BlasterController = {}

local enabled = true
local started = false
local mouseHeld = false
local padHeld = false
local touchInput: InputObject? = nil
local touchPos = Vector2.zero
local lastInputAt = os.clock() -- any input event; the touch safety stop reads it
local lastKind = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Touch" else "Mouse"
local nextFireAt = 0
local aimUid: string? = nil
local aimModel: Model? = nil
local aimPointWorld: Vector3? = nil
local centreCache: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-------------------------------------------------------------------------------- helpers
local function paintColour(): number
	local c = player:GetAttribute(World.PlayerAttributes.PaintColour)
	if type(c) == "number" then
		return c
	end
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	return FALLBACK_COLOURS[((if type(idx) == "number" then idx else 1) - 1) % #FALLBACK_COLOURS + 1]
end

local function rangeNow(): number
	local u = Config.UpgradeById.BlasterRange
	local base = AimAssist.upgradeValue(u.base, u.perLevel, StateView.upgradeLevel("BlasterRange"))
	-- Reach pets stretch the range; the server applies the same buff to its check
	local caps = Config.Pets and Config.Pets.caps
	return AimAssist.reachRange(base, StateView.petReach(), if caps and caps.Reach then caps.Reach else 0.3)
end

local function fireRateNow(): number
	local u = Config.UpgradeById.FireRate
	return AimAssist.upgradeValue(u.base, u.perLevel, StateView.upgradeLevel("FireRate"))
end

local function charRoot(): BasePart?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function muzzlePosition(): Vector3?
	local char = player.Character
	local root = charRoot()
	if not char or not root then
		return nil
	end
	local m = char:FindFirstChild("Muzzle", true)
	if m and m:IsA("Attachment") then
		return m.WorldPosition
	end
	return root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 1.5
end

local function viewportSize(): Vector2
	local cam = Workspace.CurrentCamera
	return if cam then cam.ViewportSize else Vector2.new(800, 600)
end

local function aimScreenPoint(): Vector2
	local size = viewportSize()
	if lastKind == "Touch" then
		if touchInput then
			return touchPos
		end
		return size * 0.5
	elseif lastKind == "Gamepad" then
		return size * 0.5
	end
	return UserInputService:GetMouseLocation()
end

local function wantsToFire(): boolean
	return mouseHeld or padHeld or touchInput ~= nil
end

-- Drops every held state. Called for every way a release can be lost: window focus, a text box taking
-- focus, a GUI swallowing the press, death, reset, or a touch that went quiet.
local function releaseAll(_reason: string)
	mouseHeld, padHeld, touchInput = false, false, nil
end

-- Aim point on a creature: its root plus the model's centre height, measured once per model.
local function aimPointOf(model: Model, root: BasePart): Vector3
	local attr = model:GetAttribute("AimHeight")
	local off = if type(attr) == "number" then attr else centreCache[model]
	if not off then
		local ok, cf = pcall(function()
			local bb = model:GetBoundingBox()
			return bb.Position.Y - model:GetPivot().Position.Y
		end)
		off = if ok then cf else 1.5
		centreCache[model] = off
	end
	-- from the model pivot (feet on pack templates), not the Root part, which sits elsewhere
	return model:GetPivot().Position + Vector3.new(0, off, 0)
end

-------------------------------------------------------------------------------- paint feedback
local meter: BillboardGui? = nil
local meterFill: Frame? = nil

local function ensureMeter()
	if meter then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "PaintMeter"
	gui.Size = UDim2.fromOffset(84, 10)
	gui.AlwaysOnTop = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
	back.BackgroundTransparency = 0.35
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	meter, meterFill = gui, fill
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function refreshMeter()
	ensureMeter()
	local gui, fill = meter :: BillboardGui, meterFill :: Frame
	if not aimModel or not aimModel.Parent then
		gui.Enabled = false
		return
	end
	local paint = aimModel:GetAttribute(A.Paint)
	-- tamed (full bar), revealed or running away: nothing left to show above its head
	if (type(paint) == "number" and paint >= 1) or aimModel:GetAttribute("Revealed") == true or aimModel:GetAttribute(A.Fleeing) == true then
		gui.Enabled = false
		return
	end
	local by = aimModel:GetAttribute(A.PaintedBy)
	local painter = if type(by) == "number" and by ~= 0 then Players:GetPlayerByUserId(by) else nil
	local colour = if painter then painter:GetAttribute(World.PlayerAttributes.PaintColour) else nil
	fill.BackgroundColor3 = Effects.colour3(if type(colour) == "number" then colour else paintColour())
	fill.Size = UDim2.fromScale(if type(paint) == "number" then paint else 0, 1)
	local root = aimModel.PrimaryPart
	gui.Adornee = root
	-- above the head: bounding-box top plus a margin that scales with size (world space, so a turning
	-- creature never swings the bar round onto the player)
	local ok, cf, size = pcall(function()
		local c, s = (aimModel :: Model):GetBoundingBox()
		return c, s
	end)
	if ok and root then
		gui.StudsOffsetWorldSpace = Vector3.new(0, MeterMath.worldOffsetY(cf.Position.Y, size.Y, root.Position.Y), 0)
		local w, h = MeterMath.pixelSize(math.max(size.X, size.Y, size.Z))
		gui.Size = UDim2.fromOffset(w, h)
	elseif root then
		gui.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
	end
	gui.Enabled = root ~= nil
end

local fleeLast: { [string]: number } = {}
local pendingHit: { [string]: { at: number, pos: Vector3, dir: Vector3 } } = {}
local lastPaintSeen: { [Model]: number } = {}
local HIT_CONFIRM_WINDOW = 1.0

-- The painter's colour for a creature, else ours. CreatureHit paints the fill with it.
local function paintColourOf(model: Model): Color3
	local by = model:GetAttribute(A.PaintedBy)
	local painter = if type(by) == "number" and by ~= 0 then Players:GetPlayerByUserId(by) else nil
	local colour = if painter then painter:GetAttribute(World.PlayerAttributes.PaintColour) else nil
	return Effects.colour3(if type(colour) == "number" then colour else paintColour())
end

local function updateHighlight(model: Model)
	CreatureHit.refresh(model)
end

local function watchCreature(model: Instance)
	if not model:IsA("Model") then
		return
	end
	-- flee cry: the server sets Fleeing when the creature starts fleeing (at most once per 3 s each)
	model:GetAttributeChangedSignal(A.Fleeing):Connect(function()
		if model:GetAttribute(A.Fleeing) == true then
			local uid = model:GetAttribute(A.Uid)
			local pr = model.PrimaryPart
			if type(uid) == "string" and pr and SfxLogic.cooldownOk(fleeLast, uid, os.clock(), 3) then
				Sfx.play("creatureFlee", pr.Position, 0.7, 0.05)
				-- the puff waits a moment so the dust trail can measure which way it is running
				CreatureHit.setFleeing(model, true)
				task.delay(0.15, function()
					if model.Parent then
						CreatureHit.fleePuff(model)
						Sfx.play("fleePuff", pr.Position, 0.6)
					end
				end)
			else
				CreatureHit.setFleeing(model, true)
			end
		else
			CreatureHit.setFleeing(model, false)
		end
		if model == aimModel then
			refreshMeter()
		end
	end)
	model:GetAttributeChangedSignal(A.Paint):Connect(function()
		-- confirm a local shot: the server raised this creature's paint shortly after we fired
		local paintNow = model:GetAttribute(A.Paint)
		local uidNow = model:GetAttribute(A.Uid)
		if type(paintNow) == "number" and type(uidNow) == "string" then
			local pend = pendingHit[uidNow]
			if pend and os.clock() - pend.at <= HIT_CONFIRM_WINDOW and paintNow > (lastPaintSeen[model] or 0) then
				pendingHit[uidNow] = nil
				Sfx.play("paintHit", pend.pos, 0.7, 0.05)
				CreatureHit.onHit(model, pend.dir)
			elseif paintNow > (lastPaintSeen[model] or 0) then
				CreatureHit.onHit(model, nil) -- someone else's hit: flash only
			end
			lastPaintSeen[model] = paintNow
		end
		updateHighlight(model)
		if model == aimModel then
			refreshMeter()
		end
	end)
	model:GetAttributeChangedSignal("Revealed"):Connect(function()
		updateHighlight(model)
		if model == aimModel then
			refreshMeter()
		end
	end)
	model:GetAttributeChangedSignal(A.PaintedBy):Connect(function()
		updateHighlight(model)
	end)
	updateHighlight(model)
end

-------------------------------------------------------------------------------- aiming
local function setAim(model: Model?, uid: string?, point: Vector3?)
	aimPointWorld = point
	if uid ~= aimUid then
		aimUid = uid
		aimModel = model
		Events.client:emit(Events.Names.AimTargetChanged, { uid = uid })
		refreshMeter()
	end
end

local function updateAim()
	local cam = Workspace.CurrentCamera
	local root = charRoot()
	if not cam or not root then
		setAim(nil, nil, nil)
		return
	end
	local ax, ay = aimScreenPoint().X, aimScreenPoint().Y
	local range = rangeNow() + RANGE_PAD
	local myId = player.UserId
	local cands: { AimAssist.Candidate } = {}
	local byUid: { [string]: { model: Model, point: Vector3 } } = {}

	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		local model = inst :: Model
		local primary = model.PrimaryPart
		local uid = model:GetAttribute(A.Uid)
		if primary and type(uid) == "string" then
			local reserved = model:GetAttribute(A.ReservedFor)
			local revealed = model:GetAttribute("Revealed") == true
			local paint = model:GetAttribute(A.Paint)
			local island = model:GetAttribute(A.IslandId)
			if
				not revealed
				and (reserved == nil or reserved == 0 or reserved == myId)
				and (type(paint) ~= "number" or paint < 1)
				and (type(island) ~= "string" or StateView.islandUnlocked(island))
			then
				local point = aimPointOf(model, primary)
				local dist = (point - root.Position).Magnitude
				if dist <= range then
					local vp, onScreen = cam:WorldToViewportPoint(point)
					if onScreen and vp.Z > 0 then
						table.insert(cands, { uid = uid, sx = vp.X, sy = vp.Y, dist = dist })
						byUid[uid] = { model = model, point = point }
					end
				end
			end
		end
	end

	local radius = AimAssist.radiusFor(lastKind, math.min(viewportSize().X, viewportSize().Y))
	local best = AimAssist.pick(cands, ax, ay, radius, aimUid, STICKINESS)
	if best then
		local info = byUid[best.uid]
		setAim(info.model, best.uid, info.point)
	else
		setAim(nil, nil, nil)
	end
end

-------------------------------------------------------------------------------- firing
local function fire()
	local cam = Workspace.CurrentCamera
	local origin = muzzlePosition()
	local root = charRoot()
	if not cam or not origin or not root then
		return
	end
	local range = rangeNow()
	local dir: Vector3
	local uid: string? = nil
	local hitPos: Vector3
	if aimPointWorld and aimUid then
		dir = (aimPointWorld - origin).Unit
		uid = aimUid
		hitPos = aimPointWorld
	else
		local p = aimScreenPoint()
		local ray = cam:ViewportPointToRay(p.X, p.Y)
		dir = ((ray.Origin + ray.Direction * 300) - origin).Unit
		local ex: { Instance } = {}
		if player.Character then
			table.insert(ex, player.Character)
		end
		local live = Workspace:FindFirstChild(World.Folders.Creatures)
		if live then
			table.insert(ex, live)
		end
		rayParams.FilterDescendantsInstances = ex
		local r = Workspace:Raycast(origin, dir * range, rayParams)
		hitPos = if r then r.Position else origin + dir * range
	end
	Net.send("FireShot", origin, dir, uid, Workspace:GetServerTimeNow())
	Effects.shoot(origin, hitPos, paintColour(), uid ~= nil)
	Effects.kick()
	Sfx.play("blasterFire", nil, 0.6, 0.05)
	Sfx.play("muzzlePop", nil, 0.6)
	if uid then
		-- the hit sound waits for the server: the target's Paint attribute rising (see watchCreature)
		pendingHit[uid] = { at = os.clock(), pos = hitPos, dir = dir }
	end
end

local function onRender()
	if not enabled then
		return
	end
	-- the engine's own button state and the touch object's state beat our flags
	if mouseHeld and not HeldGuard.mouseStillHeld(mouseHeld, UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) then
		mouseHeld = false
	end
	local ti = touchInput
	if ti and HeldGuard.stateFinished(ti.UserInputState.Name) then
		touchInput = nil
	end
	if HeldGuard.touchIdleExpired(touchInput ~= nil, lastInputAt, os.clock()) then
		releaseAll(HeldGuard.Reasons.Idle)
	end
	updateAim()
	if wantsToFire() then
		local now = os.clock()
		if now >= nextFireAt then
			nextFireAt = now + AimAssist.fireInterval(fireRateNow())
			fire()
		end
	end
end

-------------------------------------------------------------------------------- input
local function onInputBegan(input: InputObject, processed: boolean)
	lastInputAt = os.clock()
	if processed then
		-- a GUI took this press (a button, a panel, the jump pad): any hold is over, its release may not reach us
		local ut = input.UserInputType
		if (ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch) and HeldGuard.pressClearsHold(processed) then
			releaseAll(HeldGuard.Reasons.Gui)
		end
		return
	end
	if not enabled then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 then
		mouseHeld = true
		lastKind = "Mouse"
	elseif t == Enum.UserInputType.Touch then
		if not touchInput then
			touchInput = input
			touchPos = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		end
		lastKind = "Touch"
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		padHeld = true
		lastKind = "Gamepad"
	end
end

local function onInputChanged(input: InputObject, _processed: boolean)
	lastInputAt = os.clock()
	if input == touchInput then
		touchPos = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
	end
end

local function onInputEnded(input: InputObject, _processed: boolean)
	lastInputAt = os.clock()
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 then
		mouseHeld = false
	elseif input == touchInput then
		touchInput = nil
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		padHeld = false
	end
end

-------------------------------------------------------------------------------- tame result
local function tryCinematics(): any
	local ui = clientFolder:FindFirstChild("UI")
	local mod = ui and ui:FindFirstChild("Cinematics")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			return m
		end
	end
	return nil
end

local function onTameResult(result: any)
	if type(result) ~= "table" then
		return
	end
	local cin = tryCinematics()
	if cin and type(cin.play) == "function" then
		local ok, err = pcall(cin.play, result)
		if ok then
			return
		end
		warn("Cinematics.play failed, falling back to a pop: " .. tostring(err))
	end
	-- simple pop above the player; the UI cinematic replaces this
	local root = charRoot()
	local rarity = Config.RarityById[result.rarity]
	if root and rarity then
		Effects.pop(root.Position + Vector3.new(0, 5, 0), rarity.colour, rarity.rank)
	end
end

-------------------------------------------------------------------------------- public
function BlasterController.setEnabled(value: boolean)
	enabled = value
	if not value then
		releaseAll(HeldGuard.Reasons.Released)
		setAim(nil, nil, nil)
	end
end

function BlasterController.getAimTarget(): Model?
	-- never hand out a creature that was tamed, destroyed or revealed: the HUD bar would stay up on it
	local m = aimModel
	if m and (not m.Parent or not CollectionService:HasTag(m, World.Tags.LiveCreature) or m:GetAttribute("Revealed") == true) then
		return nil
	end
	return m
end

function BlasterController.start()
	if started then
		return
	end
	started = true
	StateView.start()
	Effects.start()
	PoseSmoother.start()
	RingPulse.start()
	FlockFx.start()
	CreatureFx.start()
	SkyTakeover.start()
	CreatureHit.setColourResolver(paintColourOf)
	CreatureHit.start()
	BubbleFx.start()

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		releaseAll(HeldGuard.Reasons.FocusLost)
	end)
	UserInputService.TextBoxFocused:Connect(function()
		releaseAll(HeldGuard.Reasons.TextBox)
	end)
	-- death and reset: a new character means any finger or button held on the old one is over
	local function watchCharacter(char: Model)
		releaseAll(HeldGuard.Reasons.Reset)
		local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				releaseAll(HeldGuard.Reasons.Died)
				setAim(nil, nil, nil)
			end)
		end
	end
	player.CharacterAdded:Connect(watchCharacter)
	player.CharacterRemoving:Connect(function()
		releaseAll(HeldGuard.Reasons.Reset)
	end)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	RunService.RenderStepped:Connect(onRender)

	Net.onEvent("TameResult", onTameResult)
	Net.onEvent("ShotFx", function(shooterUserId: number, origin: Vector3, hitPos: Vector3, colour: number, hit: boolean)
		if shooterUserId ~= player.UserId then
			Effects.shoot(origin, hitPos, colour, hit)
			if hit then
				Sfx.play("paintHit", hitPos, 0.7, 0.05)
			end
		end
	end)

	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		watchCreature(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(watchCreature)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(function(inst)
		if inst:IsA("Model") then
			if inst == aimModel then
				setAim(nil, nil, nil)
			end
		end
	end)
end

return BlasterController
