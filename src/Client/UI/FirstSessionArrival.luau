--!strict
-- Pass 10 arrival moment (Config.FirstSession.arrival, docs/first_session10.md). Roblox runtime.
-- A brand-new player (never tamed): as the join cover lifts, the camera drops from high above onto the player in
-- `seconds` (Quad out) and a paint splash rings their feet, so the first thing they see is their island and the
-- glowing first creature right next to them. Input is never held: the character can move during the drop, and
-- the camera hands back to Roblox's own at the end (or at once if the player turns it). reducedMotion or
-- skipCinematics: the splash only. Event-driven (tweens), no per-frame handler.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FirstSessionArrival = {}

local played = false

local function reduced(settings: any): boolean
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return (ok and v == true) or (type(settings) == "table" and (settings.reducedMotion == true or settings.skipCinematics == true))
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

-- Plays once per client session. Returns the mode it played ("Drop" | "Splash") or nil.
function FirstSessionArrival.play(cfg: any, settings: any, colour: Color3): string?
	if played or type(cfg) ~= "table" or cfg.enabled ~= true then
		return nil
	end
	local player = Players.LocalPlayer
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local cam = Workspace.CurrentCamera
	if not root or not cam then
		return nil
	end
	played = true
	if reduced(settings) or cam.CameraType ~= Enum.CameraType.Custom then
		splash(root, cfg, colour)
		return "Splash"
	end
	local finish = cam.CFrame
	local above = root.Position + Vector3.new(0, cfg.dropStuds, cfg.dropStuds * 0.3)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(above, root.Position)
	local tween = TweenService:Create(cam, TweenInfo.new(cfg.seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = finish })
	local done = false
	local function release()
		if done then
			return
		end
		done = true
		tween:Cancel()
		cam.CameraType = Enum.CameraType.Custom
	end
	tween.Completed:Connect(release)
	tween:Play()
	task.delay(cfg.seconds * 0.6, function()
		if root.Parent then
			splash(root, cfg, colour)
		end
	end)
	-- never trap the camera: whatever happens, Roblox's camera is back shortly after the drop
	task.delay(cfg.seconds + 0.5, release)
	return "Drop"
end

return FirstSessionArrival
