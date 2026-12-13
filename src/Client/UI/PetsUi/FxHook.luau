--!strict
-- Optional link to the vfx4 library (src/Client/Fx/Fx.luau, branch fx/vfx4). The Pets UI plays its own screen-space
-- ceremony either way; when the library is in the build it also plays the world effect (orbs, flash, burst at the
-- forge or in front of the player). Missing library or a failing effect is a quiet no-op: effects are cosmetic.

local FxHook = {}

local lib: any = nil
local looked = false

local function find(): any
	if looked then
		return lib
	end
	looked = true
	local client = script.Parent.Parent.Parent -- Client/UI/PetsUi -> Client
	local folder = client and client:FindFirstChild("Fx")
	local mod = folder and folder:FindFirstChild("Fx")
	if mod and mod:IsA("ModuleScript") then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" then
			lib = result
		end
	end
	return lib
end

function FxHook.available(): boolean
	return find() ~= nil
end

-- Fx.play(name, opts) if the library has that effect.
function FxHook.play(name: string, opts: any?): boolean
	local fx = find()
	if not fx or type(fx.play) ~= "function" then
		return false
	end
	if type(fx.has) == "function" and not fx.has(name) then
		return false
	end
	local ok = pcall(fx.play, name, opts)
	return ok
end

return FxHook
