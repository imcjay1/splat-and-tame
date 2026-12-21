--!strict
-- Pass 11 luck tiers (W3): the upgrade spin. When a tame lands Gold, Rainbow or Cosmic the server's TameResult
-- carries `tier`. Pass 11 pet popups (Cameron 21 Dec: "the luck pop up should show above the animal, not on top of
-- the screen"): the spin is a PetPopup above the pet itself, not a medallion high on the screen. It ticks through
-- the tier colours, slows down (Logic/Luck.spinPlan) and lands with a burst that grows per tier (PetPopupModel.look:
-- Gold < Rainbow < Cosmic; the first-session jackpot one step more), the multiplier counting up. Wordless, never
-- blocks input, allowed during the tutorial (world-anchored feedback, not a centre card). No per-frame handler.
-- Sounds: LuckSpin per tick, LuckLand_Gold / LuckLand_Rainbow / Jackpot on landing (a missing key plays nothing).
-- The odds panel opens from its own HUD / stand entry (a world popup takes no taps).

local PetPopup = require(script.Parent.PetPopup)

local LuckSpin = {}

-- The popup spec for a TameResult, or nil when there is nothing to spin (Normal).
function LuckSpin.specFor(result: any): PetPopup.Spec?
	if type(result) ~= "table" or type(result.tier) ~= "string" or result.tier == "Normal" then
		return nil
	end
	return {
		kind = if result.tierForced == true then "jackpot" else "luck",
		uid = if type(result.uid) == "string" then result.uid else nil,
		creatureId = if type(result.creatureId) == "string" then result.creatureId else nil,
		tier = result.tier,
		finish = if type(result.finish) == "string" then result.finish else nil,
		wildUid = if type(result.wildUid) == "string" then result.wildUid else nil,
	}
end

-- result: a TameResult; only Gold or better spins. PetPopup queues per pet (best first) and caps the screen at 3.
function LuckSpin.noteResult(result: any)
	local spec = LuckSpin.specFor(result)
	if spec then
		PetPopup.show(spec)
	end
end

function LuckSpin.start(net: any, _tap: (() -> ())?)
	net.onEvent("TameResult", LuckSpin.noteResult)
end

return LuckSpin
