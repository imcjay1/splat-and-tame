--!strict
-- The Pets HUD slot (HudSlots, order 20). Hud.luau already registers the "pets" side button through HudSlots; this
-- drives its badge (how many pets have an upgrade or a fuse the player can afford right now) and pulses it when that
-- goes from none to some. If no "pets" slot exists (a build where Hud stopped registering it), it registers one.
-- Roblox runtime.

local HudSlots = require(script.Parent.Parent.HudSlots)
local Locks = require(script.Parent.Parent.Locks)
local ClientState = require(script.Parent.Parent.ClientState)
local PetsDeps = require(script.Parent.PetsDeps)
local PetsModel = require(script.Parent.PetsModel)
local FuseModel = require(script.Parent.FuseModel)

local PetsHud = {}

local started = false
local SLOT_ID = "pets"

-- Pets with something affordable now: a level (XP ready and coins) or an unlocked fuse action.
function PetsHud.readyCount(state: any, coins: number): number
	local deps = PetsDeps.get(state)
	local n = 0
	local upgradeOpen = not Locks.isLocked("PetUpgrade")
	local fuseOpen = not Locks.isLocked("Fusion")
	for _, c in PetsModel.cards(state, deps) do
		local ready = upgradeOpen and not c.atCap and c.xpReady and coins >= c.upgradeCost
		if not ready and fuseOpen then
			for _, a in FuseModel.actions(c, state, deps, false, coins) do
				if a.ready and not Locks.isLocked(a.featureId) then
					ready = true
					break
				end
			end
		end
		if ready then
			n += 1
		end
	end
	return n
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
			slot = HudSlots.register({ id = SLOT_ID, featureId = "Pets", icon = "heart", label = "Pets", order = 20, variant = "good", onActivated = openPanel })
		end
		local last: number? = nil
		while true do
			task.wait(1)
			local state = ClientState.get()
			if state and state.pen and not Locks.isLocked("Pets") then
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
