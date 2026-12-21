--!strict
-- Pass 11 luck tiers (W3): the upgrade spin. When a tame lands Gold, Rainbow or Cosmic the server's TameResult
-- carries `tier`; this plays a coloured medallion high on the screen that ticks through the tier colours, slows
-- down (Logic/Luck.spinPlan) and lands with a burst that grows per tier: Gold a gold burst and edge glow;
-- Rainbow a cycling rainbow ring, screen flash and shake; Cosmic all of that, bigger and longer, with the Jackpot
-- stinger. Wordless: colour, motion and one number ("x2.5"). Non-blocking (nothing is Active, never centre-screen)
-- so it is allowed during the tutorial. No per-frame handler: ticks are task.delay, motion is Motion tweens.
-- Sounds: LuckSpin per tick, LuckLand_Gold / LuckLand_Rainbow / Jackpot on landing (W6 adds the keys; a missing
-- key plays nothing). Tapping the medallion opens the odds panel once it is unlocked.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Audio = require(script.Parent.Audio)
local FxScreen = require(script.Parent.FxScreen)
local LuckModel = require(script.Parent.LuckModel)
local Motion = require(script.Parent.Motion)
local Ui: any = require(script.Parent.UiKit)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Luck = require(Shared:WaitForChild("Logic"):WaitForChild("Luck")) :: any

local LuckSpin = {}

local gui: ScreenGui? = nil
local queue: { any } = {}
local playing = false
local onTap: () -> () = function() end

local RAINBOW = { 0xFF4D4D, 0xFFB23D, 0xFFE84D, 0x4DE07A, 0x4DB8FF, 0x9A6BFF, 0xFF5FD2 }

local function cfg(): any
	return Config.LuckTiers or Luck.DEFAULT_TIERS
end

local function sound(key: string, volume: number?)
	local keys = Config.Sounds and Config.Sounds.keys
	if type(keys) == "table" and keys[key] ~= nil then
		pcall(Audio.play, key, volume)
	end
end

local function rainbowGradient(parent: Instance): UIGradient
	local points = {}
	for i, hex in RAINBOW do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#RAINBOW - 1), Ui.rgb(hex)))
	end
	return Ui.make("UIGradient", { Color = ColorSequence.new(points) }, parent)
end

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	gui = Ui.make("ScreenGui", {
		Name = "LuckSpin", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 30,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	return gui :: ScreenGui
end

-- One spin, start to finish. done() runs when it has faded out so spins never overlap.
local function play(result: any, done: () -> ())
	local c = cfg()
	local tier: string = result.tier
	local plan = Luck.spinPlan(tier, c)
	if #plan.ticks == 0 then
		done()
		return
	end
	local look = LuckModel.landing(tier)
	local reduced = Motion.isReduced()
	local root = ensureGui()
	-- High on the screen (18% down, centred left-right): above the action, clear of the centre box.
	local holder = Ui.make("Frame", {
		Name = "Medallion", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.fromOffset(92, 92), Active = false,
	}, root)
	local behind = Ui.make("Frame", { Name = "Behind", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, holder)
	local disc = Ui.make("TextButton", {
		Name = "Disc", Text = "", AutoButtonColor = false, BackgroundColor3 = Ui.rgb(0xFFFFFF), BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 3,
	}, holder)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	local ring = Ui.make("UIStroke", { Thickness = 6, Color = Ui.rgb(0x1B1D42), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, disc)
	local icon = Ui.icon("stat_luck", 56, 0xFFFFFF, disc)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 4
	disc.Activated:Connect(function()
		onTap()
	end)
	Motion.popIn(holder)

	local i = 0
	local function tick()
		i += 1
		if not holder.Parent then
			done()
			return
		end
		local id = plan.ticks[i]
		local t = Luck.tierOf(id, c)
		disc.BackgroundColor3 = Ui.rgb(t.colour)
		local g = disc:FindFirstChildOfClass("UIGradient")
		if g then
			g:Destroy()
		end
		if id == "Rainbow" or id == "Cosmic" then
			rainbowGradient(disc).Rotation = (i * 47) % 360
		end
		-- the tick climbs in pitch as the spin slows: the ear hears it getting closer
		sound("LuckSpin", 0.5 + 0.5 * i / #plan.ticks)
		if not reduced then
			Motion.punch(disc, 0.04)
		end
		if i < #plan.ticks then
			task.delay(plan.gaps[i], tick)
			return
		end
		-- Landed.
		local landed = Luck.tierOf(tier, c)
		sound(LuckModel.landSound(tier, result.tierForced == true), 1)
		Motion.tween(Motion.scaleOf(holder), 0.25, "back", { Scale = look.scale })
		Motion.rays(behind, landed.colour)
		ring.Color = Ui.rgb(landed.colour)
		ring.Thickness = 8
		if look.rainbow then
			local g2 = disc:FindFirstChildOfClass("UIGradient") or rainbowGradient(disc)
			Motion.loop(g2, 1.2, "linear", { Rotation = (g2 :: UIGradient).Rotation + 360 })
		end
		if look.flash > 0 then
			Motion.flash(landed.colour, look.flash, 0.6)
		end
		if look.edge > 0 then
			FxScreen.fadeEdge(landed.colour, look.edge, 0.25)
			task.delay(look.hold, function()
				FxScreen.fadeEdge(landed.colour, 0, 0.6)
			end)
		end
		if look.shake then
			Motion.shake(holder, { amplitude = if tier == "Cosmic" then 10 else 6 })
		end
		if look.confetti > 0 then
			local palette = if look.rainbow then RAINBOW else { landed.colour, 0xFFFFFF, 0xFFE84D }
			Motion.confetti(disc.AbsolutePosition + disc.AbsoluteSize / 2, look.confetti, palette, {})
		end
		-- the one number: how much stronger the pet is
		local mult = Ui.text({ text = "x" .. tostring(landed.power), type = "value", Size = UDim2.fromOffset(120, 34),
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 10), ZIndex = 5 }, holder)
		Motion.popIn(mult, { delay = 0.1 })
		task.delay(look.hold, function()
			if holder.Parent then
				Motion.fade(disc, 1, 0.35)
				Motion.fade(mult, 1, 0.35)
				task.delay(0.4, function()
					holder:Destroy()
					done()
				end)
			else
				done()
			end
		end)
	end
	task.delay(0.15, tick)
end

local function pump()
	if playing then
		return
	end
	local nextResult = table.remove(queue, 1)
	if nextResult == nil then
		return
	end
	playing = true
	play(nextResult, function()
		playing = false
		pump()
	end)
end

-- result: a TameResult; only Gold or better spins. At most 3 wait (a burst of tames shows the best first).
function LuckSpin.noteResult(result: any)
	if type(result) ~= "table" or type(result.tier) ~= "string" or result.tier == "Normal" then
		return
	end
	table.insert(queue, result)
	table.sort(queue, function(a, b)
		return Luck.tierIndex(a.tier, cfg()) > Luck.tierIndex(b.tier, cfg())
	end)
	while #queue > 3 do
		table.remove(queue)
	end
	pump()
end

function LuckSpin.start(net: any, tap: (() -> ())?)
	if tap then
		onTap = tap
	end
	net.onEvent("TameResult", LuckSpin.noteResult)
end

return LuckSpin
