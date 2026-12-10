--!strict
-- In-memory stand-in for a DataStore, used in Studio without API access and in tests. Pure.
-- Values are deep-copied on the way in and out, like real serialisation, so aliasing bugs show up.

local MemoryStore = {}
MemoryStore.__index = MemoryStore

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

export type Store = typeof(setmetatable({} :: { values: { [string]: any } }, MemoryStore))

function MemoryStore.new(): Store
	return setmetatable({ values = {} }, MemoryStore)
end

-- Same contract as DataStore:UpdateAsync: transform(old) returns the new value, or nil to cancel.
-- Returns the stored value after the call.
function MemoryStore.update(self: Store, key: string, transform: (any) -> any): any
	local new = transform(deepCopy(self.values[key]))
	if new ~= nil then
		self.values[key] = deepCopy(new)
	end
	return deepCopy(self.values[key])
end

function MemoryStore.get(self: Store, key: string): any
	return deepCopy(self.values[key])
end

return MemoryStore
