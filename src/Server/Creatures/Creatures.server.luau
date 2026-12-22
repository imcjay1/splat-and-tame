--!strict
-- Entry script for the Creatures and combat role (one entry script per role).

-- 22 Dec (phone loading): the licensed animal pack is 35,000 instances nobody needs at runtime, and anything in
-- ReplicatedStorage is sent to every player before they can play. ClipPack keeps it in ServerStorage; if a sync ever puts
-- it back, move it out again before anyone joins.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
if ReplicatedStorage:FindFirstChild("CreatureKit") then
	local pack = ReplicatedStorage:FindFirstChild("CatchingAnimalsPack")
	if pack then
		pack.Parent = game:GetService("ServerStorage")
	end
end

local CreatureService = require(script.Parent.CreatureService)
CreatureService.start()
