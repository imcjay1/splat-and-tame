--!strict
-- The one per-frame loop for the animated things of the world (premium12): signs, eggs and altars, podiums, machines.
-- Do not connect RenderStepped or Heartbeat for a prop: add a show here. The loop picks what is awake by distance and
-- device (ShowLogic), steps far shows less often, stops everything under Reduce motion and trims hard on Low effects.
--
--   local remove = ShowLoop.add({
--       at = function() return model:GetPivot().Position end,   -- read at 2 Hz, cheap
--       radius = 120,                                          -- studs at which it may start moving
--       cost = 1,                                              -- 1 = a few parts; 3 = a big machine
--       wake = function() end,                                 -- optional: collect parts, make emitters
--       step = function(t, dt) end,                            -- t: seconds, steady; pose from t, never accumulate
--       rest = function() end,                                 -- put every part back to its built pose
--   })
--
-- Move parts with ShowLoop.move(part, cframe) inside step: all moves of a frame go out in one BulkMoveTo. A part that
-- the server also moves must not be used here. A show that errors is put to rest and never runs again.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Logic = require(script.Parent.ShowLogic)
local FxKit = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any

local ShowLoop = {}

export type Show = {
	at: () -> Vector3?,
	radius: number,
	cost: number?,
	wake: (() -> ())?,
	step: (t: number, dt: number) -> (),
	rest: (() -> ())?,
}
type Entry = { id: number, show: Show, awake: boolean, distance: number, last: number, dead: boolean }

local entries: { [number]: Entry } = {}
local nextId = 0
local started = false
local tier = "phone"
local parts: { BasePart }, cframes: { CFrame } = {}, {}

local function guard(e: Entry, name: string, fn: any, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("ShowLoop: " .. name .. " failed, show stopped: " .. tostring(err))
		e.dead = true
		if name ~= "rest" and e.show.rest then
			pcall(e.show.rest)
		end
		e.awake = false
	end
end

local function choose()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	tier = if FxKit.low() then "low" else FxKit.form()
	local from = camera.CFrame.Position
	local list: { Logic.Candidate } = {}
	for id, e in entries do
		if not e.dead then
			local ok, at = pcall(e.show.at)
			if ok and typeof(at) == "Vector3" then
				e.distance = ((at :: any) - from).Magnitude
				table.insert(list, { id = id, distance = e.distance, radius = e.show.radius, cost = e.show.cost or 1 })
			else
				e.distance = math.huge
			end
		end
	end
	local keep = Logic.choose(list, tier, FxKit.reduced())
	for id, e in entries do
		if not e.dead and keep[id] ~= e.awake and (keep[id] or e.awake) then
			e.awake = keep[id] == true
			if e.awake then
				e.last = -1
				if e.show.wake then
					guard(e, "wake", e.show.wake)
				end
			elseif e.show.rest then
				guard(e, "rest", e.show.rest)
			end
		end
	end
end

function ShowLoop.move(part: BasePart, cf: CFrame)
	table.insert(parts, part)
	table.insert(cframes, cf)
end

function ShowLoop.add(show: Show): () -> ()
	nextId += 1
	local id = nextId
	entries[id] = { id = id, show = show, awake = false, distance = math.huge, last = -1, dead = false }
	return function()
		local e = entries[id]
		if e then
			entries[id] = nil
			if e.awake and show.rest then
				pcall(show.rest)
			end
		end
	end
end

function ShowLoop.start()
	if started then
		return
	end
	started = true
	local sinceChoose = 1
	RunService.RenderStepped:Connect(function(dt: number)
		sinceChoose += dt
		if sinceChoose >= 0.5 then
			sinceChoose = 0
			choose()
		end
		local t = Workspace:GetServerTimeNow() % 86400 -- shared clock: everyone sees the same beat
		table.clear(parts)
		table.clear(cframes)
		for _, e in entries do
			if e.awake then
				local since = if e.last < 0 then dt else t - e.last
				if since < 0 or e.last < 0 or since >= Logic.interval(e.distance, e.show.radius, tier) then
					e.last = t
					guard(e, "step", e.show.step, t, math.clamp(since, 0, 0.1))
				end
			end
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return ShowLoop
