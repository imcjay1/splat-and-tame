--!strict
-- Client side of the combat remotes (Remotes.ShotResult, Remotes.PetShotFx), through Net since pass 4b.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Net")) :: any

local CombatLink = {}

export type ShotResultFn = (uid: string, result: string, drops: number, paint: number, crit: boolean) -> ()
export type PetShotFn = (ownerUserId: number, fromPos: Vector3, uid: string, drops: number) -> ()

local started = false

function CombatLink.start(onShotResult: ShotResultFn, onPetShot: PetShotFn)
	if started then
		return
	end
	started = true
	Net.onEvent("ShotResult", function(uid: any, result: any, drops: any, paint: any, crit: any)
		if type(uid) == "string" and type(result) == "string" then
			onShotResult(uid, result, if type(drops) == "number" then drops else 0, if type(paint) == "number" then paint else 0, crit == true)
		end
	end)
	Net.onEvent("PetShotFx", function(owner: any, fromPos: any, uid: any, drops: any)
		if type(owner) == "number" and typeof(fromPos) == "Vector3" and type(uid) == "string" then
			onPetShot(owner, fromPos, uid, if type(drops) == "number" then drops else 0)
		end
	end)
end

function CombatLink.isReady(): boolean
	return started
end

return CombatLink
