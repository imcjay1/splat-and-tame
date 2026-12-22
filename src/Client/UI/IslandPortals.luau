--!strict
-- Pass 11 island11: the island portals on the client (rules: Shared/Logic/IslandPortal, Lune-tested).
--   * Look: each summit and way-back portal (tag IslandPortal, built by BuildStages) gets its swirl in the destination
--     island's colours, swirl particles and a light, a wordless board over the arch (the island's picture and its coin
--     price, or the picture and a tick once open), and the beacon (a tall gold beam while shut, a thin thread once
--     open) so a player can see from anywhere on the island where the way on is.
--   * Buy: walking up to a shut portal docks the PortalPanel card (UI/WalkUp: opens within R, closes past R + 6). The
--     hub's island arches (IslandGate) sell their island the same way. Buy sends UnlockStage for the island's stage 1.
--   * The unlock sequence (IslandPortal.SEQUENCE): riser, the swirl spins up in the new colours, light burst and
--     particle explosion, camera punch and the Jackpot stinger, a whoosh and a colour wash, TravelToStage, then an
--     arrival burst round the player at the new island and the Reveal stinger. The centre stays free (Present.hold)
--     until the player has landed, so the unlock summary's island tile opens on the new island, not over the portal.
--   * Open portals carry the player both ways when they walk in (a short hop: whoosh, wash, travel, arrival burst).
-- A 0.15 s task loop (no per-frame handler); every effect is a tween, a particle Emit or a Beam. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local FeatureGateClient = require(script.Parent.FeatureGateClient)
local Format = require(script.Parent.Format)
local Motion = require(script.Parent.Motion)
local PortalPanel = require(script.Parent.PortalPanel)
local Present = require(script.Parent.Present)
local StageActions = require(script.Parent.StageActions)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)
local WalkUp = require(script.Parent.WalkUp)
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Paint = require(Onboarding:WaitForChild("Paint"))
local IslandPortal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("IslandPortal")) :: any

local IslandPortals = {}

local Config = Deps.Config
local World = Deps.World
local player = Players.LocalPlayer
local TICK = 0.15
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local GOLD = Color3.fromRGB(255, 196, 60)

type Portal = {
	key: string,
	inst: BasePart,
	to: string,
	back: boolean,
	hub: boolean,
	model: Instance?,
	swirl: BasePart?,
	beam: Beam?,
	emitter: ParticleEmitter?,
	burst: ParticleEmitter?,
	light: PointLight?,
	board: BillboardGui?,
	boardIcon: GuiObject?,
	boardText: TextLabel?,
	boardCoin: GuiObject?,
	shown: string?, -- the look last applied ("open" | "shut"), so a still state writes nothing
	beaconShown: string?,
	boardKey: string?,
}

local portals: { [Instance]: Portal } = {}
local walk = WalkUp.new()
local lastHop = -math.huge
local busy = false
local started = false

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function islandOf(stageId: string): any
	local isl = IslandPortal.split(stageId)
	return if isl then Config.IslandById[isl] else nil
end

local function tintOf(stageId: string): Color3
	local isl = islandOf(stageId)
	return if isl and isl.palette and isl.palette[1] then rgb(isl.palette[1]) else GOLD
end

local function islandIcon(stageId: string): string
	local isl = IslandPortal.split(stageId)
	return if isl then "island_" .. string.lower(isl) else "island"
end

local function islandName(stageId: string): string?
	local isl = IslandPortal.split(stageId)
	local def = if isl then Config.IslandById[isl] else nil
	return if def then def.displayName else nil
end

local function root(): BasePart?
	local char = player.Character
	local r = if char then char:FindFirstChild("HumanoidRootPart") else nil
	return if r and r:IsA("BasePart") then r else nil
end

------------------------------------------------------------------------ state

local CTX = { creatures = Config.Creatures, rarityById = Config.RarityById }

-- The portal's state and the gate view behind it (needs for the card).
local function stateOf(p: Portal): (string, any?, number)
	local st = ClientState.get()
	local stage = Config.StageById[p.to]
	if not st or not stage then
		return "far", nil, 0
	end
	local prev = Config.Stages[stage.order - 1]
	local coins = ClientState.coinsNow()
	local gv = Deps.StageModel.gateView(st, stage, coins, CTX)
	local othersOk = gv.othersOk
	for _, r in stage.gate do
		if r.kind == "PlayerLevel" and (st.level or 1) < (r.level or 0) then
			othersOk = false
		end
	end
	local cost = IslandPortal.coinCost(stage)
	local s = IslandPortal.state({
		targetUnlocked = st.stages ~= nil and st.stages[p.to] == true,
		previousUnlocked = prev == nil or (st.stages ~= nil and st.stages[prev.id] == true),
		requirementsMet = othersOk,
		coins = coins,
		cost = cost,
	})
	return s, gv, cost
