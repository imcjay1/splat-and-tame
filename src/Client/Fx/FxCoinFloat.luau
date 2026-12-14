--!strict
-- Pass 9: coin numbers in the world.
--   FxCoinFloat.float(pos | part, coins, scale?)  a "+n" that pops, rises and fades; bigger for bigger sums
--                                                  (log scale, capped), gold to orange as the value climbs.
--   Fx.play("incomeTick", { model | pos, coins })  the reusable pen income tick: a coin hops up off the target with
--                                                  a few sparkles and a small "+n". At most one per target per
--                                                  minGap seconds, so a busy pen never spams.
-- Floats are pooled BillboardGuis capped per quality tier (Config.Fx.coinFloat.max): the oldest goes first.
-- The number format is the HUD's own (UI/Format.coins), so "+1.2K" here reads like the coin counter.

local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxCoinModel = require(script.Parent.FxCoinModel)
local FxPool = require(script.Parent.FxPool)

local Format: any = nil
do
	local ui = script.Parent.Parent:FindFirstChild("UI")
	local mod = ui and ui:FindFirstChild("Format")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			Format = m
		end
	end
end

local Cfg = FxKit.cfg
local F = Cfg.coinFloat
local T = Cfg.incomeTick

local FxCoinFloat = {}

type Float = { part: Part, gui: BillboardGui, label: TextLabel, stroke: UIStroke, born: number, alive: boolean }

local pool: any = FxPool.new(function(): Float
	local p = FxKit.quietPart("FxCoinFloat")
	local g = Instance.new("BillboardGui")
	g.LightInfluence = 0
	g.AlwaysOnTop = true
	g.MaxDistance = F.maxDistance
	g.Enabled = false
	g.Adornee = p
	g.Parent = p
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.LuckiestGuy -- Theme7 hero face: numbers read like the HUD's
	l.TextScaled = false
	l.Parent = g
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = FxKit.c3(F.ink)
	s.Parent = l
	p.Parent = FxKit.folder()
	return { part = p, gui = g, label = l, stroke = s, born = 0, alive = false }
end, function(f: Float)
	f.alive = false
	f.gui.Enabled = false
	f.part.CFrame = CFrame.new(0, -10000, 0)
end, function(f: Float)
	f.part:Destroy()
end, 10)

local live: { Float } = {}

local function text(coins: number): string
	local n = math.max(0, math.floor(coins + 0.5))
	local s = if Format then Format.coins(n) else tostring(n)
	return "+" .. s
end

local function targetPos(target: any): Vector3?
	if typeof(target) == "Vector3" then
		return target
	elseif typeof(target) == "Instance" then
		if target:IsA("BasePart") then
			return target.Position + Vector3.new(0, target.Size.Y * 0.5, 0)
		elseif target:IsA("Model") then
			local ok, cf, size = pcall(function()
				local c, s = target:GetBoundingBox()
				return c, s
			end)
			if ok and typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
				return cf.Position + Vector3.new(0, size.Y * 0.5, 0)
			end
		end
	end
	return nil
end

-- A "+coins" float over `target` (Vector3, BasePart or Model). scale multiplies the value's own size (ticks: 0.7).
function FxCoinFloat.float(target: any, coins: number, scale: number?)
	if type(coins) ~= "number" or coins <= 0 then
		return
	end
	local at = targetPos(target)
	if not at then
		return
	end
	local cap = F.max[FxKit.form()] or F.max.phone
	if FxKit.low() then
		cap = math.max(1, math.floor(cap * 0.5))
	end
	while #live >= cap do
		local oldest = table.remove(live, 1)
		if oldest then
			pool:release(oldest)
		end
	end
	local f: Float = pool:acquire()
	f.alive = true
	f.born = os.clock()
	table.insert(live, f)
	local k = FxCoinModel.scale(coins, F) * (scale or 1)
	local px = F.textSize * k
	f.label.Text = text(coins)
	f.label.TextColor3 = FxKit.c3(FxCoinModel.colour(coins, F))
	f.label.TextTransparency = 1
	f.stroke.Transparency = 1
	f.gui.Size = UDim2.fromOffset(px * 5, px * 1.4)
	local base = (at :: Vector3) + Vector3.new(0, F.lift, 0)
	f.part.CFrame = CFrame.new(base)
	f.gui.Enabled = true
	local reduced = FxKit.reduced()
	FxKit.every(function(_dt, age)
		if not f.alive then
			return false
		end
		local rise, alpha = FxCoinModel.motion(age, F.time)
		local pop = if reduced then 1 else FxCoinModel.pop(age)
		f.part.CFrame = CFrame.new(base + Vector3.new(0, F.rise * rise, 0))
		f.label.TextSize = math.floor(px * pop + 0.5)
		f.label.TextTransparency = alpha
		f.stroke.Transparency = alpha
		if age >= F.time then
			local i = table.find(live, f)
			if i then
				table.remove(live, i)
			end
			pool:release(f)
			return false
		end
		return true
	end)
end

---------------------------------------------------------------- income tick
local lastTick: { [any]: number } = {}

-- Fx.play("incomeTick", { model? | part? | pos?, coins }): the pen's income tick. Silent when the target is far
-- from the camera (nobody would see it) or ticked under minGap ago.
function FxCoinFloat.incomeTick(opts: any)
	local target = opts.model or opts.part or opts.pos
	local at = targetPos(target)
	if not at then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam and ((at :: Vector3) - cam.CFrame.Position).Magnitude > F.maxDistance then
		return
	end
	local now = os.clock()
	local n = 0
	for k, t in lastTick do
		n += 1
		if now - t > 10 then
			lastTick[k] = nil -- forget old targets so a long session does not hold every pen model
		end
	end
	if n > 64 then
		table.clear(lastTick)
	end
	if not FxCoinModel.tickAllowed(lastTick, target, now, T.minGap) then
		return
	end
	local pos = at :: Vector3
	local coin = FxKit.coin(pos)
	coin.gui.Size = UDim2.fromScale(Cfg.coins.size * 0.7, Cfg.coins.size * 0.7)
	FxKit.every(function(_dt, age)
		local a = math.clamp(age / T.time, 0, 1)
		local hop = math.sin(a * math.pi) * T.hop + a * T.hop * 0.5
		coin.part.CFrame = CFrame.new(pos + Vector3.new(0, hop, 0))
		coin.image.Rotation = (age * 540) % 360
		coin.image.ImageTransparency = math.clamp((a - 0.6) / 0.4, 0, 1)
		if a >= 1 then
			FxKit.releaseCoin(coin)
			return false
		end
		return true
	end)
	FxKit.burst(pos + Vector3.new(0, 0.5, 0), { tex = "sparkle_4pt", size = { 0.4, 0 }, life = { 0.35, 0.6 }, speed = { 2, 5 },
		spread = 35, accel = { 0, 5, 0 }, light = 1 }, T.sparkles, { priority = "reward", colour = { 0xFFF0A8, 0xFFC93C } })
	if type(opts.coins) == "number" and opts.coins > 0 then
		FxCoinFloat.float(pos, opts.coins, T.scale)
	end
end

-- Floats on screen now (DevChecks).
function FxCoinFloat.count(): number
	return #live
end

return FxCoinFloat
