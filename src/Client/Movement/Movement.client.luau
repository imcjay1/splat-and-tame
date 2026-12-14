--!strict
-- Entry script for movement on the client (14 Dec: sprint and auto-run). One entry script for the folder.
local ok, err = pcall(function()
	(require(script.Parent.MovementController) :: any).start()
end)
if not ok then
	warn("Movement: failed to start: " .. tostring(err))
end