end

local function needsOf(p: Portal, gv: any): { PortalPanel.Need }
	local out: { PortalPanel.Need } = {}
	local st = ClientState.get()
	local stage = Config.StageById[p.to]
	for _, r in (if stage then stage.gate else {}) do
		if r.kind == "PlayerLevel" and st and (st.level or 1) < (r.level or 0) then
			table.insert(out, { icon = "level_up", text = tostring(r.level) })
		end
	end
	for _, req in (if gv then gv.reqs else {}) do
		if not req.ok and req.kind ~= "Coins" then
			local icon = if req.kind == "IndexSpecies" then "index" elseif req.kind == "Tames" then "tame"
				elseif req.kind == "Rebirths" then "rebirth" else "upgrade"
			table.insert(out, { icon = icon, text = tostring(req.have) .. "/" .. tostring(req.need) })
		end
	end
	return out
end

------------------------------------------------------------------------ look

local function boardFor(p: Portal)
	if p.board or p.hub then
		return
	end
	local key = p.model and p.model:FindFirstChild("Keystone")
	local adornee = if key and key:IsA("BasePart") then key else p.inst
	local g = Ui.make("BillboardGui", {
		Name = "PortalBoard", Adornee = adornee, Size = UDim2.new(9, 0, 3.6, 0), StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0),
		LightInfluence = 0, MaxDistance = 260, AlwaysOnTop = false, ResetOnSpawn = false,
	}, player:WaitForChild("PlayerGui"))
	local plate = Paint.block(g, { name = "Plate", ramp = "plate", size = UDim2.fromScale(1, 1), radius = 12, bevel = false })
	local icon = Paint.icon(plate.face, islandIcon(p.to), 64, 4)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Size = UDim2.fromScale(0.34, 0.86)
	icon.Position = UDim2.fromScale(0.03, 0.5)
	local coin = Paint.icon(plate.face, "coin", 40, 4)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Size = UDim2.fromScale(0.16, 0.5)
	coin.Position = UDim2.fromScale(0.39, 0.5)
	local text = Paint.text(plate.face, { text = "", token = "heading", onColour = true, scaled = true, size = UDim2.fromScale(0.42, 0.62),
		position = UDim2.fromScale(0.56, 0.19), zindex = 4 })
	p.board, p.boardIcon, p.boardText, p.boardCoin = g, icon, text, coin
end

local function fxFor(p: Portal)
	if p.hub or p.emitter then
		return
	end
	local m = p.inst.Parent
	p.model = m
	local swirl = m and m:FindFirstChild("Swirl")
	if not (swirl and swirl:IsA("BasePart")) then
		return -- an old build without the arch: the board and the card still work
	end
	p.swirl = swirl
	local key = m and m:FindFirstChild("Keystone")
	local beam = key and key:FindFirstChild("Beacon")
	p.beam = if beam and beam:IsA("Beam") then beam else nil
	-- QA4: make the beacon world-vertical whatever the build (old builds stored a tilted top end: a diagonal streak)
	if p.beam and key and key:IsA("BasePart") then
		local b = p.beam :: Beam
		local e0, e1 = IslandPortal.beaconEnds(key.Position.X, key.Position.Y, key.Position.Z)
		if b.Attachment0 then
			b.Attachment0.WorldPosition = Vector3.new(e0[1], e0[2], e0[3])
		end
		if b.Attachment1 then
			b.Attachment1.WorldPosition = Vector3.new(e1[1], e1[2], e1[3])
		end
		local kps = {}
		for _, k in IslandPortal.BEACON.transparency do
			table.insert(kps, NumberSequenceKeypoint.new(k[1], k[2]))
		end
		b.Transparency = NumberSequence.new(kps)
		b.Brightness = IslandPortal.BEACON.brightness
		b.FaceCamera = true
	end
	local tint = tintOf(p.to)
	p.emitter = Ui.make("ParticleEmitter", {
		Name = "PortalSwirl", Texture = SPARKLE, Color = ColorSequence.new(tint, Color3.new(1, 1, 1)), LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.4), Rate = 14, Speed = NumberRange.new(1, 3), RotSpeed = NumberRange.new(-180, 180),
		SpreadAngle = Vector2.new(180, 180), EmissionDirection = Enum.NormalId.Front,
	}, swirl)
	p.burst = Ui.make("ParticleEmitter", {
		Name = "PortalBurst", Texture = SPARKLE, Color = ColorSequence.new(GOLD, tint), LightEmission = 1, Enabled = false,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.9, 1.6), Speed = NumberRange.new(18, 40), SpreadAngle = Vector2.new(180, 180),
		Drag = 3, RotSpeed = NumberRange.new(-360, 360),
	}, swirl)
	p.light = Ui.make("PointLight", { Name = "PortalLight", Color = tint, Range = 16, Brightness = 1.2, Shadows = false }, swirl)
