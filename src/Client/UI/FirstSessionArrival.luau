--!strict
-- Pass 10 arrival moment (Config.FirstSession.arrival, docs/first_session10.md). Roblox runtime.
-- A brand-new player (never tamed): as the join cover lifts, the camera drops from high above onto the player in
-- `seconds` (Quad out) and a paint splash rings their feet, so the first thing they see is their island and the
-- glowing first creature right next to them. Input is never held: the character can move during the drop, and
-- the camera hands back to Roblox's own at the end. Reduced motion: the splash only. The drop is a 1.4 s transient render bind (tests/perf_budget).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraLease = require(script.Parent.CameraLease)

local FirstSessionArrival = {}

local played = false
local BIND = "SplatArrivalDrop"

local function reduced(settings: any): boolean
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	-- reduced motion only (QA pass 10, v155): skipping tame cinematics is not a reason to skip the arrival
	return (ok and v == true) or (type(settings) == "table" and settings.reducedMotion == true)
end

local function splash(root: BasePart, cfg: any, colour: Color3)
	local ring = Instance.new("Part")
	ring.Name = "ArrivalSplash"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = colour
	ring.Transparency = 0.15
	ring.Size = Vector3.new(0.3, 2, 2)
	-- a cylinder's axis is X: lay it flat on the ground under the feet
	ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = Workspace
	local d = cfg.splashStuds
	TweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, d, d), Transparency = 1,
	}):Play()
	task.delay(0.7, function()
		ring:Destroy()
	end)
end

-- Waits (at most `limit` s) until fn() is true, a frame at a time.
local function waitFor(limit: number, fn: () -> boolean): boolean
	local t0 = os.clock()
	while not fn() do
		if os.clock() - t0 > limit then
			return false
		end
		RunService.RenderStepped:Wait()
	end
	return true
end

-- Plays once per client session. Returns the mode it played ("Drop" | "Splash") or nil. Yields until the character
-- and the camera are ready (QA pass 10, v155: at join the camera was not yet Custom, or Roblox's camera reset it
-- after CharacterAdded, so it fell back to the splash and never rose above 5.7 studs). The drop is driven by a
-- transient render bind (tests/perf_budget) that re-asserts Scriptable every frame for its 1.4 s, so Roblox's camera
-- cannot take it back half way; Custom returns at the end. Input stays free throughout.
function FirstSessionArrival.play(cfg: any, settings: any, colour: Color3): string?
	if played or type(cfg) ~= "table" or cfg.enabled ~= true then
		return nil
	end
	played = true
	local player = Players.LocalPlayer
	local char: Model? = nil
	local root: BasePart? = nil
	local hum: Humanoid? = nil
	waitFor(5, function(): boolean
		char = player.Character
		root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		return root ~= nil and hum ~= nil
	end)
	local cam = Workspace.CurrentCamera
	if not root or not cam then
		return nil
	end
	local r = root :: BasePart
	if reduced(settings) then
		splash(r, cfg, colour)
		return "Splash"
	end
	-- the camera follows the character and has settled behind it (a couple of frames after the subject is set)
	waitFor(3, function(): boolean
		return cam.CameraSubject == hum and cam.CameraType == Enum.CameraType.Custom
	end)
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	local settled = cam.CFrame
	local offset = settled.Position - r.Position -- the follow camera's place, kept relative as the character moves
	local look = settled.Rotation
	local start = CFrame.lookAt(r.Position + Vector3.new(0, cfg.dropStuds, cfg.dropStuds * 0.3), r.Position)
	local t0 = os.clock()
	local done = false
	local lease: number? = nil
	local function release()
		if done then
			return
		end
		done = true
		pcall(function()
			RunService:UnbindFromRenderStep(BIND)
		end)
		CameraLease.release("arrival", lease) -- Custom and the Humanoid back (UI/CameraLease, QA pass 10, v156)
	end
	lease = CameraLease.take("arrival", cfg.seconds + 0.5)
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local k = math.clamp((os.clock() - t0) / cfg.seconds, 0, 1)
		if k >= 1 or not r.Parent then
			release()
			return
		end
		cam.CameraType = Enum.CameraType.Scriptable
		local e = 1 - (1 - k) * (1 - k) -- Quad out
		local finish = CFrame.new(r.Position + offset) * look
		cam.CFrame = start:Lerp(finish, e)
	end)
	task.delay(cfg.seconds * 0.6, function()
		if r.Parent then
			splash(r, cfg, colour)
		end
	end)
	-- never trap the camera: whatever happens, Roblox's camera is back shortly after the drop
	task.delay(cfg.seconds + 0.5, release)
	return "Drop"
end

return FirstSessionArrival
