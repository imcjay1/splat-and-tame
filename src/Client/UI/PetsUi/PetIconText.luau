--!strict
-- Initials for the stand-in pet icon (PetIcon): "Clovertoe" -> "Cl", "Puff Bun" -> "PB". Pure.

local PetIconText = {}

function PetIconText.initials(name: string?): string
	if type(name) ~= "string" or name == "" then
		return "?"
	end
	local words = {}
	for w in string.gmatch(name, "%a+") do
		table.insert(words, w)
	end
	if #words == 0 then
		return "?"
	end
	if #words >= 2 then
		return string.upper(string.sub(words[1], 1, 1)) .. string.upper(string.sub(words[2], 1, 1))
	end
	return string.upper(string.sub(words[1], 1, 1)) .. string.lower(string.sub(words[1], 2, 2))
end

return PetIconText
