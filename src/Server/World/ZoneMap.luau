--!strict
-- The 80-stage zone map, built once from Config. Runtime wrapper over StageZoneLogic (pure).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local StageZoneLogic = require(script.Parent.StageZoneLogic)

return StageZoneLogic.build(Config.Islands, Config.Stages)
