--!strict
-- Rares set 2 carry their own Idle, Walk and Run clips (fans, upright wings, orbiting moons the kit's procedural motion
-- cannot do). This keeps the right loop running on every "RareSet" model in the Workspace: wild, pen, follower. It only
-- writes the kit's clip attributes on this client; a one-off clip from the server (Spawn, Celebrate) plays out first.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local RareSetMotion = {}
RareSetMotion.TAG = "RareSet"
local LOOPS = { idle = "Idle", walk = "Walk", run = "Run" }
type State = { mine: number, clip: string, busyUntil: number }
local live: { [Model]: State } = {}

local function clipLength(m: Model, name: string): number
	local clips = m:FindFirstChild("Clips")
	local k = clips and clips:FindFirstChild(name)
	local best = 0
	if k then
		for _, f in k:GetChildren() do
			if f:IsA("Keyframe") then
				best = math.max(best, f.Time)
			end
		end
	end
	return best
end

local function step(m: Model, s: State, now: number)
	-- pen copies on this client are driven by Pen/PenController, which matches clip speed to how fast they walk
	if m:GetAttribute("PenDriven") then
		return
	end
	local id = m:GetAttribute("ClipId")
	local cid = if type(id) == "number" then id else 0
	if cid ~= s.mine and s.clip ~= "" then
		local name = m:GetAttribute("Clip")
		if type(name) == "string" and name ~= "Idle" and name ~= "Walk" and name ~= "Run" then
			s.busyUntil = now + clipLength(m, name)
		end
		s.mine = cid
		s.clip = "busy"
	end
	if now < s.busyUntil then
		return
	end
	local want = LOOPS[m:GetAttribute("Motion") or "idle"] or "Idle"
	if s.clip ~= want then
		s.clip = want
		s.mine = cid + 100000
		m:SetAttribute("Clip", want)
		m:SetAttribute("ClipLooped", true)
		m:SetAttribute("ClipSpeed", 1)
		m:SetAttribute("ClipId", s.mine)
	end
end

function RareSetMotion.start()
	local function add(m: Instance)
		if m:IsA("Model") and live[m] == nil and m:IsDescendantOf(Workspace) then
			live[m] = { mine = 0, clip = "", busyUntil = os.clock() + 0.25 } -- let the kit attach first
		end
	end
	CollectionService:GetInstanceAddedSignal(RareSetMotion.TAG):Connect(add)
	for _, m in CollectionService:GetTagged(RareSetMotion.TAG) do
		add(m)
	end
	task.spawn(function()
		while true do
			local now = os.clock()
			for m, s in live do
				if not m:IsDescendantOf(Workspace) then
					live[m] = nil
				else
					step(m, s, now)
				end
			end
			task.wait(0.15)
		end
	end)
end

return RareSetMotion
