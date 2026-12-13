--!strict
-- Combat's server-to-client remotes. Since pass 4b they are contracts (Remotes.ShotResult, Remotes.PetShotFx)
-- sent through Net; this module only keeps the call sites short and drops sends to players who have left.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any

local CombatNet = {}

-- Kept for callers from pass 4; Net creates the remotes itself.
function CombatNet.start() end

-- To the shooter only. result: Hit | Crit | Dodged | Miss | Tamed. drops is an integer (the Remotes contract).
function CombatNet.shotResult(player: Player, uid: string, result: string, drops: number, paint: number, crit: boolean)
	if player.Parent then
		Net.fire("ShotResult", player, uid, result, math.floor(drops + 0.5), paint, crit)
	end
end

-- To every client: a pet's hit landed.
function CombatNet.petShot(ownerUserId: number, fromPos: Vector3, uid: string, drops: number)
	Net.fireAll("PetShotFx", ownerUserId, fromPos, uid, math.floor(drops + 0.5))
end

return CombatNet
