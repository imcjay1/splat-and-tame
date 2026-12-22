--!strict
-- live11: the ONE client copy of a creature that has just been caught. The reveal camera (Cinematics) and the popup
-- above the animal (PetPopup) used to build their own copies, at two different heights, while the server's real one
-- flew off in its bubble: up to three animals on screen. Now both hold the same stand-in, by uid:
--   StandIn.hold(uid, creatureId, "snap"|"beside"?) -> Model?   build it (or share the one standing) and keep it
--   StandIn.drop(uid)                                            the last holder gone: it shrinks away
-- It is a copy of the real creature when the client can still see it (in Creatures, or in CreatureBubbles, where the
-- server moves it BEFORE the TameResult arrives: the old lookup missed that folder every time and always fell back to
-- the bare template), else the template. Upright on the floor (StandInPose), planted: it turns to the camera once, when
-- it is put down, and never again. It is alive: while nobody drives it, it hops and idles on its own clips
-- (Fx/RareSetClip); Cinematics takes over with StandIn.drive and gives it back.
--   StandIn.actor(uid)        its rig, base, size and the room it has
--   StandIn.plant(uid, base)  put it down somewhere else, or facing another way
-- While it stands, the real model in its bubble is hidden on this client (its sparkle trail still flies to the pen).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Clip = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("RareSetClip"))
local Perform = require(script.Parent.CinematicPerform)
local Pose = require(script.Parent.StandInPose)
local Scenery = require(script.Parent.Scenery)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local ClipLib = require(Shared:WaitForChild("Clips"):WaitForChild("ClipLib")) :: any

local StandIn = {}

StandIn.BUBBLES = "CreatureBubbles" -- CreatureService.bubblesFolder
StandIn.MAX_DROP = 8 -- studs: a floor further below than this is not "the ground it was on" (a flyer over a gap)
StandIn.STAGE_MAX = 10 -- studs: the biggest a revealed animal stands
StandIn.MAX_LIFE = 60 -- seconds: whatever its holders do, it never stands longer

export type Actor = {
	rig: Clip.Rig,
	base: CFrame, -- the floor point it stands on, facing forward
	size: Vector3,
	room: number, -- studs it may wander from there (0 = things stand close)
	move: string, -- Config.Creatures movement
	creatureId: string?,
	lengths: { [string]: number }, -- its clips
	driven: boolean, -- Cinematics poses it
	born: number,
}
type Entry = { model: Model, holds: number, hidden: { BasePart }, quiet: { [Instance]: boolean }, conns: { RBXScriptConnection }, actor: Actor }
local live: { [string]: Entry } = {}
local leaving: { { actor: Actor, model: Model, at: number, from: number } } = {}
StandIn.LEAVE = 0.24 -- seconds of its shrink at the end
local folder: Folder? = nil

function StandIn.host(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "CreatureStandIns" -- outside Creatures / PenCreatures so nothing mistakes it for a pet
	f.Parent = Workspace
	folder = f
	return f
end

-- A tamed creature's pet uid -> the wild creature's own uid. The server gives every new pet a fresh uid, so looking
-- the caught model up by TameResult.uid never found it: the reveal and the popup fell back to "beside the player"
-- on every single tame, with the real one flying off next to it.
local wild: { [string]: string } = {}
local wildOrder: { string } = {}
function StandIn.link(uid: string?, wildUid: any)
	if uid and type(wildUid) == "string" and wild[uid] == nil then
		wild[uid] = wildUid
		table.insert(wildOrder, uid)
		if #wildOrder > 32 then
			wild[table.remove(wildOrder, 1) :: string] = nil
		end
	end
end
function StandIn.wildOf(uid: string): string
	return wild[uid] or uid
end

-- The real caught creature while the client still has it: wild, or already in the server's bubble.
function StandIn.findReal(petUid: string): Model?
	local uid = StandIn.wildOf(petUid)
	for _, name in { World.Folders.Creatures, StandIn.BUBBLES } do
		local f = Workspace:FindFirstChild(name)
		if f then
			for _, m in f:GetChildren() do
				if m:IsA("Model") and m:GetAttribute(World.CreatureAttributes.Uid) == uid then
					return m
				end
			end
		end
	end
	return nil
end

function StandIn.template(creatureId: any): Model?
	local def = if type(creatureId) == "string" then Config.CreatureById[creatureId] else nil
	local lib = ReplicatedStorage:FindFirstChild("CreatureModels")
	local src = if def and lib then lib:FindFirstChild(def.modelKey) else nil
	return if src and src:IsA("Model") then src else nil
end

-- The first six rares keep their Reveal clip as json beside the effects (Fx/RareReveals); newer pets carry it in Clips.
local function revealData(creatureId: any): any
	local folder = script.Parent.Parent.Fx:FindFirstChild("RareReveals")
	local mod = if folder and type(creatureId) == "string" then folder:FindFirstChild(creatureId) else nil
	if mod and mod:IsA("ModuleScript") then
		local ok, data = pcall(require, mod)
		return if ok and type(data) == "table" then data else nil
	end
	return nil
end

-- Creatures, players and stand-ins: never ground, never in the way.
local function movers(): { Instance }
	local ex: { Instance } = { StandIn.host() }
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures, StandIn.BUBBLES } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ex, p.Character)
		end
	end
	return ex
