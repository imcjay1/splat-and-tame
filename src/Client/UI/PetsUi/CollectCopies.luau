--!strict
-- The copies count on the collect toast row (design sections 3, 7 and 8): "Puff Bun collected. Copies 4/5". Pure.
-- Shown only once Fusion is unlocked, so a new player is not shown a number that means nothing yet. `have` prefers
-- TameResult.copies (the server's count after this tame) over client state, which may not have patched yet.

local CollectCopies = {}

function CollectCopies.have(result: any, stateCopies: number?): number?
	if type(result) == "table" then
		local c = result.copies
		if type(c) == "number" and c == c and c >= 0 then
			return math.floor(c)
		elseif type(c) == "table" and type(result.creatureId) == "string" then
			local v = c[result.creatureId]
			if type(v) == "number" and v == v and v >= 0 then
				return math.floor(v)
			end
		end
	end
	if type(stateCopies) == "number" and stateCopies == stateCopies then
		return math.max(0, math.floor(stateCopies))
	end
	return nil
end

-- template = PetsCopy.toast.collectCopies ("{text}. Copies {have}/{need}"); ready = PetsCopy.toast.collectReady
-- ("{text}. Ready to fuse"), used once the copies reach the need, so the row never reads "Copies 6/5" (QA pass 4,
-- B9). need nil (nothing left to fuse) keeps the plain line.
function CollectCopies.text(template: string, ready: string, baseText: string, fusionOpen: boolean, have: number?, need: number?): string
	if not fusionOpen or have == nil or need == nil or need <= 0 then
		return baseText
	end
	if have >= need then
		template = ready
	end
	local out = string.gsub(template, "{text}", function()
		return baseText
	end)
	out = string.gsub(out, "{have}", tostring(have))
	out = string.gsub(out, "{need}", tostring(need))
	return out
end

return CollectCopies
