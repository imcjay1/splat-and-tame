--!strict
-- First-chest hint: while the player is within about 40 studs of a Paint Chest they can open and have not, a soft
-- sparkle and a small bobbing arrow mark it. Off once they have opened a few chests (they know the trick by then).
-- Client-only parts under Workspace.SplatGuide. Roblox runtime; the picking rules are GuideModel (Lune-tested).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local GuideModel = require(script.Parent.GuideModel)
local Theme7 = require(script.Parent.Theme7)
local Paint = require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("Paint"))
local WorldArrow = require(script.Parent.WorldArrow)

local ChestHint = {}

local HINT_AFTER_CHESTS = 3 -- the hint retires once this many chests are open
local CHECK_EVERY = 0.25

local marker: Part? = nil
local emitter: ParticleEmitter? = nil
local worldArrow: WorldArrow.Arrow? = nil
local shownFor: Instance? = nil
local lowEffects = false

local function pivotOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function ensureMarker()
	if marker and marker.Parent then
		return
	end
	local folder = Workspace:FindFirstChild("SplatGuide")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "SplatGuide"
		folder.Parent = Workspace
	end
	local p = Instance.new("Part")
	p.Name = "ChestHint"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dmp"
	e.Color = ColorSequence.new(Paint.rgb(Theme7.accent.gold.top))
	e.LightEmission = 1
	e.Rate = 6
	e.Lifetime = NumberRange.new(0.9, 1.4)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Enabled = false
	e.Parent = p
	-- Paintbox chest hint: the 3D chest on an ink plate disc riding just above the gold guide arrow (UI/WorldArrow, the
	-- same arrow as every guide), in the arrow's own billboard, so it bobs and sizes with it and nothing hides it
	local wa = WorldArrow.new("Chest")
	worldArrow = wa
	local a = wa.badge(60)
	local disc = Paint.block(a, {
		name = "Disc", ramp = "plate", size = UDim2.fromOffset(56, 56), position = UDim2.new(0.5, 0, 0, 0), anchor = Vector2.new(0.5, 0),
		radius = Theme7.radius.pill, outline = Theme7.outline.normal, edge = Theme7.edge.chip, zindex = 2, bevel = false,
	})
	local chest = Paint.icon(disc.face, "chest", 40, 4)
	chest.AnchorPoint = Vector2.new(0.5, 0.5)
	chest.Position = UDim2.fromScale(0.5, 0.5)
	marker, emitter = p, e
end

local function hide()
	shownFor = nil
	if emitter then
		emitter.Enabled = false
	end
	if worldArrow then
		worldArrow.setVisible(false)
	end
end

local function step()
	local state = ClientState.get()
	local char = Players.LocalPlayer.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not state or not root or not root:IsA("BasePart") then
		return hide()
	end
	local opened: { [string]: boolean } = state.chests or {}
	if not GuideModel.chestHintActive(opened, HINT_AFTER_CHESTS) then
		return hide()
	end
	local chests: { GuideModel.ChestPos } = {}
	local byId: { [string]: Instance } = {}
	for _, c in CollectionService:GetTagged(Deps.World.Tags.StageChest) do
		local id = c:GetAttribute(Deps.World.StageAttributes.StageId)
		local at = pivotOf(c)
		if type(id) == "string" and at then
			table.insert(chests, { stageId = id, x = at.X, y = at.Y, z = at.Z })
			byId[id] = c
		end
	end
	local p = root.Position
	local best = GuideModel.nearestChest(chests, opened, state.stages or {}, { x = p.X, y = p.Y, z = p.Z }, GuideModel.CHEST_HINT_RADIUS)
	local inst = if best then byId[best.stageId] else nil
	if not best or not inst then
		return hide()
	end
	ensureMarker()
	local m = marker :: Part
	m.Position = Vector3.new(best.x, best.y + 2, best.z)
	if worldArrow then
		worldArrow.setAt(Vector3.new(best.x, best.y + 1.5, best.z))
		worldArrow.setVisible(true)
	end
	shownFor = inst
	;(emitter :: ParticleEmitter).Enabled = not lowEffects
end

function ChestHint.setLowEffects(on: boolean)
	lowEffects = on
end

function ChestHint.init()
	-- a quarter-second check, not a per-frame handler: WorldArrow bobs the arrow and its chest disc
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			local ok, err = pcall(step)
			if not ok then
				warn("ChestHint: " .. tostring(err))
			end
		end
	end)
end

return ChestHint
