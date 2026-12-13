--!strict
-- Generic object pool. Pure: the caller supplies make, reset and destroy, so Lune can test it with plain
-- tables and the runtime uses it for Parts, emitters, billboards and beams.
-- acquire() hands back a free object (or makes one); release() resets it and keeps it while there are fewer
-- than `max` free ones, otherwise destroys it. Releasing twice is ignored.

local FxPool = {}
FxPool.__index = FxPool

export type Pool<T> = {
	make: () -> T,
	reset: (T) -> (),
	destroy: (T) -> (),
	max: number,
	free: { T },
	busy: { [T]: boolean },
	made: number,
	reused: number,
}

function FxPool.new<T>(make: () -> T, reset: (T) -> (), destroy: ((T) -> ())?, max: number?): Pool<T>
	local self = {
		make = make,
		reset = reset,
		destroy = destroy or function(_: T) end,
		max = max or 16,
		free = {},
		busy = {},
		made = 0,
		reused = 0,
	}
	return setmetatable(self, FxPool) :: any
end

function FxPool.acquire<T>(self: Pool<T>): T
	local n = #self.free
	local obj: T
	if n > 0 then
		obj = self.free[n]
		self.free[n] = nil
		self.reused += 1
	else
		obj = self.make()
		self.made += 1
	end
	self.busy[obj] = true
	return obj
end

-- Returns true when the object went back to the pool, false when it was destroyed (or was not ours).
function FxPool.release<T>(self: Pool<T>, obj: T): boolean
	if not self.busy[obj] then
		return false
	end
	self.busy[obj] = nil
	if #self.free < self.max then
		self.reset(obj)
		table.insert(self.free, obj)
		return true
	end
	self.destroy(obj)
	return false
end

function FxPool.inUse<T>(self: Pool<T>): number
	local n = 0
	for _ in self.busy do
		n += 1
	end
	return n
end

function FxPool.freeCount<T>(self: Pool<T>): number
	return #self.free
end

-- Destroys every free object (busy ones stay with their users).
function FxPool.drain<T>(self: Pool<T>)
	for _, obj in self.free do
		self.destroy(obj)
	end
	table.clear(self.free)
end

return FxPool
