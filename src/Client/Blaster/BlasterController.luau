--!strict
-- Client blaster: input, aim, firing, prediction visuals and hit feedback. The server validates and
-- decides everything (hits, damage, crits, dodges, tames); this decides what to aim at, when to ask,
-- and makes every shot feel good.
--
-- Pass 4 (combat/feel4) changes, and why:
--  * Aim is camera-aligned: a ray from the camera through the reticle finds the real world point and
--    the glob flies from the muzzle to THAT point (it used to fly at a fixed point 300 studs out, so
--    close shots landed off to the side of the cursor).
--  * Touch: a press that starts on a creature paints it and follows the finger; a press on empty sky or
--    ground is a camera drag and never fires (every camera swipe used to spray paint). A quick tap on
--    nothing fires once. A hold-to-fire button shoots at the crosshair (just above screen centre).
--  * Aim assist reads Config.Combat.aim per device, magnetises the drawn reticle on touch and gamepad,
--    and leads moving creatures by the glob's travel time.
--  * Hits are confirmed by the server's ShotResult (CombatNet), with damage numbers, crits, dodges,
--    hit markers, the paint ring, camera kick and distinct shoot / hit / crit / tame / dodge sounds.
--
-- Public API (Services.BlasterController): setEnabled, getAimTarget. start() is called by Blaster.client.luau.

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
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any

local AimAssist = require(script.Parent.AimAssist)
local AimMath = require(script.Parent.AimMath)
local TouchAssist = require(script.Parent.TouchAssist)
local HitVolume = require(Shared:WaitForChild("Logic"):WaitForChild("HitVolume")) :: any
local StateView = require(script.Parent.StateView)
local HoldPose = require(script.Parent.HoldPose)
local FirstPersonBlaster = require(script.Parent.FirstPersonBlaster)
local BlasterTiers = require(Shared:WaitForChild("Logic"):WaitForChild("BlasterTiers")) :: any
local Effects = require(script.Parent.Effects)
local PoseSmoother = require(script.Parent.PoseSmoother)
local Sfx = require(script.Parent.Sfx)
local SfxLogic = require(script.Parent.SfxLogic)
local RingPulse = require(script.Parent.RingPulse)
local FlockFx = require(script.Parent.FlockFx)
local CreatureFx = require(script.Parent.CreatureFx)
local CreatureHit = require(script.Parent.CreatureHit)
local BubbleFx = require(script.Parent.BubbleFx)
local SkyTakeover = require(script.Parent.SkyTakeover)
local HeldGuard = require(script.Parent.HeldGuard)
local Reticle = require(script.Parent.Reticle)
local PointerMode = require(script.Parent.PointerMode)
local HitNumbers = require(script.Parent.HitNumbers)
local HealthRing = require(script.Parent.HealthRing)
local CameraBounce = require(script.Parent.CameraBounce)
-- pass 9 game feel
local ComboMeter = require(script.Parent.ComboMeter)
local FxSettings = require(script.Parent.FxSettings)
local CritFov = require(script.Parent.CritFov)
local HitStop = require(script.Parent.HitStop)
local JuiceMath = require(script.Parent.JuiceMath)
local TameMoment = require(script.Parent.TameMoment)
local CombatLink = require(script.Parent.CombatLink)
local CombatCopy = require(script.Parent.CombatCopy)

local A = World.CreatureAttributes
local AIM = Combat.aim
local BL = Combat.blaster
local SND = Combat.sounds
local FEEL = Combat.feelSounds
local player = Players.LocalPlayer
local clientFolder = script.Parent.Parent

local RANGE_PAD = 2 -- aim at things the server will still accept at the edge of range
local MAX_LEAD_TAN = math.tan(math.rad(5)) -- lead never bends the shot past the server's 6 degree cone
local FALLBACK_COLOURS = Config.Economy.paintColours

local BlasterController = {}

type Cand = AimAssist.Candidate
type Shot = { id: number, at: number, dir: Vector3, model: Model?, landed: boolean, landPos: Vector3?, missed: boolean, result: any? }

local enabled = true
local started = false
local mouseHeld = false
local padHeld = false
local worldTouch: InputObject? = nil -- a press that started on a creature: fires while held, follows the finger
local worldTouchPos = Vector2.zero
local pendingTouches: { [InputObject]: { t0: number, start: Vector2, pos: Vector2, moved: number } } = {}
local lastInputAt = os.clock()
local lastKind = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Touch" else "Mouse"
local nextFireAt = 0
local aimUid: string? = nil
local aimModel: Model? = nil
local aimPointWorld: Vector3? = nil
local aimScreen = Vector2.zero
local drawPos: Vector2? = nil
local lastCands: { Cand } = {}
local candInfo: { [string]: { model: Model, point: Vector3 } } = {}
-- big1: the nearest creature whose hit volume the crosshair ray passes through this frame (uid, entry point)
local rayHitUid: string? = nil
local rayHitPoint: Vector3? = nil
local coneCands: { AimMath.ConeCand } = {}
local tCands: { TouchAssist.Cand } = {} -- aim11: touch and gamepad candidates with body size and Alpha flag
local lockSince = 0 -- os.clock() when the current target was locked (touch auto-fire dwell)
local camPrevLook: Vector3? = nil
local camStepAt = 0
local camSwipeX, camSwipeY = 0, 0 -- camera turn since the last render, in screen px (for target switching)
local airborneNear = false -- an in-range target well above the player: lift the camera's look target
local camLift = 0
local track = { model = nil :: Model?, pos = Vector3.zero, t = 0, vx = 0, vy = 0, vz = 0 }
local uidModel: { [string]: Model } = {}
local ownShots: { [string]: { Shot } } = {}
local lastOwnShotAt: { [string]: number } = {}
local lastPaintSeen: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local fleeLast: { [string]: number } = {}
local centreCache: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local mouseIconHidden = false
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

