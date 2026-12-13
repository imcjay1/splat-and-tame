--!strict
-- Client side of Server/Creatures/CombatNet: the pass-4 combat remotes that are not in Contracts yet.
-- Waits for them in the background so a server without them (an older build) never blocks the blaster.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLink = {}

export type ShotResultFn = (uid: string, result: string, drops: number, paint: number, crit: boolean) -> ()
export type PetShotFn = (ownerUserId: number, fromPos: Vector3, uid: string, drops: number) -> ()

local started = false

function CombatLink.start(onShotResult: ShotResultFn, onPetShot: PetShotFn)
	if started then
		return
	end
	started = true
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("CombatNet", 60)
		if not folder then
			warn("CombatLink: no CombatNet folder; hit feedback falls back to paint changes")
			return
		end
		local r = folder:WaitForChild("ShotResult", 10)
		if r and r:IsA("RemoteEvent") then
			r.OnClientEvent:Connect(function(uid: any, result: any, drops: any, paint: any, crit: any)
				if type(uid) == "string" and type(result) == "string" then
					onShotResult(uid, result, if type(drops) == "number" then drops else 0, if type(paint) == "number" then paint else 0, crit == true)
				end
			end)
		end
		local p = folder:WaitForChild("PetShotFx", 10)
		if p and p:IsA("UnreliableRemoteEvent") then
			p.OnClientEvent:Connect(function(owner: any, fromPos: any, uid: any, drops: any)
				if type(owner) == "number" and typeof(fromPos) == "Vector3" and type(uid) == "string" then
					onPetShot(owner, fromPos, uid, if type(drops) == "number" then drops else 0)
				end
			end)
		end
	end)
end

function CombatLink.isReady(): boolean
	local f = ReplicatedStorage:FindFirstChild("CombatNet")
	return f ~= nil and f:FindFirstChild("ShotResult") ~= nil
end

return CombatLink
