--!strict
-- One-off celebrations that ride on a toast key (spec 5.3): the island-unlocked ribbon and the rebirth sequence.
-- Toasts.show calls Celebrations.onToast(key, params) before it shows its own toast (so the rebirth stack can hold it back).
-- Own ScreenGui (DisplayOrder 27: above the panels, below the cinematic card and SplatFx). Roblox runtime.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local FxScreen = require(script.Parent.FxScreen)
local Hud = require(script.Parent.Hud)
local HudFrame = require(script.Parent.HudFrame)
local Layout = require(script.Parent.Layout)
local Present = require(script.Parent.Present)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)
local UnlockGate = require(script.Parent.UnlockGate)
local CardLayout = require(script.Parent.CardLayout)

local Celebrations = {}

local gui: ScreenGui? = nil
local root: Frame? = nil
local scaleObj: UIScale? = nil
local busyUntil = 0
local unlockGate = UnlockGate.new()
local cardProbe: (() -> CardLayout.Span?)? = nil

-- The tier card's vertical span in design px while it is on screen (set by UI.client from Cinematics), so the unlock
-- ribbon can stack below it instead of covering it or being covered.
function Celebrations.setCardProbe(fn: () -> CardLayout.Span?)
	cardProbe = fn
end

-- Rebirth panel: the hold completed and the request is going out. Unlocks the reset causes must stay quiet.
function Celebrations.rebirthStarting()
	UnlockGate.expectRebirth(unlockGate, os.clock())
end
function Celebrations.rebirthFailed()
	UnlockGate.cancel(unlockGate)
end
-- Toasts.show asks before it queues an island-unlocked toast.
function Celebrations.allowUnlock(): boolean
	return UnlockGate.allows(unlockGate, os.clock())
end