local function colourOfUser(userId: number): number
	local p = Players:GetPlayerByUserId(userId)
	local c = p and p:GetAttribute(World.PlayerAttributes.PaintColour)
	return if type(c) == "number" then c else paintColour()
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
	-- pass 9: the equipped blaster tier's fire rate percent (the server's Blasters stat provider adds the same)
	local tier = Config.Blasters and BlasterTiers.tier(Config.Blasters, StateView.blasterTier())
	local pct = if tier then tier.fireRate else 0
	return math.min(BL.caps.fireRate, AimAssist.upgradeValue(u.base, u.perLevel, StateView.upgradeLevel("FireRate")) * (1 + pct))
end

local function charRoot(): BasePart?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function alive(): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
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

local function minSide(): number
	local s = viewportSize()
	return math.min(s.X, s.Y)
end

local function crosshairPoint(): Vector2
	local s = viewportSize()
	return Vector2.new(s.X * 0.5, s.Y * AIM.crosshairY)
end

local function mouseLocked(): boolean
	return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

-- Where the player is aiming on screen right now.
local function aimScreenPoint(): Vector2
	if lastKind == "Touch" then
		if worldTouch then
			return worldTouchPos
		end
		return crosshairPoint()
	elseif lastKind == "Gamepad" then
		return crosshairPoint()
	end
	if mouseLocked() then
		return viewportSize() * 0.5 -- shift lock: the engine's own crosshair is the screen centre
	end
	return UserInputService:GetMouseLocation()
end

-- Pass 9: phones get the TouchPhone profile (larger pick radius, light magnetism); Config.Combat.aim tunes it.
local function aimCfg(): any
	return AIM[JuiceMath.aimKey(lastKind, FxSettings.form(), AIM)] or AIM.Mouse
end

