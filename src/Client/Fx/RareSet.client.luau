--!strict
-- Entry script for the animals' own unlock layer (RareSetFx, every species), the looping motion of the sets that carry
-- their own Idle, Walk and Run clips (RareSetMotion), and in Studio the dev preview of any unlock (UI/RevealPreview).
local RunService = game:GetService("RunService")

task.spawn(require(script.Parent.RareSetMotion).start)
task.spawn(require(script.Parent.RareSetFx).start)
if RunService:IsStudio() then
	task.spawn(require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("RevealPreview")).start)
end