end

local function floorUnder(pos: Vector3): (Vector3, boolean)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = movers()
	local hit = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -3 - StandIn.MAX_DROP, 0), params)
	return if hit then hit.Position else pos, hit ~= nil
end

-- Nothing solid or visible in the room an animal of this size needs at a floor point.
local function isClear(floor: Vector3, size: Vector3, near: { Scenery.Piece }): boolean
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = movers()
	local side = math.max(size.X, size.Z) + Pose.ROOM
	for _, p in near do
		local at = p.cf:PointToObjectSpace(floor)
		if Pose.touches(at.X, at.Y, at.Z, p.size.X / 2, p.size.Y / 2, p.size.Z / 2, side, size.Y) then
			return false
		end
	end
	local box = Vector3.new(side, size.Y, side)
	for _, p in Workspace:GetPartBoundsInBox(CFrame.new(floor + Vector3.new(0, size.Y / 2 + 0.6, 0)), box, op) do
		if p.CanCollide or p.Transparency < 0.5 then
			return false
		end
	end
	return true
end

-- The floor point to stand on: where it was caught, or the nearest clear one round it (a creature caught against a
-- fence post stood halfway inside the post in the jackpot shot).
local function clearSpot(at: Vector3, size: Vector3): Vector3
	local first, onGround = floorUnder(at)
	local near = Scenery.near(at, 30 + size.Magnitude / 2)
	if not onGround or isClear(first, size, near) then
		return first
	end
	for _, o in Pose.SPOTS do
		local f, ok = floorUnder(Vector3.new(at.X + o[1], first.Y + 0.5, at.Z + o[2]))
		if ok and math.abs(f.Y - first.Y) <= 2 and isClear(f, size, near) then
			return f
		end
	end
	return first
end

-- Turns a model about its feet to look at a point (level). Used once, as it is put down.
function StandIn.face(m: Model, at: Vector3)
	local p = m:GetPivot().Position
	local flat = Vector3.new(at.X, p.Y, at.Z)
	if (flat - p).Magnitude > 0.1 then
		m:PivotTo(CFrame.lookAt(p, flat))
	end
end

local function place(m: Model, at: Vector3): number
	local _, body = m:GetBoundingBox()
	local floor = clearSpot(at, body)
	-- how far it may run about: a body's width when that ring is clear, half of it, or not at all
	local reach = math.clamp(math.max(body.X, body.Z) * 0.9, 1.5, 7)
	local near = Scenery.near(floor, 30 + body.Magnitude / 2)
	local room = 0
	for _, k in { 1, 0.5 } do
		if isClear(floor, body + Vector3.new(reach * 2 * k, 0, reach * 2 * k), near) then
			room = reach * k
			break
		end
	end
	m:PivotTo(CFrame.new(floor))
	local cam = Workspace.CurrentCamera
	if cam then
		StandIn.face(m, cam.CFrame.Position)
	end
	local cf, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + Vector3.new(0, floor.Y - (cf.Position.Y - size.Y / 2), 0))
	return room
end

