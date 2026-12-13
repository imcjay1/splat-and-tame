--!strict
-- Combat remotes that are not in Contracts/Remotes yet (pass 4). Server-to-client only, so there is
-- nothing to validate or rate-limit: the server never listens on them. The orchestrator can move
-- them into Remotes.luau and Net later; the client side (Blaster/CombatLink) looks them up by name.
--
--   ReplicatedStorage.CombatNet.ShotResult  (RemoteEvent, to the shooter only)
--     (uid: string, result: "Hit" | "Crit" | "Dodged" | "Miss" | "Tamed", drops: integer, paint: number, critFlag: boolean)
--   ReplicatedStorage.CombatNet.PetShotFx   (UnreliableRemoteEvent, to all clients)
--     (ownerUserId: integer, fromPos: Vector3, uid: string, drops: integer)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatNet = {}

local folder: Folder? = nil
local shotResult: RemoteEvent? = nil
local petShotFx: UnreliableRemoteEvent? = nil

function CombatNet.start()
	if folder then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "CombatNet"
	local r = Instance.new("RemoteEvent")
	r.Name = "ShotResult"
	r.Parent = f
	local p = Instance.new("UnreliableRemoteEvent")
	p.Name = "PetShotFx"
	p.Parent = f
	f.Parent = ReplicatedStorage
	folder, shotResult, petShotFx = f, r, p
end

function CombatNet.shotResult(player: Player, uid: string, result: string, drops: number, paint: number, crit: boolean)
	local r = shotResult
	if r and player.Parent then
		r:FireClient(player, uid, result, drops, paint, crit)
	end
end

function CombatNet.petShot(ownerUserId: number, fromPos: Vector3, uid: string, drops: number)
	local p = petShotFx
	if p then
		p:FireAllClients(ownerUserId, fromPos, uid, drops)
	end
end

return CombatNet
