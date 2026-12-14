--!strict
-- The mouse pointer while a menu is up (pass 7). Cameron: "Cursor doesn't show above UI pop ups."
-- Panels already switched the blaster off, which gave the arrow back; popup cards (onboarding, unlocks, level-ups,
-- welcome back) did not, so on PC the pointer stayed hidden behind the crosshair or locked to the centre of the
-- screen. Anything modal now takes a hold here. While at least one hold is taken:
--   * the blaster is off (BlasterLink lock), so its crosshair is hidden and it stops hiding the arrow;
--   * MouseBehavior is Default and MouseIconEnabled is true, re-applied every frame after the camera scripts,
--     because shift lock and first person set LockCenter every frame.
-- Nothing is forced on touch or gamepad. Roblox runtime; the rule is CursorModel-free: holds are just a set.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BlasterLink = require(script.Parent.BlasterLink)

local Cursor = {}

local LOCK = "cursor"
local BIND = "SplatCursorFree"
local holds: { [string]: boolean } = {}
local bound = false

local function free()
	if not UserInputService.MouseEnabled then
		return
	end
	if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if not UserInputService.MouseIconEnabled then
		UserInputService.MouseIconEnabled = true
	end
end

local function apply()
	local any = next(holds) ~= nil
	if any and not bound then
		bound = true
		BlasterLink.lock(LOCK)
		-- after the camera (which is where shift lock and first person lock the mouse)
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value, free)
		free()
	elseif not any and bound then
		bound = false
		pcall(function()
			RunService:UnbindFromRenderStep(BIND)
		end)
		BlasterLink.unlock(LOCK) -- the blaster and the camera take the mouse back on their next frame
	end
end

-- `reason` names the menu ("panel", "popup", "goals"): one hold per reason, released by the same name.
function Cursor.hold(reason: string)
	holds[reason] = true
	apply()
end

function Cursor.release(reason: string)
	holds[reason] = nil
	apply()
end

function Cursor.isFree(): boolean
	return next(holds) ~= nil
end

return Cursor
