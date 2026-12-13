--!strict
-- Global live-particle budget for the pass-4 in-world FX layer. Pure: no requires, no Roblox globals;
-- the caller passes the config table (Config.Fx.budget) and the clock.
--
-- Two kinds of load:
--   bursts   Emit(n) calls. Each is booked with the time its particles die and frees itself then.
--   standing continuous emitters (ambient layers, auras, trails' sparkle streams). Each registers the
--            live particles it wants (rate x lifetime) and reads back a scale 0..1 to apply to its rate.
-- Priorities (cinematic > tame > reward > ambient): a request at a priority may fill the cap only up to its
-- ceiling share, so lower priorities always leave room above them. Standing loads are re-granted highest
-- priority first after every change, so a burst squeezes the ambience instead of being refused.

local FxBudget = {}
FxBudget.__index = FxBudget

export type Config = {
	caps: { [string]: number },
	priorities: { [string]: number },
	ceilings: { [string]: number },
	lowScale: number,
	lowAmbient: number,
	minBurst: number,
}

type Burst = { n: number, ends: number, priority: string }
type Standing = { want: number, granted: number, priority: string }

export type Budget = typeof(setmetatable(
	{} :: {
		cfg: Config,
		form: string,
		low: boolean,
		bursts: { Burst },
		standing: { [string]: Standing },
		now: number,
	},
	FxBudget
))

function FxBudget.new(cfg: Config, form: string?, low: boolean?): Budget
	local self = setmetatable({
		cfg = cfg,
		form = form or "desktop",
		low = low == true,
		bursts = {},
		standing = {},
		now = 0,
	}, FxBudget)
	return self
end

-- Effective cap for the device and the Low effects setting.
function FxBudget.cap(self: Budget): number
	local c = self.cfg.caps[self.form] or self.cfg.caps.phone or 120
	if self.low then
		c = c * self.cfg.lowScale
	end
	return math.floor(c)
end

-- Multiplier every effect applies to its own counts before it asks: Low effects halves bursts and cuts
-- the ambience to lowAmbient.
function FxBudget.scaleFor(self: Budget, priority: string): number
	if not self.low then
		return 1
	end
	if priority == "ambient" then
		return self.cfg.lowAmbient
	end
	return self.cfg.lowScale
end

local function ceilingOf(self: Budget, priority: string): number
	return (self.cfg.ceilings[priority] or 0) * FxBudget.cap(self)
end

local function rank(self: Budget, priority: string): number
	return self.cfg.priorities[priority] or 0
end

-- Drops bursts whose particles are dead. Call with the current clock (os.clock on Roblox).
function FxBudget.tick(self: Budget, now: number)
	self.now = now
	local list = self.bursts
	local i = 1
	while i <= #list do
		if list[i].ends <= now then
			list[i] = list[#list]
			list[#list] = nil
		else
			i += 1
		end
	end
end

function FxBudget.burstLive(self: Budget): number
	local n = 0
	for _, b in self.bursts do
		n += b.n
	end
	return n
end

local function standingAtOrAbove(self: Budget, r: number, except: string?): number
	local n = 0
	for key, s in self.standing do
		if key ~= except and rank(self, s.priority) >= r then
			n += s.granted
		end
	end
	return n
end

-- Live particles right now (bursts plus granted standing loads).
function FxBudget.live(self: Budget): number
	local n = FxBudget.burstLive(self)
	for _, s in self.standing do
		n += s.granted
	end
	return n
end

-- Re-grants every standing load, highest priority first, inside each one's ceiling.
function FxBudget.rebalance(self: Budget)
	local keys = {}
	for key in self.standing do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local ra, rb = rank(self, self.standing[a].priority), rank(self, self.standing[b].priority)
		if ra ~= rb then
			return ra > rb
		end
		return a < b
	end)
	local used = FxBudget.burstLive(self)
	for _, key in keys do
		local s = self.standing[key]
		local room = math.max(0, ceilingOf(self, s.priority) - used)
		s.granted = math.min(s.want, room)
		used += s.granted
	end
end

-- Books a burst of `count` particles living `lifetime` seconds. Returns how many may be emitted (0..count).
-- Bursts are never squeezed later; standing loads below this priority give way on the next rebalance.
function FxBudget.request(self: Budget, priority: string, count: number, lifetime: number, now: number?): number
	if now then
		FxBudget.tick(self, now)
	end
	if count <= 0 then
		return 0
	end
	local r = rank(self, priority)
	local room = ceilingOf(self, priority) - FxBudget.burstLive(self) - standingAtOrAbove(self, r, nil)
	room = math.floor(room)
	if room <= 0 then
		return 0
	end
	local granted = math.min(math.floor(count), room)
	if granted < self.cfg.minBurst then
		granted = math.min(self.cfg.minBurst, room)
	end
	table.insert(self.bursts, { n = granted, ends = self.now + math.max(0, lifetime), priority = priority })
	FxBudget.rebalance(self)
	return granted
end

-- Registers or updates a continuous load. Returns the scale 0..1 to apply to the emitter's rate.
function FxBudget.setStanding(self: Budget, key: string, priority: string, want: number): number
	local s = self.standing[key]
	if not s then
		s = { want = 0, granted = 0, priority = priority }
		self.standing[key] = s
	end
	s.want = math.max(0, want)
	s.priority = priority
	FxBudget.rebalance(self)
	return FxBudget.standingScale(self, key)
end

function FxBudget.standingScale(self: Budget, key: string): number
	local s = self.standing[key]
	if not s or s.want <= 0 then
		return 0
	end
	return math.clamp(s.granted / s.want, 0, 1)
end

function FxBudget.release(self: Budget, key: string)
	if self.standing[key] then
		self.standing[key] = nil
		FxBudget.rebalance(self)
	end
end

-- Device form ("desktop" | "tablet" | "phone") and Low effects; re-grants at once.
function FxBudget.setDevice(self: Budget, form: string, low: boolean)
	if form ~= self.form or low ~= self.low then
		self.form = form
		self.low = low
		FxBudget.rebalance(self)
	end
end

return FxBudget
