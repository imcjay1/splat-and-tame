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

function FxSettings.reduced(): boolean
	if StateView.reducedMotion() then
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