local function ensure(): (ScreenGui, Frame)
	if gui and gui.Parent and root then
		return gui, root
	end
	local g = Ui.make("ScreenGui", {
		Name = "SplatCelebrate", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 27,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	gui = g
	root = Ui.make("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, g)
	scaleObj = Ui.make("UIScale", { Scale = 1 }, root)
	return g, root :: Frame
end

-- design-px size of the screen at the current scale
local function viewport(): (number, number, number)
	local g, r = ensure()
	local a = g.AbsoluteSize
	local scale = select(2, Layout.scaleFor(a.X, a.Y, UserInputService.TouchEnabled))
	;(scaleObj :: UIScale).Scale = scale
	r.Size = UDim2.fromScale(1 / scale, 1 / scale)
	return a.X / scale, a.Y / scale, scale
end

local function lowEffects(): boolean
	local s = ClientState.get()
	return s ~= nil and s.settings ~= nil and s.settings.lowEffects == true
end

local function islandFor(params: { [string]: any }?): any?
	if not params then
		return nil
	end
	local id = params.islandId
	if type(id) == "string" and Deps.Config.IslandById[id] then
		return Deps.Config.IslandById[id]
	end
	for _, isl in Deps.Config.Islands do
		if isl.displayName == params.island then
			return isl
		end
	end
	return nil
end

-- Full-width ribbon 28 percent from the top: drops in 0.4 s back, rays behind the name, 50 confetti in the island palette,
-- edge glow, holds 2.6 s, slides up 0.25 s.
local lastIsland, lastIslandAt = "", -10
-- Set by Cinematics (it requires this module, so no require back): true while a tame reveal is on screen.
local busyProbe: (() -> boolean)? = nil
function Celebrations.setBusyProbe(fn: () -> boolean)
	busyProbe = fn
end

local showUnlock: (string, { number }) -> ()
function Celebrations.islandUnlocked(name: string, palette: { number })
	-- Pass 7: the ribbon takes its turn in the presentation queue (Present), behind any reveal or card already up.
	Present.enqueue({
		id = "island:" .. name, priority = Present.priority.high,
		-- pass 11 summary11: a tile on the one unlock summary (the ribbon is the fallback)
		summary = { { key = "island:" .. name, kind = "island", icon = "island", label = name } },
		show = function(done: () -> ())
			local before = lastIslandAt
			showUnlock(name, palette)
			if lastIslandAt == before then
				done() -- a duplicate, or a rebirth re-unlock: nothing was shown
			else
				task.delay(0.4 + 2.6 + 0.3, done)
			end
		end,
	})
end

showUnlock = function(name: string, palette: { number })
	if name == lastIsland and os.clock() - lastIslandAt < 4 then
		return -- the gate and the server Notify both report the same unlock
	end
	if not Celebrations.allowUnlock() then
		return -- a rebirth reset re-unlocked it: the REBIRTH celebration owns the screen
	end
	lastIsland, lastIslandAt = name, os.clock()
	local g, r = ensure()
	local vw, vh = viewport()
	local c1, c2 = palette[1] or 0x6B5BFF, palette[2] or palette[1] or 0xFFC93C
	local width = math.min(vw - 24, 620)
	-- ribbon centre: 28 percent down, but never above the safe area under the coins pill and first toast rows
	local safeTop = HudFrame.safeTop(g.AbsoluteSize, 2, select(3, viewport()))
	local centreY = CardLayout.ribbonCentre(math.max(0.28 * vh, safeTop + 48 + 4), 96, if cardProbe then cardProbe() else nil, vh, safeTop + 48 + 4)
	local holder, face = Ui.surface({
		Name = "UnlockRibbon", Size = UDim2.fromOffset(width, 96), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, centreY - 140), radius = Theme.radius.large, elevation = 3, fill = c1, canvas = true, ZIndex = 5,
	}, r)
	-- the ribbon face is a CanvasGroup: its colour goes on the background frame so the title and icon stay white
	Ui.setCanvasGradient(face, Theme.lerpHex(c1, 0xFFFFFF, 0.12), c2, 0)
	local rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(width / 2, 48), Size = UDim2.fromOffset(120, 120), ZIndex = 3, Active = false }, holder)
	local sub = Ui.text({ text = Copy.celebrate.islandUnlocked, type = "body", colour = Theme.colours.white, Size = UDim2.new(1, -120, 0, 24), Position = UDim2.fromOffset(100, 12), align = Enum.TextXAlignment.Left, ZIndex = 8 }, face)
	sub.Name = "Sub"
	local title = Ui.text({ text = name, type = "title", colour = Theme.colours.white, Size = UDim2.new(1, -120, 0, 44), Position = UDim2.fromOffset(100, 38), align = Enum.TextXAlignment.Left, scaled = true, ZIndex = 8 }, face)
	title.Name = "IslandName"
	local icon = Ui.icon("island", 56, Theme.colours.white, holder)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromOffset(48, 48)
	icon.ZIndex = 9
	Motion.tween(holder, 0.4, "back", { Position = UDim2.new(0.5, 0, 0, centreY) })
	Motion.pop(icon, { delay = 0.15, peak = 1.3 })
	local rays: any = nil
	task.delay(0.6, function()
		rays = Motion.rays(rayHost, c2)
	end)
	local abs = g.AbsoluteSize
	task.delay(0.5, function()
		Motion.confetti(Vector2.new(abs.X / 2, centreY * abs.Y / vh), 50, { c1, c2, palette[3] or 0xFFFFFF, 0xFFFFFF })
	end)
	if not lowEffects() then
		FxScreen.fadeEdge(c1, 0.6, 0.3)
		task.delay(1.0, function()
			FxScreen.fadeEdge(c1, 0, 0.5)
		end)
	end
	Audio.play("goalDone", 0.9)
	task.delay(0.4 + 2.6, function()
		if rays then
			rays:cancel(false)
		end
		Motion.tween(holder, 0.25, "exit", { Position = UDim2.new(0.5, 0, 0, centreY - 160) }):onDone(function()
			Motion.cancelAll(holder)
			holder:Destroy()
		end)
	end)
end

-- Rebirth, 2.2 s, not skippable (spec 5.3). `oldMult` and `newMult` are the income multipliers.
local rebirthNow: (number, number) -> ()
function Celebrations.rebirth(oldMult: number, newMult: number)
	-- island re-unlocks are suppressed from now, not from when the stack gets its turn on screen
	UnlockGate.rebirthDone(unlockGate, os.clock())
	Present.enqueue({
		id = "rebirth", priority = Present.priority.urgent,
		show = function(done: () -> ())
			local before = busyUntil
			rebirthNow(oldMult, newMult)
			if busyUntil == before then
				done()
			else
				task.delay(2.6, done)
			end
		end,
	})
end

