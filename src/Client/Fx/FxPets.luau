--!strict
-- Pet effects: a subtle follow trail on equipped pets, the pet attack projectile and impact, the pet
-- level-up burst, and the fuse ceremony (orbs circle in and merge, a flash, the reveal).
-- Follower pets are the client clones Pets/PetController puts in Workspace.PenCreatures.LocalPets
-- (attributes PetClone, Rarity, Finish, PenUid "pet:<userId>:<slot>"); pass 4 also tags them FollowerPet.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)
local FxAura = require(script.Parent.FxAura)

local Cfg = FxKit.cfg
local player = Players.LocalPlayer

local FxPets = {}

---------------------------------------------------------------- follow trails
type Follow = { model: Model, stop: () -> () }
local follows: { [Model]: Follow } = {}
local trailCount = 0

-- Adds the subtle follow trail to a pet model. Returns a stop function (also runs when the model goes).
function FxPets.petTrail(model: Model, rarity: string?): () -> ()
	if follows[model] then
		return follows[model].stop
	end
	local centre = FxKit.centrePart(model)
	local cap = Cfg.caps.trails[FxKit.form()] or 6
	if not centre or trailCount >= cap then
		return function() end
	end
	local p = FxRarity.profile(Cfg, rarity)
	local ext = FxKit.extent(model)
	local half = math.max(0.3, math.min(ext.X, ext.Y) * Cfg.pet.trailWidth * 0.5)
	local a0 = Instance.new("Attachment")
	a0.Name = "FxFollowA"
	a0.Position = Vector3.new(0, half, 0)
	a0.Parent = centre
	local a1 = Instance.new("Attachment")
	a1.Name = "FxFollowB"
	a1.Position = Vector3.new(0, -half, 0)
	a1.Parent = centre
	local tr = Instance.new("Trail")
	tr.Name = "FxFollowTrail"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.FaceCamera = true
	tr.Lifetime = Cfg.pet.trailLife
	tr.MinLength = 0.2
	tr.LightEmission = 0.4
	tr.Color = if p.prism then FxKit.prism else ColorSequence.new(FxKit.c3(p.colours[2]), FxKit.c3(p.colours[1]))
	tr.Transparency = FxKit.seq(Cfg.pet.trailAlpha, 1)
	tr.WidthScale = FxKit.seq(1, 0)
	tr.Parent = centre
	trailCount += 1
	local stopped = false
	local function stop()
		if stopped then
			return
		end
		stopped = true
		trailCount = math.max(0, trailCount - 1)
		follows[model] = nil
		a0:Destroy()
		a1:Destroy()
		tr:Destroy()
	end
	follows[model] = { model = model, stop = stop }
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			stop()
		end
	end)
	return stop
end

