--!strict
-- Soft link to the Blaster role's BlasterController (Services.BlasterController). It may load after the UI or
-- not exist yet in a given build, so every call is guarded. Menus and cinematics take "locks" on firing; the
-- blaster is enabled only while no lock is held.

local BlasterLink = {}

local controller: any = nil
local resolved = false
local locks: { [string]: boolean } = {}

local function resolve(): any
	if controller then
		return controller
	end
	local clientFolder = script.Parent.Parent
	local blaster = clientFolder:FindFirstChild("Blaster")
	local module = if blaster then blaster:FindFirstChild("BlasterController") else nil
	if module and module:IsA("ModuleScript") then
		local ok, mod = pcall(require, module)
		if ok and type(mod) == "table" then
			controller = mod
		end
	end
	resolved = controller ~= nil
	return controller
end

local function apply()
	local c = resolve()
	if c and c.setEnabled then
		local enabled = next(locks) == nil
		pcall(c.setEnabled, enabled)
	end
end

function BlasterLink.lock(reason: string)
	locks[reason] = true
	apply()
end

function BlasterLink.unlock(reason: string)
	locks[reason] = nil
	apply()
end

function BlasterLink.isLocked(): boolean
	return next(locks) ~= nil
end

-- The creature Model under the crosshair, or nil.
function BlasterLink.getAimTarget(): Model?
	local c = if resolved then controller else resolve()
	if c and c.getAimTarget then
		local ok, model = pcall(c.getAimTarget)
		if ok and typeof(model) == "Instance" and model:IsA("Model") and model.Parent then
			return model
		end
	end
	return nil
end

return BlasterLink
