--!strict
-- Studio-only sanity checks, run once on start. Errors loudly in Studio, does nothing in a live server.

local RunService = game:GetService("RunService")

local Copy = require(script.Parent.Copy)
local NotifyPrep = require(script.Parent.NotifyPrep)

local DevChecks = {}

function DevChecks.run()
	if not RunService:IsStudio() then
		return
	end
	local missing: { string } = {}
	for _, key in NotifyPrep.toastKeys do
		if Copy.toast(key) == nil then
			table.insert(missing, key)
		end
	end
	for code, key in Copy.codeToKey :: any do
		if Copy.toast(key) == nil then
			table.insert(missing, code .. "->" .. key)
		end
	end
	if #missing > 0 then
		error("DevChecks: missing Copy toast keys: " .. table.concat(missing, ", "))
	end
end

return DevChecks
