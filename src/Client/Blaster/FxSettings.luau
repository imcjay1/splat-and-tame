--!strict
-- One place the world FX ask "how much should I do on this device". Reads the client settings through
-- StateView (lowEffects, reducedMotion) and Roblox's own reduced-motion flag.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StateView = require(script.Parent.StateView)
local VfxMath = require(script.Parent.VfxMath)

local FxSettings = {}

local cachedForm = "desktop"
local cachedAt = -10

function FxSettings.low(): boolean
	return StateView.lowEffects()
end

-- UI's Motion (optional: the blaster runs without the UI folder in some test places). Motion.isReduced is the one
-- switch the Settings toggle and the device flag both drive (ui9/devices); pass 9 asks every feel effect to follow it.
local motion: any = nil
local function uiReduced(): boolean
	if motion == nil then
		motion = false
		local ui = script.Parent.Parent:FindFirstChild("UI")
		local mod = ui and ui:FindFirstChild("Motion")
		if mod and mod:IsA("ModuleScript") then
			local ok, m = pcall(require, mod)
			if ok and type(m) == "table" and type(m.isReduced) == "function" then
				motion = m
			end
		end
	end
	if motion then
		local ok, v = pcall(motion.isReduced)
		return ok and v == true
	end
	return false
end

-- Reduced motion: the saved setting, UI Motion's switch or Roblox's own flag. Turns off the crit hit-stop, the FOV
-- punch, the camera bounce (the shake), the hit wobble and flinch, the tame spin and the stamp slam.
function FxSettings.reduced(): boolean
	if StateView.reducedMotion() or uiReduced() then
		return true
	end
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and v == true
end

-- "phone" | "tablet" | "desktop", re-read at most once a second.
function FxSettings.form(): string
	local now = os.clock()
	if now - cachedAt > 1 then
		cachedAt = now
		local cam = Workspace.CurrentCamera
		local size = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		cachedForm = VfxMath.classify(size.X, size.Y, UserInputService.TouchEnabled)
	end
	return cachedForm
end

-- Sets a texture only when an id exists, so an un-uploaded asset keeps the engine's default particle look
-- (an empty Texture would draw a plain square).
function FxSettings.texture(emitter: ParticleEmitter, id: string)
	if id ~= "" then
		emitter.Texture = id
	end
end

return FxSettings
