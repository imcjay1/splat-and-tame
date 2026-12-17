--!strict
-- The Pets HUD slot (HudSlots, order 20). Hud.luau already registers the "pets" side button through HudSlots; this
-- drives its badge (how many pets are ready to fuse or level up right now) and pulses it when that
-- goes from none to some. If no "pets" slot exists (a build where Hud stopped registering it), it registers one.
-- Roblox runtime.

local HudSlots = require(script.Parent.Parent.HudSlots)
local ClientState = require(script.Parent.Parent.ClientState)
local PetsDeps = require(script.Parent.PetsDeps)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)
local ReadyModel = require(script.Parent.ReadyModel)

local PetsHud = {}

local started = false
local SLOT_ID = "pets"

-- Pets that can fuse or level up now: the same scan as the tile pills and the Ready filter (ReadyModel).
function PetsHud.readyCount(state: any, coins: number): number
	local deps = PetsDeps.get(state)
	local scan = ReadyModel.scan(PetsModel.cards(state, deps), state, deps, {
		fuse = FuseModel, coins = coins, substitute = PetsDeps.session.substitute == true,
		levelOpen = not PetsDeps.locked("PetUpgrade"), fuseOpen = not PetsDeps.locked("Fusion"), locked = PetsDeps.locked,
	})
	return scan.n
end

function PetsHud.start(openPanel: () -> ())
	if started then
		return
	end
	started = true
	task.spawn(function()
		local slot = nil
		for _ = 1, 40 do
			slot = HudSlots.get(SLOT_ID)
			if slot then
				break
			end
			task.wait(0.5)
		end
		if not slot then
			slot = HudSlots.register({ id = SLOT_ID, featureId = "Pets", icon = "pets", label = "Pets", order = 20, variant = "good", onActivated = openPanel })
		end
		local last: number? = nil
		while true do
			task.wait(1)
			local state = ClientState.get()
			if state and state.pen and not PetsDeps.locked("Pets") then
				local ok, n = pcall(PetsHud.readyCount, state, ClientState.coinsNow())
				if ok and n ~= last and (n > 0 or (last or 0) > 0) then
					slot.setBadge(if n > 0 then n else nil)
					if n > 0 and (last or 0) == 0 then
						slot.pulse(3)
					end
					last = n
				elseif ok and last == nil then
					last = n
				end
			end
		end
	end)
end

return PetsHud
