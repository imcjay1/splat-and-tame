--!strict
-- Validates remote arguments against the ArgSpec lists in Remotes.luau.
-- Pure apart from typeof(), which Roblox and Lune both provide.

local Validate = {}

local MAX_STRING = 64
local MAX_ABS_NUMBER = 1e13 -- above epoch seconds and GetServerTimeNow (~1.8e9), below float precision trouble

local function finite(n: number): boolean
	return n == n and n > -math.huge and n < math.huge and math.abs(n) <= MAX_ABS_NUMBER
end

local function checkOne(value: any, typeName: string): boolean
	local optional = string.sub(typeName, -1) == "?"
	local base = if optional then string.sub(typeName, 1, -2) else typeName
	if value == nil then
		return optional
	end
	local t = typeof(value)
	if base == "number" then
		return t == "number" and finite(value)
	elseif base == "integer" then
		return t == "number" and finite(value) and math.floor(value) == value
	elseif base == "string" then
		return t == "string" and #value <= MAX_STRING
	elseif base == "boolean" then
		return t == "boolean"
	elseif base == "Vector3" then
		return t == "Vector3" and finite(value.X) and finite(value.Y) and finite(value.Z)
	elseif base == "table" then
		return t == "table"
	end
	return false
end

-- args: the values received (after the Player for C2S). Returns ok, failingArgName.
function Validate.args(specs: { { name: string, type: string } }, args: { any }, argCount: number): (boolean, string?)
	if argCount > #specs then
		return false, "<extra>"
	end
	for i, spec in ipairs(specs) do
		if not checkOne(args[i], spec.type) then
			return false, spec.name
		end
	end
	return true, nil
end

Validate._checkOne = checkOne
return Validate