rebirthNow = function(oldMult: number, newMult: number)
	local g, r = ensure()
	local now = os.clock()
	if now < busyUntil then
		return
	end
	busyUntil = now + 2.4
	UnlockGate.rebirthDone(unlockGate, now)
	-- "Rebirth N complete" waits until the stack has gone (spec 5.3: toast after), and nothing else shows over it
	Toasts.setPaused(true, "rebirth")
	task.delay(2.2, function()
		Toasts.setPaused(false, "rebirth")
	end)
	local _, _, scale = viewport()
	local abs = g.AbsoluteSize
	Hud.setHidden(true)
	Motion.flash(0xFFFFFF, 0.8, 0.5) -- capped at 0.35 in reduced motion by Motion
	if not lowEffects() then
		FxScreen.fadeEdge(Theme.grad.gold.top, 0.5, 0.3)
	end
	local stack = Ui.make("Frame", { Name = "RebirthStack", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(420, 190), ZIndex = 6, Active = false }, r)
	local sc = Ui.make("UIScale", { Scale = 2 }, stack)
	local rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(300, 300), ZIndex = 3, Active = false }, stack)
	local word = Ui.text({ text = Copy.celebrate.rebirth, type = "hero", colour = Theme.colours.white, Size = UDim2.new(1, 0, 0, 84), Position = UDim2.fromOffset(0, 10), ZIndex = 7 }, stack)
	Ui.textGradient(word, "gold")
	local mult = Ui.text({ text = "x" .. Format.value(oldMult), type = "display", colour = Theme.colours.white, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromOffset(0, 100), ZIndex = 7 }, stack)
	Ui.textGradient(mult, "coin")
	word.TextTransparency = 1
	mult.TextTransparency = 1
	task.delay(0.2, function()
		word.TextTransparency = 0
		mult.TextTransparency = 0
		Motion.tween(sc, 0.18, "backIn", { Scale = 1 })
		Motion.rays(rayHost, Theme.grad.gold.top)
		Audio.play("flashStinger", 0.9)
	end)
	task.delay(0.5, function()
		Motion.countTo(mult, oldMult, newMult, 0.4, function(v: number): string
			return "x" .. Format.value(v)
		end)
		local palette = { Theme.grad.gold.top, 0xFFFFFF, Theme.grad.gold.bottom }
		Motion.confetti(Vector2.new(abs.X * 0.08, abs.Y * 0.95), 30, palette)
		Motion.confetti(Vector2.new(abs.X * 0.92, abs.Y * 0.95), 30, palette)
	end)
	task.delay(1.6, function()
		local target = Hud.coinsTarget()
		local toPos = UDim2.fromScale(0.5, 0.1)
		if target then
			local c = (target.AbsolutePosition + target.AbsoluteSize / 2) / scale
			toPos = UDim2.fromOffset(c.X, c.Y)
		end
		Motion.tween(sc, 0.3, "exit", { Scale = 0.15 })
		Motion.tween(stack, 0.3, "exit", { Position = toPos })
		FxScreen.fadeEdge(Theme.grad.gold.top, 0, 0.4)
		Hud.setHidden(false)
		task.delay(0.35, function()
			Motion.cancelAll(stack)
			stack:Destroy()
		end)
	end)
end

function Celebrations.onToast(key: string, params: { [string]: any }?)
	if key == "IslandUnlocked" then
		if not Celebrations.allowUnlock() then
			return
		end
		local isl = islandFor(params)
		local name = if params and type(params.island) == "string" then params.island elseif isl then isl.displayName else nil
		-- pass 7: the island's first gate already plays its moment (NEW ISLAND); a second card would stack
		if isl then
			local firstStage = Deps.stages.byOrder and (function(): any
				for _, st in Deps.Config.Stages do
					if st.island == isl.id and st.index == 1 then
						return st
					end
				end
				return nil
			end)()
			local ok, SB = pcall(require, script.Parent.StageBanner)
			if firstStage and ok and type(SB) == "table" and (SB :: any).recentGate(firstStage.id, 30) then
				return
			end
		end
		if name then
			Celebrations.islandUnlocked(name, if isl then isl.palette else {})
		end
	elseif key == "RebirthDone" and params then
		local n = tonumber(params.rebirths)
		local new = tonumber(params.multiplier)
		if n and new then
			local old = Deps.rebirthCosts.rebirthMultiplier(Deps.Config.Economy, math.max(0, n - 1))
			Celebrations.rebirth(old, new)
		end
	end
end

-- Kept for the entry modules: nothing to wire up, the toast path drives everything.
function Celebrations.init() end

return Celebrations
