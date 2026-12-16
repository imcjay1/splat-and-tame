--!strict
-- Whether the detail card's Equip can work right now, and what to say when it cannot (UI pass 7, QA ui7b N4: with
-- no open slot the button was green and the server's "All pet slots are full" was wrong). Pure: counts in, a verdict
-- out (tests/onboard_equipgate.spec.luau).

local EquipGate = {}

export type Verdict = { enabled: boolean, reason: string?, kind: string?, swap: boolean? } -- kind: "noSlots" | "full"

-- open: open slots (stage slots earned plus pass slots); used: pets equipped; equipped: this pet is one of them.
-- nextStage: display name of the stage that opens the next slot (nil when none is left). copy: PetsCopy.detail.
function EquipGate.verdict(open: number, used: number, equipped: boolean, nextStage: string?, copy: any): Verdict
	if equipped then
		return { enabled = true } -- unequip always works
	end
	if open <= 0 then
		local text = if nextStage then string.gsub(copy.noSlotsYet, "{stage}", nextStage) else copy.noSlotsNone
		return { enabled = false, reason = text, kind = "noSlots" }
	end
	if used >= open then
		-- iPad 16 Dec: a full team showed a bare padlock on a pet that can join. Now the button says Swap and works:
		-- this pet takes the weakest team member's place (EquipGate.swapOut). `reason` says what a tap does.
		local text = if open == 1 and copy.slotsFullOne then copy.slotsFullOne else (string.gsub(copy.slotsFull, "{n}", tostring(open)))
		return { enabled = true, reason = text, kind = "full", swap = true }
	end
	return { enabled = true }
end

-- The team member a Swap sends back to the pen: the lowest power (the first equipped on a tie). team: { uid, power }.
function EquipGate.swapOut(team: { { uid: string, power: number } }): string?
	local pick: { uid: string, power: number }? = nil
	for _, m in team do
		if pick == nil or m.power < (pick :: any).power then
			pick = m
		end
	end
	return if pick then pick.uid else nil
end

return EquipGate
