--!strict
-- The Pets panel's calls to the pets4-server remotes (Contracts/Remotes: EquipPet, EquipBestPets, UpgradePet,
-- FusePet). One place maps a refusal to a toast line and the `denied` sound. Roblox runtime.

local PetsCopy = require(script.Parent.PetsCopy)

local PetsNet = {}

local inFlight: { [string]: boolean } = {}

local function refuse(api: any, name: string, res: any)
	local code = if type(res.code) == "string" then res.code else "Busy"
	local line = (PetsCopy.codes :: any)[code] or PetsCopy.codes.Busy
	if code == "NotEnoughCopies" and type(res.data) == "table" and type(res.data.need) == "number" then
		line = PetsCopy.render(PetsCopy.fuse.needCopies, { have = res.data.have or 0, need = res.data.need })
	end
	api.toasts.showText("Pets:" .. name, line, "bad", 2.2)
	api.audio.play("denied", 0.45)
end

-- One call per remote at a time: a second tap while one is in flight is dropped, not queued.
local function call(api: any, name: string, ...: any): any
	if inFlight[name] then
		return { ok = false, code = "Busy", quiet = true }
	end
	inFlight[name] = true
	local ok, res = pcall(api.net.invoke, name, ...)
	inFlight[name] = nil
	if not ok or type(res) ~= "table" then
		res = { ok = false, code = "Busy" }
	end
	if not res.ok then
		refuse(api, name, res)
	end
	return res
end

function PetsNet.equip(api: any, uid: string, equip: boolean): any
	return call(api, "EquipPet", uid, equip)
end

function PetsNet.equipBest(api: any): any
	return call(api, "EquipBestPets")
end

function PetsNet.upgrade(api: any, uid: string, levels: number): any
	return call(api, "UpgradePet", uid, math.clamp(math.floor(levels), 1, 10))
end

function PetsNet.fuse(api: any, uid: string, action: string, substitute: boolean): any
	return call(api, "FusePet", uid, action, substitute == true)
end

-- Pass 10: one operation on a list of pets (BatchPets). Returns the server's reply; `data.skipped` says which pets
-- were left out and why. A refused call is toasted like every other pets call.
function PetsNet.batch(api: any, op: string, uids: { string }, opts: { action: string?, levels: number?, substitute: boolean? }?): any
	local o = opts or {}
	return call(api, "BatchPets", op, uids, o.action or "", math.clamp(math.floor(o.levels or 1), 1, 10), o.substitute == true)
end

-- Pass 10: the favourite toggle for one pet (BatchPets Favourite / Unfavourite).
function PetsNet.lock(api: any, uid: string, locked: boolean): any
	return PetsNet.batch(api, if locked then "Favourite" else "Unfavourite", { uid })
end

return PetsNet
