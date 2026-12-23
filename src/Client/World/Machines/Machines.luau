--!strict
-- Runs every podium, stand and machine (premium12, docs/machines12.md). tools/studio/world/MachinesBuild.luau puts each
-- one in the place as a Model tagged Machine12: attribute Machine = its kind in MachineSpec, Base = where it stands; every
-- moving part carries Rel (its place in the machine before any pose) and Size0. This file finds them, tells
-- MachineLogic how near the player is, what they own and what they just did, and moves the parts through ShowLoop.
-- Works with streaming: a machine that is missing, half there, or hidden by StandGate is simply not moved.
--   Machines.show(podium, item)  stands `item` on a store podium's stage; it then turns with the stage
--   Machines.mountOf(machine)    where that stage's top is now, or nil

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Spec = require(script.Parent.MachineSpec)
local Logic = require(script.Parent.MachineLogic) :: any
local State = require(script.Parent.MachineState)
local ShowLoop = require(script.Parent.Parent.ShowLoop)
local Client = script.Parent.Parent.Parent
local FxKit = require(Client:WaitForChild("Fx"):WaitForChild("FxKit")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local BoardText = require(Shared:WaitForChild("Logic"):WaitForChild("BoardText")) :: any
local Daily = require(Shared:WaitForChild("Logic"):WaitForChild("Daily")) :: any

local Machines = {}
Machines.TAG = "Machine12"

local lp = Players.LocalPlayer
local PLOT = World.PlayerAttributes.PlotIndex
local READ_EVERY = 0.12 -- seconds between looks at the player's state, per awake machine
local BURST_RANGE = 55 -- studs: no particles for a machine further off

type Piece = { part: BasePart, rel: CFrame, size: Vector3 }
type Node = { name: string, index: number, parent: number, joint: Vector3, pieces: { Piece }, k: number }
type Rig = {
	model: Model, kind: string, spec: Spec.Machine, base: CFrame, seed: number, nodes: { Node }, frames: { CFrame }, plot: number?,
	near: number, look: number, grow: number, wantGrow: number, on: number, key: any, usedAt: number, readAt: number, before: number,
	hidden: boolean, inside: number, wasInside: boolean, extra: any,
	size: number, -- 1, or the attribute Scale of a machine built smaller (the hub's portals)
}
local rigs: { [Model]: Rig } = {}
local fused = 0 -- pets fused this session: the forge performs when it goes up

-- Modules of other roles, loaded off to one side at start: a require that has to wait must never wait inside the frame
-- loop, and a missing one only costs its reaction.
local mods: { [string]: any } = {}
local function load(folder: string, name: string)
	task.spawn(function()
		local f = Client:WaitForChild(folder, 20)
		local m = f and f:WaitForChild(name, 20)
		if m and m:IsA("ModuleScript") then
			local ok, res = pcall(require, m)
			if ok then
				mods[name] = res
			else
				warn("Machines: " .. name .. " did not load: " .. tostring(res))
			end
		end
	end)
end
local function ui(name: string): any
	return mods[name]
end
local function state(): any
	local cs = ui("ClientState")
	return if cs then cs.get() else nil
end

------------------------------------------------------------------------ what the player has and does

local function mine(rig: Rig): boolean
	return rig.plot == nil or lp:GetAttribute(PLOT) == rig.plot -- hub13: the ones in the shared areas are everyone's own
end
local function up(rig: Rig, attribute: string): any
	local node: Instance? = rig.model
	while node and node ~= Workspace do
		local v = node:GetAttribute(attribute)
		if v ~= nil then
			return v
		end
		node = node.Parent
	end
	return nil
end

local function readStand(rig: Rig, s: any): boolean
	local u = Config.UpgradeById[rig.kind]
	if not u or not s then
		return false
	end
	local owner: Player? = if rig.plot then BoardText.ownerOfPlot(Players:GetPlayers(), rig.plot, PLOT) else nil
	local own = if s.upgrades then s.upgrades[rig.kind] else nil
	local level = BoardText.standLevel(rig.plot, lp:GetAttribute(PLOT), own, owner ~= nil, if owner then owner:GetAttribute(World.PlayerAttributes.UpgradeLevelPrefix .. rig.kind) else nil)
	rig.wantGrow = State.size(level, u.maxLevel)
	-- only a rise is a purchase; a new owner or a reset starts over quietly
	local before = rig.key
	rig.key = level
	return type(before) == "number" and level > before and level - before < 40
end

local function changed(rig: Rig, value: any): boolean
	local before = rig.key
	rig.key = value
	return before ~= nil and value ~= nil and before ~= value
end
local function rose(rig: Rig, value: number?): boolean
	local before = rig.key
	rig.key = value
	return type(before) == "number" and type(value) == "number" and value > before
end

-- Steps on: true once each time the player arrives on top.
local function stepped(rig: Rig): boolean
	local is = rig.inside == 1
	local was = rig.wasInside
	rig.wasInside = is
	return is and not was
end

-- kind -> looks at the state, sets on, and says whether the machine was just used
local READ: { [string]: (rig: Rig, s: any) -> boolean? } = {
	Forge = function(rig)
		return rose(rig, fused)
	end,
	Skill = function(rig, s)
		local n = nil
		if s and s.tree and s.tree.ranks then
			n = 0
			for _, r in s.tree.ranks do
				n += if type(r) == "number" then r else 1
			end
		end
		return rose(rig, n)
	end,
	Rebirth = function(rig, s)
		return rose(rig, if s and mine(rig) then s.rebirths else nil)
	end,
	Luck = function(rig, s)
		return rose(rig, if s and mine(rig) and s.luck then s.luck.stand else nil)
	end,
	Gift = function(rig, s)
		local gate = ui("FeatureGateClient")
		local open = gate == nil or gate.isUnlocked("DailyGift")
		if not (s and s.daily and mine(rig) and open) then
			rig.on, rig.key = 0, nil -- asleep: somebody else's, or not open yet
			return false
		end
		local today = math.floor(Workspace:GetServerTimeNow() / 86400)
		rig.on = if Daily.status(s.daily, today).claimable then 1 else 0
		return rose(rig, s.daily.lastClaimDay)
	end,
	Nest = function(rig, s)
		local model = ui("NestModel")
		local cfg = Config.Retention and Config.Retention.nest
		if not (s and model and cfg and mine(rig)) then
			rig.on, rig.key = 0, nil
			return false
		end
		local ready, full = 0, 0
		for _, slot in model.slots(s.nest, cfg, s.highestStage or 1, os.time()) do
			if slot.status == "ready" then
				ready = 1
			end
			if slot.eggId then
				full += 1
			end
		end
		rig.on = ready
		return changed(rig, full)
	end,
	Chest = function(rig, s)
		local id = up(rig, "StageId")
		local key = up(rig, "ChestKey") -- an extra chest has its own lid, not the stage chest's
		local open = false
		if type(key) == "string" then
			open = s ~= nil and type(s.bonusChests) == "table" and s.bonusChests[key] == true
		else
			open = s ~= nil and type(s.chests) == "table" and s.chests[id] == true
		end
		rig.on = if open then 1 else 0
		return rose(rig, if s then rig.on else nil)
	end,
	SpawnPad = stepped, Waypoint = stepped, Bounce = stepped,
	FireRate = readStand, BlasterRange = readStand, PaintStrength = readStand, PenSpace = readStand, PetPower = readStand, PetRange = readStand,
}

------------------------------------------------------------------------ sparks

local LOOK = {
	paint = { tex = "vfx_paint_droplet", colour = { 0xFF6F9C, 0xFFB3D1 }, size = { 0.7, 0.2 }, life = { 0.4, 0.8 }, speed = { 7, 13 }, spread = 45, accel = { 0, -34, 0 } },
	blue = { tex = "vfx_paint_droplet", colour = { 0x3DA5FF, 0x9AD8FF }, size = { 0.7, 0.2 }, life = { 0.4, 0.8 }, speed = { 7, 13 }, spread = 45, accel = { 0, -34, 0 } },
	gold = { tex = "sparkle_4pt", colour = { 0xFFC93C, 0xFFF1A0 }, size = { 0.8, 0 }, life = { 0.4, 0.8 }, speed = { 5, 10 }, spread = 70, accel = { 0, -8, 0 }, light = 0.8 },
	spark = { tex = "sparkle_4pt", colour = { 0xFF9A3C, 0xFFE36B }, size = { 0.6, 0 }, life = { 0.3, 0.6 }, speed = { 9, 16 }, spread = 60, accel = { 0, -24, 0 }, light = 1 },
	steam = { tex = "glow_soft", colour = { 0xFFFFFF, 0xE6ECF5 }, size = { 0.8, 2.2 }, alpha = { 0.45, 1 }, life = { 0.5, 0.9 }, speed = { 4, 7 }, spread = 16 },
} :: { [string]: any }
-- what flies off a machine when it is used
local USED: { [string]: { string } } = {
	FireRate = { "hit", "paint" }, BlasterRange = { "lens", "blue" }, PaintStrength = { "squeeze", "paint" }, PenSpace = { "pup", "gold" },
	PetPower = { "top", "gold" }, PetRange = { "head", "gold" }, Forge = { "star", "gold" }, Skill = { "crown", "gold" }, Rebirth = { "orb", "gold" },
	Gift = { "mouth", "gold" }, Luck = { "cup", "gold" }, Nest = { "pod", "paint" }, Chest = { "mouth", "paint" }, Bounce = { "top", "paint" },
}

local function v3(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end

local function burst(rig: Rig, spot: string, look: string, n: number, priority: string)
	local at = rig.spec.spots[spot]
	if at and LOOK[look] then
		FxKit.burst((rig.base * CFrame.new(v3(at) * rig.size)).Position, LOOK[look], n, { priority = priority, perParticle = true })
	end
end

------------------------------------------------------------------------ posing

local function collect(rig: Rig)
	local byName: { [string]: number } = {}
	table.clear(rig.nodes)
	for i, p in rig.spec.parts do
		rig.nodes[i] = { name = p.name, index = p.index, parent = if p.parent then (byName[p.parent] or 0) else 0, joint = v3(p.joint), pieces = {}, k = -1 } -- k -1: the first pose sets every size
		byName[p.name] = byName[p.name] or i
	end
	for _, d in rig.model:GetDescendants() do
		if d:IsA("BasePart") then
			local n, rel, size = d:GetAttribute("Node"), d:GetAttribute("Rel"), d:GetAttribute("Size0")
			local node = if type(n) == "number" then rig.nodes[n] else nil
			if node and typeof(rel) == "CFrame" and typeof(size) == "Vector3" then
				table.insert(node.pieces, { part = d, rel = rel, size = size })
			end
		end
	end
end

local function pose(rig: Rig, t: number, near: number, use: number, on: number, look: number, still: boolean)
	local s = rig.size
	for i, node in rig.nodes do
		local x, y, z, rx, ry, rz, k = Logic.pose(rig.kind, node.name, node.index, t, near, use, rig.grow, on, look)
		local parent = if node.parent > 0 then rig.frames[node.parent] else rig.base
		local turned = parent * CFrame.new((node.joint + Vector3.new(x, y, z)) * s) * CFrame.fromEulerAnglesYXZ(rx, ry, rz)
		rig.frames[i] = turned * CFrame.new(-node.joint * s)
		local size: number = k or 1
		local resize = math.abs(size - node.k) > 0.01 or (still and size ~= node.k)
		if resize then
			node.k = size
		end
		if node.name ~= "Body" then -- a body never leaves its place
			for _, piece in node.pieces do
				if resize then
					piece.part.Size = piece.size * (size * s)
				end
				local cf = turned * CFrame.new((piece.rel.Position - node.joint) * (node.k * s)) * piece.rel.Rotation
				if still then
					piece.part.CFrame = cf
				else
					ShowLoop.move(piece.part, cf)
				end
			end
		end
	end
end

function Machines.mountOf(model: Model): CFrame?
	local rig = rigs[model]
	if not rig or not rig.spec.mount then
		return nil
	end
	local at = CFrame.new(v3(rig.spec.mount) * rig.size)
	for i, node in rig.nodes do
		if node.name == rig.spec.mountParent then
			return (rig.frames[i] or rig.base) * at
		end
	end
	return rig.base * at
end

------------------------------------------------------------------------ what stands on a stage

local host: Folder? = nil
local function folder(): Folder
	local f = host
	if not f or not f.Parent then
		f = Instance.new("Folder")
		f.Name = "MachineGuests" -- client-made: never replicates, never mistaken for a pet
		f.Parent = Workspace
		host = f
	end
	return f :: Folder
end

local function carry(rig: Rig, still: boolean)
	local item: Model? = rig.extra.item
	local mount = if item and item.Parent then Machines.mountOf(rig.model) else nil
	if item and mount then
		if rig.extra.root and still then
			rig.extra.root.CFrame = mount * rig.extra.offset
		elseif rig.extra.root then
			ShowLoop.move(rig.extra.root, mount * rig.extra.offset)
		else
			item:PivotTo(mount * rig.extra.offset)
		end
	end
end

-- Stands item on the stage of `podium` (its base centre on the mount, facing the podium's front). nil clears it. The
-- caller owns the model: it is not destroyed here.
function Machines.show(podium: Model, item: Model?)
	local rig = rigs[podium]
	if not rig then
		return
	end
	rig.extra.item, rig.extra.root = item, nil
	local mount = Machines.mountOf(podium)
	if item and mount then
		local cf, size = item:GetBoundingBox()
		rig.extra.offset = CFrame.new(0, size.Y / 2, 0) * cf:ToObjectSpace(item:GetPivot())
		item:PivotTo(mount * rig.extra.offset)
	end
end

-- The showcase: my rarest pet, on my own plot, and the rim in its colour.
local function showcase(rig: Rig, s: any)
	if not ui("PetModel") then
		return
	end
	local best = if s and mine(rig) then State.bestPet(s.pen, function(r: string): number
		return if Config.RarityById[r] then Config.RarityById[r].rank else 0
	end) else nil
	local key = if best then best.uid .. best.creatureId else ""
	if key == rig.extra.petKey then
		return
	end
	rig.extra.petKey = key
	if rig.extra.item then
		rig.extra.item:Destroy()
		rig.extra.item = nil
	end
	local def = if best then Config.CreatureById[best.creatureId] else nil
	local rarity = if best then Config.RarityById[best.rarity] else nil
	if def and rarity then
		local maker = ui("PetModel")
		local built = if maker then maker.build(def, rarity, 4.5) else nil
		if built then
			built.model.Parent = folder()
			rig.extra.item, rig.extra.root = built.model, built.root
			rig.extra.offset = CFrame.new(0, built.footOffset, 0) * built.pivotToRoot
		end
	end
	for _, node in rig.nodes do
		if node.name == "Rim" then
			for _, piece in node.pieces do
				if piece.part.Material == Enum.Material.Neon then
					rig.extra.rimWas = rig.extra.rimWas or piece.part.Color
					piece.part.Color = if rarity then FxKit.c3(rarity.colour) else rig.extra.rimWas
				end
			end
		end
	end
end

------------------------------------------------------------------------ the winners' podium

local MEDAL = { Color3.fromRGB(255, 201, 60), Color3.fromRGB(199, 208, 224), Color3.fromRGB(233, 138, 74) }
local SPOTS = { "first", "second", "third" }

-- An avatar turned to metal: one colour, no clothes, no scripts, nothing that moves. Simple on purpose and light.
local function statue(racer: State.Racer, place: number): Model?
	local ok, made = pcall(function()
		return (Players :: any):CreateHumanoidModelFromUserId(racer.id)
	end)
	local model: Model? = if ok and typeof(made) == "Instance" and made:IsA("Model") then made else nil
	if not model then
		local p = Players:GetPlayerByUserId(racer.id)
		local ch = p and p.Character
		if ch then
			ch.Archivable = true
			model = ch:Clone()
		end
	end
	if not model then
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery = true, false, false, false
			d.Color, d.Material = MEDAL[place], Enum.Material.SmoothPlastic
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
		elseif d:IsA("SpecialMesh") then
			d.TextureId = ""
		elseif d:IsA("LuaSourceContainer") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("Decal") or d:IsA("SurfaceAppearance") or d:IsA("Humanoid")
			or d:IsA("Tool") or d:IsA("LayerCollector") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Light") or d:IsA("Sound") or d:IsA("Highlight") then
			d:Destroy()
		end
	end
	model.Name = "Statue" .. place
	local gui = Instance.new("BillboardGui")
	gui.Name = "StatueName"
	gui.Size = UDim2.fromScale(6, 1.1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
	gui.MaxDistance, gui.LightInfluence = 70, 0
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.TextScaled, l.Size = 1, true, UDim2.fromScale(1, 1)
	l.Font, l.Text, l.TextColor3 = Enum.Font.FredokaOne, racer.name, Color3.new(1, 1, 1)
	local st = Instance.new("UIStroke")
	st.Color, st.Thickness = Color3.fromRGB(27, 29, 66), 3
	st.Parent = l
	l.Parent = gui
	gui.Parent = model
	return model
end

local function clearStatues(rig: Rig)
	for _, m in rig.extra.statues or {} do
		m:Destroy()
	end
	rig.extra.statues, rig.extra.podiumKey = nil, nil
end

local function podium(rig: Rig)
	local list: { State.Racer } = {}
	for _, p in Players:GetPlayers() do
		local ls = p:FindFirstChild("leaderstats")
		local stage, rebirths = ls and ls:FindFirstChild("Stage"), ls and ls:FindFirstChild("Rebirths")
		if stage and stage:IsA("IntValue") and stage.Value > 0 then
			table.insert(list, { id = p.UserId, name = p.DisplayName, stage = stage.Value, rebirths = if rebirths and rebirths:IsA("IntValue") then rebirths.Value else 0 })
		end
	end
	local top = State.podium(list)
	local key = ""
	for _, r in top do
		key ..= r.id .. ","
	end
	if key == rig.extra.podiumKey or rig.extra.building then
		return
	end
	rig.extra.building = true
	task.spawn(function()
		local made: { Model } = {}
		for place, racer in top do
			local ok, m = pcall(statue, racer, place)
			if ok and m then
				local root = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
				if root then
					m:PivotTo(CFrame.new())
					local cf, size = m:GetBoundingBox()
					if size.Y > 6 then
						m:ScaleTo(m:GetScale() * 6 / size.Y)
						cf, size = m:GetBoundingBox()
					end
					local foot = m:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
					m:PivotTo(rig.base * CFrame.new(v3(rig.spec.spots[SPOTS[place]])) * CFrame.new(0, foot, 0))
					;(m:FindFirstChild("StatueName") :: BillboardGui).Adornee = root :: BasePart
					table.insert(made, m)
				else
					m:Destroy()
				end
			end
		end
		clearStatues(rig)
		rig.extra.building = nil
		if rigs[rig.model] ~= rig or rig.extra.asleep then
			for _, m in made do
				m:Destroy()
			end
			return
		end
		for _, m in made do
			m.Parent = folder()
		end
		rig.extra.statues, rig.extra.podiumKey = made, key
	end)
end

-- Soft shafts of light from the hero podium's two lamps: they hang on the lamps, so they sweep as the lamps do.
local function shafts(rig: Rig, on: boolean)
	if not rig.extra.shafts then
		rig.extra.shafts = {}
		for _, node in rig.nodes do
			local piece = if node.name == "Lamp" then node.pieces[1] else nil
			local lens = rig.spec.spots["lamp" .. node.index]
			if piece and lens then
				local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
				a0.Position = piece.rel:PointToObjectSpace(v3(lens))
				a1.Position = piece.rel:PointToObjectSpace(v3(lens) + Vector3.new(0, 0, 13))
				a0.Parent, a1.Parent = piece.part, piece.part
				local b = Instance.new("Beam")
				b.Attachment0, b.Attachment1 = a0, a1
				b.Width0, b.Width1, b.Segments, b.FaceCamera = 1, 6, 1, true
				b.LightEmission, b.LightInfluence = 1, 0
				b.Color = ColorSequence.new(Color3.fromRGB(255, 241, 200))
				b.Transparency = NumberSequence.new(0.72, 1)
				b.Parent = piece.part
				table.insert(rig.extra.shafts, b)
			end
		end
	end
	for _, b in rig.extra.shafts do
		b.Enabled = on and not FxKit.low()
	end
end

------------------------------------------------------------------------ the loop

local function clock(rig: Rig, t: number): number
	return t + rig.seed -- neighbours of the same kind are not in step; everyone still sees the same moment
end

local function step(rig: Rig, t: number, dt: number)
	local root = FxKit.root(lp)
	local d = math.huge
	if root then
		local at = rig.base:PointToObjectSpace(root.Position)
		d = Vector2.new(at.X, at.Z).Magnitude
		-- the head faces the machine's +Z; it follows the player only so far round
		rig.look = State.ease(rig.look, math.clamp(math.atan2(at.X, at.Z), -1.2, 1.2), dt, 5)
		local top = rig.spec.spots.top
		rig.inside = if top and State.standsOn(at.X, at.Y - 3, at.Z, rig.spec.size[1] / 2 - 0.4, top[2]) then 1 else 0 -- feet are 3 below the root
	end
	rig.near = State.ease(rig.near, State.nearness(d, rig.spec.size[1] / 2), dt, 4)
	rig.readAt -= dt
	if rig.readAt <= 0 then
		rig.readAt = READ_EVERY
		rig.hidden = up(rig, "FgHidden") == true
		local s = state()
		local read = READ[rig.kind]
		if read and read(rig, s) and not rig.hidden then
			rig.usedAt = t
			local u = USED[rig.kind]
			if u and d < BURST_RANGE then
				task.delay(0.35, burst, rig, u[1], u[2], 12, "reward")
			end
		end
		if rig.kind == "Showcase" then
			showcase(rig, s)
		elseif rig.kind == "Podium123" then
			podium(rig)
		end
	end
	if rig.hidden then
		return
	end
	rig.grow = State.ease(rig.grow, rig.wantGrow, dt, 3)
	local time = clock(rig, t)
	local use = t - rig.usedAt
	pose(rig, time, rig.near, if use >= 0 then use else 99, rig.on, rig.look, false)
	if rig.extra.item then
		carry(rig, false)
	end
	local beats = State.BEATS[rig.kind]
	if beats then
		local now = time % Logic.PERIOD[rig.kind]
		if d < BURST_RANGE and rig.before >= 0 then
			for _, b in beats do
				local wanted = if rig.kind == "Chest" then rig.on == 0 else (not b.ready or rig.on == 1)
				if wanted and State.crossed(rig.before, now, b.at) then
					burst(rig, b.spot, b.look, b.n, "ambient")
				end
			end
		end
		rig.before = now
	end
end

local function watch(inst: Instance)
	if not inst:IsA("Model") or rigs[inst] or not inst:IsDescendantOf(Workspace) then
		return
	end
	local kind, base = inst:GetAttribute("Machine"), inst:GetAttribute("Base")
	local spec = if type(kind) == "string" then Spec[kind] else nil
	if not spec or typeof(base) ~= "CFrame" then
		return
	end
	local p = base.Position
	local rig: Rig = {
		model = inst, kind = kind :: string, spec = spec, base = base, seed = math.floor(p.X * 0.37 + p.Z * 0.83) % 7, nodes = {}, frames = {},
		plot = BoardText.plotIndexOfChain(inst, World.Folders.Plots, PLOT), near = 0, look = 0, grow = 1, wantGrow = 1, on = 0, key = nil, usedAt = -1000,
		readAt = 0, before = -1, hidden = false, inside = 0, wasInside = true, extra = { asleep = true },
		size = if type(inst:GetAttribute("Scale")) == "number" then inst:GetAttribute("Scale") :: number else 1,
	}
	rigs[inst] = rig
	rig.extra.remove = ShowLoop.add({
		at = function(): Vector3?
			return if inst.Parent then p else nil
		end,
		radius = spec.radius,
		cost = spec.cost,
		wake = function()
			-- what changed while it slept is old news: no performance for it
			rig.key, rig.before, rig.readAt, rig.usedAt, rig.near, rig.extra.asleep = nil, -1, 0, -1000, 0, false
			rig.wasInside = rig.kind ~= "SpawnPad" -- the pad greets a player who arrives on it
			collect(rig)
			if rig.kind == "StoreA" then
				shafts(rig, true)
			end
		end,
		step = function(t: number, dt: number)
			step(rig, t, dt)
		end,
		rest = function()
			rig.extra.asleep = true
			pose(rig, 0, 0, 99, rig.on, 0, true)
			if rig.extra.item then
				carry(rig, true)
			end
			if rig.kind == "Podium123" then
				clearStatues(rig)
			elseif rig.kind == "StoreA" then
				shafts(rig, false)
			end
		end,
	})
end

local function forget(inst: Instance)
	local rig = rigs[inst :: any]
	if rig then
		rigs[inst :: any] = nil
		rig.extra.remove()
		if rig.kind == "Podium123" then
			clearStatues(rig)
		elseif rig.kind == "Showcase" and rig.extra.item then
			rig.extra.item:Destroy()
		end
	end
end

function Machines.start()
	load("UI", "ClientState")
	load("UI", "FeatureGateClient")
	load("UI", "NestModel")
	load("Pets", "PetModel")
	Net.onEvent("Notify", function(key: any)
		if key == "PetFused" then
			fused += 1
		end
	end)
	CollectionService:GetInstanceAddedSignal(Machines.TAG):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(Machines.TAG):Connect(forget)
	for _, m in CollectionService:GetTagged(Machines.TAG) do
		watch(m)
	end
end

return Machines