end

local function applyLook(p: Portal, state: string, cost: number)
	local featureOpen = FeatureGateClient.isUnlocked(IslandPortal.FEATURE)
	local look = if state == "open" then "open" else "shut"
	if p.swirl and p.shown ~= look then
		p.shown = look
		local tint = tintOf(p.to)
		local swirl = p.swirl :: BasePart
		swirl.Color = if look == "open" then tint else tint:Lerp(Color3.fromRGB(70, 70, 90), 0.55)
		swirl.Transparency = if look == "open" then 0.25 else 0.55
		if p.emitter then
			p.emitter.Rate = if look == "open" then 26 else 8
		end
		if p.light then
			p.light.Brightness = if look == "open" then 2 else 0.6
		end
	end
	local beacon = IslandPortal.beacon(state, p.back, featureOpen)
	if p.beam and p.beaconShown ~= beacon then
		p.beaconShown = beacon
		local b = p.beam :: Beam
		b.Enabled = beacon ~= nil
		local W = IslandPortal.BEACON.width
		if beacon == "beacon" then
			b.Width0, b.Width1 = W.beacon[1], W.beacon[2]
			b.Color = ColorSequence.new(GOLD)
		elseif beacon == "thread" then
			b.Width0, b.Width1 = W.thread[1], W.thread[2]
			b.Color = ColorSequence.new(tintOf(p.to))
		end
	end
	-- the board: absent until the feature (a player still on stage 3 never sees a price for the next island)
	if p.board then
		local g = p.board :: BillboardGui
		g.Enabled = featureOpen or state == "open"
		local key = state .. ":" .. tostring(cost)
		if p.boardKey ~= key then
			p.boardKey = key
			local open = state == "open"
			if p.boardCoin then
				(p.boardCoin :: GuiObject).Visible = not open
			end
			if p.boardText then
				(p.boardText :: TextLabel).Text = if open then "" else Format.coins(cost)
			end
			if open and p.boardIcon then
				(p.boardIcon :: GuiObject).Position = UDim2.fromScale(0.33, 0.5)
			elseif p.boardIcon then
				(p.boardIcon :: GuiObject).Position = UDim2.fromScale(0.03, 0.5)
			end
		end
	end
end

------------------------------------------------------------------------ effects

local function cameraPunch(strength: number)
	local cam = Workspace.CurrentCamera
	if not cam or Motion.isReduced() then
		return
	end
	local base = cam.FieldOfView
	local tIn = TweenService:Create(cam, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = base - 8 * strength })
	tIn:Play()
	tIn.Completed:Once(function()
		TweenService:Create(cam, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { FieldOfView = base }):Play()
	end)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		task.spawn(function()
			for i = 1, 6 do
				local a = (7 - i) / 6 * 0.6 * strength
				hum.CameraOffset = Vector3.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
				task.wait(0.04)
			end
			hum.CameraOffset = Vector3.zero
		end)
	end
end

-- A one-shot burst at a world point (the arrival): a ring of sparkles and a flash of light, cleaned up after.
local function burstAt(pos: Vector3, colour: Color3, count: number)
	local host = Instance.new("Part")
	host.Name = "PortalArrival"
	host.Anchored, host.CanCollide, host.CanQuery, host.CanTouch = true, false, false, false
	host.Transparency = 1
	host.Size = Vector3.new(6, 0.2, 6)
	host.CFrame = CFrame.new(pos)
	host.Parent = Workspace
	local e = Ui.make("ParticleEmitter", {
		Texture = SPARKLE, Color = ColorSequence.new(GOLD, colour), LightEmission = 1, Enabled = false,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.3), Speed = NumberRange.new(10, 26), SpreadAngle = Vector2.new(25, 180),
		EmissionDirection = Enum.NormalId.Top, Drag = 2.5, Acceleration = Vector3.new(0, -12, 0),
	}, host)
	local light = Ui.make("PointLight", { Color = colour, Range = 22, Brightness = 6, Shadows = false }, host)
	e:Emit(if Motion.isLowEffects() then math.floor(count / 2) else count)
	TweenService:Create(light, TweenInfo.new(0.9), { Brightness = 0 }):Play()
	task.delay(2, function()
		host:Destroy()
	end)