local function isMine(model: Model): boolean
	local key = model:GetAttribute("PenUid")
	return type(key) == "string" and string.sub(key, 1, #("pet:" .. player.UserId .. ":")) == "pet:" .. player.UserId .. ":"
end

---------------------------------------------------------------- star pips
-- Fusion stars as small gold pips over a pet: from its Star (or PetStar) attribute, else from the owner's
-- EquippedPets entry for its slot. Rebuilt only when the count changes.
local function slotOf(model: Model): (number?, number?)
	local key = model:GetAttribute("PenUid")
	if type(key) ~= "string" then
		return nil, nil
	end
	local uid, slot = string.match(key, "^pet:(%d+):(%d+)$")
	return tonumber(uid), tonumber(slot)
end

local function starsOf(model: Model): number
	local S = Cfg.stars
	local raw = model:GetAttribute("Star")
	if raw == nil then
		raw = model:GetAttribute("PetStar")
	end
	if raw ~= nil then
		return FxRarity.starCount(raw, S.max)
	end
	local userId, slot = slotOf(model)
	local owner = if userId then Players:GetPlayerByUserId(userId) else nil
	if owner and slot then
		local e = FxRarity.parseEquipped(owner:GetAttribute("EquippedPets"))[slot]
		if e then
			return FxRarity.starCount(e.star, S.max)
		end
	end
	return 0
end

function FxPets.setStars(model: Model, count: number)
	local S = Cfg.stars
	local centre = FxKit.centrePart(model)
	if not centre then
		return
	end
	local old = centre:FindFirstChild("FxStarPips")
	local n = math.clamp(count, 0, S.max)
	if old and old:GetAttribute("Count") == n then
		return
	end
	if old then
		old:Destroy()
	end
	if n <= 0 then
		return
	end
	local ext = FxKit.extent(model)
	local g = Instance.new("BillboardGui")
	g.Name = "FxStarPips"
	g:SetAttribute("Count", n)
	g.LightInfluence = 0
	g.MaxDistance = S.maxDistance
	g.Size = UDim2.fromScale(n * S.pip + (n - 1) * S.gap, S.pip)
	g.StudsOffsetWorldSpace = Vector3.new(0, ext.Y * 0.5 + S.above, 0)
	g.Parent = centre
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(S.gap / (n * S.pip + (n - 1) * S.gap), 0)
	list.Parent = g
	for i = 1, n do
		local img = Instance.new("ImageLabel")
		img.Name = "Pip" .. i
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(S.pip / (n * S.pip + (n - 1) * S.gap), 1)
		img.Image = FxKit.texture("sparkle_4pt")
		img.ImageColor3 = FxKit.c3(S.colour)
		img.LayoutOrder = i
		img.Parent = g
	end
end

local function watchStars(model: Model)
	local function read()
		FxPets.setStars(model, starsOf(model))
	end
	read()
	model:GetAttributeChangedSignal("Star"):Connect(read)
	model:GetAttributeChangedSignal("PetStar"):Connect(read)
	local userId = slotOf(model)
	local owner = if userId then Players:GetPlayerByUserId(userId) else nil
	if owner then
		local conn = owner:GetAttributeChangedSignal("EquippedPets"):Connect(read)
		model.AncestryChanged:Connect(function()
			if not model.Parent then
				conn:Disconnect()
			end
		end)
	end
end

local seen: { [Model]: boolean } = {}

local function onPetModel(inst: Instance)
	if not inst:IsA("Model") or seen[inst :: Model] then
		return
	end
	local model = inst :: Model
	seen[model] = true
	model.AncestryChanged:Connect(function()
		if not model.Parent then
			seen[model] = nil
		end
	end)
	task.defer(function()
		if model:GetAttribute("PetClone") ~= true and not CollectionService:HasTag(model, "FollowerPet") then
			return
		end
		local mine = isMine(model)
		if mine or (Cfg.pet.othersTrails and not FxKit.low()) then
			local r = model:GetAttribute("Rarity")
			FxPets.petTrail(model, if type(r) == "string" then r else nil)
		end
		FxAura.watchFinish(model)
		watchStars(model)
	end)
end

-- Follower pet model for a player's slot ("pet:<userId>:<slot>"), or nil.
function FxPets.findPet(userId: number, slot: number?): Model?
	local pens = Workspace:FindFirstChild("PenCreatures")
	local box = pens and pens:FindFirstChild("LocalPets")
	if not box then
		return nil
	end
	local prefix = "pet:" .. userId .. ":"
	for _, m in box:GetChildren() do
		if m:IsA("Model") then
			local key = m:GetAttribute("PenUid")
			if type(key) == "string" and string.sub(key, 1, #prefix) == prefix then
				if not slot or key == prefix .. slot then
					return m
				end
			end
		end
	end
	return nil
end

-- Nearest follower pet of a player to a point (the pet that most likely fired).
local function nearestPet(userId: number, pos: Vector3): Model?
	local pens = Workspace:FindFirstChild("PenCreatures")
	local box = pens and pens:FindFirstChild("LocalPets")
	if not box then
		return nil
	end
	local prefix = "pet:" .. userId .. ":"
	local best, bestD = nil, math.huge
	for _, m in box:GetChildren() do
		if m:IsA("Model") then
			local key = m:GetAttribute("PenUid")
			if type(key) == "string" and string.sub(key, 1, #prefix) == prefix then
				local c = m.PrimaryPart or FxKit.centrePart(m)
				if c then
					local d = (c.Position - pos).Magnitude
					if d < bestD then
						best, bestD = m, d
					end
				end
			end
		end
	end
	return best
end

---------------------------------------------------------------- attack projectile
local function targetPos(target: any): Vector3?
	if typeof(target) == "Vector3" then
		return target
	elseif typeof(target) == "Instance" then
		if target:IsA("Model") then
			local c = target.PrimaryPart or FxKit.centrePart(target)
			return if c then c.Position else nil
		elseif target:IsA("BasePart") then
			return target.Position
		end
	end
	return nil
end

-- Fx.petShot(fromPos, target, rarity): a rarity-coloured orb with a trail flies to the target (a Model,
-- Part or Vector3, followed while it moves) and bursts on impact. Others' shots play at othersScale.
function FxPets.petShot(fromPos: Vector3, target: any, rarity: string?, opts: any?)
	local o = opts or {}
	local scale = o.scale or 1
	local p = FxRarity.profile(Cfg, rarity, scale)
	local main, light = FxKit.c3(p.colours[1]), FxKit.c3(p.colours[2])
	local to = targetPos(target)
	if not to then
		return
	end
	local orb = FxKit.orb(fromPos, Cfg.pet.shotSize + p.rank * 0.04, light, Color3.new(1, 1, 1), 0.3 + p.rank * 0.06,
		Cfg.pet.shotTrailLife + p.rank * 0.01, if p.rank >= 5 and scale >= 1 then 1 else 0)
	local pos = fromPos
	FxKit.every(function(dt, age)
		local goal = targetPos(target) or to :: Vector3
		local d = goal - pos
		local step = Cfg.pet.shotSpeed * dt
		if d.Magnitude <= step or age > 2 then
			FxKit.releaseOrb(orb)
			FxKit.burst(goal, { tex = "sparkle_4pt", size = { 0.6, 0 }, life = { 0.25, 0.45 }, speed = { 5, 11 }, drag = 3, light = 1 },
				Cfg.pet.impact[p.id] or 6, { priority = "reward", scale = scale, colour = if p.prism then FxKit.prism else { light, main } })
			FxKit.burst(goal, { tex = "glow_soft", size = { 1.6, 0 }, alpha = { 0.2, 1 }, life = { 0.18, 0.2 }, light = 1 }, 1,
				{ priority = "reward", colour = light })
			return false
		end
		pos += d.Unit * step
		orb.part.CFrame = CFrame.new(pos)
		return true
	end)
end

-- uid -> live creature, kept from the LiveCreature tag signals so a pet shot never scans every creature.
local byUid: { [string]: Model } = {}

local function trackCreature(inst: Instance)
	if inst:IsA("Model") then
		local uid = inst:GetAttribute("Uid")
		if type(uid) == "string" then
			byUid[uid] = inst
		end
	end
end

local petController: any = nil
local function shotFrom(ownerUserId: number, uid: string): (Vector3?, Model?)
	if petController == nil then
		local ok, mod = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Pets", 5):WaitForChild("PetController", 5)) :: any
		end)
		petController = if ok then mod else false
	end
	if petController and petController.shotFrom then
		return petController.shotFrom(ownerUserId, uid)
	end
	return nil, nil
end

-- Handler for Remotes.PetShotFx (via Net) (ownerUserId, fromPos, uid, drops). The server sends it to
-- everyone, so the cull happens here: beyond Config.Fx.pet.shotRange from the camera nothing is drawn, and
-- on phone (or Low effects) other players' shots are dropped while the budget is busy.
function FxPets.onPetShotFx(ownerUserId: number, fromPos: Vector3, uid: string, _drops: number)
	local cam = Workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - fromPos).Magnitude > Cfg.pet.shotRange then
		return
	end
	local mine = ownerUserId == player.UserId
	if not mine and (FxKit.low() or FxKit.form() == "phone") then
		local b = FxKit.budget
		if b:live() > b:cap() * Cfg.pet.phoneOthersBusy then
			return
		end
	end
	local target = byUid[uid]
	if not target or not target.Parent then
		byUid[uid] = nil
		return
	end
	-- 23 Dec: the pets are out at the animal, so the shot leaves from the pet, not from its place behind the owner
	local at, firing = shotFrom(ownerUserId, uid)
	local pet = firing or nearestPet(ownerUserId, fromPos)
	fromPos = at or fromPos
	local rarity = if pet then pet:GetAttribute("Rarity") else nil
	FxPets.petShot(fromPos, target, if type(rarity) == "string" then rarity else nil, { scale = if mine then 1 else Cfg.othersScale })
end

---------------------------------------------------------------- level-up
-- Fx.play("petLevelUp", { model?, pos?, rarity? }).
function FxPets.levelUp(opts: any)
	local model: Model? = if typeof(opts.model) == "Instance" and opts.model:IsA("Model") then opts.model else nil
	local pos: Vector3? = opts.pos
	if model then
		local c = FxKit.centrePart(model)
		pos = if c then c.Position else pos
	end
	if not pos then
		local root = FxKit.root(player)
		pos = if root then root.Position + Vector3.new(3, 1, 0) else nil
	end
	if not pos then
		return
	end
	local rarity = opts.rarity or (model and model:GetAttribute("Rarity"))
	local p = FxRarity.profile(Cfg, if type(rarity) == "string" then rarity else nil)
	local main, light = FxKit.c3(p.colours[1]), FxKit.c3(p.colours[2])
	local L = Cfg.pet.levelUp
	FxKit.burst(pos, { tex = "sparkle_4pt", size = { 0.6, 0 }, life = { L.life * 0.6, L.life }, speed = { 3, 7 }, spread = 35,
		accel = { 0, 6, 0 }, light = 1 }, L.sparkles, { priority = "reward", colour = { 0xFFE36B, p.colours[2] }, perParticle = true })
	FxKit.burst(pos, { tex = "glow_soft", size = { 3, 0 }, alpha = { 0.3, 1 }, life = { 0.35, 0.4 }, light = 1 }, 1,
		{ priority = "reward", colour = light })
	FxKit.ring(pos - Vector3.new(0, 1.2, 0), main, 1, L.ringSize, 0.55)
end

---------------------------------------------------------------- fuse ceremony
local function forgePos(near: Vector3): Vector3?
	for _, m in CollectionService:GetTagged("FusionForge") do
		local pos: Vector3? = nil
		if m:IsA("Model") then
			pos = m:GetPivot().Position
		elseif m:IsA("BasePart") then
			pos = m.Position
		end
		if pos and (pos - near).Magnitude <= Cfg.fuse.forgeRange then
			return pos + Vector3.new(0, 5, 0)
		end
	end
	return nil
end

-- Fx.play("fuse", { pos?, rarity?, action? = "Star" | "Shiny" | "Gold", onReveal? }): orbs circle in and
-- merge, a flash, then the reveal burst. One cinematic: plays at cinematic priority.
function FxPets.fuse(opts: any)
	local F = Cfg.fuse
	local root = FxKit.root(player)
	local pos: Vector3? = opts.pos
	if not pos and root then
		pos = forgePos(root.Position)
		if not pos then
			local cam = Workspace.CurrentCamera
			local look = if cam then cam.CFrame.LookVector else root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
			pos = root.Position + flat * F.distance + Vector3.new(0, 2, 0)
		end
	end
	if not pos then
		return
	end
	local centre = pos :: Vector3
	local p = FxRarity.profile(Cfg, opts.rarity)
	local actionHex = F.actionColours[opts.action or "Star"] or F.actionColours.Star
	local accent = FxKit.c3(actionHex)
	local light = FxKit.c3(p.colours[2])
	local orbsList: { FxKit.Orb } = {}
	local n = math.max(2, F.orbs)
	for i = 1, n do
		orbsList[i] = FxKit.orb(centre, F.orbSize, if i % 2 == 0 then accent else light, Color3.new(1, 1, 1), 0.8, 0.35, if i == 1 then 1.5 else 0)
	end
	-- charge-up particles drawn in while the orbs circle
	FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.5, 0.1 }, life = { 0.9, 1.2 }, speed = { F.radius * 1.2, F.radius * 1.5 },
		light = 1, inward = true, surface = true, shape = "Sphere" }, 30, { priority = "cinematic", radius = F.radius * 1.4,
		colour = { actionHex, p.colours[2] } })
	local revealed = false
	FxKit.every(function(_dt, age)
		local a = age / F.spinTime
		if a < 1 then
			for i, o in orbsList do
				local r, ang = FxRarity.swirl(a, i, n, F.turns)
				local bob = math.sin(age * 6 + i) * 0.4 * r
				o.part.CFrame = CFrame.new(centre + Vector3.new(math.cos(ang) * F.radius * r, bob, math.sin(ang) * F.radius * r))
				o.part.Size = Vector3.one * F.orbSize * (0.7 + 0.3 * r + 0.4 * a)
			end
			return true
		end
		if not revealed then
			revealed = true
			for _, o in orbsList do
				FxKit.releaseOrb(o)
			end
			-- flash
			FxKit.flash(centre, accent, F.flashLight, 30, 0.6)
			FxKit.burst(centre, { tex = "glow_soft", size = { 6, 0 }, alpha = { 0, 1 }, life = { F.flashTime + 0.15, F.flashTime + 0.2 },
				light = 1 }, 1, { priority = "cinematic", colour = 0xFFFFFF })
			FxKit.burst(centre, { tex = "sparkle_4pt", size = { 1, 0 }, life = { 0.5, 1 }, speed = { 10, 24 }, drag = 2.5, light = 1 },
				F.flashSparkles, { priority = "cinematic", colour = if opts.action == "Shiny" then FxKit.prism else { actionHex, 0xFFFFFF } })
			FxKit.ring(centre - Vector3.new(0, 2, 0), accent, 2, F.revealRing, 0.7)
			-- reveal shower a beat later
			task.delay(0.25, function()
				FxKit.burst(centre + Vector3.new(0, 4, 0), { tex = "sparkle_4pt", size = { 0.7, 0 }, life = { 1, 1.6 }, speed = { 2, 6 },
					accel = { 0, -6, 0 }, light = 1 }, F.revealSparkles, { priority = "cinematic",
					colour = if p.prism or opts.action == "Shiny" then FxKit.prism else { p.colours[2], actionHex } })
				FxKit.ring(centre - Vector3.new(0, 2, 0), light, 2, F.revealRing * 0.7, 0.9)
				if type(opts.onReveal) == "function" then
					task.spawn(opts.onReveal, centre)
				end
			end)
		end
		return false
	end)