-- Hides the real model for as long as the stand-in is up, so there is one animal on screen, not two.
local function hideReal(e: Entry, real: Model)
	local function hide(d: Instance)
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			table.insert(e.hidden, d)
		elseif (d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Highlight")) and e.quiet[d] == nil then
			-- its aura too: a hidden Secret left a 20-stud ball of haze and a light burning over the reveal (seen in Studio)
			-- FxAura switches its own parts back on when it next looks, so they are held off, and handed back as it left them
			e.quiet[d] = d.Enabled
			local function off()
				if d.Enabled then
					e.quiet[d] = true
					d.Enabled = false
					if d:IsA("ParticleEmitter") then
						d:Clear()
					end
				end
			end
			off()
			table.insert(e.conns, d:GetPropertyChangedSignal("Enabled"):Connect(off))
		end
	end
	for _, d in real:GetDescendants() do
		hide(d)
	end
	table.insert(e.conns, real.DescendantAdded:Connect(hide)) -- BubbleFx adds its glass a moment later
end

local function besidePlayer(extent: number): Vector3?
	local ch = Players.LocalPlayer.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		-- right and ahead as the player sees it, not as the character happens to be turned
		local cam = workspace.CurrentCamera
		local look = if cam then cam.CFrame.LookVector else root.CFrame.LookVector
		look = Vector3.new(look.X, 0, look.Z)
		look = if look.Magnitude > 0.05 then look.Unit else root.CFrame.LookVector
		local r, a = Pose.besideOffset(extent, cam ~= nil and cam.ViewportSize.X > cam.ViewportSize.Y)
		return root.Position + look:Cross(Vector3.yAxis) * r + look * a
	end
	return nil
end

function StandIn.get(uid: string?): Model?
	local e = if uid then live[uid] else nil
	return if e and e.model.Parent then e.model else nil
end

function StandIn.remove(uid: string)
	local e = live[uid]
	if not e then
		return
	end
	live[uid] = nil
	for _, c in e.conns do
		c:Disconnect()
	end
	for d, was in e.quiet do
		if was and d.Parent then
			(d :: any).Enabled = true
		end
	end
	for _, p in e.hidden do
		if p.Parent then
			p.LocalTransparencyModifier = 0
		end
	end
	table.insert(leaving, { actor = e.actor, model = e.model, at = os.clock(), from = if e.actor.driven then e.actor.rig.sized / 1000 else 1 })
end

function StandIn.actor(uid: string?): Actor?
	local e = if uid then live[uid] else nil
	return if e and e.model.Parent then e.actor else nil
end

function StandIn.plant(uid: string, base: CFrame)
	local e = live[uid]
	if e then
		e.actor.base = base
	end
end

-- Hands the posing to the caller (true) or back to the stand-in's own idle (false).
function StandIn.drive(uid: string, on: boolean)
	local e = live[uid]
	if e then
		e.actor.driven = on
		if not on then
			e.actor.born = os.clock() - 1 -- straight to the idle, not the hello again
		end
	end
end

-- On its own: pops up, two glad hops, then its idle. Nothing here ever turns it to the camera.
local function idle(a: Actor, now: number, dt: number, scale: number)
	local t = now - a.born
	local alt = Perform.altitude(a.move, a.size.Y)
	local y = if alt > 0 then alt + alt * 0.16 * math.sin(t * 2.6) else 0
	local grow = math.clamp(t / 0.2, 0.02, 1)
	if t < 0.76 then
		y += a.size.Y * 0.2 * math.abs(math.sin(t / 0.38 * math.pi)) * (1 - t * 0.6)
	end
	local clip, at = nil :: string?, 0
	local celebrate = a.lengths.Celebrate
	if celebrate and t < celebrate then
		clip, at = "Celebrate", t
	elseif a.lengths.Idle then
		clip, at = "Idle", t % a.lengths.Idle
	end
	Clip.pose(a.rig, a.base * CFrame.new(0, y, 0), clip, at, { tall = 1 + 0.014 * math.sin(t * 2.6), scale = grow * scale, dt = dt })
end

local loop: RBXScriptConnection? = nil
local function step(dt: number)
	local now = os.clock()
	for uid, e in live do
		if not e.model.Parent then
			live[uid] = nil
		elseif not e.actor.driven then
			idle(e.actor, now, dt, 1)
		end
	end
	for i = #leaving, 1, -1 do
		local l = leaving[i]
		local k = (now - l.at) / StandIn.LEAVE
		if k >= 1 or l.from < 0.05 or not l.model.Parent then
			l.model:Destroy()
			table.remove(leaving, i)
		else
			idle(l.actor, now, dt, math.max(0.02, l.from * (1 - k * k)))
		end
	end
	if next(live) == nil and #leaving == 0 and loop then
		loop:Disconnect() -- connected only while an animal is up
		loop = nil
	end
end

-- `at`: where it was last seen (used when the client no longer has the real one). `beside`: put it next to the
-- player instead (a reward or an egg, or a spot off the screen). nil when there is no art for it at all.
function StandIn.hold(uid: string, creatureId: any, at: Vector3?, beside: boolean?): Model?
	local have = live[uid]
	if have and have.model.Parent then
		have.holds += 1
		return have.model
	end
	local real = StandIn.findReal(uid)
	local copy: Model? = nil
	local spot = at
	if real then
		spot = real:GetPivot().Position
		-- a Mythic or Secret roll can swap the species: only a copy of the right one
		if creatureId == nil or real:GetAttribute(World.CreatureAttributes.CreatureId) == creatureId then
			local ok, c = pcall(function()
				return real:Clone()
			end)
			copy = if ok then c else nil
		end
	end
	if not copy then
		local src = StandIn.template(creatureId)
		if src then
			local c = src:Clone()
			copy = c
			local row = Config.CreatureById[creatureId] or {} -- (robux12: a store animal is built at its finished size)
			local rarity = Config.RarityById[row.rarity]
			if rarity and row.exclusive ~= true and type(rarity.scale) == "number" then
				c:ScaleTo(c:GetScale() * rarity.scale)
			end
		end
	end
	if copy then
		Pose.strip(copy) -- the bubble goes first: it must not count towards the animal's size
	end
	if copy and (beside or not spot) then
		local _, size = copy:GetBoundingBox()
		local extent = math.max(size.X, size.Y, size.Z)
		local k = Pose.besideScale(extent)
		if k < 1 then
			copy:ScaleTo(copy:GetScale() * k)
		end
		spot = besidePlayer(extent * k) or spot
	end
	if copy and not beside then
		-- a giant is shown at STAGE_MAX studs: at its real size (a 35-stud Secret on the plot) the camera stood so far
		-- back that stands and signs came between (seen in Studio). The camera frames it, so it looks no smaller.
		local _, size = copy:GetBoundingBox()
		local k = StandIn.STAGE_MAX / math.max(size.X, size.Y, size.Z, 0.1)
		if k < 1 then
			copy:ScaleTo(copy:GetScale() * k)
		end
	end
	if not copy or not spot then
		return nil
	end
	-- its joints and clips are read first; prepare then strips it to loose anchored parts that only we move
	local def = if type(creatureId) == "string" then Config.CreatureById[creatureId] else nil
	local art = StandIn.template(creatureId)
	local rig = Clip.capture(copy, ClipLib.source(art or copy), revealData(creatureId))
	if not Pose.prepare(copy) then
		copy:Destroy()
		return nil
	end
	local _, size = copy:GetBoundingBox()
	copy.Name = "StandIn"
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		end
	end
	copy.Parent = StandIn.host()
	local room = place(copy, spot)
	local e: Entry = {
		model = copy, holds = 1, hidden = {}, quiet = {}, conns = {},
		actor = {
			rig = rig, base = copy:GetPivot(), size = size, room = room, move = if def then def.movement else "Walk", creatureId = creatureId,
			lengths = Clip.lengths(rig), driven = false, born = os.clock(),
		},
	}
	live[uid] = e
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	if real then
		hideReal(e, real)
	end
	-- a Mythic or Secret roll swaps the caught model for the rolled species AFTER the TameResult: a second animal then
	-- stood in the same place, not turning with the camera, through the whole reveal
	local wildUid = StandIn.wildOf(uid)
	for _, name in { World.Folders.Creatures, StandIn.BUBBLES } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(e.conns, f.ChildAdded:Connect(function(m)
				if m:IsA("Model") and m ~= real and m:GetAttribute(World.CreatureAttributes.Uid) == wildUid then
					hideReal(e, m)
				end
			end))
		end
	end
	task.delay(StandIn.MAX_LIFE, function()
		if live[uid] == e then
			StandIn.remove(uid)
		end
	end)
	return copy
end

function StandIn.drop(uid: string)
	local e = live[uid]
	if e then
		e.holds -= 1
		if e.holds <= 0 then
			StandIn.remove(uid)
		end
	end
end

return StandIn