end

local function travel(to: string): boolean
	local ok = false
	local res = Deps.Net.invoke("TravelToStage", to)
	if type(res) == "table" and res.ok then
		ok = true
	else
		-- not carried: say why (the travel map's toast for the same reply)
		Toasts.show((Copy.travelCodeToKey :: any)[if type(res) == "table" then res.code else ""] or "TravelBusy")
	end
	return ok
end

local function arrive(colour: Color3, big: boolean)
	task.wait(0.15) -- the server's move replicates
	local r = root()
	if r then
		burstAt(r.Position - Vector3.new(0, 2.6, 0), colour, if big then 90 else 40)
	end
	Audio.play(if big then "Reveal" else "impact", if big then 1 else 0.6)
	if big then
		cameraPunch(0.7)
	end
end

-- The premium unlock: the player bought the next island at its portal.
local function unlockSequence(p: Portal)
	busy = true
	local S = IslandPortal.SEQUENCE
	local tint = tintOf(p.to)
	local held = false
	task.spawn(function()
		Present.hold("islandPortal") -- the unlock summary waits for the landing
		held = true
	end)
	local t0 = os.clock()
	local function at(t: number)
		local left = t - (os.clock() - t0)
		if left > 0 then
			task.wait(left)
		end
	end
	-- ignite
	Audio.play("riser", 1)
	p.shown = nil
	if p.swirl then
		local swirl = p.swirl :: BasePart
		TweenService:Create(swirl, TweenInfo.new(S.burst - S.ignite, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Color = tint, Transparency = 0.05 }):Play()
	end
	if p.emitter then
		p.emitter.Rate = 120
		p.emitter.Speed = NumberRange.new(4, 10)
	end
	if p.light then
		TweenService:Create(p.light, TweenInfo.new(S.burst - S.ignite), { Brightness = 4, Range = 26 }):Play()
	end
	if p.beam then
		local b = p.beam :: Beam
		b.Enabled = true
		b.Color = ColorSequence.new(GOLD, tint)
		b.Width0, b.Width1 = IslandPortal.BEACON.width.burst[1], IslandPortal.BEACON.width.burst[2]
	end
	-- burst
	at(S.burst)
	Audio.play("Jackpot", 1)
	if p.burst then
		(p.burst :: ParticleEmitter):Emit(if Motion.isLowEffects() then 60 else 140)
	end
	if p.light then
		p.light.Brightness = 10
		TweenService:Create(p.light, TweenInfo.new(0.8), { Brightness = 3 }):Play()
	end
	cameraPunch(1)
	local isl = islandOf(p.to)
	local hex = if isl and isl.palette then isl.palette[1] else 0xFFC43C
	Motion.flash(hex, 0.35, 0.5)
	-- travel
	at(S.travel)
	Audio.play("gliderWhoosh", 0.9)
	Motion.flash(hex, 0.8, 0.6)
	local ok = travel(p.to)
	at(S.arrive)
	if ok then
		lastHop = os.clock()
		arrive(tint, true)
	end
	if p.emitter then
		p.emitter.Speed = NumberRange.new(1, 3)
	end
	p.shown, p.beaconShown = nil, nil
	at(S.done)
	task.spawn(function()
		while not held do
			task.wait(0.1)
		end
		Present.release("islandPortal")
	end)
	busy = false
end

-- Walking into an open portal: the short hop.
local function hop(p: Portal)
	busy = true
	lastHop = os.clock()
	local H = IslandPortal.HOP
	local tint = tintOf(p.to)
	Audio.play("gliderWhoosh", 0.7)
	if p.burst then
		(p.burst :: ParticleEmitter):Emit(if Motion.isLowEffects() then 20 else 45)
	end
	local isl = islandOf(p.to)
	Motion.flash(if isl and isl.palette then isl.palette[1] else 0xFFC43C, 0.7, 0.45)
	task.wait(H.travel)
	local ok = travel(p.to)
	task.wait(math.max(0, H.arrive - H.travel))
	if ok then
		lastHop = os.clock()
		arrive(tint, false)
	end
	busy = false
end

local function buy(p: Portal)
	WalkUp.touch(walk, os.clock())
	if busy then
		return
	end
	busy = true
	local res = Deps.Net.invoke("UnlockStage", p.to)
	busy = false
	if type(res) == "table" and res.ok then
		PortalPanel.hide()
		task.spawn(unlockSequence, p)
	else
		PortalPanel.deny()
		StageActions.unlockResult(p.to, res) -- the toast that says what is short
	end
end

------------------------------------------------------------------------ discovery and the loop

local function add(inst: Instance, hub: boolean)
	if portals[inst] or not inst:IsA("BasePart") then
		return
	end
	local to: string?
	local back = false
	if hub then
		local isl = inst:GetAttribute("IslandId")
		if type(isl) ~= "string" or isl == "Home" or IslandPortal.islandIndex(isl) == nil or isl == IslandPortal.ISLAND_ORDER[1] then
			return -- Puffmeadow's arch is the bridge, Home is home
		end
		to = isl .. "_01"
	else
		local v = inst:GetAttribute("To")
		to = if type(v) == "string" then v else nil
		back = inst:GetAttribute("Back") == true
	end
	if not to or not Config.StageById[to] then
		return
	end
	local p: Portal = { key = (if hub then "hub:" else "portal:") .. inst:GetFullName(), inst = inst, to = to, back = back, hub = hub }
	portals[inst] = p
	fxFor(p)
	boardFor(p)
	inst.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			local q = portals[inst]
			if q and q.board then
				q.board:Destroy()
			end
			portals[inst] = nil
			PortalPanel.hide(p.key)
		end
	end)