end

function FxPets.start()
	for _, inst in CollectionService:GetTagged("LiveCreature") do
		trackCreature(inst)
	end
	CollectionService:GetInstanceAddedSignal("LiveCreature"):Connect(trackCreature)
	CollectionService:GetInstanceRemovedSignal("LiveCreature"):Connect(function(inst)
		if inst:IsA("Model") then
			local uid = inst:GetAttribute("Uid")
			if type(uid) == "string" and byUid[uid] == inst then
				byUid[uid] = nil
			end
		end
	end)
	-- LocalPets sits in Workspace.PenCreatures, or straight in Workspace when that folder is missing
	local function watchBox(box: Instance)
		if box.Name ~= "LocalPets" then
			return
		end
		for _, m in box:GetChildren() do
			onPetModel(m)
		end
		box.ChildAdded:Connect(onPetModel)
	end
	for _, c in Workspace:GetChildren() do
		watchBox(c)
	end
	Workspace.ChildAdded:Connect(watchBox)
	local pens = Workspace:WaitForChild("PenCreatures", 60)
	if pens then
		for _, c in pens:GetChildren() do
			watchBox(c)
		end
		pens.ChildAdded:Connect(watchBox)
	end
	-- pen display copies with fusion stars get pips too
	if pens then
		local function penModel(m: Instance)
			if m:IsA("Model") and (m:GetAttribute("Star") ~= nil or m:GetAttribute("PetStar") ~= nil) then
				watchStars(m)
			end
		end
		local function penFolder(f: Instance)
			if f:IsA("Folder") then
				for _, m in f:GetChildren() do
					penModel(m)
				end
				f.ChildAdded:Connect(function(m)
					task.defer(penModel, m)
				end)
			end
		end
		for _, f in pens:GetChildren() do
			penFolder(f)
		end
		pens.ChildAdded:Connect(penFolder)
	end
	-- pass 4: pets tagged FollowerPet anywhere
	for _, m in CollectionService:GetTagged("FollowerPet") do
		onPetModel(m)
	end
	CollectionService:GetInstanceAddedSignal("FollowerPet"):Connect(onPetModel)
end

return FxPets
