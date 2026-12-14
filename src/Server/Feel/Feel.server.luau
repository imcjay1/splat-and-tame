--!strict
-- Entry script for the pass 9 game-feel role on the server: tame combos (ComboService).
local ok, err = pcall(function()
	(require(script.Parent.ComboService) :: any).start()
end)
if not ok then
	warn("Feel: ComboService failed to start: " .. tostring(err))
end
