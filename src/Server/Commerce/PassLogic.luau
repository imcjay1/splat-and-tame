--!strict
-- Pure reading of Roblox's pass answers. A free trial looks like a purchase everywhere except in GetPassOwnershipAsync's
-- Owned field, so this is the one place that tells them apart (docs/robux12.md A7).

local PassLogic = {}

export type Read = { owned: boolean, active: boolean, unsure: boolean? }

-- ownership: GetPassOwnershipAsync's table (nil = the call failed). owns: UserOwnsGamePassAsync's answer (nil = not asked
-- or failed). nil = Roblox did not answer: keep whatever we knew.
-- With only `owns` = true to go on we cannot tell a buyer from a trial: `unsure`. The benefits run, nothing permanent is
-- given or taken away, and the store does not offer the pass.
function PassLogic.read(ownership: any, owns: boolean?): Read?
	if type(ownership) == "table" and type(ownership.Owned) == "boolean" then
		return { owned = ownership.Owned, active = ownership.Owned or ownership.Active == true }
	end
	if type(owns) == "boolean" then
		return { owned = false, active = owns, unsure = if owns then true else nil }
	end
	return nil
end

-- After "purchase finished: true". Sale: log it, once. Trial: benefits only. Wait: Roblox has not caught up, ask again.
function PassLogic.afterPrompt(read: Read?, alreadyOwned: boolean): string
	if read == nil or not read.active or read.unsure then
		return "Wait"
	elseif read.owned then
		return if alreadyOwned then "Known" else "Sale"
	end
	return "Trial"
end

return PassLogic
