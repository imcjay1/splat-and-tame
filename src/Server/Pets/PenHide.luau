--!strict
-- Hides equipped pets from the pen display (world spec 5.1: an equipped creature "still counts in
-- the pen and keeps earning ... is hidden from the pen display").
--
-- The pen contents stay untouched in Data, so income, capacity and the index never change. Only the
-- list handed to Creatures' PenDisplay.sync is filtered. PenDisplay is Creatures' module and this
-- role may not edit it, so this wraps PenDisplay.sync at runtime (the call sites read the field on
-- every call, so the wrapper takes effect whatever the start order). It is a stop-gap: the clean fix
-- is the one-line change in CreatureService listed in the hand-back as a contract request, after
-- which this module can be deleted (install() then finds nothing to wrap and stays quiet).
--
-- An unequipped pet is no longer in the filtered list's "hidden" set, so PenDisplay adds it back on
-- its next sync and the pen's own arrival drop plays.

local ServerScriptService = game:GetService("ServerScriptService")

local PetRules = require(script.Parent.PetRules)

local PenHide = {}

local installed = false

function PenHide.install(getEquipped: (Player) -> { string }): boolean
	if installed then
		return true
	end
	local server = ServerScriptService:FindFirstChild("Server")
	local creatures = server and server:FindFirstChild("Creatures")
	local module = creatures and creatures:FindFirstChild("PenDisplay")
	if not module or not module:IsA("ModuleScript") then
		return false
	end
	local ok, PenDisplay = pcall(require, module)
	if not ok or type(PenDisplay) ~= "table" or type((PenDisplay :: any).sync) ~= "function" then
		return false
	end
	local display = PenDisplay :: any
	local original = display.sync
	display.sync = function(player: Player, penList: { any }, penPart: BasePart?, resting: { string }?)
		local equipped = getEquipped(player)
		return original(player, PetRules.penWithoutEquipped(penList, equipped), penPart, resting)
	end
	installed = true
	return true
end

return PenHide
