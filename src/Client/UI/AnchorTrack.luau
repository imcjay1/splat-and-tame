--!strict
-- Waits for a tagged model's parts to exist before reporting its bounds, and reports again if more parts stream
-- in later, so anchors are never placed at the origin. Invisible parts (Transparency 1) count like any other.
-- Roblox runtime; the readiness rules live in Anchoring (Lune-tested).

local Anchoring = require(script.Parent.Anchoring)

local AnchorTrack = {}

local TIMEOUT = 30 -- seconds to wait for a model to stream in before giving up
local REQUIRED_GRACE = 5 -- seconds to wait for the named parts before using whatever has arrived

-- World-space bounds of every BasePart under inst (our own anchor parts excluded).
local function boundsOf(inst: Instance): (CFrame?, Vector3?)
	local lo: Vector3? = nil
	local hi: Vector3? = nil
	local function add(p: BasePart)
		if Anchoring.isAnchorName(p.Name) then
			return
		end
		local cf, s = p.CFrame, p.Size
		local r = cf.RightVector:Abs() * (s.X / 2) + cf.UpVector:Abs() * (s.Y / 2) + cf.LookVector:Abs() * (s.Z / 2)
		local a, b = cf.Position - r, cf.Position + r
		lo = if lo then lo:Min(a) else a
		hi = if hi then hi:Max(b) else b
	end
	if inst:IsA("BasePart") then
		add(inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			add(d)
		end
	end
	if lo and hi then
		local size = hi - lo
		if Anchoring.anchorReady(size) then
			return CFrame.new((lo + hi) / 2), size
		end
	end
	return nil, nil
end

-- onChange(cf, size, first): called once when the bounds first become real, then again if they move.
-- `parts`: names that should exist first (waits up to REQUIRED_GRACE s, then uses what is there).
function AnchorTrack.watch(inst: Instance, parts: { string }?, onChange: (CFrame, Vector3, boolean) -> ())
	local required = parts or {}
	local started = os.clock()
	local first = true
	local lastPos: Vector3? = nil
	local lastSize: Vector3? = nil
	local dirty = true
	local warned = false
	local conns: { RBXScriptConnection } = {}

	local function have(): { [string]: boolean }
		local h: { [string]: boolean } = {}
		for _, n in required do
			h[n] = inst:FindFirstChild(n, true) ~= nil
		end
		return h
	end

	local function evaluate()
		dirty = false
		if first and not Anchoring.hasParts(have(), required) and os.clock() - started < REQUIRED_GRACE then
			return
		end
		local cf, size = boundsOf(inst)
		if not cf or not size then
			return
		end
		local pos = cf.Position
		if first or (lastPos :: Vector3):FuzzyEq(pos, 0.01) == false or (lastSize :: Vector3):FuzzyEq(size, 0.01) == false then
			local wasFirst = first
			first = false
			lastPos, lastSize = pos, size
			onChange(cf, size, wasFirst)
		end
	end

	local function mark()
		dirty = true
	end
	table.insert(conns, inst.DescendantAdded:Connect(mark))
	table.insert(conns, inst.DescendantRemoving:Connect(mark))

	task.spawn(function()
		while inst.Parent ~= nil do
			if dirty or first then
				evaluate()
			end
			if first and not warned and os.clock() - started > TIMEOUT then
				warned = true -- keep waiting (it may still stream in); just say so once
				warn("AnchorTrack: still waiting for parts of " .. inst:GetFullName())
			end
			task.wait(if first then 0.2 else 0.5)
		end
		for _, c in conns do
			c:Disconnect()
		end
	end)
end

return AnchorTrack
