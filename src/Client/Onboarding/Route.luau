--!strict
-- The walkable route from the player to a guide target (Roblox runtime; the maths is RouteMath, tested).
-- Both guides use it: the onboarding ground path (GuidePath) and the goal-chip beams (UI/Guide), so the arrows on
-- the floor follow the way the player really has to walk: round the plot fence, over the bridge deck, through the
-- gate, instead of a straight line across the grass and the void.
--
--   local r = Route.new()
--   local line = r:update(feet, goal, target)   -- every frame: the line to draw, player first, target last
--
-- PathfindingService gives the raw waypoints (agent narrow enough for the bridges); RouteMath simplifies and
-- rounds them, and every drawn point is snapped onto the ground or deck below it once per route. A new route is
-- asked for only when the target changes or moves, the player strays off the line, or the route is old, and never
-- more than once every RouteMath.look.minInterval seconds. With no path (an unstreamed island, a target in the air)
-- it falls back to a straight ground-hugging line, and keeps trying.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local RouteMath = require(script.Parent.RouteMath)

local Route = {}
Route.__index = Route

-- Agent: radius 1.5 fits every bridge deck (the narrowest is 4 studs); it may jump (bounce pads, steps).
local AGENT = { AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4 }
local LIFT = 0.12 -- drawn line sits this far above the surface
local STRAIGHT_REFRESH = 0.3 -- seconds between re-snaps of the straight fallback line

export type P = RouteMath.P
export type Tracker = typeof(setmetatable({} :: {
	path: Path?,
	points: { P }?, -- cleaned, ground-snapped route (nil = none yet or no path)
	cum: { number }?,
	target: Instance?,
	goalAsked: P?,
	askedAt: number,
	madeAt: number,
	pending: boolean,
	token: number,
	straight: { P }?,
	straightAt: number,
	straightFrom: P?,
	usingPath: boolean,
}, Route))

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
rayParams.RespectCanCollide = true
local filterAt = -math.huge

local function refreshFilter()
	local now = os.clock()
	if now - filterAt < 1 then
		return
	end
	filterAt = now
	local list: { Instance } = {}
	local char = Players.LocalPlayer.Character
	if char then
		table.insert(list, char)
	end
	for _, name in { "Creatures", "SplatOnboardingGuide", "SplatGuide" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

local function v3(p: P): Vector3
	return Vector3.new(p.x, p.y, p.z)
end

local function p3(v: Vector3): P
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Snap a point onto the surface under it (deck, ground, stairs); keeps its height over a gap.
local function snap(p: P): P
	local hit = Workspace:Raycast(Vector3.new(p.x, p.y + 4, p.z), Vector3.new(0, -14, 0), rayParams)
	return { x = p.x, y = (if hit then hit.Position.Y else p.y) + LIFT, z = p.z }
end

local function snapAll(points: { P }): { P }
	refreshFilter()
	local out = table.create(#points)
	for i, p in points do
		out[i] = snap(p)
	end
	return out
end

function Route.new(): Tracker
	return setmetatable({
		path = nil, points = nil, cum = nil, target = nil, goalAsked = nil, askedAt = -math.huge, madeAt = -math.huge,
		pending = false, token = 0, straight = nil, straightAt = -math.huge, straightFrom = nil, usingPath = false,
	}, Route)
end

function Route.reset(self: Tracker)
	self.token += 1
	self.points, self.cum, self.target, self.goalAsked = nil, nil, nil, nil
	self.askedAt, self.madeAt = -math.huge, -math.huge
	self.pending = false
	self.straight = nil
	self.usingPath = false
end

-- Whether the last update drew a real route (false = the straight fallback).
function Route.isPath(self: Tracker): boolean
	return self.usingPath
end

local function compute(self: Tracker, feet: P, goal: P)
	self.pending = true
	self.askedAt = os.clock()
	self.goalAsked = goal
	local my = self.token
	task.spawn(function()
		local path = self.path
		if not path then
			local ok, made = pcall(function()
				return PathfindingService:CreatePath(AGENT)
			end)
			path = if ok then made else nil
			self.path = path
		end
		local raw: { P } = {}
		if path then
			local ok = pcall(function()
				(path :: Path):ComputeAsync(v3(feet), v3(goal))
			end)
			local status = (path :: Path).Status
			if ok and (status == Enum.PathStatus.Success or status == Enum.PathStatus.ClosestNoPath) then
				for _, w in (path :: Path):GetWaypoints() do
					table.insert(raw, p3(w.Position))
				end
				if status == Enum.PathStatus.ClosestNoPath and #raw > 0 then
					table.insert(raw, goal) -- the rest of the way is unknown: finish straight
				end
			end
		end
		if self.token ~= my then
			return
		end
		self.pending = false
		if #raw >= 2 then
			local pts = snapAll(RouteMath.clean(raw))
			self.points = pts
			self.cum = RouteMath.cumulative(pts)
			self.madeAt = os.clock()
		else
			self.points, self.cum = nil, nil -- no path: straight fallback until the next try
		end
	end)
end

-- The straight fallback, resampled and snapped a few times a second.
local function straightLine(self: Tracker, feet: P, goal: P): { P }
	local now = os.clock()
	local s = self.straight
	local from = self.straightFrom
	if s and from and now - self.straightAt < STRAIGHT_REFRESH then
		local dx, dz = feet.x - from.x, feet.z - from.z
		if dx * dx + dz * dz < 4 then
			return s
		end
	end
	local line = snapAll(RouteMath.resample({ feet, goal }, RouteMath.look.resampleStep * 2))
	self.straight = line
	self.straightAt = now
	self.straightFrom = feet
	return line
end

-- The line to draw this frame, from the feet to the goal. `target` identifies the goal (a new one asks again).
function Route.update(self: Tracker, feet: P, goal: P, target: Instance?): { P }
	local now = os.clock()
	if target ~= self.target then
		self:reset()
		self.target = target
	end
	local strayed = math.huge
	local pts, cum = self.points, self.cum
	if pts and cum then
		strayed = (RouteMath.project(pts, cum, feet))
	end
	local moved = 0
	local ga = self.goalAsked
	if ga then
		local dx, dz = goal.x - ga.x, goal.z - ga.z
		moved = math.sqrt(dx * dx + dz * dz)
	end
	if not self.pending and RouteMath.shouldRecompute({
		hasRoute = pts ~= nil, sameTarget = true, targetMoved = moved, strayed = strayed,
		sinceAsked = now - self.askedAt, age = now - self.madeAt,
	}) then
		compute(self, feet, goal)
	end
	if pts and cum and strayed <= RouteMath.look.strayDistance * 2 then
		self.usingPath = true
		local line = RouteMath.fromPlayer(pts, cum, snap(feet), snap(goal))
		return line
	end
	self.usingPath = false
	return straightLine(self, feet, goal)
end

return Route
