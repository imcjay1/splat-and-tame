--!strict
-- Entry script for the World systems role on the client (one entry script per role).
-- Each part starts on its own so one failing never takes down the others.
local function safeStart(name: string, module: ModuleScript)
	local ok, err = pcall(function()
		(require(module) :: any).start()
	end)
	if not ok then
		warn("World: " .. name .. " failed to start: " .. tostring(err))
	end
end

task.spawn(safeStart, "Gates", script.Parent.Gates)
task.spawn(safeStart, "ChestPrompts", script.Parent.ChestPrompts)
task.spawn(safeStart, "GliderClient", script.Parent.GliderClient)
task.spawn(safeStart, "BounceClient", script.Parent.BounceClient)
task.spawn(safeStart, "FarLodSwap", script.Parent.FarLodSwap)
task.spawn(safeStart, "ShowLoop", script.Parent.ShowLoop) -- premium12: the one loop for animated signs, eggs, altars, machines
task.spawn(safeStart, "Signs", script.Parent.Signs.Signs) -- premium12: hub signs, gate boards, way posts, the paw trail
task.spawn(safeStart, "WorldLife", script.Parent.WorldLife) -- centrepiece shows, swaying props, balloons
task.spawn(safeStart, "DeviceTuning", script.Parent.DeviceTuning) -- slow phones: Low effects for the visit, animal detail
task.spawn(safeStart, "HubSigns", script.Parent.HubSigns) -- isle5: the hub's big name boards
task.spawn(safeStart, "PlotSigns", script.Parent.PlotSigns) -- isle5: names on the pet stages
task.spawn(safeStart, "ArriveView", script.Parent.ArriveView) -- hub13: the camera behind the player after a portal
task.spawn(safeStart, "EggShow", script.Parent.Eggs.EggShow) -- premium12: the living pods on altars and in the pod shop
task.spawn(safeStart, "GroupBoard", script.Parent.GroupBoard) -- pass 9: the Kaizen Games group board
task.spawn(safeStart, "Machines", script.Parent:WaitForChild("Machines"):WaitForChild("Machines")) -- premium12: podiums, stands and machines