local function touchPos(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
end

-- Drops every held state. Called for every way a release can be lost: window focus, a text box taking
-- focus, a GUI swallowing the press, death, reset, or a touch that went quiet.
local function releaseAll(_reason: string)
	mouseHeld, padHeld, worldTouch = false, false, nil
	table.clear(pendingTouches)
end

-- big1: the creature's hit volume in world space (centre, yaw, half extents), from the server's attributes.
local function volumeOf(model: Model): (Vector3?, number, Vector3)
	local c, size = model:GetAttribute(A.HitCentre), model:GetAttribute(A.HitSize)
	if typeof(c) ~= "Vector3" or typeof(size) ~= "Vector3" then
		return nil, 0, Vector3.zero
	end
	local pv = model:GetPivot()
	local _, yaw = pv:ToEulerAnglesYXZ()
	return pv:PointToWorldSpace(c), yaw, size * 0.5
end

-- Aim point on a creature: the hit-volume centre (big1; the server aims at the same point), else its pivot
-- plus the model's centre height, measured once per model.
local function aimPointOf(model: Model): Vector3
	local vc = volumeOf(model)
	if vc then
		return vc
	end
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

local function walking(): boolean
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.MoveDirection.Magnitude > 0.1
end

local function wantsToFire(): boolean
	return mouseHeld or padHeld or worldTouch ~= nil or Reticle.fireButtonHeld()
		or TouchAssist.autoFire(lastKind, StateView.autoFire(), aimUid ~= nil, os.clock() - lockSince,
			TouchAssist.playing(StateView.tames(), os.clock() - lastInputAt, walking()))
end

-- The painter's colour for a creature, else ours. CreatureHit and the paint ring use it.
local function paintColourOf(model: Model): Color3
	local by = model:GetAttribute(A.PaintedBy)
	return Effects.colour3(if type(by) == "number" and by ~= 0 then colourOfUser(by) else paintColour())
end

-------------------------------------------------------------------------------- hit feedback
local function shotsFor(uid: string): { Shot }
	local q = ownShots[uid]
	if not q then
		q = {}
		ownShots[uid] = q
	end
	-- forget shots whose answer never came (a lost packet, a server without CombatNet)
	local now = os.clock()
	while #q > 0 and now - q[1].at > 2.5 do
		table.remove(q, 1)
	end
	return q
end

local function feedbackPos(shot: Shot?, model: Model?): Vector3?
	if shot and shot.landPos then
		return shot.landPos
	end
	if model and model.Parent then
		return aimPointOf(model)
	end
	return nil
end

-- The glob landed on a creature we expected to hit: the instant part of the feel (predicted). The
-- server's answer adds the number, the crit and the tame on top (applyResult).
local function onPredictedLand(shot: Shot)
	if shot.missed then
		return
	end
	local model = shot.model
	Reticle.hit("Hit")
	if model and model.Parent then
		CreatureHit.onHit(model, shot.dir, false)
		HealthRing.bump(model)
	end
	Sfx.cue(SND.hit, shot.landPos)
end

local function applyResult(shot: Shot?, uid: string, result: string, drops: number, crit: boolean)
	local model = uidModel[uid]
	local pos = feedbackPos(shot, model)
	if result == "Dodged" then
		if pos then
			HitNumbers.word(pos, CombatCopy.dodged)
		end
		Sfx.cue(SND.dodge, pos)
		return
	end
	if result == "Miss" then
		return
	end
	if pos and drops > 0 then
		HitNumbers.damage(pos, drops, crit, nil, model)
	end
	if result == "Tamed" then
		Reticle.hit("Tamed")
		Sfx.cue(SND.tame, pos)
		-- pass 9: the creature spins, glows and pops into a paint burst before the bubble takes it
		if model and model.Parent then
			local r = model:GetAttribute(A.Rarity)
			TameMoment.play(model, if type(r) == "string" then r else nil)
		end
	elseif crit then
		Reticle.hit("Crit")
		Sfx.cue(SND.crit, pos)
		CameraBounce.add(true)
		-- pass 9: a 30 to 50 ms hit-stop on the creature, a soft thud and a tiny FOV punch
		if model and model.Parent then
			HitStop.hold(model, Combat.feedback.hitStopSeconds)
		end
		Sfx.cue(FEEL.critStop, pos)
		CritFov.punch()
		if model and model.Parent and shot then
			CreatureHit.onHit(model, shot.dir, true)
		end
	end
	if not shot then
		-- no local prediction for this one (it came from Auto Tag or the queue was lost): do the basics
		Reticle.hit(if crit then "Crit" else "Hit")
		if model and model.Parent then
			CreatureHit.onHit(model, nil, crit)
			HealthRing.bump(model)
		end
		if not crit then
			Sfx.cue(SND.hit, pos)
		end
	end
end

local function onShotResult(uid: string, result: string, drops: number, _paint: number, crit: boolean)
	local q = shotsFor(uid)
	local shot = table.remove(q, 1)
	if result == "Dodged" or result == "Miss" then
		if shot then
			shot.missed = true
			Effects.setMiss(shot.id)
		end
		if shot and not shot.landed then
			-- show the word where the creature is now; the glob carries on into the world
			applyResult(nil :: Shot?, uid, result, drops, crit)
			return
		end
	end
	if shot and not shot.landed then
		shot.result = { result = result, drops = drops, crit = crit }
		return
	end
	applyResult(shot, uid, result, drops, crit)
end

local function onPetShot(ownerUserId: number, fromPos: Vector3, uid: string, drops: number)
	-- pass 4: Client/Fx draws the pet projectile and impact (Config.Fx.pet.listenPetShotFx); this keeps only
	-- the hit feedback, timed to the Fx orb's flight (260 studs/s), and culls beyond 150 studs.
	local model = uidModel[uid]
	local cam = Workspace.CurrentCamera
	if not model or not model.Parent or not cam or (cam.CFrame.Position - fromPos).Magnitude > 150 then
		return
	end
	local mine = ownerUserId == player.UserId
	task.delay((aimPointOf(model) - fromPos).Magnitude / 260, function()
		if not model.Parent then
			return
		end
		CreatureHit.onHit(model, nil, false)
		if mine then
			HitNumbers.damage(aimPointOf(model), drops, false, true, model)
			HealthRing.bump(model)
		end
	end)
end

-------------------------------------------------------------------------------- creatures
local function watchCreature(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	local uid0 = model:GetAttribute(A.Uid)
	if type(uid0) == "string" then
		uidModel[uid0] = model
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
	end)
	-- a dodge dash or a low-health burst: a puff of dust as it darts away
	model:GetAttributeChangedSignal("Evade"):Connect(function()
		local mode = model:GetAttribute("Evade")
		if (mode == "Dash" or mode == "Burst") and model.Parent then
			CreatureHit.fleePuff(model)
			if mode == "Burst" then
				local pr = model.PrimaryPart
				if pr then
					Sfx.play("creatureFlee", pr.Position, 0.6, 0.05)
				end
			end
		end
	end)
	model:GetAttributeChangedSignal(A.Paint):Connect(function()
		local paintNow = model:GetAttribute(A.Paint)
		local uidNow = model:GetAttribute(A.Uid)
		if type(paintNow) == "number" and type(uidNow) == "string" then
			-- someone else's hit (ours have their own feedback): a flash only
			local mineRecently = os.clock() - (lastOwnShotAt[uidNow] or -10) < 1.5
			if paintNow > (lastPaintSeen[model] or 0) + 1e-4 and not mineRecently then
				CreatureHit.onHit(model, nil)
			end
			lastPaintSeen[model] = paintNow
		end
		CreatureHit.refresh(model)
	end)
	model:GetAttributeChangedSignal("Revealed"):Connect(function()
		CreatureHit.refresh(model)
	end)
	model:GetAttributeChangedSignal(A.PaintedBy):Connect(function()
		CreatureHit.refresh(model)
	end)
	CreatureHit.refresh(model)
end

-------------------------------------------------------------------------------- aiming
local function setAim(model: Model?, uid: string?, point: Vector3?)
	aimPointWorld = point
	if uid ~= aimUid then
		aimUid = uid
		aimModel = model
		Events.client:emit(Events.Names.AimTargetChanged, { uid = uid })
		HealthRing.setAimed(model)
		track.model = model
		track.vx, track.vy, track.vz = 0, 0, 0
		if model and point then
			track.pos, track.t = aimPointOf(model), os.clock() -- big1: velocity follows the centre, not the crosshair spot
		end
	end
end

-- Rebuilds the on-screen candidate list (every frame).
local function gatherCandidates(): boolean
	local cam = Workspace.CurrentCamera
	local root = charRoot()
	table.clear(lastCands)
	table.clear(candInfo)
	table.clear(coneCands)
	table.clear(tCands)
	airborneNear = false
	rayHitUid, rayHitPoint = nil, nil
	if not cam or not root then
		return false
	end
	local range = rangeNow() + RANGE_PAD
	local cp = aimScreenPoint()
	local cray = cam:ViewportPointToRay(cp.X, cp.Y)
	local myId = player.UserId
	local vpY = viewportSize().Y
	local pxPerRad = (vpY * 0.5) / math.tan(math.rad(cam.FieldOfView) * 0.5)
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		local model = inst :: Model
		local primary = model.PrimaryPart
		local uid = model:GetAttribute(A.Uid)
		if primary and type(uid) == "string" then
			local reserved = model:GetAttribute(A.ReservedFor)
			local paint = model:GetAttribute(A.Paint)
			local island = model:GetAttribute(A.IslandId)
			if
				model:GetAttribute("Revealed") ~= true
				and (reserved == nil or reserved == 0 or reserved == myId)
				and (type(paint) ~= "number" or paint < 1)
				and (type(island) ~= "string" or StateView.islandUnlocked(island))
			then
				local point = aimPointOf(model)
				local dist = (point - root.Position).Magnitude
				-- body radius counts, as on the server, so big Alphas overhead stay in reach
				local vc, vyaw, half = volumeOf(model)
				local radius = if vc then HitVolume.radius(half.X, half.Z) else math.max(0, centreCache[model] or 0)
				-- big1: the crosshair ray against the hit volume. A big body whose centre is far from the crosshair
				-- (or off screen) is still the target when the crosshair is on it; the nearest entry wins.
				local onBody = false
				if vc then
					local t = HitVolume.rayEntry(cray.Origin.X, cray.Origin.Y, cray.Origin.Z, cray.Direction.X, cray.Direction.Y, cray.Direction.Z,
						vc.X, vc.Y, vc.Z, vyaw, half.X, half.Y, half.Z)
					if t then
						local entry = cray.Origin + cray.Direction.Unit * t
						-- a point a little inside the box, so lead and rounding never push it off the edge
						local p = entry:Lerp(vc, 0.15)
						local best = rayHitPoint
						if AimMath.inReach(root.Position.X, root.Position.Y, root.Position.Z, p.X, p.Y, p.Z, 0, range)
							and (best == nil or (p - cray.Origin).Magnitude < (best - cray.Origin).Magnitude) then
							rayHitUid, rayHitPoint = uid, p
							onBody = true
						end
					end
				end
				if AimMath.inReach(root.Position.X, root.Position.Y, root.Position.Z, point.X, point.Y, point.Z, radius, range) then
					if AimMath.isAirborne(root.Position.Y, point.Y) then
						airborneNear = true
					end
					local vp, onScreen = cam:WorldToViewportPoint(point)
					if onBody and not (onScreen and vp.Z > 0) then
						-- centre off screen but the crosshair is on the body: a candidate at the crosshair
						table.insert(lastCands, { uid = uid, sx = cp.X, sy = cp.Y, dist = dist })
						table.insert(tCands, { uid = uid, sx = cp.X, sy = cp.Y, dist = dist, boss = model:GetAttribute(A.Alpha) == true, sr = 0 })
						candInfo[uid] = { model = model, point = point }
					elseif onScreen and vp.Z > 0 then
						table.insert(lastCands, { uid = uid, sx = vp.X, sy = vp.Y, dist = dist })
						-- body size on screen: the pick measures to the body's edge, so a big Alpha is easy to lock
						table.insert(tCands, {
							uid = uid, sx = vp.X, sy = vp.Y, dist = dist,
							boss = model:GetAttribute(A.Alpha) == true,
							sr = math.min(pxPerRad * math.max(0.5, radius) / math.max(1, vp.Z), minSide() * 0.3),
						})
						candInfo[uid] = { model = model, point = point }
						-- angle from the crosshair ray (camera centre line through the crosshair), for the cone assist
						table.insert(coneCands, {
							uid = uid,
							angle = AimMath.angleTo(cray.Origin.X, cray.Origin.Y, cray.Origin.Z, cray.Direction.X, cray.Direction.Y, cray.Direction.Z, point.X, point.Y, point.Z),
							boss = model:GetAttribute(A.Alpha) == true,
							dist = dist,
						})
					end
				end
			end
		end
	end
	return true
end

local function pickAt(p: Vector2, radius: number, currentUid: string?): Cand?
	return AimAssist.pick(lastCands, p.X, p.Y, radius, currentUid, aimCfg().stickiness)
end

local function updateAim(dt: number)
	if not gatherCandidates() then
		setAim(nil, nil, nil)
		return
	end
	aimScreen = aimScreenPoint()
	local radius = AimAssist.radiusFromCfg(aimCfg(), minSide())
	local best = pickAt(aimScreen, radius, aimUid)
	-- touch and gamepad (crosshair aim, no finger on the world): aim11 strong assist. A wide screen cone scored by screen
	-- distance to the body's edge, world distance and Alpha bonus, sticky on the current lock, a clear swipe switches.
	local crossAim = lastKind == "Gamepad" or (lastKind == "Touch" and not worldTouch)
	if crossAim then
		local tr = TouchAssist.radius(lastKind, minSide())
		local sw = TouchAssist.swipeSwitch(tCands, aimScreen.X, aimScreen.Y, tr, aimUid, camSwipeX, camSwipeY)
		local c = sw or TouchAssist.pick(tCands, aimScreen.X, aimScreen.Y, tr, aimUid)
		best = nil
		if c then
			for _, lc in lastCands do
				if lc.uid == c.uid then
					best = lc
					break
				end
			end
		end
	elseif not best then
		local c = AimMath.pickCone(coneCands, AimMath.MOUSE_CONE_DEG)
		if c then
			for _, lc in lastCands do
				if lc.uid == c.uid then
					best = lc
					break
				end
			end
		end
	end
	-- big1: the crosshair on a body beats every assist pick, and the shot goes where the crosshair is
	local hitUid = rayHitUid
	if hitUid and candInfo[hitUid] then
		for _, lc in lastCands do
			if lc.uid == hitUid then
				best = lc
				break
			end
		end
		local hp = rayHitPoint
		if best and best.uid == hitUid and hp then
			candInfo[hitUid].point = hp
		end
	end
	local prevUid = aimUid
	if best then
		local info = candInfo[best.uid]
		setAim(info.model, best.uid, info.point)
		if aimUid ~= prevUid then
			lockSince = os.clock()
		end
		-- velocity for leading the shot
		local now = os.clock()
		local tdt = now - track.t
		if tdt > 0.02 then
			local p = aimPointOf(info.model)
			track.vx = AimAssist.velocity(track.vx, track.pos.X, p.X, tdt, 0.35)
			track.vy = AimAssist.velocity(track.vy, track.pos.Y, p.Y, tdt, 0.35)
			track.vz = AimAssist.velocity(track.vz, track.pos.Z, p.Z, tdt, 0.35)
			track.pos, track.t = p, now
		end
	else
		setAim(nil, nil, nil)
	end
	-- the drawn reticle: magnetised towards the lock on touch and gamepad, eased so it glides
	local target = aimScreen
	if best then
		local mx, my = AimAssist.magnet(aimScreen.X, aimScreen.Y, best.sx, best.sy, aimCfg().magnet)
		target = Vector2.new(mx, my)
	end
	local dp = drawPos
	if not dp or lastKind == "Mouse" then
		drawPos = target
	else
		drawPos = dp:Lerp(target, math.min(1, dt * 22))
	end
end

-------------------------------------------------------------------------------- firing
-- Camera ray through a screen point -> the world point under it (or a far point along the ray).
local function worldPointAt(p: Vector2, range: number): Vector3?
	local cam = Workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ray = cam:ViewportPointToRay(p.X, p.Y)
	local ex: { Instance } = {}
	if player.Character then
		table.insert(ex, player.Character)
	end
	local fx = Workspace:FindFirstChild("BlasterEffects")
	if fx then
		table.insert(ex, fx)
	end
	rayParams.FilterDescendantsInstances = ex
	local reach = range + (cam.CFrame.Position - cam.Focus.Position).Magnitude + 10
	local r = Workspace:Raycast(ray.Origin, ray.Direction * reach, rayParams)
	return if r then r.Position else ray.Origin + ray.Direction * reach
end

-- One shot. tapAt: a touch tap fires once at that screen point instead of the current aim.
local function fire(tapAt: Vector2?)
	local origin = muzzlePosition()
	if not origin or not charRoot() then
		return
	end
	local range = rangeNow()
	local model, uid, point = aimModel, aimUid, aimPointWorld
	if tapAt then
		local c = pickAt(tapAt, AimAssist.radiusFromCfg(AIM[JuiceMath.aimKey("Touch", FxSettings.form(), AIM)], minSide()), nil)
		local info = c and candInfo[c.uid]
		model, uid, point = if info then info.model else nil, if c then c.uid else nil, if info then info.point else nil
	end

	local dir: Vector3
	local hitPos: Vector3
	if model and uid and point then
		-- lead a moving creature by the glob's flight time, never past the server's cone
		local target = point
		if model == track.model then
			local lx, ly, lz = AimAssist.lead(point.X, point.Y, point.Z, track.vx, track.vy, track.vz, origin.X, origin.Y, origin.Z, BL.projectileSpeed, BL.maxTravelSeconds)
			local lead = Vector3.new(lx, ly, lz) - point
			local maxLead = (point - origin).Magnitude * MAX_LEAD_TAN
			if lead.Magnitude > maxLead and lead.Magnitude > 1e-3 then
				lead = lead.Unit * maxLead
			end
			target = point + lead
		end
		dir = (target - origin).Unit
		hitPos = target
	else
		uid, model = nil, nil
		local wp = worldPointAt(tapAt or aimScreen, range) or (origin + Vector3.zAxis)
		local base = (wp - origin)
		base = if base.Magnitude > 1e-3 then base.Unit else Vector3.zAxis
		dir = base -- no spread or bloom: the glob goes exactly where the crosshair points
		local ex: { Instance } = {}
		if player.Character then
			table.insert(ex, player.Character)
		end
		local fx = Workspace:FindFirstChild("BlasterEffects")
		if fx then
			table.insert(ex, fx)
		end
		rayParams.FilterDescendantsInstances = ex
		local r = Workspace:Raycast(origin, dir * range, rayParams)
		hitPos = if r then r.Position else origin + dir * range
	end

	Net.send("FireShot", origin, dir, uid, Workspace:GetServerTimeNow())
	local id = Effects.shoot(origin, hitPos, paintColour(), uid ~= nil, model)
	CameraBounce.add(false) -- a tiny camera bounce; no recoil, no kick on the blaster
	Sfx.cue(SND.shoot)
	Sfx.cue(SND.shootLayer)
	if uid then
		lastOwnShotAt[uid] = os.clock()
		local shot: Shot = { id = id, at = os.clock(), dir = dir, model = model, landed = false, landPos = nil, missed = false, result = nil }
		table.insert(shotsFor(uid), shot)
		local shotUid = uid
		Effects.onImpact(id, function(pos: Vector3?)
			shot.landed = true
			shot.landPos = pos
			onPredictedLand(shot)
			local r = shot.result
			if r then
				shot.result = nil
				applyResult(shot, shotUid, r.result, r.drops, r.crit)
			end
		end)
	end
end

local function updateReticle()
	local show = enabled and alive()
	local mouse = lastKind == "Mouse"
	local locked = mouseLocked()
	local dp0 = drawPos or aimScreen
	-- feel11: over a button or panel the crosshair steps aside and the arrow comes back (PointerMode)
	local over = show and mouse and not locked and Reticle.overUi(dp0.X, dp0.Y)
	local drawCross, iconOn = PointerMode.decide(show, mouse, locked, over)
	Reticle.setVisible(drawCross)
	Reticle.setTouchMode(lastKind == "Touch")
	Reticle.setTeach(StateView.tames() < TouchAssist.HAND_TAMES)
	-- the reticle replaces the arrow on PC while the blaster is live (menus give the arrow back)
	local hideIcon = not iconOn
	if hideIcon ~= mouseIconHidden then
		mouseIconHidden = hideIcon
		UserInputService.MouseIconEnabled = not hideIcon
	end
	if show then
		local dp = drawPos or aimScreen
		Reticle.update(dp.X, dp.Y, aimModel ~= nil, Effects.colour3(paintColour()), 0) -- no bloom: the ticks never open
	end
	-- pass 9 combo meter: beside the crosshair, hidden with the blaster, counting underneath
	ComboMeter.setVisible(show)
	local cp = aimScreenPoint()
	ComboMeter.step(cp.X, cp.Y)
end

-------------------------------------------------------------------------------- camera help (aim11)
-- After the camera script has moved the view (priority Camera + 1): measure how far the player turned it, slow that turn
-- near a lock (friction) and nudge the view toward the locked target while they are still moving it. Blended by input
-- size, released the moment they swipe away, so it never fights the player. Touch and gamepad only; Reduce motion keeps
-- the friction but drops the pull.
local function wrapRad(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function camStep()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local look = cam.CFrame.LookVector
	local prev = camPrevLook
	camPrevLook = look
	local now = os.clock()
	local dt = math.clamp(now - camStepAt, 1 / 240, 0.1)
	camStepAt = now
	camSwipeX, camSwipeY = camSwipeX * 0.8, camSwipeY * 0.8
	if not prev or not enabled or lastKind == "Mouse" then
		return
	end
	local yawNow, yawPrev = math.atan2(-look.X, -look.Z), math.atan2(-prev.X, -prev.Z)
	local dYaw, dPitch = wrapRad(yawNow - yawPrev), math.asin(math.clamp(look.Y, -1, 1)) - math.asin(math.clamp(prev.Y, -1, 1))
	local pxPerRad = (viewportSize().Y * 0.5) / math.tan(math.rad(cam.FieldOfView) * 0.5)
	camSwipeX += -dYaw * pxPerRad
	camSwipeY += -dPitch * pxPerRad
	local pt = aimPointWorld
	if not aimUid or not pt or worldTouch then
		return
	end
	local to = pt - cam.CFrame.Position
	if to.Magnitude < 1e-3 then
		return
	end
	local td = to.Unit
	local eYaw = wrapRad(math.atan2(-td.X, -td.Z) - yawNow)
	local ePitch = math.asin(math.clamp(td.Y, -1, 1)) - math.asin(math.clamp(look.Y, -1, 1))
	local errDeg = math.deg(math.sqrt(eYaw * eYaw + ePitch * ePitch))
	local inDeg = math.deg(math.sqrt(dYaw * dYaw + dPitch * dPitch))
	local toward = 0
	if inDeg > 1e-4 and errDeg > 1e-4 then
		toward = (dYaw * eYaw + dPitch * ePitch) / (math.sqrt(dYaw * dYaw + dPitch * dPitch) * math.sqrt(eYaw * eYaw + ePitch * ePitch))
	end
	local coneDeg = TouchAssist.radius(lastKind, minSide()) / math.rad(1) / pxPerRad
	local friction, pullDeg = TouchAssist.camera(errDeg, inDeg, toward, coneDeg)
	if FxSettings.reduced() then
		pullDeg = 0
	end
	local pull = math.rad(pullDeg) * dt
	local errMag = math.sqrt(eYaw * eYaw + ePitch * ePitch)
	if errMag > 1e-6 then
		pull = math.min(pull, errMag)
	end
	local adjYaw = -(1 - friction) * dYaw + (if errMag > 1e-6 then eYaw / errMag * pull else 0)
	local adjPitch = -(1 - friction) * dPitch + (if errMag > 1e-6 then ePitch / errMag * pull else 0)
	if math.abs(adjYaw) < 1e-6 and math.abs(adjPitch) < 1e-6 then
		return
	end
	local newPitch = math.asin(math.clamp(look.Y, -1, 1)) + adjPitch
	if math.abs(newPitch) > math.rad(AimMath.MAX_PITCH_DEG) then
		adjPitch = 0
	end
	local f = cam.Focus.Position
	local rotated = CFrame.new(f) * CFrame.Angles(0, adjYaw, 0) * CFrame.new(-f) * cam.CFrame
	rotated = CFrame.new(f) * CFrame.fromAxisAngle(rotated.RightVector, adjPitch) * CFrame.new(-f) * rotated
	cam.CFrame = rotated
	camPrevLook = cam.CFrame.LookVector
end

local function onRender(dt: number)
	-- pass 9 feel, also while menus hold the blaster: the crit FOV punch and the tame spins and stamp
	CritFov.step()
	TameMoment.step()
	if not enabled then
		updateReticle()
		return
	end
	-- the engine's own button state and the touch object's state beat our flags
	if mouseHeld and not HeldGuard.mouseStillHeld(mouseHeld, UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) then
		mouseHeld = false
	end
	local wt = worldTouch
	if wt and HeldGuard.stateFinished(wt.UserInputState.Name) then
		worldTouch = nil
	end
	if HeldGuard.touchIdleExpired(worldTouch ~= nil, lastInputAt, os.clock()) then
		releaseAll(HeldGuard.Reasons.Idle)
	end
	for input in pendingTouches do
		if HeldGuard.stateFinished(input.UserInputState.Name) then
			pendingTouches[input] = nil
		end
	end
	updateAim(dt)
	-- touch and gamepad: raise the camera's look target while something flies overhead, so looking up keeps the
	-- camera above the ground instead of swinging it under the island
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local want = if airborneNear and (lastKind == "Touch" or lastKind == "Gamepad") then AimMath.LIFT_STUDS else 0
		camLift += (want - camLift) * math.min(1, dt * 4)
		if math.abs(camLift - hum.CameraOffset.Y) > 0.01 then
			hum.CameraOffset = Vector3.new(hum.CameraOffset.X, camLift, hum.CameraOffset.Z)
		end
	end
	local firing = wantsToFire() and alive()
	if firing then
		local now = os.clock()
		if now >= nextFireAt then
			nextFireAt = now + AimAssist.fireInterval(fireRateNow())
			fire(nil)
		end
	end
	updateReticle()
end

-------------------------------------------------------------------------------- input
local function onInputBegan(input: InputObject, processed: boolean)
	lastInputAt = os.clock()
	local t = input.UserInputType
	if t == Enum.UserInputType.Touch then
		lastKind = "Touch"
	elseif (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Keyboard) and UserInputService.MouseEnabled then
		lastKind = "Mouse" -- phones can report emulated mouse events: only a real mouse switches modes
	elseif string.sub(t.Name, 1, 7) == "Gamepad" then
		lastKind = "Gamepad"
	end
	if processed then
		-- a GUI took this press (a button, a panel, the jump pad, the fire button): any world hold is over,
		-- its release may not reach us. The fire button tracks its own hold.
		if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and HeldGuard.pressClearsHold(processed) then
			mouseHeld, worldTouch = false, nil
		end
		return
	end
	if not enabled then
		return
	end
	if t == Enum.UserInputType.MouseButton1 then
		mouseHeld = true
	elseif t == Enum.UserInputType.Touch then
		local pos = touchPos(input)
		-- a press that starts on a creature paints it; anything else may be a camera drag or a tap
		gatherCandidates()
		local onCreature = pickAt(pos, AIM.touchStartRadiusFrac * minSide(), nil) ~= nil
		if onCreature and not worldTouch then
			worldTouch = input
			worldTouchPos = pos
		else
			pendingTouches[input] = { t0 = os.clock(), start = pos, pos = pos, moved = 0 }
		end
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		padHeld = true
	end
end

local function onInputChanged(input: InputObject, _processed: boolean)
	lastInputAt = os.clock()
	if input.UserInputType == Enum.UserInputType.MouseMovement and lastKind ~= "Mouse" and UserInputService.MouseEnabled and not worldTouch then
		lastKind = "Mouse"
	end
	if input == worldTouch then
		worldTouchPos = touchPos(input)
	else
		local p = pendingTouches[input]
		if p then
			p.pos = touchPos(input)
			p.moved = math.max(p.moved, (p.pos - p.start).Magnitude)
		end
	end
end

local function onInputEnded(input: InputObject, _processed: boolean)
	lastInputAt = os.clock()
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 then
		mouseHeld = false
	elseif input == worldTouch then
		worldTouch = nil
	elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
		padHeld = false
	else
		local p = pendingTouches[input]
		if p then
			pendingTouches[input] = nil
			local kind = AimAssist.classifyTouch(false, os.clock() - p.t0, p.moved, AIM.tapMaxSeconds, AIM.tapMaxMovePx)
			if kind == "Tap" and enabled and alive() and os.clock() >= nextFireAt then
				nextFireAt = os.clock() + AimAssist.fireInterval(fireRateNow())
				gatherCandidates()
				fire(p.pos)
			end
		end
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
	-- pass 9: a team tame gets the TEAM TAME stamp and the first tame of a species the NEW SPECIES stamp, after any
	-- reveal cinematic (they queue one behind the other)
	local team = if type(result.teamUserIds) == "table" and #result.teamUserIds > 0 then result.teamUserIds else nil
	if result.isNewToIndex == true or team then
		task.spawn(function()
			local waited = 0
			task.wait(0.15)
			while cin and type(cin.isPlaying) == "function" and cin.isPlaying() and waited < 15 do
				waited += task.wait(0.25)
			end
			if team then
				TameMoment.teamTame(team)
			end
			if result.isNewToIndex == true then
				TameMoment.newSpecies()
			end
		end)
	end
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
	updateReticle()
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
	Effects.setTargetResolver(aimPointOf)
	PoseSmoother.start()
	HoldPose.start() -- pass 9: right arm raised forward while a blaster is held (every character)
	FirstPersonBlaster.start() -- QA pass 9: the held blaster stays visible in first person
	RingPulse.start()
	FlockFx.start()
	CreatureFx.start()
	SkyTakeover.start()
	CreatureHit.setColourResolver(paintColourOf)
	CreatureHit.start()
	BubbleFx.start()
	Reticle.start()
	HitNumbers.start()
	HealthRing.setColourResolver(paintColourOf)
	HealthRing.start()
	CameraBounce.start()
	ComboMeter.start()
	CombatLink.start(onShotResult, onPetShot)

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
	RunService:BindToRenderStep("SplatAimAssistCam", Enum.RenderPriority.Camera.Value + 2, camStep)
	RunService.RenderStepped:Connect(onRender)

	Net.onEvent("TameResult", onTameResult)
	Net.onEvent("ComboState", function(combo: number, coins: number, banked: number, window: number)
		ComboMeter.onState(combo, coins, banked, window)
	end)
	Net.onEvent("ShotFx", function(shooterUserId: number, origin: Vector3, hitPos: Vector3, colour: number, hit: boolean)
		if shooterUserId ~= player.UserId then
			Effects.shoot(origin, hitPos, colour, hit)
			if hit then
				Sfx.play("paintHit", hitPos, 0.5, 0.05)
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
			local uid = inst:GetAttribute(A.Uid)
			if type(uid) == "string" and uidModel[uid] == inst then
				-- keep the model a moment so a late ShotResult ("Tamed") can still place its number
				task.delay(3, function()
					if uidModel[uid] == inst then
						uidModel[uid] = nil
						ownShots[uid] = nil
						lastOwnShotAt[uid] = nil
					end
				end)
			end
		end
	end)
end

return BlasterController
