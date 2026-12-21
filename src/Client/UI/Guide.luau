--!strict
-- 3D guidance: a glowing line along the walkable route from the player to a target (Onboarding/Route: round
-- fences, over bridges) plus a bobbing arrow above it. Used for the goal chip's beams: the bridge, the next gate,
-- the goal stand and the Pen Space stand. Client-only parts under Workspace.SplatGuide. Roblox runtime.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GuideModel = require(script.Parent.GuideModel)
local Ui = require(script.Parent.UiKit)
local WorldArrow = require(script.Parent.WorldArrow)
-- The walkable route is shared with the onboarding guide (pass 7): both draw the way the player has to walk.
local Onboarding = script.Parent.Parent:WaitForChild("Onboarding")
local Route = require(Onboarding:WaitForChild("Route"))
local RouteMath = require(Onboarding:WaitForChild("RouteMath"))

local Guide = {}

local SEGMENTS = 14 -- beam pieces along the route (enough to bend round a corner and over a bridge)
local LIFT = 0.45 -- the line floats just over the floor so it never z-fights the deck
local MAX_DRAWN = 260 -- studs of route drawn ahead of the player

type Entry = {
	target: Instance, anchor: Part, host: Part, atts: { Attachment }, beams: { Beam }, glows: { Beam },
	arrow: WorldArrow.Arrow, hideWithin: number, glowBase: number, style: string, route: Route.Tracker,
	topAt: number, top: number, -- the target's top (bounding box), re-read every 2 s
	-- pass 9 perf: what was last written, so a still player or a settled pulse costs no property writes
	enabled: boolean?, glowShown: number?, points: { Vector3 },
}
local entries: { [string]: Entry } = {}
local folder: Folder
-- While the onboarding flow runs it owns the guidance (Onboarding/GuidePath): these beams stay hidden so the player
-- follows one thing at a time. They come back the moment the flow ends.
local suppressed = false

local function pivotOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

-- The top of a target (its bounding box), where the arrow's tip points.
local function topOf(inst: Instance, fallback: Vector3): number
	local ok, top = pcall(function(): number
		if inst:IsA("Model") then
			local cf, size = inst:GetBoundingBox()
			return cf.Position.Y + size.Y / 2
		elseif inst:IsA("BasePart") then
			return inst.Position.Y + inst.Size.Y / 2
		end
		return fallback.Y + 2
	end)
	return if ok then top else fallback.Y + 2
end

local function rootPart(): BasePart?
	local char = Players.LocalPlayer.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

function Guide.clear(key: string)
	local e = entries[key]
	if e then
		e.route:reset()
		e.arrow.destroy()
		e.anchor:Destroy()
		e.host:Destroy()
		entries[key] = nil
	end
end