end

local function step()
	local r = root()
	if not r then
		return
	end
	local pos = r.Position
	local featureOpen = FeatureGateClient.isUnlocked(IslandPortal.FEATURE)
	local targets: { [string]: { d: number, r: number } } = {}
	local byKey: { [string]: Portal } = {}
	for _, p in portals do
		local inst = p.inst
		if inst.Parent then
			local state, gv, cost = stateOf(p)
			applyLook(p, state, cost)
			local d = (inst.Position - pos).Magnitude
			byKey[p.key] = p
			if IslandPortal.cardEligible(state, featureOpen) then
				targets[p.key] = { d = d, r = IslandPortal.NEAR }
			end
			-- the hub arches carry the player themselves (World/Travel, on touch)
			if not p.hub and not busy then
				local flat = Vector3.new(inst.Position.X - pos.X, 0, inst.Position.Z - pos.Z).Magnitude
				local dy = pos.Y - inst.Position.Y
				if IslandPortal.shouldHop(state, flat, dy, os.clock(), lastHop, busy) then
					task.spawn(hop, p)
				end
			end
			if PortalPanel.currentKey() == p.key then
				if gv then
					PortalPanel.refresh()
				end
			end
		end
	end
	local showing = PortalPanel.currentKey() ~= nil
	local act = WalkUp.step(walk, os.clock(), targets, showing or walk.current == nil, busy)
	if act then
		if act.kind == "close" then
			PortalPanel.hide(act.key)
		else
			local p = byKey[act.key]
			if p then
				local pp = p
				PortalPanel.show({
					key = pp.key,
					view = function(): PortalPanel.View
						local state, gv, cost = stateOf(pp)
						return {
							name = islandName(pp.to), islandIcon = islandIcon(pp.to), needs = needsOf(pp, gv), price = Format.coins(cost),
							canBuy = state == "buy", canAfford = ClientState.coinsNow() >= cost,
						}
					end,
					buy = function()
						task.spawn(buy, pp)
					end,
				})
			end
		end
	end
end

-- The summit portal that sells `stageId` (an island's stage 1), for the goal guidance: the next gate's own arch is on
-- the next island, out of reach, so the beam points here instead. nil when none is built.
function IslandPortals.portalFor(stageId: string): Instance?
	if not IslandPortal.isIslandGate(stageId) then
		return nil
	end
	for _, inst in CollectionService:GetTagged(World.Tags.IslandPortal or "IslandPortal") do
		if inst:GetAttribute("To") == stageId then
			return inst
		end
	end
	return nil
end

-- The guidance beam's look for that portal ("bright" | "dim" | nil): bright once one tap buys it.
function IslandPortals.guideStyle(stageId: string): string?
	for _, p in portals do
		if p.to == stageId and not p.hub then
			local state = stateOf(p)
			return IslandPortal.guideStyle(state)
		end
	end
	return nil
end

function IslandPortals.init()
	if started then
		return
	end
	started = true
	local tagP = World.Tags.IslandPortal or "IslandPortal"
	for _, inst in CollectionService:GetTagged(tagP) do
		add(inst, false)
	end
	CollectionService:GetInstanceAddedSignal(tagP):Connect(function(inst)
		add(inst, false)
	end)
	for _, inst in CollectionService:GetTagged(World.Tags.IslandGate) do
		add(inst, true)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.IslandGate):Connect(function(inst)
		add(inst, true)
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(step)
			if not ok then
				warn("IslandPortals: " .. tostring(err))
			end
			task.wait(TICK)
		end
	end)
end

return IslandPortals
