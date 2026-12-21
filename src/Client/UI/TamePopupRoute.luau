--!strict
-- Pass 11 QA3 (Studio p11d: plain repeat tames felt flat, no popup seen above the animal): which PetPopup kind a
-- TameResult shows, for every variant: new species, a repeat, a luck tier, the jackpot, a pen-resting tame and the
-- first hatch. Every tame gets one beat above its animal. Pure (tests/qa11c_tamepop.spec.luau); UI.client calls it.
--   TamePopupRoute.kind(result, action) -> kind?, via?
--     action: the client's verdict ("reveal" | "toast" | "defer" | "jackpot" | "hatch")
--     via:    "luck" (LuckSpin's own TameResult listener shows it) or "ui" (UI.client shows it)

local TamePopupRoute = {}

function TamePopupRoute.kind(result: any, action: string): (string?, string?)
	if type(result) ~= "table" then
		return nil, nil
	end
	if type(result.tier) == "string" and result.tier ~= "Normal" then
		-- Gold or better spins above the pet (LuckSpin.noteResult); a hatched one spins from the hatch screen too
		return if result.tierForced == true then "jackpot" else "luck", "luck"
	end
	if action == "hatch" or result.firstHatch == true then
		return "hatch", "ui"
	end
	if action == "defer" then
		return nil, nil -- a reveal waiting for a panel to close: its popup comes with the reveal
	end
	local shiny = type(result.finish) == "string" and result.finish ~= "None"
	if action == "reveal" or action == "jackpot" then
		if shiny then
			return "shiny", "ui"
		elseif result.isNewToIndex == true then
			return "new", "ui"
		end
	end
	-- a repeat (and a pen-resting tame, whose pet goes to rest): the "+1" above it, never nothing
	return "caught", "ui"
end

return TamePopupRoute