-- Points at `target` (Model or BasePart) along the walkable route. Replaces any existing guide with the same key.
-- `style` is "bright" (default) or "dim" (GuideModel.styles): a dim line says "that way, when you are ready".
function Guide.set(key: string, target: Instance, colour: number, hideWithin: number?, style: string?)
	local look = GuideModel.styles[style or "bright"] or GuideModel.styles.bright
	local existing = entries[key]
	if existing and existing.target == target and existing.style == (style or "bright") then
		return -- same target, same look: keep the live line instead of rebuilding it every second
	end
	Guide.clear(key)
	local pos = pivotOf(target)
	if not pos then
		return
	end
	local anchor = Ui.anchor(folder, pos + Vector3.new(0, 2, 0), "Guide_" .. key)
	local host = Ui.anchor(folder, Vector3.zero, "GuideRoute_" .. key)
	local atts: { Attachment } = {}
	for i = 1, SEGMENTS + 1 do
		local a = Instance.new("Attachment")
		a.Name = "R" .. i
		a.Parent = host
		atts[i] = a
	end
	local beams: { Beam } = {}
	local glows: { Beam } = {}
	for i = 1, SEGMENTS do
		beams[i] = Ui.make("Beam", {
			Attachment0 = atts[i], Attachment1 = atts[i + 1], Width0 = 0.5, Width1 = 0.5,
			Color = ColorSequence.new(Ui.rgb(colour)), LightEmission = 1, FaceCamera = true,
			Segments = 1, Transparency = NumberSequence.new(look.beam), Enabled = false,
		}, host)
		-- soft wide glow under the crisp line, so it reads against bright grass
		glows[i] = Ui.make("Beam", {
			Attachment0 = atts[i], Attachment1 = atts[i + 1], Width0 = 1.6, Width1 = 1.6,
			Color = ColorSequence.new(Ui.rgb(colour)), LightEmission = 1, FaceCamera = true,
			Segments = 1, Transparency = NumberSequence.new(look.glow), Enabled = false,
		}, host)
	end
	-- the gold guide arrow pointing down at the target (UI/WorldArrow: a billboard over the world, the same arrow as
	-- the onboarding guide's), with a soft ring on the ground under it; a dim guide is smaller and fainter
	local arrow = WorldArrow.new("Guide_" .. key, { ring = true })
	arrow.setLook(look.arrowScale, look.arrowAlpha)
	entries[key] = {
		target = target, anchor = anchor, host = host, atts = atts, beams = beams, glows = glows, arrow = arrow,
		hideWithin = hideWithin or 8, glowBase = look.glow, style = style or "bright", route = Route.new(),
		enabled = false, glowShown = nil, points = {}, topAt = -math.huge, top = pos.Y,
	}
end

local function setEnabled(e: Entry, on: boolean)
	if e.enabled == on then
		return
	end
	e.enabled = on
	for i = 1, SEGMENTS do
		e.beams[i].Enabled = on
		e.glows[i].Enabled = on
	end
end

-- Lays the beam pieces along the route from the player's feet to the target.
local function layRoute(e: Entry, root: BasePart, pos: Vector3, glowAlpha: number)
	local feet = root.Position - Vector3.new(0, root.Size.Y / 2 + 2.6, 0)
	local line = e.route:update({ x = feet.X, y = feet.Y, z = feet.Z }, { x = pos.X, y = pos.Y, z = pos.Z }, e.target)
	local cum = RouteMath.cumulative(line)
	local length = math.min(cum[#cum] or 0, MAX_DRAWN)
	if length < 0.5 then
		setEnabled(e, false)
		return
	end
	for i = 1, SEGMENTS + 1 do
		local p = RouteMath.at(line, cum, length * (i - 1) / SEGMENTS)
		local v = Vector3.new(p.x, p.y + LIFT, p.z)
		local was = e.points[i]
		-- a still player gives the same line: skip the write (each one re-dirties the beam)
		if was == nil or (was - v).Magnitude > 0.02 then
			e.points[i] = v
			e.atts[i].WorldPosition = v
		end
	end
	-- the glow breathes in 0.02 steps: about one write in four frames instead of every frame
	local glow = math.floor(glowAlpha * 50 + 0.5) / 50
	if glow ~= e.glowShown then
		e.glowShown = glow
		local glowSeq = NumberSequence.new(glow)
		for i = 1, SEGMENTS do
			e.glows[i].Transparency = glowSeq
		end
	end
	setEnabled(e, true)
end

-- The onboarding flow hides these beams while it runs (see `suppressed`).
function Guide.setSuppressed(on: boolean)
	suppressed = on
end

function Guide.isSuppressed(): boolean
	return suppressed
end

function Guide.has(key: string): boolean
	return entries[key] ~= nil
end

function Guide.init()
	folder = Instance.new("Folder")
	folder.Name = "SplatGuide"
	folder.Parent = Workspace
	RunService.Heartbeat:Connect(function()
		local root = rootPart()
		local t = os.clock()
		for key, e in entries do
			if not e.target.Parent then
				Guide.clear(key)
			else
				local pos = pivotOf(e.target)
				if pos then
					e.anchor.Position = pos + Vector3.new(0, 2, 0)
					local near = root ~= nil and (root.Position - pos).Magnitude < e.hideWithin
					-- the arrow stands on the target's top; the glow breathes
					if t - e.topAt > 2 then
						e.topAt = t
						e.top = topOf(e.target, pos)
					end
					e.arrow.setAt(Vector3.new(pos.X, e.top, pos.Z))
					-- clean11: the arrow steps aside at the target, and the route line only draws while this beam's
					-- arrow is the one cue on screen (CueArbiter)
					e.arrow.setVisible(not suppressed and not near)
					local ph = math.sin(t * (2 * math.pi / 1.2))
					if root and not near and not suppressed and e.arrow.granted() then
						local ok, err = pcall(layRoute, e, root, pos, math.min(1, e.glowBase + ph * 0.08))
						if not ok then
							warn("Guide: " .. tostring(err))
							setEnabled(e, false)
						end
					else
						setEnabled(e, false)
					end
				end
			end
		end
	end)
end

return Guide
